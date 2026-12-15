import sys; sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from tnc import *; from dcd import Rx
def fr(info):
    return addr("APRS",0,True,False)+addr("VK2APL",9,False,False)+addr("WIDE1",1,False,False)+addr("WIDE2",1,False,True)+[3,0xF0]+list(info.encode())
rate=8000
audio=[0.0]*4000+modulate(fr("x"*60),rate,lead=36)
r=Rx(rate); busy=[]
for i in range(0,len(audio),160):
    r.proc(audio[i:i+160]); busy.append(r.h.busy())
print(len(busy), "silence any busy:", any(busy[:25]), " packet blocks all busy:", all(busy[33:len(busy)-2]))
print(''.join('#' if b else '.' for b in busy))
