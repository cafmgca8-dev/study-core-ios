"""고2 화학 중화 반응 문제은행. 모든 부피는 mL, 물질량은 mmol로 계산한다."""
import json
import random
import sqlite3
from fractions import Fraction as F
from pathlib import Path

root = Path(__file__).resolve().parents[1]
rows = []
source = 'STUDY CORE · 고2 중화 반응 200제'


def fmt(x):
    x = F(x)
    if x.denominator == 1:
        return str(x.numerator)
    if 1000 % x.denominator == 0:
        return f'{float(x):.3f}'.rstrip('0').rstrip('.')
    return str(x)


def add(topic, level, prompt, value, unit, reason, step=1):
    n = len(rows)+1
    value, step = F(value), F(step)
    distractors = [value+i*step for i in (-2,-1,1,2,3,4) if value+i*step >= 0]
    rng = random.Random(18000+n)
    options = sorted([value, *rng.sample(distractors, 3)])
    opts = [f'{fmt(x)} {unit}'.strip() for x in options]
    rows.append([f'SC18-{n:04}', '화학', '중화 반응', topic, level, prompt,
                 json.dumps(opts, ensure_ascii=False), str(options.index(value)+1),
                 reason, 'choice', 0, 0, None, source])


for k in range(1,11):
    a, b = 4+k, 2+k
    c = F(5+k,100)
    v = 5*(k+1)
    mix = f'염산에 들어 있는 H⁺가 {a} mmol, 수산화 나트륨 수용액에 들어 있는 OH⁻가 {b} mmol이다.'
    add('알짜 이온 반응','최하', mix+' 두 용액을 섞으면 중화로 새로 생기는 물은 몇 mmol인가?', b,'mmol',
        f'H⁺와 OH⁻는 1 대 1로 반응한다. 양이 더 적은 OH⁻ {b} mmol이 모두 소모되어 물 {b} mmol이 생긴다.')
    add('중화점과 부피','하',f'0.10 M 염산 {2*v} mL를 정확히 중화하는 데 필요한 0.20 M NaOH 수용액의 부피는?', v,'mL',
        f'NaOH의 농도가 염산의 2배이므로 같은 물질량을 공급하는 데 필요한 부피는 {2*v}÷2 = {v} mL이다.',5)
    add('중화 적정','중하',f'농도를 모르는 염산 20 mL에 0.10 M KOH 수용액을 넣었다. {2*(5+k)} mL에서 중화점에 도달했다. 염산의 농도는?',c,'M',
        f'중화점에서 HCl과 KOH의 물질량이 같다. 염산의 농도는 0.10×{2*(5+k)}÷20 = {fmt(c)} M이다.',F(1,100))
    add('과량 이온','하',f'HCl {b} mmol과 NaOH {2*a} mmol을 물에 녹여 섞었다. 완전히 반응한 뒤 남는 OH⁻의 양은?',2*a-b,'mmol',
        f'OH⁻는 처음에 {2*a} mmol이고 H⁺와 반응하면서 {b} mmol 줄어든다. 남은 양은 {2*a-b} mmol이다.')
    add('구경꾼 이온','최하',f'KOH {a} mmol이 녹은 용액에 HCl {b} mmol이 녹은 용액을 섞었다. 혼합 후 용액에 존재하는 K⁺는 몇 mmol인가?',a,'mmol',
        f'KOH 한 화학식 단위당 K⁺ 하나가 생긴다. K⁺는 중화에서 소모되지 않으므로 {a} mmol이 그대로 남는다.')
    add('혼합 후 이온 농도','중',f'0.30 M 염산 {v} mL와 0.10 M NaOH 수용액 {v} mL를 섞고 물을 더해 전체 부피를 {10*(k+2)} mL로 맞췄다. 남은 H⁺의 몰 농도는?', F(v,5)/(10*(k+2)),'M',
        f'H⁺가 (0.30−0.10)×{v} = {fmt(F(v,5))} mmol 남는다. 이를 최종 부피 {10*(k+2)} mL로 나누면 {fmt(F(v,5)/(10*(k+2)))} M이다.',F(1,100))
    add('다가 염기','중하',f'완전히 녹아 있는 Ba(OH)₂ {a} mmol을 포함한 수용액을 정확히 중화하려 한다. 필요한 HCl의 물질량은?',2*a,'mmol',
        f'Ba(OH)₂ 1 mmol당 OH⁻ 2 mmol이 생긴다. HCl은 1 mmol당 H⁺ 1 mmol을 공급하므로 {2*a} mmol이 필요하다.')
    add('전하량과 이온 수','중상',f'Ba(OH)₂ {a} mmol과 HCl {3*a} mmol을 각각 수용액으로 만들어 섞었다. 반응 후 양이온의 총 물질량은? 물의 자동 이온화는 무시한다.',2*a,'mmol',
        f'OH⁻ {2*a} mmol이 소모되어 H⁺ {a} mmol이 남는다. Ba²⁺ {a} mmol까지 더하면 양이온은 {2*a} mmol이다. 이온 수를 셀 때 전하수는 곱하지 않는다.')
    add('단계적 혼합','중',f'염산에 NaOH {3*a} mmol을 넣은 뒤에도 H⁺가 {b} mmol 남았다. 이 염산을 처음과 같은 양으로 다시 취해 NaOH {a} mmol만 넣으면, 남는 H⁺의 양은?',2*a+b,'mmol',
        f'처음의 H⁺는 {3*a}+{b} = {3*a+b} mmol이다. 두 번째 과정에서 {a} mmol을 중화하면 {2*a+b} mmol이 남는다.')
    add('분취와 희석','중상',f'염산 {v} mL에 물을 넣어 전체 부피를 {4*v} mL로 맞췄다. 잘 섞은 뒤 {v} mL를 덜어 적정하니 0.20 M NaOH 용액 {k+4} mL가 필요했다. 희석 전 염산 전체를 중화하는 데 필요한 0.10 M NaOH 용액은?',8*(k+4),'mL',
        f'분취액에는 원래 산의 1/4이 들어 있다. 산 전체에는 0.20 M 기준 {4*(k+4)} mL가 필요하다. 농도가 절반이면 부피는 두 배인 {8*(k+4)} mL이다.',4)
    add('적정 자료 해석','중',f'염산에 NaOH 용액을 넣으면서 남은 H⁺를 기록했다. 첨가량 5 mL에서 {a+2} mmol, 15 mL에서 {a} mmol이었다. 같은 용액을 계속 넣을 때 중화점까지의 총 첨가량은?',15+5*a,'mL',
        f'10 mL당 H⁺가 2 mmol 감소한다. 15 mL 이후 남은 {a} mmol을 없애려면 {5*a} mL가 더 필요하여 총 {15+5*a} mL이다.',5)
    add('반응열','하',f'HCl {a} mmol과 KOH {2*a} mmol이 들어 있는 두 수용액을 섞는다. 물이 1 mmol 생성될 때 열 56 J이 방출된다고 하면, 방출되는 열량은?',56*a,'J',
        f'H⁺가 먼저 소모되어 물 {a} mmol이 생성된다. 방출 열량은 56×{a} = {56*a} J이다.',56)
    add('열량과 중화량','중상',f'산과 염기를 섞자 용액 {50*k} g의 온도가 1.6 ℃ 상승했다. 열은 모두 용액에 흡수되고 비열은 4.2 J/(g·℃)이다. 물 1 mmol을 생성할 때 56 J이 방출된다면 중화로 생긴 물은?',6*k,'mmol',
        f'흡수한 열량은 {50*k}×4.2×1.6 = {336*k} J이다. 이를 56 J/mmol로 나누면 {6*k} mmol이다.',3)
    add('적정 오차','중',f'0.10 M NaOH 표준 용액으로 염산 10.0 mL를 적정했다. 실제 중화점은 첨가량 {a*2}.0 mL였으나 {a*2+1}.0 mL로 기록했다. 계산한 염산 농도는 실제보다 몇 % 큰가? 실제값을 기준으로 한다.',F(100,2*a),'%',
        f'계산한 농도는 기록 부피에 비례한다. 초과분 1 mL를 실제 부피 {2*a} mL로 나누고 100을 곱하면 {fmt(F(100,2*a))}%이다.',1)
    add('역적정','상',f'CaCO₃만 산과 반응하는 시료에 HCl {4*a+b} mmol을 가했다. 반응 뒤 CO₂를 제거하고 남은 산을 적정하는 데 NaOH {b} mmol이 필요했다. 시료 속 CaCO₃의 몰 질량이 100 g/mol일 때 CaCO₃의 질량은?',200*a,'mg',
        f'시료가 소모한 HCl은 {4*a+b}−{b} = {4*a} mmol이다. CaCO₃+2HCl → CaCl₂+CO₂+H₂O이므로 CaCO₃는 {2*a} mmol, 질량은 {200*a} mg이다.',100)
    add('혼합 염기 역산','최상',f'NaOH와 Ba(OH)₂만 들어 있는 수용액에서 두 용질의 물질량 합은 {a+b} mmol이다. 전체를 중화하는 데 HCl {a+2*b} mmol이 필요했다. 이 용액에 처음 들어 있던 NaOH는?',a,'mmol',
        f'두 용질이 모두 1가 염기라면 산 {a+b} mmol이 필요하다. 실제 소모량의 초과분 {b} mmol은 Ba(OH)₂의 양이다. 나머지 {a} mmol이 NaOH이다.')
    add('미지 농도 연립 추론','최상',f'같은 염산과 NaOH 용액으로 두 번 혼합했다. 염산 20 mL와 염기 10 mL를 섞으면 H⁺ {fmt(10*c)} mmol이 남고, 염산 20 mL와 염기 30 mL를 섞으면 OH⁻ {fmt(10*c)} mmol이 남는다. NaOH 용액의 농도는?',c,'M',
        f'염기 20 mL를 더 넣으면 산 과량 {fmt(10*c)} mmol에서 염기 과량 {fmt(10*c)} mmol로 바뀐다. 추가한 OH⁻는 {fmt(20*c)} mmol이므로 농도는 {fmt(20*c)}÷20 = {fmt(c)} M이다.',F(1,100))
    add('혼합 용액 분취','상',f'HCl {5*a} mmol과 NaOH {a} mmol이 든 두 용액을 혼합한 뒤, 전체의 1/4을 덜어 냈다. 남은 용액 전부에 0.20 M KOH 수용액을 몇 mL 넣어야 중성이 되는가?',15*a,'mL',
        f'처음 혼합 후 H⁺는 {4*a} mmol이다. 남은 용액에 그중 3/4인 {3*a} mmol이 들어 있다. 필요한 부피는 {3*a}÷0.20 = {15*a} mL이다.',5)
    add('이온 수 비','상',f'NaOH {4*a} mmol이 녹은 수용액에 HCl을 넣었더니 반응 후 Cl⁻와 OH⁻의 물질량 비가 3 대 1이었다. 이때 넣은 HCl은 몇 mmol인가? 물의 자동 이온화는 무시한다.',3*a,'mmol',
        f'HCl을 x mmol 넣으면 Cl⁻는 x, 남은 OH⁻는 {4*a}−x mmol이다. x = 3×({4*a}−x)를 풀면 x = {3*a}이다.')
    add('이온 수 변화','중상',f'염산에 NaOH 용액을 가할 때 전체 이온의 양이 처음에는 {4*a} mmol로 일정하다가 증가하기 시작했다. 중화점을 지난 뒤 전체 이온이 {6*a} mmol인 순간, 용액 속 OH⁻는 몇 mmol인가? 물의 자동 이온화는 무시한다.',a,'mmol',
        f'중화점 전에는 H⁺가 Na⁺로 교체되어 총량이 일정하다. 중화점 이후에는 NaOH 1 mmol당 Na⁺와 OH⁻가 각각 1 mmol씩 늘어난다. OH⁻는 ({6*a}−{4*a})÷2 = {a} mmol이다.')

assert len(rows) == len({r[5] for r in rows}) == 200
assert all(len(set(json.loads(r[6]))) == 4 and r[8] for r in rows)
db = sqlite3.connect(root/'assets/bank.sqlite')
with db:
    for row in rows:
        old = db.execute('SELECT * FROM q WHERE id=?', [row[0]]).fetchone()
        if old is None:
            db.execute('INSERT INTO q VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)',row)
        else:
            assert old == tuple(row)
(root/'assets/unit_pack18.json').write_text(json.dumps(rows,ensure_ascii=False))
