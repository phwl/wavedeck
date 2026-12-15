# Mirrors PacketTests.testDecodeWithNoiseTwistAndTwoFrames and testNoFramesFromNoise exactly.
import sys, math; sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from tnc import *
M=(1<<64)-1
class Noise:
    def __init__(s): s.st=12345
    def next(s):
        s.st=(s.st*6364136223846793005+1442695040888963407)&M
        return ((s.st>>11)%2001-1000)/1000
def fr(info,dst="APRS"):
    return addr(dst,0,True,False)+addr("VK2APL",9,False,False)+addr("WIDE1",1,False,False)+addr("WIDE2",1,False,True)+[3,0xF0]+list(info.encode())
rate=8000
f1=fr('`I(Ql!>/]"4W}first',"S32UVT"); f2=fr(">second frame")
audio=modulate(f1,rate)+[0.0]*2000+modulate(f2,rate)
a=math.exp(-1/(rate*300e-6)); y=0
for i in range(len(audio)): y=a*y+(1-a)*audio[i]; audio[i]=y
n=Noise(); rms=math.sqrt(sum(x*x for x in audio)/len(audio))
audio=[x+0.3*rms*n.next() for x in audio]
got=Receiver(rate).proc(audio)
print("twist+noise:", [g==f1 for g in got], [g==f2 for g in got])
n=Noise(); noise=[0.3*n.next() for _ in range(80000)]
print("noise frames:", len(Receiver(8000).proc(noise)))
# HDLC stuffing test
by=fr("\x7f\x7f~~ stuffing")+[0xFF,0xFF,0x7E]
h=HDLC(); out=[]
for b in enc_bits(by,3,2):
    r=h.proc(b)
    if r: out.append(r)
print("hdlc:", out==[by])
for rate in (8000,16000,44100):
    f=fr("!3351.20S/15112.40E>088/036 test"); au=[0.0]*500+modulate(f,rate)+[0.0]*500
    print(rate, Receiver(rate).proc(au)==[f])
