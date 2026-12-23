"""Derive a small, explicit coverage plan from completed positive-run pin samples."""
import csv, sys
from pathlib import Path
from collections import Counter
root = Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).with_name("evidence")
decode={0:'CTRL',4:'FIFO',8:'COUNT',12:'FLAGS'}
goals=[('CTRL','R',0),('CTRL','W',0),('FIFO','R',0),('FIFO','W',0),
       ('FIFO','R',1),('FIFO','W',1),('COUNT','R',0),('COUNT','W',1),
       ('FLAGS','R',0),('FLAGS','W',0),('OTHER','R',1),('OTHER','W',1)]
def completions(path):
    with path.open() as f:
        for t in csv.DictReader(f):
            if all(t[k]=='1' for k in ['rst_n','sel','enable','ready']):
                a=int(t['address_hex'],16)
                yield (decode.get(a,'OTHER'),'W' if int(t['write']) else 'R',int(t['err']))
hits=Counter()
files=sorted(root.glob('*_normal.csv'))
if not files:raise SystemExit('No normal trace files found')
for f in files:
    hits.update(completions(f))
    print(f.name,'cumulative',sum(bool(hits[g]) for g in goals),'of',len(goals))
for g in goals: print(*g,'hits',hits[g])
extra=set(hits)-set(goals)
if extra: raise SystemExit(f"Review unexpected result classes: {extra}")
print('Transfers',sum(hits.values()),'of which rejected',sum(hits[g] for g in goals if g[2]))
