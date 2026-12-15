import sys, math, numpy as np, wave, itertools
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from tnc import HDLC
from variants import causal_bp
from offline import ax25
w=wave.open(sys.argv[1]);fs=w.getframerate()
x=np.frombuffer(w.readframes(w.getnframes()),dtype=np.int16).astype(float)/32768
a,b=float(sys.argv[2]),float(sys.argv[3]); x=x[int(a*fs):int(b*fs)]
srcs={'flat':x,'bp':np.array(causal_bp(x,fs))}
def env(y,f,win):
    n=np.arange(len(y)); z=y*np.exp(-2j*np.pi*f*n/fs)
    c=np.cumsum(np.concatenate([[0],z])); return abs(c[win:]-c[:-win])
def norm(e,fs):
    p=1e-6; att=0.3; dec=math.exp(-1/(0.5*fs)); out=np.empty_like(e)
    for i,v in enumerate(e):
        p = p+att*(v-p) if v>p else p*dec; out[i]=v/max(p,1e-6)
    return out
found={}
for (fm,fsp),wms,src in itertools.product([(1200,2200),(1174,2226)],[0.833,1.125,1.5],['flat','bp']):
    win=max(2,int(round(fs*wms*1e-3))); y=srcs[src]
    M=norm(env(y,fm,win),fs); S=norm(env(y,fsp,win),fs)
    for gdb in np.arange(-3,12.1,1.5):
        g=10**(gdb/20); d=(M-g*S)>0
        for pg in (0.1,0.2,0.3,0.5):
            step=1200/fs; ph=0.0; lv=False; last=True; h=HDLC()
            for now in d:
                if now!=lv: ph-=pg*(ph-0.5); lv=now
                ph+=step
                if ph<1: continue
                ph-=1; bit=lv==last; last=lv
                f=h.proc(bit)
                if f: found.setdefault(bytes(f),[]).append((fm,wms,src,round(gdb,1),pg))
for f,cfg in found.items():
    print(ax25(f)); print('  by',len(cfg),'configs, e.g.',cfg[:6])
print('total configs', 2*3*2*11*4, 'frames', len(found))
