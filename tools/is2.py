"""Build the 2022 integrated science II bank, using classroom evidence scenarios."""
from collections import Counter,defaultdict
from itertools import combinations,product
from pathlib import Path
import json,random,sqlite3
root=Path(__file__).resolve().parents[1]
units=['변화와 다양성','환경과 에너지','과학과 미래 사회']
cases=defaultdict(list)
for line in (root/'tools/is2_cases.txt').read_text().splitlines():
    if line.startswith('['):
        code,topic,scene=line[1:-1].split('|')
        claims=[]
        cases[code].append((topic,scene,claims))
    elif line.strip():
        claims.append(line.split('|'))

def calculation(code,n,b):
    if code=='01-01':
        if b:return f'지층 경계 아래에서 화석 {n+22}종, 위에서 {n+16}종이 확인됐다. 공통으로 확인된 것은 {n+8}종이다. 두 층을 합쳐 구별되는 종수는?',n+30,'종',f'두 층의 종수를 더하고 중복된 {n+8}종을 한 번 뺀다.'
        return f'같은 조사 면적에서 경계 전후를 비교했다. 경계 전 기록된 {4*n+40}종 중 1/4이 경계 위에서도 확인됐다. 위에서 다시 확인되지 않은 종수는?',3*n+30,'종','전체의 3/4이다. 위에서 확인되지 않았다는 사실만으로 전 지구적 멸종까지 확정하지는 않는다.'
    if code=='01-02':
        if b:return f'한 집단에서 어두운 몸색 개체 비율이 20%에서 {25+n}%가 되었다. 세대 사이에 관측된 비율 상승 폭을 퍼센트포인트로 나타내면?',n+5,'%p','나중 백분율에서 처음 백분율을 뺀다. 상승 원인을 판정하려면 추가 자료가 필요하다.'
        return f'조류 두 형질 집단이 같은 수의 부모로 시작했다. 생존해 번식한 부모들이 남긴 자손은 A가 {3*n+24}마리, B가 {2*n+10}마리이다. 다음 세대에 대한 자손 수 기여의 차는?',n+14,'마리','부모 한 마리의 일시적 변화가 아니라 관찰된 두 집단의 자손 총수 차이를 계산한다.'
    if code=='01-03':
        if b:return f'Fe₂O₃ + 3CO → 2Fe + 3CO₂의 입자 모형에서 Fe₂O₃ 화학식 단위 {n+3}개가 전부 반응했다. 철 산화물에서 CO 쪽으로 옮겨진 산소 원자는?',3*(n+3),'개','화학식 단위 하나가 산소 원자 3개를 잃어 환원된다.'
        return f'전자 이동 모형에서 Mg 원자 {n+4}개가 각각 Mg²⁺가 되고 Cu²⁺가 그 전자를 모두 받았다. 이동한 전자 총수는?',2*(n+4),'개','Mg 하나의 산화에서 전자 두 개가 이동한다.'
    if code=='01-04':
        if b:return f'완전 해리한 강산과 강염기의 입자 모형에서 H⁺ {4*n+12}개와 OH⁻ {3*n+8}개만을 추적한다. 충분히 섞은 뒤 남는 과량 H⁺는?',n+4,'개','두 이온이 1:1로 반응하므로 많은 쪽에서 적은 쪽 수를 뺀다.'
        return f'부피 1 mL당 OH⁻를 2단위 공급하는 강염기 모형이 있다. H⁺ {2*n+20}단위와 정확히 중화하는 데 필요한 부피는?',n+10,'mL','반응량의 비는 1:1이다. 필요한 OH⁻ 단위를 1 mL당 공급량으로 나눈다.'
    if code=='01-05':
        if b:return f'냉각 팩의 모형에서 과정 전체가 {4*n+40} J을 흡수했다. 이 중 1/4은 주변 공기에서 왔고 나머지는 냉각 대상에서 왔다. 대상이 잃은 열량은?',3*n+30,'J','전체 흡수량의 3/4을 대상이 공급했다.'
        return f'발열 현상으로 용액과 용기의 온도가 함께 3 ℃ 상승했다. 둘의 합한 열용량은 {n+15} J/℃이다. 외부 열손실을 무시할 때 용액과 용기가 얻은 열량은?',3*(n+15),'J','흡수한 열량은 전체 열용량 × 온도 상승 폭이다.'
    if code=='02-01':
        if b:return f'서로 겹치지 않는 같은 크기의 방형구 4개에서 관찰한 어린나무 수가 {n+2}, {n+4}, {n+6}, {n+8}개체였다. 방형구 하나당 평균은?',n+5,'개체','네 구획의 개체 수를 더해 4로 나눈다.'
        return f'낙엽 분해 관찰에서 두 주머니의 처음 건조 질량은 각각 {3*n+40} g이었다. 마지막 질량은 습한 곳이 {n+15} g, 건조한 곳이 {2*n+20} g이다. 습한 곳에서 더 많이 감소한 질량은?',n+5,'g','처음 질량이 같으므로 마지막 질량의 차가 감소량의 차이다.'
    if code=='02-02':
        if b:return f'같은 면적·기간의 에너지 피라미드에서 1차 소비자의 생산량은 {20*(n+4)} kJ, 2차 소비자의 생산량은 그 5%이다. 2차 소비자의 생산량은?',n+4,'kJ','1차 소비자의 생산량에 영양 단계 전달 비율 0.05를 곱한다.'
        return f'호수의 작은 물고기 집단에 한 계절 동안 {4*n+25}마리가 태어나고 {2*n+10}마리가 죽었다. 유입·유출이 없을 때 개체 수 순증가는?',2*n+15,'마리','닫힌 집단 모형에서 출생 수에서 사망 수를 뺀다.'
    if code=='02-03':
        if b:return f'사막화 대응 식생 복원지를 같은 넓이의 100구획으로 나눴다. 식물이 덮인 구획 수가 {n+20}개에서 {2*n+36}개가 됐다. 피복 비율의 증가 폭은?',n+16,'%p','100구획 중 피복 구획 수가 그대로 백분율이므로 두 비율의 차를 구한다.'
        return f'적도 동태평양 한 해역에서 해당 월의 장기 평균 표층 수온은 24 ℃, 관측값은 {24+(n+2)/10:.1f} ℃였다. 평년값에서 벗어난 양의 수온 편차는?',(n+2)/10,'℃','관측 수온에서 같은 시기의 장기 평균 수온을 뺀다. 한 번의 값만으로 엘니뇨를 확정할 수 없다.'
    if code=='02-04':
        if b:return f'태양 에너지로 작동하는 물 순환 모형에서 물 {n+6} kg이 증발했다. 모형에서 1 kg의 증발에 2.4 MJ가 필요하다면 흡수한 에너지 합은?',2.4*(n+6),'MJ','단위 질량당 필요한 에너지에 물의 질량을 곱한다.'
        return f'태양 핵융합을 설명하는 단순 계산에서 질량 결손이 {n+2} mg이다. 1 mg의 질량에 해당하는 에너지를 90 GJ로 두면 방출 에너지는?',90*(n+2),'GJ','질량 결손에 단위 질량당 에너지를 곱한다. 질량-에너지 관계는 E=Δmc²이다.'
    if code=='02-05':
        if b:return f'발전기 축에 {5*n+100} kJ가 입력되고 {n+12} kJ가 열 등 전기 이외 형태로 나갔다. 내부 저장량 변화가 없으면 전기 출력 에너지는?',4*n+88,'kJ','에너지 보존에 따라 역학적 입력에서 전기 이외 출력을 뺀다.'
        return f'터빈 발전기의 평균 전기 출력이 {n+4} MW이다. 이 출력으로 3시간 발전할 때 전기 에너지 생산량은?',3*(n+4),'MWh','전력과 에너지는 다른 양이다. 평균 출력에 가동 시간을 곱한다.'
    if code=='02-06':
        if b:return f'배터리에 낮 동안 남은 태양광 전력량 {5*(n+6)} kWh를 충전했다. 왕복 효율이 80%이면 나중에 사용할 수 있는 전력량은?',4*(n+6),'kWh','왕복 효율은 꺼내 쓰는 에너지와 넣는 에너지의 비이다.'
        return f'같은 밝기의 등 A와 B의 소비 전력은 각각 {3*n+18} W와 {2*n+8} W이다. B로 교체하여 하루 5시간 사용할 때 절감 전력량은?',5*(n+10),'Wh','소비 전력 차에 같은 사용 시간을 곱한다.'
    if code=='03-01':
        if b:return f'수업용 가상 검사 자료에서 독립적으로 기준 양성인 {5*(n+6)}건 중 80%가 선별 검사에서도 양성이었다. 기준 양성이지만 선별에서 놓친 사례는?',n+6,'건','기준 양성을 분모로 삼는다. 놓친 사례는 그중 나머지 20%이다.'
        return f'보건 자료 비교 수업에서 가상 지역의 주간 검사 {10*(n+12)}건 중 양성 판정이 {n+12}건이었다. 다음 주 검사 수가 두 배가 되고 관측 양성률이 같다면 다음 주 양성 건수는?',2*(n+12),'건','양성률이 고정되면 검사 수가 두 배일 때 관측 양성 건수도 두 배이다. 전체 주민 감염률을 뜻하지 않는다.'
    if code=='03-02':
        if b:return f'버스 혼잡 모형의 미사용 평가 자료에서 출근 시간 오차가 {3*n+15}명, 낮 시간 오차가 {n+5}명이었다. 두 기록의 오차는 모두 절댓값이다. 두 건의 평균 절대 오차는?',2*n+10,'명','각 절대 오차를 더해 기록 수 2로 나눈다.'
        return f'교통카드 자료에 {5*n+120}건이 있다. 같은 사건의 중복 기록 {n+8}건과 분석 대상 밖 노선 {n+4}건을 제외한다. 두 제외 집합이 겹치지 않을 때 남는 건수는?',3*n+108,'건','전체에서 중복과 대상 밖 기록을 각각 한 번씩 뺀다.'
    if code=='03-03':
        if b:return f'재활용 분류기가 새 환경에서 캔 {5*(n+6)}개를 판정했다. 실제 캔 중 4/5를 캔으로 맞혔다. 다른 재질로 잘못 분류된 캔은?',n+6,'개','실제 캔 중 잘못 분류한 비율은 1/5이다. 이것은 모든 재질의 정확도와는 다르다.'
        return f'온실 센서 {n+4}대가 각각 12번씩 측정값을 보냈다. 이 중 {n+2}건이 수신되지 않았다. 서버가 받은 기록은?',11*n+46,'건','예정 기록 수인 센서 수 × 12에서 누락 건수를 뺀다.'
    if b:return f'연구비 지원 사실을 밝힌 실험 보고서가 원자료 {6*n+80}건을 보관했다. 사전 공지된 고장 판정 기준에 해당한 {n+3}건만 별도 표시하고 분석에서 뺐다. 분석 대상은?',5*n+77,'건','사전에 정의한 기준에 해당하는 기록만 전체에서 제외하며 그 근거와 원자료를 보존한다.'
    return f'통학로 소음 연구에 자발적으로 참여한 {3*n+70}명 중 {n+4}명이 분석 전 철회했다. 철회자 기록을 제외하고 남은 각 사람의 자료를 1건씩 집계하면 참여자 수는?',2*n+66,'명','처음 참여자에서 철회자를 뺀다. 비참여자나 철회자의 기록을 임의로 더하지 않는다.'

