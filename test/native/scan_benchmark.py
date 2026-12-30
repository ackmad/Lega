"""Synthetic 50k metadata/index benchmark. Never opens device or user media."""
import platform
import re
import resource
import statistics
import sqlite3
import sys
import tempfile
import time
from pathlib import Path

root = Path(__file__).resolve().parents[2]
native = root / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
source = '\n'.join((native / f'{name}.kt').read_text() for name in (
    'MediaInventory', 'ScanStore', 'DuplicateStore', 'ReviewStore', 'CleanupStore',
    'PhotoStore', 'SimilarStore', 'ReceiptStore'))
sql = re.findall(r'"""(.*?)"""', source, re.S)
sql += re.findall(r'"(CREATE INDEX[^"]+)"', source)
batch = 200
total = 50_000
volume = 'synthetic'
started = time.perf_counter()


def elapsed(since):
    return time.perf_counter() - since


def file_row(session, media_id, folder='Synthetic/'):
    return (session,volume,media_id,0,f'content://synthetic/{media_id}',
        f'sample-{media_id:05}.jpg',folder,'image/jpeg',250_000+(media_id%200)*4096,
        1_800_000_000,1_790_000_000,2048,1536,0,media_id)


insert_file = """INSERT INTO files
    (session,volume,media_id,video,uri,name,folder,mime,size,modified,taken,width,height,favorite,generation)
    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)"""
insert_photo = """INSERT OR REPLACE INTO photo_tags
    (session,volume,media_id,source,source_hint,shot_hint,screen_shape,stamp,date_kind)
    VALUES (?,?,?, 'unknown', NULL, NULL, 0, ?, 'taken')"""


