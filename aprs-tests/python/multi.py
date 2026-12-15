import sys, wave, math, numpy as np
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from tnc import Demod, Clock, HDLC
from variants import causal_bp
from offline import ax25
GAINS_DB=[float(g) for g in sys.argv[2].split(',')] if len(sys.argv)>2 else [0.0]
class Slicer:
    def __init__(s,fs,g): s.g=g; s.c=Clock(fs); s.h=HDLC(); s.last=True
class Path:
    def __init__(s,fs):
        s.d=Demod(fs); s.sl=[Slicer(fs,10**(g/20)) for g in GAINS_DB]
    def proc(s,xs):
        d=s.d; out=[]; busy=0
        for x in xs:
            m=d.m.proc(x); sp=d.s.proc(x)
            d.mp = d.mp+d.att*(m-d.mp) if m>d.mp else d.mp*d.dec
            d.sp = d.sp+d.att*(sp-d.sp) if sp>d.sp else d.sp*d.dec
            mn=m/max(d.mp,1e-6); sn=sp/max(d.sp,1e-6)
            for q in s.sl:
                c=q.c; now=mn-q.g*sn>0
                if now!=c.lv: c.ph-=0.3*(c.ph-0.5); c.lv=now
                c.ph+=c.step
                if c.ph<1: continue
                c.ph-=1; t=c.lv; bit=t==q.last; q.last=t
                f=q.h.proc(bit)
                if f: out.append(bytes(f))
        return out
def run(path):
    w=wave.open(path); fs=w.getframerate()
    x=np.frombuffer(w.readframes(w.getnframes()),dtype=np.int16).astype(float)/32768
    got=[]
    for src in (x,causal_bp(x,fs)):
        for f in Path(fs).proc(list(src)):
            if f not in got: got.append(f)
    return got
for p in sys.argv[1].split(':'):
    g=run(p); print(p.split('/')[-1][:40], len(g)); [print('   ',ax25(bytes(f)+b'\0\0')) for f in g]
