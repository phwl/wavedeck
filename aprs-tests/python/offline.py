import numpy as np
def crc_x25(data):
    crc=0xFFFF
    for b in data:
        crc^=b
        for _ in range(8): crc=(crc>>1)^0x8408 if crc&1 else crc>>1
    return crc^0xFFFF
def inst_freq(x,fs,lo=700,hi=2900):
    S=np.fft.fft(x); fr=np.fft.fftfreq(len(x),1/fs)
    S[(np.abs(fr)<lo)|(np.abs(fr)>hi)]=0; S[fr<0]=0
    a=np.fft.ifft(S)*2
    return np.concatenate([[0],np.diff(np.unwrap(np.angle(a)))*fs/(2*np.pi)])
def frames_from_bits(tones):
    # tones: list of True for mark(1200)? NRZI: same tone -> 1, change -> 0
    bits=[1 if tones[i]==tones[i-1] else 0 for i in range(1,len(tones))]
    out=[]; ones=0; cur=[]; inframe=False
    for b in bits:
        if b==1:
            ones+=1; cur.append(1)
            continue
        # b==0
        if ones==6:   # flag
            data=cur[:-6]
            if inframe and len(data)>=8*17:
                n=len(data)//8
                by=bytes(sum(data[i*8+j]<<j for j in range(8)) for i in range(n))
                out.append(by)
            cur=[]; inframe=True; ones=0; continue
        if ones==5: ones=0; continue   # stuffed bit
        if ones>6: cur=[]; inframe=False; ones=0; continue
        ones=0; cur.append(0)
    return out
def decode(x,fs,baud=1200):
    f=inst_freq(x,fs)
    spb=fs/baud; good={}
    for ph in np.linspace(0,spb,8,endpoint=False):
        n=int((len(f)-ph)/spb)
        tones=[np.median(f[int(ph+k*spb+spb*0.25):int(ph+k*spb+spb*0.75)+1])<1700 for k in range(n)]
        for fr in frames_from_bits(tones):
            if len(fr)>2 and crc_x25(fr[:-2])==(fr[-2]|fr[-1]<<8): good[fr]=ph
    return good
def ax25(fr):
    def call(a):
        c=''.join(chr(b>>1) for b in a[:6]).strip(); s=(a[6]>>1)&15
        return c+('-%d'%s if s else '')
    i=0; addrs=[]
    while True:
        addrs.append(call(fr[i:i+7])); last=fr[i+6]&1; i+=7
        if last: break
    info=fr[i+2:-2]
    return f"{addrs[1]}>{addrs[0]}"+(','+','.join(addrs[2:]) if len(addrs)>2 else '')+":"+info.decode('latin1')
