"""Seven reasoning tasks for each science model. All numbers are illustrative."""
import json,random,sqlite3
from pathlib import Path
from collections import Counter,defaultdict
from itertools import product
root=Path(__file__).resolve().parents[1]
db=sqlite3.connect(root/'assets/bank.sqlite')
subjects={u:s for s,u in db.execute('SELECT DISTINCT subject,unit FROM q')}
levels=['최하','하','중하','중','중상','상','최상']
models=defaultdict(list)
for name in ['pack13_models.txt','high17_models.txt']:
    for line in (root/'tools'/name).read_text().splitlines():
        if not line or line.startswith('#'):continue
        if line.startswith('['):unit=line[1:-1]
        else:models[unit].append(line.split('|'))
def series(s):
    if ':' not in s:return list(map(int,s.split(',')))
    a,b=map(int,s.split(':'));return [a+i*b for i in range(5)]
def render(model,i,x,y,x2,y2):
    topic,scene,a,b,c,op,units,*_=model
    u,v,w=units.split(',')
    mul=op=='*'
    f=lambda h,k:h*k if mul else h+k
    z=f(x,y);z2=f(x2,y2)
    symbol='×' if mul else '+'
    rule=f'{c} = {a} {symbol} {b}'
    facts=f'{a} {x} {u}, {b} {y} {v}'
    if i==0:
        question=f'관찰표에 {facts}로 기록했다. 이 자료에서 ‘{b}’에 해당하는 값을 단위와 함께 고르면?'
        return scene,question,y,v,f'표에서 {b} 항목을 읽으면 {y} {v}이다.'
    if i==1:return scene,f'{facts}이다. {c}을(를) 구하면?',z,w,f'{rule}. 따라서 {x} {symbol} {y} = {z} {w}이다.'
    if i==2:
        inv='÷' if mul else '−'
        return scene,f'{b}는 {y} {v}, {c}는 {z} {w}이다. 기록에서 빠진 {a}의 값은?',x,u,f'{rule}를 거꾸로 적용한다. {z} {inv} {y} = {x} {u}이다.'
    if i==3:
        change='증가' if z2>=z else '감소'
        return scene,f'기록 A는 {facts}이다. 기록 B에서 두 값은 각각 {x2} {u}, {y2} {v}이다. 두 기록에서 {c}의 차이의 크기는?',abs(z2-z),w,f'{rule}에 따라 A는 {z} {w}, B는 {z2} {w}이다. B에서 {abs(z2-z)} {w}만큼 {change}했다.'
    if i==4:
        err=1+(x+y)%4
        return scene,f'두 차례 조사했다. {a}의 기록값은 차례로 {x+err}, {x2+err} {u}이며 둘 다 실제보다 {err} {u} 크게 옮겨 적었다. {b}의 정확한 값은 차례로 {y}, {y2} {v}이다. 보정한 두 {c} 값의 합은?',z+z2,w,f'잘못 더해진 {err}을 빼면 {a}는 {x}, {x2}이다. 각 결과 {z}와 {z2}를 더하면 {z+z2} {w}이다.'
    if i==5:
        return scene,f'두 사례의 {c} 합계는 {z+z2} {w}이다. 첫 사례는 {facts}이다. 둘째 사례의 {a}가 {x2} {u}일 때, 둘째 사례의 {b} 값을 복원하면?',y2,v,f'첫 결과는 {z}이다. 합계에서 빼면 둘째 결과는 {z2}이다. 여기서 {x2}를 '+('나누면' if mul else '빼면')+f' {y2} {v}이다.'
    # Recover an unknown measurement using a constraint across both records.
    target=y+y2
    return scene,f'두 기록에서 {a}는 각각 {x}, {x2} {u}이고 {b}는 둘째가 첫째보다 {y2-y} {v} 크다. 두 {c}의 합은 {z+z2} {w}이다. 두 기록의 {b}를 합하면?',target,v,(f'첫 {b}를 t라 두면 {x}t + {x2}(t+{y2-y}) = {z+z2}이다.' if mul else f'첫 {b}를 t라 두면 ({x}+t)+({x2}+t+{y2-y}) = {z+z2}이다.')+f' t={y}, 둘째는 {y2}이므로 합은 {target} {v}이다.'
seen={r[0] for r in db.execute("SELECT body FROM q WHERE id NOT LIKE 'SC17-%'")}
rows=[]
for unit,group in models.items():
    assert len(group)==4
    for levelindex,level in enumerate(levels):
        candidates=[]
        for model in group:
            xs,ys=map(series,model[-2:])
            pairs=[]
            for j,(x,y) in enumerate(product(xs,ys)):
                x2=xs[(xs.index(x)+1)%len(xs)]
                # Both observations must be meaningful under the scenario conditions.
                if levelindex==6 and y==max(ys):continue
                y2=ys[(ys.index(y)+1)%len(ys)]
                scene,question,target,answerunit,solution=render(model,levelindex,x,y,x2,y2)
                body=scene+'\n'+question
                pairs.append((body,target,answerunit,solution,model[0]))
            random.Random(unit+level+model[0]+model[1]).shuffle(pairs)
            candidates.append(pairs)
        added=0
        while added<50:
            for pool in candidates:
                if added==50:break
                while pool:
                    body,target,answerunit,solution,topic=pool.pop()
                    if body in seen:continue
                    seen.add(body)
                    idx=len(rows)+1
                    rng=random.Random(170000+idx)
                    step=max(1,target//9)
                    values=[target,*rng.sample([target+d*step for d in [-3,-2,-1,1,2,3,4] if target+d*step>=0],3)]
                    rng.shuffle(values)
                    opts=[f'{n} {answerunit}' for n in values]
                    rows.append([f'SC17-{idx:04}',subjects[unit],unit,topic,level,body,json.dumps(opts,ensure_ascii=False),str(values.index(target)+1),solution,'choice',0,0,None,'STUDY CORE · 단원별 추가 연습'])
                    added+=1
                    break
                assert any(candidates) or added==50
counts=Counter((r[2],r[4]) for r in rows)
assert len(counts)==182 and set(counts.values())=={50} and len(rows)==9100
with db:
    for r in rows:
        old=db.execute('select * from q where id=?',(r[0],)).fetchone()
        if old is None:db.execute('insert into q values('+','.join('?'*14)+')',r)
        else:assert old==tuple(r)
(root/'assets/unit_pack17.json').write_text(json.dumps(rows,ensure_ascii=False,separators=(',',':')))
