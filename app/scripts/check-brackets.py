#!/usr/bin/env python3
# Quick bracket-balance check for every Swift file (no compiler needed).
# Run from the project folder:  python3 scripts/check-brackets.py
import os; os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import re, sys, glob
def strip(src):
    # remove block comments, line comments, and string literals (incl. multi-line) roughly
    src = re.sub(r'/\*.*?\*/', '', src, flags=re.S)
    out=[]; i=0; n=len(src)
    while i<n:
        if src.startswith('"""', i):
            j=src.find('"""', i+3); i = n if j<0 else j+3; out.append('""'); continue
        c=src[i]
        if c=='/' and src.startswith('//', i):
            j=src.find('\n', i); i = n if j<0 else j; continue
        if c=='"':
            j=i+1
            while j<n and src[j]!='"' and src[j]!='\n':
                if src[j]=='\\':
                    # skip \( ... ) interpolation crudely
                    if j+1<n and src[j+1]=='(':
                        depth=1; j+=2
                        while j<n and depth>0:
                            if src[j]=='(': depth+=1
                            elif src[j]==')': depth-=1
                            j+=1
                        continue
                    j+=2; continue
                j+=1
            out.append('""'); i=j+1; continue
        out.append(c); i+=1
    return ''.join(out)
bad=0
import os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
for f in sorted(glob.glob('WaveDeck/**/*.swift', recursive=True) + glob.glob('WaveDeckTests/**/*.swift', recursive=True)):
    s=strip(open(f).read())
    depth={'{':0,'(':0,'[':0}; pairs={'}':'{',')':'(',']':'['}
    topCloses=0; line=1; problem=None
    for ch in s:
        if ch=='\n': line+=1
        if ch in depth: depth[ch]+=1
        elif ch in pairs:
            depth[pairs[ch]]-=1
            if depth[pairs[ch]]<0 and not problem: problem=f"extra '{ch}' at line {line}"
            if ch=='}' and depth['{']==0: topCloses+=1
    if not problem and any(v!=0 for v in depth.values()): problem=f"unbalanced {depth}"
    if problem: bad+=1; print("✗", f, problem)
print("files with problems:", bad)
sys.exit(1 if bad else 0)
