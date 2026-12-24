import re,json
rows={}
for b in range(1,8):
    cur=None
    for l in open(f'full/b{b}.txt'):
        l=l.strip()
        if l.startswith('#'): n,y=l[1:].split();cur=(int(n),int(y));rows[cur]=[]
        elif l: rows[cur]=[(p.rsplit(' ',1)[0],int(p.rsplit(' ',1)[1])) for p in l.split(';')]
A={}
for y in (2021,2026):
    for l in open(f'a{y}.csv'):
        p=l.strip().split(',');A[(int(p[0]),y)]=(p[1],p[2],int(p[3]),p[5],int(p[6]))
SKIP={'NOTA','SDPI','AAP','BSP','WPOI','SUCI(C)','Independent','MCPI','CPI(ML)L','Anna DHRM','API','BJKP','KJ(S)','KJ (S)'}
out={};bad=[]
for (n,y),(nm,w,wv,r,rv) in A.items():
    if (n,y) not in rows: rows[(n,y)]=[]
    rs=rows[(n,y)];v={}
    order=sorted(range(len(rs)),key=lambda k:-rs[k][1]);used=set(order[:2])
    for f,val in ((w,wv),(r,rv)):
        if f in 'LUN': v[f]=val
    rest=[x for k,x in enumerate(rs) if k not in used]
    if y==2021: SK=SKIP|{'TTP'}
    else: SK=SKIP
    miss=[f for f in 'LUN' if f not in v]
    if (n,y)==(56,2026): v['L']=33931;miss=[]
    if (n,y)==(101,2021): v['U']=34633;v['N']=2965;miss=[]
    if (n,y)==(131,2021): v['N']=round((wv+rv)*0.165);miss=[]  # estimate, no table
    if len(miss)==1:
        c=[(p,x) for p,x in rest if p not in SK]
        if c: v[miss[0]]=c[0][1]
        else: bad.append((n,y,'no third',rest));v[miss[0]]=0
    elif miss: bad.append((n,y,'two missing',w,r,rest));
    out[(n,y)]=(nm,[v.get(f,0) for f in 'LUN'])
for b in bad: print(b)
json.dump({f'{n}_{y}':val for (n,y),val in out.items()},open('full/full.json','w'))
# totals check vs official state shares 2026 L 37.64 U 46.55 N 14.13
for y in (2026,2021):
    t=[sum(out[(n,y)][1][i] for n in range(1,141)) for i in range(3)];s=sum(t)
    print(y,[round(x/s*100,2) for x in t], 'of first three only')
