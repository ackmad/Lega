"""Exercise scan checkpoints and lifecycle transitions with synthetic SQLite rows."""
import re
import sqlite3
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[2]
native = root / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
scan_store = (native / 'ScanStore.kt').read_text()
media = (native / 'MediaInventory.kt').read_text()
documents = (native / 'LocalDocuments.kt').read_text()

sql = []
for source in (scan_store, media, documents):
    sql.extend(re.findall(r'"""(.*?)"""', source, re.S))
    sql.extend(re.findall(r'"(CREATE INDEX[^"]+)"', source))
create = [statement for statement in sql if statement.startswith('CREATE')]
transition = re.search(
    r'db\.execSQL\("(UPDATE scan_sessions SET state=\? WHERE session=\? AND state=\?)"',
    scan_store,
).group(1)
save_batch = re.search(
    r'db\.execSQL\("""(UPDATE scan_sources SET last_id=.*?)""",', scan_store, re.S,
).group(1)
cancel_state = re.search(
    r'db\.execSQL\("(UPDATE scan_sessions SET state=\'cancelled\' WHERE session=\?)"',
    scan_store,
).group(1)

with tempfile.TemporaryDirectory(prefix='lega-scan-state-') as directory:
    path = Path(directory) / 'inventory.db'
    db = sqlite3.connect(path)
    for statement in create:
        db.execute(statement)

    db.execute("INSERT INTO scan_sources(session,volume,video,version,generation,complete,processed,reused) "
               "VALUES('published','primary',0,'v1',8,1,1,0)")
    db.execute("INSERT INTO files(session,volume,media_id,video,uri,name,size,generation) "
               "VALUES('published','primary',1,0,'content://fixture/1','kept.jpg',100,8)")
    db.execute("INSERT INTO published(id,session,finished,partial,images,videos,bytes,unknown) "
               "VALUES(1,'published',1,0,1,0,100,0)")

    db.execute("INSERT INTO scan_sessions VALUES(1,'staging','full','running')")
    db.execute("INSERT INTO scan_sources(session,volume,video,version,generation) "
               "VALUES('staging','primary',0,'v1',8)")
    db.execute("INSERT INTO files(session,volume,media_id,video,uri,name,size,generation) "
               "VALUES('staging','primary',2,0,'content://fixture/2','stage.jpg',200,8)")
    db.execute(save_batch, (2,0,1,0,'staging','primary',0))
    db.commit()
    db.close()

    # A new connection represents process death and recovery from the last committed batch.
    db = sqlite3.connect(path)
    assert db.execute("SELECT state FROM scan_sessions WHERE session='staging'").fetchone()[0] == 'running'
    assert db.execute("SELECT last_id,processed FROM scan_sources WHERE session='staging'").fetchone() == (2,1)
    state = db.execute("SELECT state FROM scan_sessions WHERE session='staging'").fetchone()[0]
    assert state == 'running'

    # Pause is requested and settled only after the committed checkpoint.
    db.execute(transition, ('pause_requested','staging','running'))
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    assert db.execute("SELECT state FROM scan_sessions WHERE session='staging'").fetchone() == ('pause_requested',)
    db.execute("UPDATE scan_sessions SET state='paused' WHERE session=? AND state='pause_requested'", ('staging',))
    assert db.execute("SELECT last_id,processed,state FROM scan_sources JOIN scan_sessions USING(session) "
                      "WHERE session='staging'").fetchone() == (2,1,'paused')

    # Resume retains the same rows/checkpoint; the next committed batch advances it.
    db.execute(transition, ('running','staging','paused'))
    db.execute(save_batch, (4,0,1,0,'staging','primary',0))
    db.commit()
    assert db.execute("SELECT last_id,processed FROM scan_sources WHERE session='staging'").fetchone() == (4,2)

    # Refresh a changed MediaStore generation without discarding a verified prefix.
    db.execute("UPDATE scan_sources SET generation=?,complete=? WHERE session=? AND volume=? AND video=?",
               (9,0,'staging','primary',0))
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    db.execute(transition, ('paused','staging','running'))
    db.execute(transition, ('running','staging','paused'))
    assert db.execute("SELECT last_id,processed,generation FROM scan_sources WHERE session='staging'").fetchone() == (4,2,9)
    assert db.execute("SELECT COUNT(*) FROM files WHERE session='staging'").fetchone() == (1,)

    # Cancel drops only staging media and leaves the previous published result untouched.
    db.execute(transition, ('cancel_requested','staging','running'))
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    assert db.execute("SELECT state FROM scan_sessions WHERE session='staging'").fetchone() == ('cancel_requested',)
    assert 'settleWorkerRequest(saved.session)' in media
    db.execute(cancel_state, ('staging',))
    db.execute("DELETE FROM files WHERE session=?", ('staging',))
    db.commit()
    assert db.execute("SELECT state FROM scan_sessions WHERE session='staging'").fetchone()[0] == 'cancelled'
    assert db.execute("SELECT COUNT(*) FROM files WHERE session='staging'").fetchone()[0] == 0
    assert db.execute("SELECT name FROM files WHERE session='published'").fetchone()[0] == 'kept.jpg'

    # A halfway checkpoint survives closing the database and a generation refresh.
    db.execute("INSERT INTO scan_sessions VALUES(2,'halfway','partial','running')")
    db.execute("INSERT INTO scan_sources(session,volume,video,version,generation) "
               "VALUES('halfway','primary',0,'v1',10)")
    for media_id in range(1, 51):
        db.execute("INSERT INTO files(session,volume,media_id,video,uri,generation) VALUES(?,?,?,?,?,?)",
                   ('halfway','primary',media_id,0,f'content://fixture/{media_id}',media_id))
    db.execute(save_batch, (50,0,50,0,'halfway','primary',0))
    db.execute(transition, ('paused','halfway','running'))
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    assert db.execute("SELECT last_id,processed FROM scan_sources WHERE session='halfway'").fetchone() == (50,50)
    db.execute("UPDATE scan_sources SET generation=?,complete=? WHERE session=? AND volume=? AND video=?",
               (11,0,'halfway','primary',0))
    db.execute(transition, ('running','halfway','paused'))
    assert db.execute("SELECT last_id,processed FROM scan_sources WHERE session='halfway'").fetchone() == (50,50)
    assert db.execute("SELECT COUNT(*) FROM files WHERE session='halfway'").fetchone()[0] == 50
    db.execute(save_batch, (51,0,1,0,'halfway','primary',0))
    db.commit()
    assert db.execute("SELECT last_id,processed FROM scan_sources WHERE session='halfway'").fetchone() == (51,51)

    # SAF checkpoint semantics: complete directories remain committed across pause/resume.
    db.execute("INSERT INTO source(slot,session,root,tree,processed,skipped,state) "
               "VALUES(1,'docs','primary:Documents',1,2,1,'running')")
    db.execute("INSERT INTO pending VALUES('primary:Documents/next')")
    db.execute("UPDATE source SET state='paused' WHERE slot=1 AND session='docs' AND state='running'")
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    assert db.execute("SELECT processed,skipped,state FROM source WHERE session='docs'").fetchone() == (2,1,'paused')
    db.execute("UPDATE source SET state='running' WHERE slot=1 AND session='docs' AND state='paused'")
    db.commit()
    # An interrupted directory transaction must leave both the queue and counters intact.
    db.execute("DELETE FROM pending WHERE id='primary:Documents/next'")
    db.execute("UPDATE source SET processed=processed+1 WHERE session='docs'")
    db.close()
    db = sqlite3.connect(path)
    assert db.execute("SELECT id FROM pending").fetchall() == [('primary:Documents/next',)]
    assert db.execute("SELECT processed,skipped FROM source WHERE session='docs'").fetchone() == (2,1)
    db.execute("DELETE FROM pending WHERE id='primary:Documents/next'")
    db.execute("UPDATE source SET state='complete' WHERE slot=1 AND session='docs' AND state='running'")
    db.commit()
    assert db.execute("SELECT processed,skipped,state FROM source WHERE session='docs'").fetchone() == (2,1,'complete')
    db.execute("UPDATE source SET session='docs-cancel',state='running' WHERE slot=1 AND session='docs'")
    db.execute("INSERT INTO pending VALUES('primary:Documents/last')")
    db.execute("UPDATE source SET state='cancelled' WHERE slot=1 AND session='docs-cancel' AND state='running'")
    db.execute("DELETE FROM pending")
    db.commit()
    assert db.execute("SELECT processed,skipped,state FROM source WHERE session='docs-cancel'").fetchone() == (2,1,'cancelled')
    assert db.execute("SELECT COUNT(*) FROM pending").fetchone()[0] == 0
    db.close()

