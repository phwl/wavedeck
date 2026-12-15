import sys, math, numpy as np, wave
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from variants import causal_bp
w=wave.open(sys.argv[1]); fs=w.getframerate()
x=np.frombuffer(w.readframes(w.getnframes()),dtype=np.int16).astype(float)/32768
def env(y,f,win):
    n=np.arange(len(y)); z=y*np.exp(-2j*np.pi*f*n/fs)
    c=np.cumsum(np.concatenate([[0],z])); r=abs(c[win:]-c[:-win]); return np.concatenate([np.zeros(win-1),r])
def norm(e):
    # peak follower: fast attack, 0.5 s decay; vectorised approximately with a running max over 0.25 s blocks
    blk=int(0.05*fs); m=np.maximum.accumulate
    out=np.empty_like(e); p=1e-6; dec=math.exp(-blk/(0.5*fs))
    for i in range(0,len(e),blk):
        seg=e[i:i+blk]; p=max(p*dec, seg.max()); out[i:i+blk]=seg/max(p,1e-6)
    return out
win=int(round(fs*1.125e-3))
y=np.array(causal_bp(x,fs)) if len(sys.argv)>2 else x
M=norm(env(y,1200,win)); S=norm(env(y,2200,win))
res=[]
for gdb in (0,3):
    d=(M-10**(gdb/20)*S)>0
    # bit clock
    step=1200/fs; ph=0.0; lv=False; last=True; bits=[]; t=[]
    # transitions-based PLL over whole array, in python (fast enough on bool list)
    dl=d.tolist()
    for i,now in enumerate(dl):
        if now!=lv: ph-=0.3*(ph-0.5); lv=now
        ph+=step
        if ph>=1:
            ph-=1; bits.append(1 if lv==last else 0); last=lv; t.append(i)
    b=''.join(map(str,bits)); import re
    fl=[t[m.start()]/fs for m in re.finditer('(?=01111110)',b)]
    res.append(fl)
# cluster flags: >=10 flags within 1 s
for gdb,fl in zip((0,3),res):
    fl=np.array(fl); cl=[]
    i=0
    while i<len(fl):
        j=i
        while j+1<len(fl) and fl[j+1]-fl[j]<0.05: j+=1
        if j-i+1>=10: cl.append((round(fl[i],2),round(fl[j],2),j-i+1))
        i=j+1
    print(('bp' if len(sys.argv)>2 else 'flat'),gdb,'dB: preamble-like runs',cl)
