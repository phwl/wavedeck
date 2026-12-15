import numpy as np, itertools, re, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from offline import inst_freq, crc_x25
def tone_decisions(seg, fs):
    fq=inst_freq(seg,fs); spb=fs/1200; best=None
    for ph in np.linspace(0,spb,16,endpoint=False):
        n=int((len(fq)-ph)/spb)
        v=np.array([np.median(fq[int(ph+k*spb+spb*0.3):int(ph+k*spb+spb*0.7)+1]) for k in range(n)])
        sc=np.mean(np.abs(v-1700))
        if best is None or sc>best[0]: best=(sc,ph,v)
    v=best[2]; return v<1700, np.abs(v-1700)
def frame_from_tones(t):
    bits=''.join('1' if t[i]==t[i-1] else '0' for i in range(1,len(t)))
    out=[];ones=0
    for b in bits:
        if b=='1':
            ones+=1
            if ones>6: return None
            out.append(1)
        else:
            if ones==5: ones=0; continue
            if ones==6: return None
            ones=0; out.append(0)
    if len(out)%8: return None
    by=bytes(sum(out[i*8+j]<<j for j in range(8)) for i in range(len(out)//8))
    return by if len(by)>17 and crc_x25(by[:-2])==(by[-2]|by[-1]<<8) else None
def repair(t, conf, s, e, max_k=12, max_flips=3):
    """t: tone decisions; frame data between tone index s and e (exclusive, includes one tone before start)."""
    tt=t[s:e].copy(); cc=conf[s:e]
    f=frame_from_tones(tt)
    if f: return f,0
    weak=list(np.argsort(cc[1:])[:max_k]+1)
    for k in range(1,max_flips+1):
        for combo in itertools.combinations(weak,k):
            u=tt.copy()
            for i in combo: u[i]=not u[i]
            f=frame_from_tones(u)
            if f: return f,k
    return None,None
