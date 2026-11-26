"""Import the four numbered volumes of Integrated Science into a seed database."""
import io
import re
import sqlite3
import sys
from pathlib import Path
import fitz
from PIL import Image

subjects = dict(PHY="물리학", CHM="화학", BIO="생명과학", EAR="지구과학")
header = re.compile(r'^(PHY|CHM|BIO|EAR)-(\d{3})\s*(?:\|\s*|\[)(최상|상|중|하)\]?\s*(.*)$')
ranges = re.compile(r'^(?:PHY|CHM|BIO|EAR)-\d{3}\s*[~–]')
pdf = fitz.open(sys.argv[1])
target = Path(sys.argv[2])
db = sqlite3.connect(str(target)+'.tmp')
db.execute('CREATE TABLE q(id TEXT PRIMARY KEY,subject TEXT,unit TEXT,topic TEXT,level TEXT,body TEXT,choices TEXT,key TEXT,solution TEXT,kind TEXT,page INTEGER,answerPage INTEGER,picture BLOB,source TEXT)')
import json
unit = topic = ''
for ix,page in enumerate(pdf):
    lines = [(line['bbox'], ''.join(s['text'] for s in line['spans']).strip()) for b in page.get_text('dict')['blocks'] for line in b.get('lines',[])]
    sol = '정답·해설편' in page.get_text()[:95]
    seen = [(b,t) for b,t in lines if header.match(t)]
    if not seen: continue
    for k,(box,title) in enumerate(seen):
        m=header.match(title)
        prefix,number,level,suffix=m.groups()
        ident=prefix+'-'+number
        y=box[1]
        upper=[t for b,t in lines if b[1]<y and b[1]>35]
        for j,t in enumerate(upper):
            if ranges.match(t) and j:
                topic=upper[j-1]
                if ' / ' in topic: unit,topic=topic.split(' / ',1)
                elif j>=2: unit=re.sub(r'^\d+\s*|\s*(?:\[9과|\| 중).*','',upper[j-2])
        end=seen[k+1][0][1]-2 if k+1<len(seen) else page.rect.height-40
        for b,t in lines:
            if y+1<b[1]<end and (t.startswith('LEVEL ') or re.match(r'^\d{2} .*(?:\[9과|\| 중)',t)): end=b[1]-2
        region=fitz.Rect(29,y-2,page.rect.width-29,end)
        body='\n'.join(t for b,t in lines if y+1<b[1]<end and t)
        if sol:
            full=(suffix.strip(' |')+'\n'+body).strip()
            ans=re.match(r'(?:정답\s*:?\s*)?([①②③④⑤]|[1-5](?=\s*·))',full)
            key=str('①②③④⑤'.index(ans[1])+1) if ans and ans[1] in '①②③④⑤' else ans[1] if ans else ''
            changed=db.execute('UPDATE q SET solution=?,key=CASE WHEN kind="choice" THEN ? ELSE "" END,answerPage=? WHERE id=? AND answerPage IS NULL',(full,key,ix+1,ident))
            assert changed.rowcount==1,ident
        else:
            # Keep the vector original in the source archive; render only the problem region for mobile.
            pix=page.get_pixmap(matrix=fitz.Matrix(2,2),clip=region,alpha=False)
            img=Image.frombytes('RGB',(pix.width,pix.height),pix.samples)
            out=io.BytesIO()
            img.save(out,'WEBP',lossless=True,method=1)
            pattern=r'(?:^|\n)([1-5])\.[ \t]+' if prefix=='EAR' else r'([①②③④⑤])\s*'
            parts=re.split(pattern,body)
            expected=list('12345' if prefix=='EAR' else '①②③④⑤')
            choices=parts[2::2] if parts[1::2]==expected else []
            kind='choice' if choices or '객관식' in suffix or '5지선다형' in suffix else 'review'
            db.execute('INSERT INTO q VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)',(ident,subjects[prefix],unit,topic,level,parts[0].strip() if choices else body,json.dumps([v.strip() for v in choices],ensure_ascii=False),'','',kind,ix+1,None,out.getvalue(),Path(sys.argv[1]).name))
assert db.execute('SELECT count(*),count(answerPage) FROM q').fetchone()==(2000,2000)
db.commit()
print(db.execute('SELECT subject,count(*),sum(key!=""),count(distinct topic) FROM q GROUP BY subject').fetchall())
db.close()
Path(str(target)+'.tmp').replace(target)
