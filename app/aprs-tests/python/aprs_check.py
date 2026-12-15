import sys; sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__))); from tnc import fcs
print("FCS 123456789 = %04X" % fcs(list(b"123456789")))
# Mic-E example from APRS 1.0.1 chapter 10: dest S32U6T, info `(_fn"Oj/
dest="S32U6T"; d=list(b'`(_fn"Oj/')
def dig(c):
    c=ord(c)
    if 0x30<=c<=0x39: return c-0x30
    if 0x41<=c<=0x4A: return c-0x41
    if 0x50<=c<=0x59: return c-0x50
    return 0
flag=lambda c: 0x50<=ord(c)<=0x5A
g=[dig(c) for c in dest]
lat=g[0]*10+g[1]+((g[2]*10+g[3])+(g[4]*10+g[5])/100)/60
if not flag(dest[3]): lat=-lat
deg=d[1]-28+(100 if flag(dest[4]) else 0)
if 180<=deg<=189: deg-=80
elif 190<=deg<=199: deg-=190
mn=d[2]-28
if mn>=60: mn-=60
hu=d[3]-28
lon=deg+(mn+hu/100)/60
if flag(dest[5]): lon=-lon
sp,dc,se=d[4]-28,d[5]-28,d[6]-28
speed=sp*10+dc//10; course=(dc%10)*100+se
if speed>=800: speed-=800
if course>=400: course-=400
print("MicE lat %.6f lon %.6f speed %d course %d sym %s%s" % (lat,lon,speed,course,chr(d[8]),chr(d[7])))
print("33 25.64 N =", 33+25.64/60, " 112 07.74 W =", -(112+7.74/60))
# compressed example from spec: "/5L!!<*e7>7P[" -> 49.5 N 72.75 W ? (spec ch9 example)
def b91(s):
    v=0
    for c in s: v=v*91+ord(c)-33
    return v
s="/5L!!<*e7>7P["
print("compressed lat %.5f lon %.5f course %d speed %.2f" % (90-b91(s[1:5])/380926, -180+b91(s[5:9])/190463, (ord(s[10])-33)*4, 1.08**(ord(s[11])-33)-1))
