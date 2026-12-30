"""Exercise the Android journal SQL on isolated SQLite fixtures."""
import re
import sqlite3
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[2]
native = root / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
source = '\n'.join((native / f'{f}.kt').read_text() for f in
                   ('MediaInventory', 'ScanStore', 'DuplicateStore', 'ReviewStore', 'CleanupStore', 'TrashStore'))
queries = re.findall(r'"""(.*?)"""', source, re.S)
queries += re.findall(r'"(UPDATE trash_items [^"]+)"',source)


def sql(prefix):
    [statement] = {q for q in queries if q.startswith(prefix)}
    return statement


def arm(start):
    rows = db.execute(sql("SELECT t.* FROM trash_items"), ('s',40)).fetchall()
    assert rows[0]['position'] == start
    for item in rows:
        db.execute(sql('UPDATE trash_items SET added='), (3,item['position']))


def reconcile(answer):
    pending = db.execute(sql("SELECT * FROM trash_items WHERE status='pending'")).fetchall()
    for row in pending:
        db.execute(sql('UPDATE trash_items SET status=?'), (answer,row['position']))
    return len(pending)


def finish():
    db.execute(sql("UPDATE trash_items SET status='skipped'"))
    db.execute(sql("UPDATE trash_items SET status='unknown'"))
    db.execute(sql("DELETE FROM published WHERE EXISTS"))
    db.execute(sql("UPDATE trash_run SET finished"), (400,123,'op'))
    db.commit()
    return {r[0]: (r[1],r[2]) for r in db.execute(sql('SELECT status,COUNT(*)'))}


with tempfile.TemporaryDirectory() as temp:
    path = Path(temp) / 'fixture.db'
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    for statement in queries:
        if statement.startswith('CREATE'):
            db.execute(statement)
    db.execute("INSERT INTO published(id,session,finished,partial) VALUES(1,'s',1,0)")
    db.execute(sql('INSERT OR REPLACE INTO scan_sources'), ('s','vol',0,'v',7))
    for number in range(1,85):
        db.execute("""INSERT INTO files(session,volume,media_id,video,uri,generation,size,favorite)
                      VALUES('s','vol',?,0,'fixture',5,100,0)""",(number,))
        db.execute("INSERT INTO hashes VALUES('s','vol',?,100,1,?)",(number,'a'*64))
        if number < 84:
            db.execute("INSERT INTO media_choices VALUES('s','vol',?,'select',?)",(number,'a'*64))
    db.execute(sql('INSERT INTO duplicate_groups'), ('s',))
    db.execute(sql('INSERT OR REPLACE INTO trash_run'), ('op','s',1,123))
    db.execute(sql('INSERT INTO trash_items'), ('s',))
    db.commit()
    db.execute("INSERT INTO receipt_checks VALUES('vol',1,'v',5,100,1,'uncertain',0,NULL)")
    assert db.execute(sql('SELECT t.* FROM trash_items'), ('s',40)).fetchone()['position'] == 2
    db.rollback()
    db.execute("UPDATE files SET favorite=1 WHERE media_id=1")
    assert db.execute(sql('SELECT t.* FROM trash_items'), ('s',40)).fetchone()['position'] == 2
    db.rollback()
    arm(1)
    db.rollback()
    assert reconcile('unknown') == 0
    arm(1)
    assert reconcile('trashed') == 40
    assert len(db.execute(sql('SELECT f.* FROM trash_items'), ('s',)).fetchall()) == 40
    db.execute(sql('UPDATE trash_items SET keeper_check=1'))
    assert db.execute(sql('SELECT MIN(keeper_check)')).fetchone()[0] == 1
    arm(41)
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    assert reconcile('cancelled') == 40
    db.rollback()
    assert reconcile('unknown') == 40
    assert reconcile('unknown') == 0
    db.rollback()
    assert reconcile('cancelled') == 40
    assert finish() == {'trashed':(40,4000), 'cancelled':(40,4000),'skipped':(3,300)}
    assert db.execute("SELECT COUNT(*) FROM published").fetchone()[0] == 0
    assert db.execute(sql('SELECT position,status,size'), (80,40)).fetchone()['position'] == 81
    assert db.execute("SELECT COUNT(*) FROM files").fetchone()[0] == 84
    db.close()
    print('PASS: 83 choices + keeper, rollback, reopen, interruption, second batch cancellation, report')