rows=[]
for code,group in sorted(cases.items()):
    part,std=map(int,code.split('-'))
    unitsize=[5,6,4][part-1]
    total=800//unitsize+(std<=800%unitsize)
    rng=random.Random('sc16'+code); pool=[]
    assert len(group)==2
    for topic,scene,claims in group:
        assert len(claims)==5 and all(len(c)==3 for c in claims)
        for idx in combinations(range(5),3):
            for mask in product([False,True],repeat=3):
                if all(mask) or not any(mask):continue
                order=list(zip(idx,mask));rng.shuffle(order)
                key='·'.join(letter for letter,(_,good) in zip('ㄱㄴㄷ',order) if good)
                choices=['ㄱ','ㄴ','ㄷ','ㄱ·ㄴ','ㄱ·ㄷ','ㄴ·ㄷ','ㄱ·ㄴ·ㄷ']
                opts=[key,*rng.sample([v for v in choices if v!=key],3)]
                body=scene+'\n자료에 대한 설명 중 옳은 것을 모두 고른 것은?\n'+'\n'.join(f'{l}. {claims[j][0 if good else 1]}' for l,(j,good) in zip('ㄱㄴㄷ',order))
                why='\n'.join(f"{l} ({'옳음' if good else '틀림'}) {claims[j][2]}" for l,(j,good) in zip('ㄱㄴㄷ',order))
                pool.append((body,opts,key,why,'중'))
    for i in range(total-len(pool)):
        body,val,unit,why=calculation(code,i//2+1,i%2)
        step=max(1,round(val/8)) if val>=5 else .1
        fmt=lambda x:f'{x:g} {unit}'
        key=fmt(val)
        alt=[fmt(val+off*step) for off in (-2,-1,1,2,3,4) if val+off*step>=0]
        pool.append((body,[key,*rng.sample(alt,3)],key,why+' 따라서 '+key+'이다.','중상' if i%2 else '하'))
    rng.shuffle(pool)
    for body,opts,key,why,level in pool:
        assert len(set(opts))==4
        rng.shuffle(opts)
        rows.append([f'SC16-{len(rows)+1:04}','통합과학2',units[part-1],topic,level,body,json.dumps(opts,ensure_ascii=False),str(opts.index(key)+1),why,'choice',0,0,None,'STUDY CORE · 통합과학2 ['+code+']'])
assert len(cases)==15 and Counter(r[2] for r in rows)=={u:800 for u in units}
assert len({r[5] for r in rows})==2400
db=sqlite3.connect(root/'assets/bank.sqlite')
with db:
    for r in rows:
        old=db.execute('select * from q where id=?',(r[0],)).fetchone()
        if old is None: db.execute('insert into q values('+','.join('?'*14)+')',r)
        else: assert tuple(r)==old
(root/'assets/unit_pack16.json').write_text(json.dumps(rows,ensure_ascii=False,separators=(',',':')))