with tempfile.TemporaryDirectory(prefix='mcm-scan-benchmark-') as directory:
    path = Path(directory) / 'synthetic.db'
    db = sqlite3.connect(path)
    db.execute('PRAGMA temp_store=MEMORY')
    for statement in sql:
        if statement.startswith('CREATE'):
            db.execute(statement)

    def insert_range(session,start,end):
        for first in range(start,end,batch):
            upper=min(first+batch,end)
            rows=[file_row(session,id) for id in range(first+1,upper+1)]
            with db:
                db.executemany(insert_file,rows)
                db.executemany(insert_photo,[(session,volume,row[2],row[10]) for row in rows])

    db.execute("INSERT INTO scan_sessions VALUES(1,'first','full','running')")
    db.execute("INSERT INTO scan_sources VALUES('first',?,0,'v1',?,0,0,0,0)",
               (volume,total))
    t=time.perf_counter()
    insert_range('first',0,total)
    first_scan=elapsed(t)
    with db:
        db.execute("UPDATE scan_sources SET complete=1,last_id=?,processed=? WHERE session='first'",
                   (total,total))
        db.execute("INSERT INTO published(id,session,finished,partial,images,videos,bytes,unknown) "
                   "VALUES(1,'first',1,0,?,0,?,0)",
                   (total,sum(file_row('first',i)[8] for i in range(1,total+1))))
        db.execute("DELETE FROM scan_sessions WHERE session='first'")
    first_db_size=path.stat().st_size

    db.execute("INSERT INTO scan_sessions VALUES(1,'rescan','full','running')")
    db.execute("INSERT INTO scan_sources VALUES('rescan',?,0,'v1',?,0,0,0,0)",
               (volume,total))
    t=time.perf_counter()
    for offset in range(0,total,batch):
        ids=list(range(offset+1,min(offset+batch,total)+1))
        marks=','.join('?' for _ in ids)
        with db:
            reusable=db.execute(
                f"SELECT media_id,generation FROM files WHERE session='first' AND volume=? AND video=0 "
                f"AND generation>0 AND media_id IN ({marks})",
                [volume,*ids]).fetchall()
            assert len(reusable)==len(ids) and all(media_id==generation for media_id,generation in reusable)
            db.execute(
                f"""INSERT INTO files(session,volume,media_id,video,uri,name,folder,mime,size,
                    modified,taken,width,height,favorite,generation)
                    SELECT 'rescan',volume,media_id,video,uri,name,folder,mime,size,modified,taken,
                    width,height,favorite,generation FROM files WHERE session='first' AND volume=?
                    AND video=0 AND media_id IN ({marks})""",[volume,*ids])
            db.execute(
                f"""INSERT INTO photo_tags(session,volume,media_id,source,source_hint,shot_hint,screen_shape,stamp,date_kind)
                    SELECT 'rescan',volume,media_id,source,source_hint,shot_hint,screen_shape,stamp,date_kind
                    FROM photo_tags WHERE session='first' AND volume=? AND media_id IN ({marks})""",
                [volume,*ids])
            db.execute("UPDATE scan_sources SET last_id=?,processed=processed+?,reused=reused+? "
                       "WHERE session='rescan'",(ids[-1],len(ids),len(reusable)))
    with db:
        db.execute("UPDATE scan_sources SET complete=1 WHERE session='rescan'")
        db.execute("INSERT OR REPLACE INTO published(id,session,finished,partial,images,videos,bytes,unknown) "
                   "SELECT 1,'rescan',2,0,COUNT(*),0,COALESCE(SUM(size),0),COUNT(*)-COUNT(size) "
                   "FROM files WHERE session='rescan'")
        db.execute("DELETE FROM scan_sessions")
        db.execute("DELETE FROM files WHERE session NOT IN (SELECT session FROM published UNION "
                   "SELECT session FROM scan_sessions WHERE state<>'cancelled')")
        db.execute("DELETE FROM scan_sources WHERE session NOT IN (SELECT session FROM published UNION "
                   "SELECT session FROM scan_sessions WHERE state<>'cancelled')")
    rescan=elapsed(t)
    rescan_db_size=path.stat().st_size
    first_page_sql="""SELECT name,folder,volume,video,size,media_id,decision,favorite,receipt,reasons,receipt_locked
        FROM review_items WHERE session=? ORDER BY size DESC,volume,media_id LIMIT ? OFFSET ?"""
    t=time.perf_counter()
    page_times=[]
    rows=0
    for offset in range(0,total,40):
        page_start=time.perf_counter()
        result=db.execute(first_page_sql,('rescan',40,offset)).fetchall()
        page_times.append(elapsed(page_start))
        rows+=len(result)
        assert len(result)==min(40,total-offset)
    paging=elapsed(t)
    ordered_pages=sorted(page_times)
    p95_page=ordered_pages[round((len(ordered_pages)-1)*0.95)]
    page_median=statistics.median(page_times)
    plan=list(db.execute('EXPLAIN QUERY PLAN '+first_page_sql,('rescan',40,0)))
    page_size_bytes=db.execute('PRAGMA page_size').fetchone()[0]
    freelist_pages=db.execute('PRAGMA freelist_count').fetchone()[0]
    allocated_db_bytes=db.execute('PRAGMA page_count').fetchone()[0]*page_size_bytes
    used_db_bytes=allocated_db_bytes-freelist_pages*page_size_bytes

    with db:
        db.execute("INSERT INTO scan_sessions VALUES(1,'resume','full','running')")
        db.execute("INSERT INTO scan_sources VALUES('resume',?,0,'v1',?,0,0,0,0)",(volume,total))
    t=time.perf_counter()
    insert_range('resume',0,total//2)
    before_pause=elapsed(t)
    with db:
        db.execute("UPDATE scan_sessions SET state='paused' WHERE session='resume'")
    assert db.execute("SELECT state FROM scan_sessions WHERE session='resume'").fetchone()[0]=='paused'
    with db:
        db.execute("UPDATE scan_sessions SET state='running' WHERE session='resume'")
    t=time.perf_counter()
    insert_range('resume',total//2,total)
    with db:
        db.execute("UPDATE scan_sources SET complete=1,last_id=?,processed=? WHERE session='resume'",
                   (total,total))
    after_resume=elapsed(t)
    assert db.execute("SELECT COUNT(*) FROM files WHERE session='resume'").fetchone()[0]==total
    peak_rss=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    if sys.platform != 'darwin':
        peak_rss *= 1024
    print(f"Host: {platform.system()} {platform.machine()}, Python {platform.python_version()}, SQLite {sqlite3.sqlite_version}")
    print(f"Synthetic images: {total:,}; batches: {total//batch}; batch size: {batch}; pages: {len(page_times):,} x 40")
    print(f"Metadata and photo-index first pass: {first_scan:.3f}s; cold index file: {first_db_size:,} bytes")
    print(f"Same-identity metadata rescan: {rescan:.3f}s including 250 write transactions and pruning")
    print(f"Page reads: {paging:.3f}s; median {page_median*1000:.1f}ms, p95 {p95_page*1000:.1f}ms; rows read: {rows:,}")
    print('SQLite query plan: '+'; '.join(row[3] for row in plan))
    assert any('largest' in row[3] for row in plan)
    print(f"Rescanned database file: {rescan_db_size:,} bytes; allocated pages: {allocated_db_bytes:,} bytes; occupied pages: {used_db_bytes:,} bytes; free pages: {freelist_pages:,}")
    print(f"Pause after {total//2:,}; resume remaining {total//2:,}: {before_pause:.3f}s + {after_resume:.3f}s")
    print(f"Synthetic harness peak RSS: {peak_rss/1024/1024:.1f} MiB (process high-water; includes Python and SQLite)")
    print("No MediaStore, image bytes, SHA-256, OCR, UI frames or Android device were measured.")
    assert rows==total and len(page_times)==1250
    db.close()

print(f"PASS: synthetic 50k scan phases in {elapsed(started):.3f}s")
