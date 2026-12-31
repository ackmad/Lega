"""Run the document index SQL on a disposable, local SQLite fixture."""
from pathlib import Path
import re
import sqlite3
import tempfile

root = Path(__file__).resolve().parents[2]
source = (root / 'android/app/src/main/kotlin/com/mycleaningmemories/my_cleaning_memories/LocalDocuments.kt').read_text()
queries = re.findall(r'"""(.*?)"""', source, re.S)
queries += re.findall(r'"((?:SELECT |UPDATE |INSERT | AND )[^"]*)"', source)


def query(prefix):
    [statement] = {sql for sql in queries if sql.startswith(prefix)}
    return statement


with tempfile.TemporaryDirectory() as directory:
    path = Path(directory) / 'fixture.db'
    db = sqlite3.connect(path)
    for sql in queries:
        if sql.startswith('CREATE'):
            db.execute(sql)
    db.execute(query('INSERT INTO source'), ('session', 'primary:Test', 1, 0, 'running'))
    db.execute(query('INSERT OR IGNORE INTO pending'), ('primary:Test',))
    db.commit()
    state = query('SELECT processed,skipped,state')
    assert db.execute(state).fetchone() == (0, 0, 'running')
    insert = query('INSERT OR IGNORE INTO documents')
    row = ('primary:Test/0.txt', '0.txt', 'text', None, None, None)
    db.execute(insert, row)
    db.execute(query('UPDATE source SET processed'), (1, 0))
    db.rollback()
    assert db.execute(state).fetchone() == (0, 0, 'running')
    db.execute(insert, row)
    db.execute(insert, row)
    for i in range(1, 82):
        db.execute(insert, (f'primary:Test/{i}.pdf', f'{i}.pdf', 'pdf', i*1048576, i, 'application/pdf'))
    db.execute('DELETE FROM pending WHERE id=?', ('primary:Test',))
    db.execute(query('UPDATE source SET processed'), (83, 1))
    db.execute("UPDATE source SET state='complete' WHERE slot=1")
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    assert db.execute(state).fetchone() == (83, 1, 'complete')
    template = query('SELECT * FROM documents$filter')

    def page(offset=0, conditions='', args=(), order='size'):
        sql = template.replace('$filter', ' WHERE 1=1'+conditions).replace('$order', order)
        return db.execute(sql, (*args, offset)).fetchall()

    all_rows = [item for offset in (0, 40, 80) for item in page(offset)]
    assert len(all_rows) == len({r[0] for r in all_rows}) == 82
    assert all_rows[0][2] == '81.pdf' and all_rows[-1][4] is None
    assert len(page(0, query(' AND kind=?')+query(' AND size>=1048576 AND'), ('pdf',))) == 9
    assert len(page(0, query(' AND modified>=?'), ('80',), 'modified')) == 2
    assert len(page(0, query(' AND modified<?'), ('3',))) == 2
    assert page(0, query(' AND size IS NULL')+query(' AND modified IS NULL'))[0][1:] == row
    assert db.execute(query('SELECT * FROM documents WHERE key'), (1,)).fetchone()[1:] == row
    assert set(r[1] for r in db.execute('PRAGMA table_info(documents)')) == {
        'key', 'id', 'name', 'kind', 'size', 'modified', 'mime'}
    db.close()
print('PASS: document checkpoint, rollback, reopen, unique IDs, 3 pages, filters and missing metadata')
