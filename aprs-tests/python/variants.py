import math, numpy as np, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from tnc import *
def bandpass(x, fs, lo=900, hi=2500, taps=63):
    n=np.arange(taps)-(taps-1)/2
    h=(2*hi/fs)*np.sinc(2*hi*n/fs)-(2*lo/fs)*np.sinc(2*lo*n/fs)
    h*=np.hamming(taps)
    return np.convolve(x,h,'same')
class DemodG(Demod):
    def __init__(s,fs,gain=1.0): super().__init__(fs); s.g=gain
    def proc(s,x):
        m=s.m.proc(x); sp=s.s.proc(x)
        s.mp = s.mp+s.att*(m-s.mp) if m>s.mp else s.mp*s.dec
        s.sp = s.sp+s.att*(sp-s.sp) if sp>s.sp else s.sp*s.dec
        return m/max(s.mp,1e-6)-s.g*sp/max(s.sp,1e-6)
class Rx:
    def __init__(s,fs,gain=1.0,pll=0.3):
        s.d=DemodG(fs,gain); s.c=Clock(fs); s.h=HDLC(); s.last=True; s.pll=pll
    def proc(s,xs):
        out=[]
        for x in xs:
            d=s.d.proc(x)
            c=s.c; now=d>0
            if now!=c.lv: c.ph-=s.pll*(c.ph-0.5); c.lv=now
            c.ph+=c.step
            if c.ph<1: continue
            c.ph-=1; t=c.lv
            bit=t==s.last; s.last=t
            f=s.h.proc(bit)
            if f: out.append(bytes(f))
        return out

class FreqDemod:
    """Quadrature frequency discriminator after a band-pass: sign of (f - 1700 Hz)."""
    def __init__(s, fs):
        s.fs=fs; s.prev=0j; s.ph=0.0; s.step=2*math.pi*1700/fs
        # complex down-conversion to 1700 Hz, then a short low-pass (moving average over ~1/2 bit)
        s.w=max(2,int(round(fs/1200/2))); s.buf=[0j]*s.w; s.k=0; s.acc=0j
    def proc(s,x):
        z=x*complex(math.cos(s.ph),-math.sin(s.ph)); s.ph+=s.step
        if s.ph>2*math.pi: s.ph-=2*math.pi
        s.acc+=z-s.buf[s.k]; s.buf[s.k]=z; s.k=(s.k+1)%s.w
        d=(s.acc*s.prev.conjugate()).imag; s.prev=s.acc
        return -d    # >0: below 1700 (mark, 1200 Hz)
class RxF(Rx):
    def __init__(s,fs,pll=0.3): super().__init__(fs,1.0,pll); s.d=FreqDemod(fs)

def bp_taps(fs, lo=900.0, hi=2500.0, seconds=0.008):
    taps=int(round(fs*seconds)) | 1
    n=np.arange(taps)-(taps-1)/2
    h=(2*hi/fs)*np.sinc(2*hi*n/fs)-(2*lo/fs)*np.sinc(2*lo*n/fs)
    return h*np.hamming(taps)
def causal_bp(x, fs):
    return np.convolve(x, bp_taps(fs))[:len(x)]
def dual(xs, fs):
    a=[bytes(f) for f in Receiver(fs).proc(list(xs))]
    b=[bytes(f) for f in Receiver(fs).proc(list(causal_bp(np.array(xs),fs)))]
    out=[]
    for f in a+b:
        if f not in out: out.append(f)
    return a,b,out