# One item can occur in several review categories, even across volumes.
candidate_sql = re.search(r'candidateCount.*?db.rawQuery\("""(.*?)"""', media, re.S).group(1)
db = sqlite3.connect(':memory:')
for store in ('DuplicateStore', 'SimilarStore', 'PhotoStore'):
    source = (native / f'{store}.kt').read_text()
    for statement in re.findall(r'"""(CREATE TABLE IF NOT EXISTS .*?)"""', source, re.S):
        db.execute(statement)
db.executescript("""
    CREATE TABLE review_items(session, volume, media_id, receipt);
    INSERT INTO hashes VALUES ('s','a',1,20,1,'x'),('s','a',2,20,1,'x');
    INSERT INTO duplicate_groups VALUES ('s',20,'x',2);
    INSERT INTO visual_features(id,session,volume,media_id,done)
        VALUES (10,'s','a',2,1),(11,'s','a',3,1);
    INSERT INTO visual_pairs VALUES ('s',0,10,11,2);
    INSERT INTO photo_tags VALUES ('s','a',1,'other',NULL,'shot',0,NULL,'unknown'),
        ('s','b',1,'other',NULL,'shot',0,NULL,'unknown');
    INSERT INTO review_items VALUES ('s','a',3,'likely'),('s','a',4,'uncertain'),
        ('s','b',6,'none'),('other','b',7,'likely');
""")
assert db.execute(candidate_sql, ('s',)*4).fetchone() == (5,)
assert db.execute(candidate_sql, ('missing',)*4).fetchone() == (0,)
db.close()

print('PASS: media batch checkpoint/reopen/pause/resume/cancel and SAF checkpoint transitions')
