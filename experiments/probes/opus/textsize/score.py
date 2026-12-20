import json,sys
key=json.load(open(sys.argv[1])); got=json.load(open(sys.argv[2]))
for s in key:
    if s not in got: continue
    res=[]
    for k,g in zip(key[s],got[s]):
        wrong=sum(a!=b for a,b in zip(k,g))+abs(len(k)-len(g))
        res.append(f"{g} vs {k} ({wrong} wrong)" if wrong else f"{g} ok")
    print(s, " | ".join(res))
