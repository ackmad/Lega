"""Exercise media index reset and protection queries on synthetic SQLite data."""
import re
import sqlite3
from pathlib import Path

native = Path(__file__).resolve().parents[2] / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
source = '\n'.join((native / f'{name}.kt').read_text() for name in (
    'MediaInventory', 'ScanStore', 'DuplicateStore', 'SimilarStore', 'ReviewStore',
    'PhotoStore', 'ReceiptStore', 'CleanupStore', 'TrashStore'))
db = sqlite3.connect(':memory:')
db.row_factory = sqlite3.Row
queries = re.findall(r'"""(.*?)"""', source, re.S)
for sql in queries:
    if sql.startswith('CREATE'):
        db.execute(sql)


def execute(prefix, params=()):
    [sql] = [q for q in queries if q.startswith(prefix)]
    return db.execute(sql, params)


def scan(session):
    execute('INSERT OR REPLACE INTO scan_sources', (session, 'v', 0, 'v1', 7))
    for i in range(1, 47):
        db.execute("""INSERT INTO files(session,volume,media_id,video,uri,generation,size,favorite)
                      VALUES (?,'v',?,0,'fixture',7,100,?)""", (session, i, i >= 6))
    db.execute('INSERT INTO published(id,session,finished,partial) VALUES(1,?,100,0)', (session,))


scan('old')
for media_id in (1, 2, 6):
    execute('INSERT INTO saved_media', ('old', 'v', media_id))
db.execute("INSERT INTO saved_media VALUES ('other',1,0,'v1',7,100)")
db.execute("INSERT INTO media_choices VALUES ('old','v',3,'select','test')")
db.execute("INSERT INTO media_choices VALUES ('old','v',4,'skip',NULL)")
db.execute("INSERT INTO scan_sessions VALUES (1,'staging','full','paused')")
db.execute("INSERT INTO receipt_checks VALUES ('v',5,'v1',7,100,1,'likely',1,'old')")
db.execute("INSERT INTO receipt_checks VALUES ('v',3,'v1',7,100,1,'clear',0,NULL)")
db.execute("INSERT INTO trash_run VALUES (1,'test','old',1,NULL,50,NULL)")
db.execute("INSERT INTO trash_items VALUES (0,'v',99,0,'v1',100,7,1,'unknown',NULL)")
db.commit()
reset = source.split('fun clearMediaIndex', 1)[1].split('fun pending(', 1)[0]
tables = re.findall(r'"(\w+)"', reset.split('listOf(', 1)[1].split('))', 1)[0])
all_tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
assert set(tables) == all_tables - {'saved_media', 'trash_items', 'trash_run', 'receipt_checks'}
assert reset.index('trash.requireIdle()') < reset.index('db.delete')
pending = re.search(r'"(SELECT operation FROM trash_run [^"]+)"', source).group(1)
assert db.execute(pending).fetchone()[0] == 'test'
db.execute('UPDATE trash_run SET finished=100')
assert db.execute(pending).fetchone() is None
db.commit()


def clear():
    for table in tables:
        db.execute(f'DELETE FROM {table}')
    for sql in re.findall(r'db.execSQL\("([^"]+)"\)', reset):
        db.execute(sql)


clear()
assert db.execute('SELECT COUNT(*) FROM files').fetchone()[0] == 0
db.rollback()
assert db.execute('SELECT COUNT(*) FROM files').fetchone()[0] == 46
assert db.execute('SELECT COUNT(*) FROM media_choices').fetchone()[0] == 2
clear()
db.commit()
for table in tables:
    assert db.execute(f'SELECT COUNT(*) FROM {table}').fetchone()[0] == 0
assert db.execute('SELECT COUNT(*) FROM saved_media').fetchone()[0] == 4
assert db.execute('SELECT status FROM trash_items').fetchone()[0] == 'unknown'
assert db.execute('SELECT finished FROM trash_run').fetchone()[0] == 100
# A fresh scan prunes orphaned caches before files have been discovered.
execute('DELETE FROM receipt_checks WHERE NOT EXISTS')
assert [tuple(r) for r in db.execute('SELECT state,unlocked_session FROM receipt_checks')] == [('likely', None)]
scan('new')
db.execute('UPDATE files SET generation=8 WHERE media_id=2')
query = 'SELECT name,folder,volume,media_id,video,size,decision,favorite,receipt,reasons,receipt_locked'
first = execute(query, ('new',41,0)).fetchall()
last = execute(query, ('new',41,40)).fetchall()
assert len(first) == 41 and len(last) == 4
assert [r['media_id'] for r in first[:40]+last] == [1,2,5,*range(6,47)]
assert [r['decision'] for r in first[:4]] == ['save','ambiguous','none','save']
assert first[2]['receipt_locked'] == 1
assert execute('SELECT COUNT(*) FROM saved_media k', ('new',)).fetchone()[0] == 1
assert db.execute("SELECT COUNT(*) FROM review_items WHERE decision IN ('select','skip')").fetchone()[0] == 0
assert db.execute('SELECT COUNT(*) FROM cleanup_candidates').fetchone()[0] == 0
print('PASS: index reset, rollback, journal, missing identities, rescan, locks and paging')
