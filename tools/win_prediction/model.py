"""Predict an Assembly election from the ones before it. Shares in % (L,U,N).
Rule fixed on 2016+2019 -> 2021, then used unchanged on 2021+2024 -> 2026."""
import numpy as np, collections, csv
rng=np.random.default_rng(7)
F='LUN'
def assembly(y):
    out=[];win=[];names=[]
    for l in open(f'a{y}.csv'):
        _,nm,w,wv,wp,r,rv,rp=l.strip().split(',')
        s={w:float(wp),r:float(rp)}
        rest=max(0,100-float(wp)-float(rp)-2)      # about 2% others
        miss=[f for f in F if f not in s]
        # one front missing gets the rest; two missing (an independent in the first two) share it
        for f,k in zip(miss,(1,) if len(miss)==1 else (.55,.45)): s[f]=rest*k
        out.append([s[f] for f in F]);win.append(w);names.append(nm)
    return np.array(out),np.array(win),names
ls={}
for l in open('ls.csv'):
    p=l.strip().split(',');v=np.array(list(map(int,p[1:])),float)
    ls[p[0]]=v
def lok(i,names):
    a=np.array([ls[n][i:i+3] for n in names])      # U,L,N votes
    a=a/a.sum(1,keepdims=True)*98
    return a[:,[1,0,2]]
A={y:assembly(y) for y in (2016,2021,2026)}
names=A[2021][2]
B={2019:lok(0,names),2024:lok(3,names)}
# official state vote shares (L,U,N) and local body swing (L,U,N), known before each vote
state={2016:np.array([43.48,38.81,15.0]),2021:np.array([45.43,39.47,12.4]),2026:np.array([37.64,46.55,14.13])}
swing={2021:np.array([2.8,.7,1.7]),2026:np.array([-4.5,2.8,-.29])}
def predict(prev,lk,target,w,k=1.):
    P=A[prev][0];Q=B[lk]
    shape=w*(P-P.mean(0))+(1-w)*(Q-Q.mean(0))
    return shape+state[prev]+k*swing[target]
def m(x): return x[:,0]-x[:,1]
print('--- fit on 2021 only')
T=A[2021][0];best=None
for w in np.arange(0,1.01,.1):
    e=(m(predict(2016,2019,2021,w))-m(predict(2016,2019,2021,w)).mean())-(m(T)-m(T).mean())
    sd=e.std(); print(f'w={w:.1f} seat error {sd:.1f}')
    if best is None or sd<best[1]: best=(w,sd)
W,SEAT=best
eN=(lambda p:((p[:,2]-p[:,2].mean())-(T[:,2]-T[:,2].mean())).std())(predict(2016,2019,2021,W))
print('chosen',W,'seat sd',round(SEAT,1),'NDA sd',round(eN,1))
def report(p,y):
    win=A[y][1];g=np.array([F[i] for i in p.argmax(1)])
    print(f'{y}: predicted',dict(collections.Counter(g)),'real',dict(collections.Counter(win)),'right',int((g==win).sum()))
    print('  state margin L-U: predicted %.1f real %.1f'%(m(p).mean(),state[y][0]-state[y][1]))
    return g
p21=predict(2016,2019,2021,W);report(p21,2021)
p=predict(2021,2024,2026,W);print('--- 2026, rule unchanged');g=report(p,2026)
win=A[2026][1]
for lab,x in (('same as Assembly 2021',A[2021][0]),('same as Lok Sabha 2024',B[2024])):
    q=np.array([F[i] for i in x.argmax(1)]);print(' simple guess:',lab,dict(collections.Counter(q)),'right',int((q==win).sum()))
def sim(p,sd_state,n=40000):
    """whole-state mood wrong by sd_state (L-U points), each seat by SEAT, NDA by eN"""
    d=rng.normal(0,sd_state,(n,1));e=rng.normal(0,SEAT,(n,140));nn=rng.normal(0,eN,(n,140))+rng.normal(0,2,(n,1))
    L=p[:,0]+(d+e)/2-nn/2;U=p[:,1]-(d+e)/2-nn/2;N=p[:,2]+nn
    top=np.stack([L,U,N]).argmax(0)
    return top
for sd in (4,6,8):
    t=sim(p,sd);c=[(t==i).sum(1) for i in range(3)]
    print(f'state error {sd}:',' '.join(f'{F[i]} {np.median(c[i]):.0f} ({np.percentile(c[i],10):.0f}-{np.percentile(c[i],90):.0f})' for i in range(3)),'L>=71 %.0f%% U>=71 %.0f%%'%((c[0]>=71).mean()*100,(c[1]>=71).mean()*100),'chance L<=35: %.1f%%'%((c[0]<=35).mean()*100))
t=sim(p,6);prob=np.stack([(t==i).mean(0) for i in range(3)],1)
print('--- are the chances honest? (LDF chance vs real)')
for a,b in ((0,.2),(.2,.4),(.4,.6),(.6,.8),(.8,1.01)):
    k=(prob[:,0]>=a)&(prob[:,0]<b);print(f'{a:.1f}-{min(b,1):.1f}: {k.sum()} seats, LDF won {(win[k]=="L").sum()}')
# ranking: does the order of seats hold, whatever the state mood?
r=prob[:,0]; Lw=r[win=='L'];O=r[win!='L']
print('ranking AUC',round(np.mean([(x>O).mean()+.5*(x==O).mean() for x in Lw]),3))
top=np.argsort(-m(p))
for n in (20,35,50): print('LDF strongest',n,'by prediction: won',(win[top[:n]]=='L').sum())
# if the state mood had been known (fresh survey / corrected visits)
shift=(state[2026]-p.mean(0)); q=p+shift; print('--- if the state mood were known'); g2=report(q,2026)
print('uniform from 2021 only, mood known',end=' ');q0=A[2021][0]+state[2026]-A[2021][0].mean(0);print((np.array([F[i] for i in q0.argmax(1)])==win).sum())
e=(m(q)-m(A[2026][0])); print('seat error with mood known sd %.1f'%e.std())
print('biggest misses:',[(names[i],round(e[i])) for i in np.argsort(-abs(e))[:12]])
np.save('p26.npy',p);np.save('prob26.npy',prob)
print('--- simple guesses on 2021')
w21=A[2021][1]
for lab,x in (('same as Assembly 2016',A[2016][0]),('same as Lok Sabha 2019',B[2019])):
    q=np.array([F[i] for i in x.argmax(1)]);print('',lab,dict(collections.Counter(q)),'right',int((q==w21).sum()))
ok=(g==win);close=np.abs(np.sort(p,1)[:,2]-np.sort(p,1)[:,1])
print('2026 clear calls (lead 10+):',(close>=10).sum(),'right',ok[close>=10].sum(),'| lead under 10:',(close<10).sum(),'right',ok[close<10].sum())
print('wrong calls',collections.Counter(zip(g[~ok],win[~ok])))
for k in (0,.5,1.5):
    q=predict(2021,2024,2026,W,k);h=np.array([F[i] for i in q.argmax(1)]);print('local swing x',k,dict(collections.Counter(h)),'right',(h==win).sum())
with open('test_2026.csv','w',newline='') as f:
    c=csv.writer(f);c.writerow(['no','constituency','predicted_LDF','predicted_UDF','predicted_NDA','chance_LDF','chance_UDF','chance_NDA','predicted_winner','real_winner','right'])
    for i in range(140): c.writerow([i+1,names[i],*p[i].round(1),*prob[i].round(2),g[i],win[i],'yes' if ok[i] else 'no'])
