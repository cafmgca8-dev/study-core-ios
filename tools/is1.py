"""2022 개정 통합과학1. 프로젝트 루트에서 python tools/is1.py 실행."""
from collections import Counter, defaultdict
from itertools import combinations, product
from pathlib import Path
import json
import random
import sqlite3

root=Path(__file__).resolve().parents[1]
cases=defaultdict(list)
for line in (root/'tools/is1_cases.txt').read_text().splitlines():
    if not line or line.startswith('#'): continue
    if line.startswith('['):
        code,topic,scene=line[1:-1].split('|')
        entries=[]
        cases[code].append((topic,scene,entries))
    else:
        entries.append(line.split('|'))
units=['과학의 기초','물질과 규칙성','시스템과 상호작용']
source='STUDY CORE · 2022 개정 통합과학1'
rows=[]
def save(code,topic,body,answer,wrong,reason,level):
    choices=[answer,*wrong]
    assert len(set(choices))==4
    rng.shuffle(choices)
    rows.append([f'SC14-{len(rows)+1:04}', '통합과학1',unit,topic,level,body,json.dumps(choices,ensure_ascii=False),str(choices.index(answer)+1),reason,'choice',0,0,None,source+' ['+code+']'])

# Two quantitative or evidence-reading exercises per achievement standard.
# n changes an actual observation, not a question label.
def task(code,n,b):
    if code=='01-01':
        if b:return f'고속 카메라가 1초에 1,000장을 촬영한다. 시작 영상부터 마지막 영상까지 프레임 사이 간격이 {n+4}개였다. 경과 시간은 몇 ms인가?',n+4,'ms','프레임 사이 간격은 1 ms이므로 간격 수를 곱한다.'
        return f'정지한 반사판에서 되돌아온 빛의 왕복 시간이 {2*n} μs이다. 빛은 1 μs 동안 300 m를 간다. 편도 거리는?',300*n,'m','왕복 시간의 절반에 300 m/μs를 곱한다.'
    if code=='01-02':
        if b:return f'두 지점 사이 {3*(n+5)} km를 30분 동안 달렸다. 이동 기록을 km/h 단위의 평균 속력으로 바꾸면?',6*(n+5),'km/h','30분은 0.5시간이므로 거리를 0.5시간으로 나눈다.'
        return f'같은 부피의 서로 다른 시료를 비교한다. 부피 2 cm³인 시료의 질량이 {2*n+4} g이었다. 질량과 길이 단위로 나타낸 밀도는?',n+2,'g/cm³','밀도는 질량을 부피로 나눈 값이다.'
    if code=='01-03':
        if b:return f'얇은 종이 {10*(n+3)}장을 빈틈없이 포개고 전체 두께를 {n+3} mm로 쟀다. 같은 종이 {n+8}장의 예상 두께는?',(n+8)/10,'mm','전체 두께를 장수로 나누면 한 장은 0.1 mm이다. 예상 장수를 곱한다.'
        return f'질량을 잴 때 저울에 일정하게 +2 g의 편차가 생긴다. 용기를 포함한 표시값이 {3*n+40} g이고 빈 용기의 실제 질량이 15 g이다. 내용물의 보정 질량은?',3*n+23,'g','표시값에서 2 g의 편차를 뺀 뒤 용기 15 g을 뺀다.'
    if code=='01-04':
        if b:return f'한 센서가 측정값 하나를 4비트 코드로 보낸다. {n+3}개 측정값을 전송할 때 부가 정보를 제외한 비트 수는?',4*(n+3),'비트','한 값의 코드 길이에 측정값의 개수를 곱한다.'
        return f'센서가 0초에 첫 값을 기록하고 이후 0.5초마다 한 번씩 기록한다. {n}초 시점의 기록까지 모두 포함하면 몇 개인가?',2*n+1,'개','시간을 간격으로 나눈 뒤 시작 시점의 기록 한 개를 더한다.'
    if code=='02-01':
        if b:return f'가상 원소 X의 실험실 기준선은 {400+n}·{520+n} nm이다. 별빛의 흡수선들이 모두 기준선보다 2 nm 긴 쪽으로 이동했다. X의 두 번째 기준선에 대응하는 관측 파장은?',522+n,'nm','두 번째 기준선에 공통 이동량 2 nm를 더한다.'
        return f'초기 우주의 단순 모형에 수소핵 {12*n}개, 헬륨핵 {n}개가 있다. 핵 하나의 질량을 각각 1과 4로 놓으면 전체 질량의 몇 단위가 헬륨인가?',4*n,'단위','헬륨핵 수에 핵 한 개의 질량 4를 곱한다.'
    if code=='02-02':
        if b:return f'별에서 방출된 탄소가 있는 두 성간 구름이 합쳐졌다. 첫 구름은 탄소 {3*n+2}단위, 둘째는 {n+4}단위를 공급했다. 이후 이 탄소의 절반이 행성계 원반으로 들어갔다면 몇 단위인가?',2*n+3,'단위','두 구름에서 온 탄소량을 합해 2로 나눈다. 원반은 이미 형성된 원소를 물려받는다.'
        return f'별에서 헬륨핵 세 개로 탄소핵 하나가 만들어지는 반응의 입자 모형이다. 헬륨핵 {3*n+2}개만 있고 다른 반응이 없다면 완성할 수 있는 탄소핵의 최대 개수는?',n,'개','세 개씩 묶는다. 남은 두 개로는 탄소핵 하나를 더 만들 수 없다.'
    if code=='02-03':
        if b:return f'가상 모형에서 17족 원자 {n+2}개가 각각 전자 하나를 얻어 1가 음이온이 됐다. 집단 전체에서 중성일 때보다 늘어난 전자 수는?',n+2,'개','원자 하나당 전자 한 개씩을 얻는다.'
        return f'마그네슘 원자 {n+2}개가 각각 가장 바깥의 전자 2개를 잃어 Mg²⁺가 되었다. 원자들이 내놓은 전자의 총수는?',2*(n+2),'개','양전하 2개에 해당하는 전자 손실이 원자 수만큼 일어난다.'
    if code=='02-04':
        if b:return f'물 분자 하나에 O–H 공유 결합이 2개 있다. 물 분자 {n+4}개와 산소 분자 3개가 함께 있을 때 O–H 결합의 총수는?',2*(n+4),'개','산소 분자에는 O–H 결합이 없으므로 물 분자 수에 2를 곱한다.'
        return f'염화 칼슘 결정 모형은 Ca²⁺와 Cl⁻만으로 전기적으로 중성이다. Ca²⁺가 {n+3}개 있으면 필요한 Cl⁻ 개수는?',2*(n+3),'개','양이온 하나의 +2 전하를 음이온 두 개가 상쇄한다.'
    if code=='02-05':
        if b:return f'규산염 사면체 {n+2}개를 한 줄로 놓아 이웃한 한 쌍마다 꼭짓점 산소 한 개를 공유시켰다. 다른 공유는 없고 끝을 연결하지 않는다. 서로 다른 산소 원자 수는?',3*(n+2)+1,'개','사면체 수를 N이라 두면 독립 합은 4N개, 중복은 N−1개이므로 3N+1개이다.'
        return f'가지와 고리가 없는 단백질 사슬 하나가 아미노산 {n+7}개로 구성된다. 이웃한 아미노산 사이 펩타이드 결합은 몇 개인가?',n+6,'개','한 줄로 연결된 N개 단위 사이의 연결 수는 N−1이다.'
    if code=='02-06':
        if b:return f'광센서에 같은 전압을 걸었다. 빛을 비추기 전에는 2 mA, 비춘 뒤에는 {2*(n+2)} mA가 흘렀다. 비추기 전의 저항은 비춘 뒤 저항의 몇 배인가?',n+2,'배','같은 전압에서는 저항비가 전류비의 역수이다.'
        return f'길이와 단면적이 같은 도선 A와 B에 같은 전압을 걸었다. A에는 {4*(n+1)} mA, B에는 4 mA가 흐른다. A의 전기 전도도는 B의 몇 배인가?',n+1,'배','형태와 전압이 같을 때 전도도 비는 전류 비와 같다.'
    if code=='03-01':
        if b:return f'숲이 하루 동안 대기에서 탄소 {3*n+30}단위를 흡수했다. 같은 날 호흡으로 {n+8}단위를 대기에 돌려보냈다. 이 두 경로만 고려한 숲의 탄소 순증가량은?',2*n+22,'단위','흡수량에서 방출량을 빼면 순변화를 얻는다.'
        return f'강수로 육지에 물 {5*n+40}단위가 왔다. 그중 {2*n+10}단위가 증발하고 5단위가 지하에 남았다. 나머지가 모두 바다로 유출됐다면 유출량은?',3*n+25,'단위','강수량에서 증발량과 육지에 남은 양을 뺀다.'
    if code=='03-02':
        if b:return f'해양판이 해구를 향해 연간 {n+2} cm 이동하고 맞은편 판이 해구 방향으로 연간 2 cm 이동한다. 같은 직선 위 두 표식은 10년 동안 얼마나 가까워지는가?',10*(n+4),'cm','서로 접근하는 상대 속력은 두 속력의 합이다.'
        return f'해령 양편의 같은 나이 암석 띠가 해령 중심에서 각각 {2*n+4} km 떨어져 있다. 두 판이 대칭으로 벌어졌다면 두 띠 사이의 현재 거리는?',4*n+8,'km','해령 중심에서 양쪽 각각의 거리를 더한다.'
    if code=='03-03':
        if b:return f'공기 저항을 무시한다. 높이 20 m에서 수평으로 던진 공의 수평 속력은 {n+3} m/s이고 바닥까지 2초 걸렸다. 수평 이동 거리는?',2*(n+3),'m','수평 알짜힘은 0이므로 수평 속력에 비행 시간을 곱한다.'
        return f'정지 상태에서 놓은 공이 균일한 중력장에서 {n/10:.1f}초 동안 떨어진다. 공기 저항 없이 g=10 m/s²일 때 속력은?',n,'m/s','정지 출발이므로 속력은 중력 가속도와 낙하 시간의 곱이다.'
    if code=='03-04':
        if b:return f'보호 매트가 운동량 변화의 크기를 {3*n+6} N·s로 유지하면서 정지 시간을 0.3초로 늘렸다. 그동안 평균 알짜힘의 크기는?',10*n+20,'N','충격량을 정지 시간으로 나눈다.'
        return f'오른쪽으로 {n+3} m/s이던 질량 2 kg인 공이 충돌 뒤 왼쪽으로 1 m/s로 튕겼다. 운동량 변화의 크기는?',2*(n+4),'kg·m/s','오른쪽을 양으로 두면 최종 운동량은 −2이고 초기 운동량은 2v이다. 차의 크기를 취한다.'
    if code=='03-05':
        if b:return f'효소 작용을 보는 수업 모형에서 기질이 처음 {5*n+30}단위였고 2분 뒤 {n+10}단위였다. 이 구간에서 분당 평균 감소량은?',2*n+10,'단위/분','처음 양에서 마지막 양을 뺀 다음 경과 시간 2분으로 나눈다.'
        return f'세포막 모형의 한 구간에서 X 입자가 밖에서 안으로 {4*n+8}개, 안에서 밖으로 {n+3}개 이동했다. 이 구간에서 안쪽으로 순이동한 수는?',3*n+5,'개','방향이 반대인 두 이동량의 차가 순이동량이다.'
    if b:return f'세포 정보 흐름 모형에서 RNA가 지정한 사슬 하나는 아미노산 {n+8}개로 이루어진다. 서로 같은 사슬 3개를 만드는 데 쓰이는 아미노산의 총수는?',3*(n+8),'개','사슬 하나의 아미노산 수에 사슬 개수를 곱한다.'
    return f'번역 과정을 나타낸 모형에서 아미노산 하나를 지정하는 RNA 염기 묶음은 세 자리이다. 종결 신호는 제외하고 아미노산 {n+5}개를 지정하는 염기 수는?',3*(n+5),'개','아미노산을 지정하는 묶음의 수에 세 자리를 곱한다.'

