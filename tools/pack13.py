"""Generate and validate unit expansion 13, preserving all earlier rows."""
from collections import Counter
from itertools import product
from pathlib import Path
import json
import random
import sqlite3

root = Path(__file__).resolve().parents[1]
db = sqlite3.connect(root / 'assets/bank.sqlite')
source = 'STUDY CORE · 단원별 추가 연습'
pack = []
topics = {(u,t):s for s,u,t in db.execute('SELECT subject,unit,topic FROM q WHERE page>0')}
existing = {r[0] for r in db.execute("SELECT body FROM q WHERE id NOT LIKE 'SC13-%'")}
seen = set()
def series(spec):
    if ':' in spec:
        start,step=map(int,spec.split(':'))
        return [start+i*step for i in range(5)]
    return list(map(int,spec.split(',')))

def values(number, unit):
    return f'{number:,} {unit}'

for line in (root/'tools/pack13_models.txt').read_text().splitlines():
    if not line or line.startswith('#'):
        continue
    if line.startswith('['):
        unit=line[1:-1]
        continue
    topic,scene,xname,yname,zname,op,units,xspec,yspec=line.split('|')
    xu,yu,zu=units.split(',')
    subject=topics[unit,topic]
    for x,y in product(series(xspec),series(yspec)):
        z = x*y if op=='*' else x+y
        for inverse in (False,True):
            number=len(pack)+1
            rng=random.Random(130000+number)
            if not inverse:
                target,missing,answer_unit=z,zname,zu
                facts=[(xname,x,xu),(yname,y,yu)]
                operation='×' if op=='*' else '+'
                rule=f'{zname} = {xname} {operation} {yname}'
                calc=f'{x:,} {operation} {y:,}'
            else:
                # Each reverse task recovers one of the two measured inputs.
                get_x=(x+y+number//5)%2==0
                name,given,gu=(yname,y,yu) if get_x else (xname,x,xu)
                missing,target,answer_unit=(xname,x,xu) if get_x else (yname,y,yu)
                facts=[(zname,z,zu),(name,given,gu)]
                operation='÷' if op=='*' else '−'
                rule=f'{missing} = {zname} {operation} {name}'
                calc=f'{z:,} {operation} {given:,}'
            assert (x*y if op=='*' else x+y)==z
            if inverse: assert (z/given if op=='*' else z-given)==target
            body=scene+'\n'+'\n'.join(f'• {n}: {values(v,u)}' for n,v,u in facts)+f'\n이 자료에서 ‘{missing}’의 값은?'
            assert body not in existing and body not in seen,body
            seen.add(body)
            delta=max(1,target//7)
            distractors={n for n in (target*2,abs(x-y),x+y,x*y,z+given if inverse else z+x) if n>0}
            distractors.update(target+i*delta for i in [-3,-2,-1,1,2,3] if target+i*delta>0)
            distractors.discard(target)
            options=[target,*rng.sample(sorted(distractors),3)]
            rng.shuffle(options)
            solution=f'{rule}. 주어진 값을 대입하면 {calc} = {values(target,answer_unit)}이다.'
            pack.append([f'SC13-{number:04}',subject,unit,topic,
                         ('중상' if op=='*' else '중') if inverse else ('중' if op=='*' else '하'),
                         body,json.dumps([values(c,answer_unit) for c in options],ensure_ascii=False),
                         str(options.index(target)+1),solution,'choice',0,0,None,source])

counts=Counter(r[2] for r in pack)
assert len(pack)==4000 and len(counts)==20 and set(counts.values())=={200}
with db:
    for row in pack:
        prior=db.execute('SELECT * FROM q WHERE id=?',(row[0],)).fetchone()
        if prior is None: db.execute('INSERT INTO q VALUES('+','.join('?'*14)+')',row)
        else: assert prior==tuple(row)
    assert db.execute('SELECT count(*) FROM q').fetchone()[0]==8000
(root/'assets/unit_pack13.json').write_text(json.dumps(pack,ensure_ascii=False,separators=(',',':')))
print(counts)
