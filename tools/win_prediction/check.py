import csv,collections
A={}
for y in (2016,2021,2026):
    r=[l.strip().split(',') for l in open(f'a{y}.csv') if l.strip()]
    A[y]=r; assert [int(x[0]) for x in r]==list(range(1,141))
    print(y,collections.Counter(x[2] for x in r))
    for x in r:
        t1=int(x[3])/float(x[4]); t2=int(x[6])/float(x[7])
        if abs(t1/t2-1)>.01: print('  % does not fit votes:',x)
        if int(x[3])<int(x[6]): print('  order',x)
L=[l.strip().split(',') for l in open('ls.csv')]
n={x[1] for x in A[2021]}; assert len(L)==140 and {x[0] for x in L}==n,(n^{x[0] for x in L})
assert {x[1] for x in A[2016]}==n=={x[1] for x in A[2026]}
for i,y in ((1,2019),(4,2024)):
    c=collections.Counter(); t=[0,0,0]
    for x in L:
        v=list(map(int,x[i:i+3])); c['ULN'[v.index(max(v))]]+=1; t=[a+b for a,b in zip(t,v)]
    print(y,c,t)
