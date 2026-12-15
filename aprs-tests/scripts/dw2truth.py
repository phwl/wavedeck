import re, sys
# atest -h output -> "time_s hexbytes" per frame
t = None; hexb = []; out = []
def flush():
    global hexb
    if t is not None and hexb: out.append(f"{t:.3f} {''.join(hexb)}")
    hexb = []
for line in open(sys.argv[1], encoding='latin-1'):
    line = re.sub(r'\x1b\[[0-9;]*m', '', line)
    m = re.match(r'DECODED\[\d+\] (\d+):([\d.]+)', line)
    if m: flush(); t = int(m[1]) * 60 + float(m[2]); continue
    m = re.match(r'\s+[0-9a-f]{3}:  ((?:[0-9a-f]{2} )+)', line)
    if m: hexb += m[1].split()
flush(); print('\n'.join(out))
