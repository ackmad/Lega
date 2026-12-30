"""Exercise the photo metadata and filter SQL against a private SQLite fixture."""
import re
import sqlite3
from pathlib import Path

native = Path(__file__).resolve().parents[2] / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
source = (native / 'PhotoStore.kt').read_text()
schema = '\n'.join((native / f'{item}.kt').read_text() for item in
                   ('MediaInventory', 'ScanStore', 'DuplicateStore', 'ReviewStore', 'SimilarStore', 'PhotoStore'))
db = sqlite3.connect(':memory:')
db.row_factory = sqlite3.Row
for statement in re.findall(r'"""(CREATE .*?)"""',schema,re.S) + re.findall(r'"(CREATE INDEX [^"]+)"',schema):
    db.execute(statement)


def sql(prefix):
    [query] = [q for q in re.findall(r'"""(.*?)"""',source,re.S) if q.startswith(prefix)]
    return query


def photos(group='all', origin=None, period=None, offset=0, session='s'):
    args = [session]
    clause = re.search(r'val from = "(.*?)" \+ where',source)[1]
    clause += re.search(r'StringBuilder\("(.*?)"\)',source)[1]
    if group == 'screenshots':
        clause += ' AND t.shot_hint IS NOT NULL'
    if group == 'duplicates':
        clause += sql(' AND EXISTS')
    if group == 'similar':
        clause += sql(' AND (t.volume')
        args.append(session)
    if origin:
        clause += ' AND t.source=?'
        args.append(origin)
    if period == 'unknown':
        clause += ' AND t.stamp IS NULL'
    elif period:
        clause += ' AND t.stamp>=? AND t.stamp<?'
        args.extend(str(x) for x in period)
    count = db.execute('SELECT COUNT(*)'+clause,args).fetchone()[0]
    order = 'f.size' if group=='large' else 't.stamp'
    rows = db.execute(sql('SELECT f.name')+clause+' ORDER BY '+order+
                      ' DESC,t.volume,t.media_id LIMIT ? OFFSET ?',args+[40,offset]).fetchall()
    return count, rows


for i in range(85):
    volume = 'card' if i==0 else 'primary'
    key = ('s',volume,max(1,i))
    db.execute('''INSERT INTO files(session,volume,media_id,video,uri,name,generation,size,favorite)
                  VALUES (?,?,?,?,?,'fixture',3,?,0)''', (*key,int(i==84),f'test/{i}',100 if i<4 else i+100))
    if i==84:
        continue
    origin = 'whatsapp' if i<82 else 'unknown'
    stamp = [999,1000,1999,2000][i] if i<4 else None
    db.execute(sql('INSERT OR REPLACE INTO photo_tags'), (*key,origin,
               'folder' if origin=='whatsapp' else None,'name' if i<5 else None,
               0,stamp,'taken' if stamp else 'unknown'))
    if i in (1,2):
        db.execute('INSERT INTO hashes VALUES (?,?,?,100,1,?)', (*key,'a'*64))
    if i in (1,3,6):
        db.execute('INSERT INTO visual_features(id,session,volume,media_id,done) VALUES (?,?,?,?,1)',(i,*key))
db.execute("INSERT INTO duplicate_groups VALUES('s',100,?,2)",('a'*64,))
db.executemany("INSERT INTO visual_pairs VALUES('s',?,1,?,4)",[(0,3),(1,6)])
db.execute("INSERT INTO media_choices VALUES('s','primary',1,'skip',NULL)")
db.execute("INSERT INTO saved_media VALUES('card',1,0,'v1',3,100)")
db.execute("INSERT INTO scan_sources(session,volume,video,version,generation) VALUES('s','card',0,'v1',3)")
assert tuple(db.execute(sql('SELECT COUNT(*),COALESCE'), ('s',)).fetchone()) == (84,82,5)
assert len(db.execute(sql('SELECT volume,media_id')+' AND volume=? AND media_id>?',('s','primary',80)).fetchall())==3
assert photos()[0]==84 and photos(session='other')[0]==0
keys=[(r['volume'],r['media_id']) for offset in [0,40,80] for r in photos(origin='whatsapp',offset=offset)[1]]
assert len(keys)==len(set(keys))==82 and ('primary',81) in keys
assert photos(origin='unknown')[0]==2 and photos(origin='camera')[0]==0
assert photos('screenshots','whatsapp','unknown')[0]==1
count, rows = photos('screenshots','whatsapp',(1000,2000))
assert count==2 and [r['stamp'] for r in rows]==[1999,1000] and rows[-1]['decision']=='skip'
assert photos('screenshots')[1][3]['decision']=='save'
assert photos('large','whatsapp')[1][0]['size']==181
assert photos('duplicates','whatsapp')[0]==2 and photos('similar','whatsapp')[0]==3
db.commit()
db.execute("DELETE FROM files WHERE session='s' AND volume='card'")
assert db.execute('SELECT COUNT(*) FROM photo_tags').fetchone()[0]==83
db.rollback()
assert photos()[0]==84
print('PASS: 84 photos, 3 pages, unique and overlapping categories, dates, decisions, pruning and rollback')
