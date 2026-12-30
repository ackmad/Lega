"""Isolated SQLite exercise for the visual scan, cache and pair order."""
from pathlib import Path
import sqlite3
import re

native = Path(__file__).resolve().parents[2] / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories'
sources = ['MediaInventory', 'ScanStore', 'DuplicateStore', 'ReviewStore', 'SimilarStore']
text = '\n'.join((native / f'{name}.kt').read_text() for name in sources)
queries = re.findall(r'"""(.*?)"""', text, re.S)
queries += re.findall(r'"(CREATE INDEX [^"]+|UPDATE visual_runs SET pairs=[^"]+)"', text)
db = sqlite3.connect(':memory:')
db.row_factory = sqlite3.Row
for statement in queries:
    if statement.startswith('CREATE'):
        db.execute(statement)


def run(prefix, *args):
    [q] = [item for item in queries if item.startswith(prefix)]
    return db.execute(q, args)


version = re.search(r'const val VERSION = "([^"]+)"', text).group(1)


def seed(session, full=True, source='v1'):
    for volume in ['card', 'primary']:
        run('INSERT OR REPLACE INTO scan_sources', session, volume, 0, source, 8)
    for i in range(17):
        volume = 'card' if i == 0 else 'primary'
        key = session, volume, max(1,i)
        db.execute('''INSERT INTO files(session,volume,media_id,video,uri,size,generation,width,height)
                      VALUES(?,?,?,?,?,100,1,10,20)''', (*key,int(i==16),f'test/{volume}/{i}'))
        if i in [2,3]:
            db.execute("INSERT INTO hashes VALUES (?,?,?,100,1,?)", (*key,'a'*64))
    if session == 'changed':
        db.execute("UPDATE files SET generation=2 WHERE session='changed' AND media_id=4")
    run('INSERT OR IGNORE INTO visual_features',session)
    if full:
        run('INSERT OR REPLACE INTO visual_features',version,session)
    run('INSERT INTO visual_runs',session,version,session)
    return tuple(run('SELECT total,checked,failed,skipped,pairs',session,version).fetchone())


def batch(session):
    rows = run('SELECT v.id AS visual_id',session).fetchall()
    for row in rows:
        assert row['video'] == 0
        bits = None if row['media_id'] == 15 else -(1 << 63)
        run('UPDATE visual_features SET done',bits,100,row['visual_id'],session)
    run('UPDATE visual_runs SET checked',len(rows),0,sum(row['media_id']==15 for row in rows),session)
    return len(rows)


assert seed('s') == (15,0,0,0,None)
db.commit()
assert batch('s') == 12
db.rollback()
assert batch('s') == 12
assert batch('s') == 3
assert batch('s') == 0
features = run('SELECT id,bits FROM visual_features','s').fetchall()
assert len(features) == 14 and features[0]['bits'] == -(1 << 63)
run('INSERT INTO visual_pairs','s',0,features[1]['id'],features[0]['id'],4)
run('UPDATE visual_runs SET pairs=',1,'s')
assert tuple(run('SELECT total,checked,failed,skipped,pairs','s',version).fetchone()) == (15,15,0,1,1)
db.execute("INSERT INTO media_choices VALUES('s','card',1,'skip',NULL)")
rows = run('SELECT f.*,p.distance','s',0).fetchall()
assert [(r['volume'],r['decision']) for r in rows] == [('primary','none'),('card','skip')]
assert not run('SELECT f.*,p.distance','other',0).fetchall()
db.execute("INSERT INTO published(id,session,finished,partial) VALUES (1,'s',1,0)")
assert seed('refresh')[1] == 14
assert seed('changed')[1] == 13
assert seed('partial',False)[1] == 0
assert seed('new',source='v2')[1] == 0
db.execute("UPDATE visual_runs SET algorithm='old' WHERE session='s'")
assert seed('upgrade')[1] == 0
print('PASS: 12+3, rollback, exact copies, video exclusion, pair order, session, decisions and cache versions')
