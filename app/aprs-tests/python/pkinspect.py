import sys, wave, numpy as np, re
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from offline import inst_freq, crc_x25
def load(f):
    w=wave.open(f); fs=w.getframerate()
    return np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(float)/32768, fs
def bits_of(seg, fs, ph_steps=16):
    fq=inst_freq(seg,fs); spb=fs/1200; best=None
    for ph in np.linspace(0,spb,ph_steps,endpoint=False):
        n=int((len(fq)-ph)/spb)
        v=np.array([np.median(fq[int(ph+k*spb+spb*0.3):int(ph+k*spb+spb*0.7)+1]) for k in range(n)])
        sc=np.mean(np.abs(v-1700))
        if best is None or sc>best[0]: best=(sc,ph,v)
    t=best[2]<1700
    return ''.join('1' if t[i]==t[i-1] else '0' for i in range(1,len(t)))
def unstuff_bytes(data):
    out=[];ones=0
    for b in data:
        if b=='1': ones+=1; out.append(1)
        else:
            if ones==5: ones=0; continue
            ones=0; out.append(0)
    n=len(out)//8
    return bytes(sum(out[i*8+j]<<j for j in range(8)) for i in range(n)), len(out)%8
