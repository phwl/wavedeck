import math, random
BAUD=1200.0
class Tone:
    def __init__(s, hz, fs, win):
        s.step=2*math.pi*hz/fs; s.ph=0.0; s.i=[0.0]*win; s.q=[0.0]*win; s.k=0; s.si=0.0; s.sq=0.0
    def proc(s,x):
        i=x*math.cos(s.ph); q=x*math.sin(s.ph); s.ph+=s.step
        if s.ph>2*math.pi: s.ph-=2*math.pi
        s.si+=i-s.i[s.k]; s.sq+=q-s.q[s.k]; s.i[s.k]=i; s.q[s.k]=q; s.k=(s.k+1)%len(s.i)
        return math.sqrt(s.si*s.si+s.sq*s.sq)
class Demod:
    def __init__(s, fs):
        w=max(2,int(round(fs*1.125e-3))); s.m=Tone(1200,fs,w); s.s=Tone(2200,fs,w); s.mp=1e-6; s.sp=1e-6; s.att=0.3; s.dec=math.exp(-1/(0.5*fs))
    def proc(s,x):
        m=s.m.proc(x); sp=s.s.proc(x)
        s.mp = s.mp+s.att*(m-s.mp) if m>s.mp else s.mp*s.dec
        s.sp = s.sp+s.att*(sp-s.sp) if sp>s.sp else s.sp*s.dec
        return m/max(s.mp,1e-6)-sp/max(s.sp,1e-6)
class Clock:
    def __init__(s,fs): s.step=BAUD/fs; s.ph=0.0; s.lv=False
    def proc(s,d):
        now=d>0
        if now!=s.lv: s.ph-=0.3*(s.ph-0.5); s.lv=now
        s.ph+=s.step
        if s.ph<1: return None
        s.ph-=1; return s.lv
def fcs(b):
    c=0xFFFF
    for x in b:
        c^=x
        for _ in range(8): c=(c>>1)^0x8408 if c&1 else c>>1
    return (~c)&0xFFFF
class HDLC:
    def __init__(s): s.ones=0; s.inf=False; s.bits=[]
    def app(s,b):
        if not s.inf: return
        s.bits.append(b)
        if len(s.bits)>400*8: s.inf=False; s.bits=[]
    def proc(s,bit):
        if bit:
            s.ones+=1
            if s.ones>=7: s.inf=False; s.bits=[]; return None
            s.app(True); return None
        o=s.ones; s.ones=0
        if o==6:
            fr=s.finish(); s.inf=True; s.bits=[]; return fr
        if o==5: return None
        s.app(False); return None
    def finish(s):
        if not s.inf or len(s.bits)<7: return None
        b=s.bits[:-7]
        if len(b)%8 or len(b)//8<18: return None
        by=[0]*(len(b)//8)
        for i,x in enumerate(b):
            if x: by[i//8]|=1<<(i%8)
        body=by[:-2]; rx=by[-2]|by[-1]<<8
        return body if fcs(body)==rx else None
def enc_bits(frame, lead, trail):
    flag=[(0x7E>>i)&1==1 for i in range(8)]
    out=flag*lead; ones=0
    f=fcs(frame); data=frame+[f&0xFF,f>>8]
    for byte in data:
        for i in range(8):
            b=(byte>>i)&1==1; out.append(b); ones=ones+1 if b else 0
            if ones==5: out.append(False); ones=0
    return out+flag*trail
def modulate(frame, fs, lead=32, trail=3, amp=0.5):
    bits=enc_bits(frame,lead,trail); spb=fs/BAUD; out=[]; mark=True; ph=0.0
    for n,b in enumerate(bits):
        if not b: mark=not mark
        st=2*math.pi*(1200 if mark else 2200)/fs
        cnt=int(round((n+1)*spb))-int(round(n*spb))
        for _ in range(cnt):
            out.append(amp*math.sin(ph)); ph+=st
            if ph>2*math.pi: ph-=2*math.pi
    return out
def addr(call, ssid, high, last):
    p=(call+"      ")[:6]; o=[ord(c)<<1 for c in p]; o.append(0x60|(ssid&15)<<1|(0x80 if high else 0)|(1 if last else 0)); return o
def frame(info, src="VK2APL", sssid=9, dst="APRS"):
    return addr(dst,0,True,False)+addr(src,sssid,False,False)+addr("WIDE1",1,False,True)+[0x03,0xF0]+list(info.encode('latin1'))
class Receiver:
    def __init__(s,fs): s.d=Demod(fs); s.c=Clock(fs); s.h=HDLC(); s.last=True
    def proc(s, xs):
        out=[]
        for x in xs:
            t=s.c.proc(s.d.proc(x))
            if t is None: continue
            bit = t==s.last; s.last=t
            f=s.h.proc(bit)
            if f: out.append(f)
        return out
