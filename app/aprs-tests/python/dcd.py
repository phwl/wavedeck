import sys, math, random; sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from tnc import *
random.seed(3)
class HDLCD(HDLC):
    def __init__(s): super().__init__(); s.n=0; s.flags=[]; s.latch=False
    def busy(s): return len(s.flags)>=3 or (s.latch and s.inf)
    def proc(s,bit):
        s.n+=1
        if s.flags and s.n-s.flags[0]>120: s.flags.pop(0)
        if bit and s.ones+1>=7: s.latch=False
        if (not bit) and s.ones==6:
            s.flags.append(s.n)
            if len(s.flags)>=3: s.latch=True
        return super().proc(bit)
class Rx(Receiver):
    def __init__(s,fs): super().__init__(fs); s.h=HDLCD()
def busy_trace(xs, fs):
    r=Rx(fs); out=[]
    for i in range(0,len(xs),160):
        r.proc(xs[i:i+160]); out.append(r.h.busy())
    return out
fs=8000
noise=[0.3*random.uniform(-1,1) for _ in range(fs*60)]
t=busy_trace(noise,fs); print("noise, squelch open: busy in %.2f%% of 20 ms blocks" % (100*sum(t)/len(t)))
silence=[0.0]*(fs*10); t=busy_trace(silence,fs); print("silence: busy %.2f%%" % (100*sum(t)/len(t)))
f=frame("!3351.20S/15112.40E>"+"x"*40)
sig=modulate(f,fs,lead=36)
pwr=sum(x*x for x in sig)/len(sig)
xs=[0.3*random.uniform(-1,1) for _ in range(fs)] + [x+random.gauss(0,math.sqrt(pwr/10)) for x in sig] + [0.3*random.uniform(-1,1) for _ in range(fs)]
t=busy_trace(xs,fs)
start=fs//160; end=(fs+len(sig))//160
inside=t[start+4:end]; print("during packet (after first 80 ms): busy %.0f%% of blocks; packet blocks %d" % (100*sum(inside)/len(inside), len(inside)))
print("busy run:", ''.join('#' if b else '.' for b in t[start-5:end+15]))
