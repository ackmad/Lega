"""Run with python3 test/native/review_store_check.py. Uses only a temporary database."""
import re
import sqlite3
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[2]
native = root / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
source = '\n'.join((native / f'{name}.kt').read_text() for name in
                   ('MediaInventory', 'ScanStore', 'DuplicateStore', 'ReviewStore', 'CleanupStore'))
sql = re.findall(r'"""(.*?)"""', source, re.S)
sql += re.findall(r'"((?:CREATE INDEX|INSERT OR REPLACE INTO media_choices|DELETE FROM media_choices)[^"]+)"', source)


def query(prefix):
    [statement] = [s for s in sql if s.startswith(prefix)]
    return statement


with tempfile.TemporaryDirectory() as directory:
    path = Path(directory) / 'fixture.db'
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    # Start with the schema and a selection from T07.
    db.execute(query('CREATE TABLE IF NOT EXISTS media_choices').replace('reviewed_digest TEXT, ', ''))
    db.execute("INSERT INTO media_choices VALUES('old','a',9,'select')")
    db.execute(re.search(r'"(ALTER TABLE media_choices [^"]+)"', source).group(1))
    assert tuple(db.execute('SELECT decision,reviewed_digest FROM media_choices').fetchone()) == ('select',None)
    for statement in sql:
        if statement.startswith('CREATE'):
            db.execute(statement)
    digest = 'a' * 64
    keys = [('s', 'a', 1), ('s', 'a', 2), ('s', 'b', 1)]
    for volume in ('a', 'b'):
        db.execute(query('INSERT OR REPLACE INTO scan_sources'), ('s', volume, 0, 'v1', 4))
    for key in keys:
        db.execute('''INSERT INTO files(session,volume,media_id,video,uri,name,generation,size,favorite)
                      VALUES (?,?,?,0,'fixture','same.jpg',3,100,0)''', key)
        db.execute('INSERT INTO hashes VALUES (?,?,?,100,1,?)', (*key, digest))
    db.execute(query('INSERT INTO duplicate_groups'), ('s',))

    def state(key):
        return db.execute(query('SELECT f.*, h.digest'), key).fetchone()['decision']

    def peers(key):
        return db.execute(query('SELECT f.* FROM hashes h'), ('s', 100, digest, *key[1:])).fetchall()

    assert len(peers(keys[2])) == 2
    choose = query('INSERT OR REPLACE INTO media_choices')
    for key in keys[:2]:
        db.execute(choose, (*key, 'select',digest))
    assert not peers(keys[2])
    totals = query('SELECT COUNT(*),COALESCE(SUM(size),0),COUNT(*)-COUNT(size)')
    candidates = query('SELECT * FROM cleanup_candidates')
    def selection():
        return db.execute(candidates, ('s',40,0)).fetchall()
    assert tuple(db.execute(totals, ('s',)).fetchone()) == (2, 200, 0)
    assert all(r['digest'] == r['reviewed_digest'] and r['copies'] == 3 for r in selection())
    members = query('SELECT f.*, c.decision AS queued')
    assert [r['queued'] for r in db.execute(members, ('s',100,digest))].count('select') == 2
    db.execute(choose, (*keys[2], 'select', digest))
    assert len(selection()) == 3
    assert all(r['queued']=='select' for r in db.execute(members, ('s',100,digest)))
    db.execute("DELETE FROM media_choices WHERE session=? AND volume=? AND media_id=? AND decision='select'", keys[2])
    db.execute("UPDATE files SET favorite=1 WHERE volume='a' AND media_id=1")
    assert selection()[0]['favorite'] == 1
    db.execute("UPDATE files SET favorite=0")
    page = query('SELECT name,folder,volume,video,size,media_id,decision,favorite,receipt,reasons,receipt_locked\n            FROM cleanup_candidates')
    assert db.execute(page, ('s',1,1)).fetchone()['media_id'] == 2
    db.commit()
    db.execute("DELETE FROM hashes WHERE volume='b'")
    assert len(db.execute(members, ('s',100,digest)).fetchall()) == 2
    db.execute("DELETE FROM hashes")
    assert all(r['digest'] is None and r['reviewed_digest']==digest and r['copies']==3
               for r in selection())
    db.rollback()
    assert state(keys[2]) == 'none'
    for statement, args in [(query('SELECT name,folder,volume,video,size,media_id,decision,favorite,receipt,reasons,receipt_locked\n            FROM review_items'), ('s', 40, 0)),
                            (query('SELECT f.name,f.folder'), ('s', 100, digest, 40, 0))]:
        assert [r['decision'] for r in db.execute(statement, args)] == ['select', 'select', 'none']
    db.execute(choose, (*keys[0], 'skip',None))
    assert len(peers(keys[2])) == 1
    db.commit()
    db.execute(query('INSERT INTO saved_media'), keys[1])
    assert selection()[0]['decision']=='save'
    db.rollback()
    assert state(keys[0]) == 'skip'
    db.execute(query('INSERT INTO saved_media'), keys[0])
    db.execute('DELETE FROM media_choices WHERE volume=? AND media_id=?', keys[0][1:])
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    db.row_factory = sqlite3.Row
    assert state(keys[0]) == 'save' and state(keys[2]) == 'none'
    db.execute("UPDATE files SET session='new'")
    db.execute("UPDATE scan_sources SET session='new'")
    db.execute(query('DELETE FROM media_choices'))
    assert state(('new', 'a', 1)) == 'save' and state(('new', 'a', 2)) == 'none'
    db.execute("UPDATE files SET generation=4")
    assert state(('new', 'a', 1)) == 'ambiguous'
    db.execute("UPDATE files SET generation=3")
    db.execute("UPDATE scan_sources SET version='v2'")
    assert state(('new', 'a', 1)) == 'ambiguous'
    db.close()
    print('OK: T07 migration, unique queue, group membership, cross-list decisions, three copies, volumes, rollback, reopen, rescan, generation and version')
