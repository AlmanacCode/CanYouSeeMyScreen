"""Compare consecutive display-link targets with unique Metal presentation slots."""
from pathlib import Path
from collections import defaultdict
import sys

runs = defaultdict(list)
for line in Path(sys.argv[1]).read_text().splitlines():
    name, hz, cost, targets, times = line.split(" ")
    hz = int(hz)
    def missed(data):
        values = sorted(set(float(x) for x in data.split(",") if x and float(x)>0))
        return sum(max(0, round((b-a)*hz/1000)-1) for a,b in zip(values,values[1:]))
    runs[name].append((missed(targets),missed(times),times.count("-1000"),float(cost)))
for name,rows in runs.items():
    print(name, len(rows), 'first', rows[0], 'rest totals', [sum(r[k] for r in rows[1:]) for k in range(3)],'clean',sum(r[1]==0 for r in rows[1:]))
