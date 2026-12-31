"""Exercise the production OCR queries with invented identifiers in memory."""
import re
import sqlite3
from pathlib import Path

native = Path(__file__).resolve().parents[2] / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
source = '\n'.join((native / f'{name}.kt').read_text() for name in (
    'MediaInventory', 'ScanStore', 'DuplicateStore', 'ReviewStore', 'PhotoStore',
    'ReceiptStore', 'CleanupStore', 'TrashStore'))
queries = re.findall(r'"""(.*?)"""', source, re.S)
db = sqlite3.connect(':memory:')
db.row_factory = sqlite3.Row


def execute(prefix, args=()):
    [sql] = [q for q in queries if q.startswith(prefix)]
    return db.execute(sql, args)


for query in queries:
    if query.startswith('CREATE'):
        db.execute(query)

# Upgrade an existing review view with a dependent cleanup view.
db.execute('DROP VIEW review_items')
db.execute("CREATE VIEW review_items AS SELECT *, 'none' AS decision FROM files")
db.execute('DROP VIEW IF EXISTS review_items')
execute('CREATE VIEW IF NOT EXISTS review_items')
assert 'receipt_locked' in [r['name'] for r in db.execute('PRAGMA table_info(cleanup_candidates)')]

for session in ('s', 'new'):
    execute('INSERT OR REPLACE INTO scan_sources', (session, 'v', 0, 'ver', 42))
    for i in range(1, 6):
        name = 'transfer.jpg' if i == 3 else 'test.jpg'
        key = (session, 'v', i)
        db.execute('''INSERT INTO files(session,volume,media_id,video,uri,name,generation,size,favorite)
                      VALUES (?,?,?,0,'fixture',?,42,100,0)''', (*key, name))
        execute('INSERT OR REPLACE INTO photo_tags', (*key, 'whatsapp' if i == 2 else 'unknown',
                None, 'folder' if i == 1 else None, 0, None, 'unknown'))
execute('INSERT INTO receipt_queue', ('s',))
execute('INSERT INTO receipt_runs', ('s', 's'))
assert db.execute('SELECT total FROM receipt_runs').fetchone()[0] == 3
assert {r['media_id'] for r in execute('SELECT f.* FROM receipt_queue', ('s',))} == {1, 2, 3}
db.execute("INSERT INTO media_choices VALUES ('s','v',1,'select','digest')")
execute('INSERT INTO saved_media', ('s', 'v', 2))
for i, state in enumerate(('likely', 'uncertain', 'failed'), 1):
    execute('UPDATE receipt_queue', (state, 7 if i == 1 else 0, 's', 'v', i))
db.commit()


def item(i, session='s'):
    return execute('SELECT * FROM review_items WHERE session=', (session, 'v', i)).fetchone()


def publish():
    execute('INSERT OR REPLACE INTO receipt_checks(volume', ('s',))
    execute("DELETE FROM media_choices WHERE decision='select' AND EXISTS")


assert item(1)['decision'] == 'select' and item(1)['receipt'] is None
publish()
assert item(1)['decision'] == 'none' and item(1)['receipt_locked']
db.rollback()
assert item(1)['decision'] == 'select' and item(1)['receipt'] is None
publish()
assert item(2)['decision'] == 'save' and item(2)['receipt_locked']
assert item(3)['receipt_locked'] and item(4)['receipt'] is None
assert tuple(execute('SELECT COUNT(receipt)', ('s',)).fetchone()) == (3, 1, 1, 1)
execute('UPDATE receipt_checks SET unlocked_session', ('s', 'v', 1, 'ver', 42, 100))
assert not item(1)['receipt_locked'] and item(1)['decision'] == 'none'
assert item(1, 'new')['receipt_locked']
execute('INSERT INTO receipt_queue', ('new',))
assert [r['media_id'] for r in execute('SELECT f.* FROM receipt_queue', ('new',))] == [3]
execute('INSERT OR REPLACE INTO receipt_checks\n', ('v', 4, 'ver', 42, 100, 'uncertain', 1))
assert item(4)['receipt_locked']
assert {r['name'] for r in db.execute('PRAGMA table_info(receipt_checks)')} == {
    'volume','media_id','version','generation','size','algorithm','state','reasons','unlocked_session'}
db.execute("UPDATE files SET generation=43 WHERE session='new'")
assert item(1, 'new')['receipt'] is None
execute('DELETE FROM receipt_checks WHERE NOT EXISTS')
assert item(1)['receipt'] == 'likely'
db.execute("UPDATE scan_sources SET version='replaced'")
execute('DELETE FROM receipt_checks WHERE NOT EXISTS')
assert db.execute('SELECT COUNT(*) FROM receipt_checks').fetchone()[0] == 0
print('PASS: receipt queue, migration, rollback, counts, protection, scope, identity and pruning')

# Staged selections cannot bypass an unexamined or flagged OCR candidate.
db.execute("INSERT INTO receipt_runs VALUES ('staged',3,1)")
db.executemany("INSERT INTO receipt_queue VALUES ('staged','v',?,?,0)",
               [(1, None), (2, 'clear'), (3, 'likely')])
assert execute('SELECT state FROM receipt_queue', ('staged','v','1')).fetchone()[0] is None
assert execute('SELECT state FROM receipt_queue', ('staged','v','2')).fetchone()[0] == 'clear'
assert execute('SELECT state FROM receipt_queue', ('staged','v','3')).fetchone()[0] == 'likely'
db.executemany("INSERT INTO media_choices VALUES ('staged','v',?,'select',NULL)", [(1,), (2,), (3,)])
assert execute('SELECT 1 FROM media_choices c', ('staged',)).fetchone()
db.execute("DELETE FROM media_choices WHERE session='staged' AND media_id IN (1,3)")
assert execute('SELECT 1 FROM media_choices c', ('staged',)).fetchone() is None
print('PASS: staged OCR pending and flagged selections remain blocked')
