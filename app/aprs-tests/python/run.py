import sys, math, random
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from tnc import *
random.seed(1)
def deemph(xs, fs, tau=75e-6*4):   # strong 1st-order lowpass ~ twist
    a=math.exp(-1/(fs*tau)); y=0; out=[]
    for x in xs: y=a*y+(1-a)*x; out.append(y)
    return out
def trial(fs, snr_db, twist=False, n=30, offset_hz=0):
    ok=0
    for k in range(n):
        info="!3351.20S/15112.40E>test %d %s" % (k, "x"*random.randint(0,40))
        fr=frame(info)
        sig=modulate(fr,fs)
        if twist: sig=deemph(sig,fs)
        pwr=sum(x*x for x in sig)/len(sig); nv=pwr/10**(snr_db/10)
        pad=[0.0]*random.randint(100,3000)
        xs=[x+random.gauss(0,math.sqrt(nv)) for x in pad+sig+pad]
        got=Receiver(fs).proc(xs)
        if any(g==fr for g in got): ok+=1
    return ok
for fs in (8000,16000,44100):
    for snr in (20,10,6):
        print(fs, "SNR", snr, "plain", trial(fs,snr), "/30   twist", trial(fs,snr,True), "/30")