for code,group in sorted(cases.items()):
    rng=random.Random(code)
    part,standard=map(int,code.split('-'))
    unit=units[part-1]
    quota=100 if part==1 else 67 if standard<=4 else 66
    base=len(rows)
    assert len(group)==2
    for topic,scene,entries in group:
        assert len(entries)==4
        for indexes in combinations(range(4),3):
            for bits in product([False,True],repeat=3):
                if all(bits) or not any(bits):continue
                chosen=list(zip(indexes,bits))
                rng.shuffle(chosen)
                lines=[entries[idx][0 if good else 1] for idx,good in chosen]
                letters='ㄱㄴㄷ'
                key='·'.join(letters[i] for i,(_,good) in enumerate(chosen) if good)
                options=['ㄱ','ㄴ','ㄷ','ㄱ·ㄴ','ㄱ·ㄷ','ㄴ·ㄷ','ㄱ·ㄴ·ㄷ']
                reason='\n'.join(f"{letters[i]} ({'옳음' if good else '틀림'}) {entries[idx][2]}" for i,(idx,good) in enumerate(chosen))
                body=scene+'\n옳은 설명을 모두 고른 것은?\n'+'\n'.join(f'{c}. {v}' for c,v in zip(letters,lines))
                save(code,topic,body,key,rng.sample([v for v in options if v!=key],3),reason,'중')
    for i in range(quota-(len(rows)-base)):
        body,value,suffix,why=task(code,i//2+1,i%2)
        def fmt(v):return f'{v:g} {suffix}'
        d=max(1,int(value/6)) if value>=2 else .1
        distract=[fmt(value+d*j) for j in (-2,-1,1,2,3,4) if value+d*j>=0]
        save(code,group[0][0],body,fmt(value),rng.sample(distract,3),why+f' 따라서 {fmt(value)}이다.','중상' if i%2 else '하')
assert Counter(r[2] for r in rows)=={u:400 for u in units}
assert len(set(r[5] for r in rows))==len(rows)==1200
db=sqlite3.connect(root/'assets/bank.sqlite')
with db:
    for r in rows:
        prior=db.execute('select * from q where id=?',(r[0],)).fetchone()
        if prior is None:db.execute('insert into q values('+','.join('?'*14)+')',r)
        else:assert tuple(r)==prior
(root/'assets/unit_pack14.json').write_text(json.dumps(rows,ensure_ascii=False,separators=(',',':')))
