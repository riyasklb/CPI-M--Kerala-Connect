import io,contextlib
with contextlib.redirect_stdout(io.StringIO()):
    from model import *
P={y:A[y][0] for y in A}
def d(a,b,c): return (P[b][:,c]-P[a][:,c])
# how much each front moved: state-wide, and each seat on top of that
for a,b in((2016,2021),(2021,2026)):
    print(a,b,'state L-U move %.1f'%((state[b][0]-state[b][1])-(state[a][0]-state[a][1])),'seat sd L-U %.1f'%(d(a,b,0)-d(a,b,1)).std(),'N state %.1f seat sd %.1f'%(state[b][2]-state[a][2],d(a,b,2).std()))
rng=np.random.default_rng(3)
SM=float(np.sqrt((1.3**2+14.9**2)/2)); 
def run(base,sm,ss,sn=3,n=40000,shift=0.):
    D=shift+rng.normal(0,sm,(n,1))+rng.normal(0,ss,(n,140));N=base[:,2]+rng.normal(0,2.5,(n,1))+rng.normal(0,sn,(n,140))
    dn=(N-base[:,2])/2;L=base[:,0]+D/2-dn;U=base[:,1]-D/2-dn
    return np.stack([L,U,N]).argmax(0)
ss=np.mean([(d(a,b,0)-d(a,b,1)).std() for a,b in((2016,2021),(2021,2026))])
sn=np.mean([d(a,b,2).std() for a,b in((2016,2021),(2021,2026))])
print('used',SM,ss,sn)
for sm in (SM,):
    t=run(P[2026],sm,ss,sn);c=[(t==i).sum(1) for i in range(3)]
    print('LUN',[(int(np.median(x)),int(np.percentile(x,10)),int(np.percentile(x,90))) for x in c],'maj L %.3f U %.3f'%((c[0]>=71).mean(),(c[1]>=71).mean()))
    pr=np.stack([(t==i).mean(0) for i in range(3)],1)
    for nm in('Kazhakkoottam','Vaikom','Manalur','Dharmadom','Thiruvananthapuram','Nemom'):
        if nm in names:i=names.index(nm);print(nm,P[2026][i].round(1),pr[i].round(2))
    print('expected L %.1f'%pr[:,0].sum(),'bins',np.histogram(pr[:,0],[0,.2,.4,.6,.8,1.01])[0])
# three steps for the design: 0 real (past results only); 1 and 2 are EXAMPLES of what visits and a survey would do
import json
steps=[]
for mean,sm,s2,n2 in((0,SM,ss,sn),(3,6.5,7.5,4.5),(4,3.5,7,4)):
    t=run(P[2026],sm,s2,n2,shift=mean);c=[(t==i).sum(1) for i in range(3)]
    pr=np.stack([(t==i).mean(0) for i in range(3)],1)
    steps.append(dict(mid=[int(np.median(x)) for x in c],lo=int(np.percentile(c[0],10)),hi=int(np.percentile(c[0],90)),maj=int(round((c[0]>=71).mean()*100)),p=[[int(round(x*100)) for x in r] for r in pr]))
    print({k:v for k,v in steps[-1].items() if k!='p'},steps[-1]['p'][131],'close',sum(40<=r[0]<=60 for r in steps[-1]['p']))
open('predict.js','w').write('var WP_PREDICT='+json.dumps(steps,separators=(',',':'))+';\n')
