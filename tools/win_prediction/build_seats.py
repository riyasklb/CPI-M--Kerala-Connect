import re,json,collections,numpy as np
exec(open('build_seats.py').read().split("A={}")[0])   # shp, path, T, ml, D helpers
full=json.load(open('full/full.json'))
A={}
for y in (2016,2021,2026): A[y]=[l.strip().split(',') for l in open(f'a{y}.csv')]
ls={l.split(',')[0]:list(map(int,l.strip().split(',')[1:])) for l in open('ls.csv')}
rows={}
for b in range(1,8):
    cur=None
    for l in open(f'full/b{b}.txt'):
        l=l.strip()
        if l.startswith('#'): n,y=l[1:].split();cur=(int(n),int(y));rows[cur]=0
        elif l: rows[cur]=sum(int(p.rsplit(' ',1)[1]) for p in l.split(';'))
PC=[("Kasaragod",[1,2,3,4,5,6,7]),("Kannur",[8,9,10,11,12,13,15]),("Vatakara",[14,16,20,21,22,23,24]),("Wayanad",[17,18,19,32,34,35,36]),("Kozhikode",[25,26,27,28,29,30,31]),("Malappuram",[33,37,38,39,40,41,42]),("Ponnani",[43,44,45,46,47,48,49]),("Palakkad",[50,51,52,53,54,55,56]),("Alathur",[57,58,59,60,61,62,65]),("Thrissur",[63,64,66,67,68,70,71]),("Chalakudy",[69,72,73,74,75,76,84]),("Ernakulam",[77,78,79,80,81,82,83]),("Idukki",[86,87,88,89,90,91,92]),("Kottayam",[85,93,94,95,96,97,98]),("Alappuzha",[102,103,104,105,107,108,116]),("Mavelikara",[99,106,109,110,118,119,120]),("Pathanamthitta",[100,101,111,112,113,114,115]),("Kollam",[117,121,122,123,124,125,126]),("Attingal",[127,128,129,130,131,136,138]),("Thiruvananthapuram",[132,133,134,135,137,139,140])]
allac=sorted(a for _,l in PC for a in l); assert allac==list(range(1,141)) and all(len(l)==7 for _,l in PC)
pcof={a:i for i,(_,l) in enumerate(PC) for a in l}
def share16(r):
    q={r[2]:float(r[4]),r[5]:float(r[7])};rest=max(0,round(100-float(r[4])-float(r[7])-2,1))
    miss=[f for f in 'LUN' if f not in q]
    for f,k in zip(miss,(1,) if len(miss)==1 else (.55,.45)): q[f]=round(rest*k,1)
    return [round(q[f],1) for f in 'LUN']
out=[]
for i in range(140):
    n=i+1;r=A[2026][i];nm=r[1];d=shp[n][0][2:]
    v26=full[f'{n}_2026'][1];v21=full[f'{n}_2021'][1]
    t26=max(rows.get((n,2026),0),sum(v26));t21=max(rows.get((n,2021),0),sum(v21))
    s26=[round(x*100/t26,1) for x in v26];s21=[round(x*100/t21,1) for x in v21]
    a=ls[nm];lk=lambda k:[round(x*100/sum(a[k:k+3]),1) for x in (a[k+1],a[k],a[k+2])]
    out.append(dict(n=n,ml=ml(nm),en=nm,dm=T[D[d]],de=D[d],pc=pcof[n],w=r[2],v=v26,t=t26,v21=v21,t21=t21,s=s26,s21=s21,p16=share16(A[2016][i])[0],k19=lk(0),k24=lk(3),c=[round(shp[n][1]/10),round(shp[n][2]/10)],d=path(shp[n][3])))
# checks
win=collections.Counter('LUN'[o['s'].index(max(o['s']))] for o in out);print('2026 by shares',win)
win21=collections.Counter('LUN'[o['s21'].index(max(o['s21']))] for o in out);print('2021 by shares',win21)
# ---- prediction with real shares
S26=np.array([o['s'] for o in out]);S21=np.array([o['s21'] for o in out]);S16=np.array([share16(A[2016][i]) for i in range(140)])
def mv(a,b): return (b-a)
d1=mv(S16,S21);d2=mv(S21,S26)
st=lambda d:(d[:,0]-d[:,1]).mean()
sm=float(np.sqrt((st(d1)**2+st(d2)**2)/2)); ss=float(np.mean([((d[:,0]-d[:,1])-(d[:,0]-d[:,1]).mean()).std() for d in (d1,d2)])); sn=float(np.mean([(d[:,2]-d[:,2].mean()).std() for d in (d1,d2)]))
print('state move sd %.1f seat sd %.1f nda sd %.1f'%(sm,ss,sn))
rng=np.random.default_rng(3)
def run(base,sm,ss,sn,n=40000,shift=0.):
    D=shift+rng.normal(0,sm,(n,1))+rng.normal(0,ss,(n,140));N=base[:,2]+rng.normal(0,2.5,(n,1))+rng.normal(0,sn,(n,140))
    dn=(N-base[:,2])/2;L=base[:,0]+D/2-dn;U=base[:,1]-D/2-dn
    return np.stack([L,U,N]).argmax(0)
steps=[]
for mean,a,b,c in((0,sm,ss,sn),(3,6.5,7.5,4.5),(4,3.5,7,4)):
    t=run(S26,a,b,c,shift=mean);cnt=[(t==i).sum(1) for i in range(3)];pr=np.stack([(t==i).mean(0) for i in range(3)],1)
    steps.append(dict(mid=[int(np.median(x)) for x in cnt],lo=int(np.percentile(cnt[0],10)),hi=int(np.percentile(cnt[0],90)),maj=int(round((cnt[0]>=71).mean()*100)),p=[[int(round(x*100)) for x in r] for r in pr]))
    print({k:v for k,v in steps[-1].items() if k!='p'})
P='/mnt/user-data/outputs/artifacts/ff7750b0-14f3-4dd4-887b-b1b53cd26549/project/'
open(P+'seats.js','w',encoding='utf8').write('var WP_SEATS='+json.dumps(out,ensure_ascii=False,separators=(',',':'))+';\nvar WP_PC='+json.dumps([p for p,_ in PC])+';\n')
open(P+'predict.js','w').write('var WP_PREDICT='+json.dumps(steps,separators=(',',':'))+';\n')
# slider check and LS picture
def cnt(x):
    c=collections.Counter()
    for o in out:
        L,U,N=o['s'];k=100-L;q=[L+x,U-x*U/k,N-x*N/k];c['LUN'[q.index(max(q))]]+=1
    return dict(c)
for x in (0,2,3,4,4.5,5): print(x,cnt(x))
for key in ('v','k24'):
    c=collections.Counter()
    for i,(p,l) in enumerate(PC):
        tot=[0,0,0]
        for a in l:
            o=out[a-1];vals=o['v'] if key=='v' else [x*o['t']/100 for x in o['k24']]
            tot=[s+v for s,v in zip(tot,vals)]
        c['LUN'[tot.index(max(tot))]]+=1
    print('LS from',key,dict(c))
lost=sorted(out,key=lambda o:o['s'][0]-o['s21'][0])[:8];print('biggest falls',[(o['en'],round(o['s'][0]-o['s21'][0],1)) for o in lost])
