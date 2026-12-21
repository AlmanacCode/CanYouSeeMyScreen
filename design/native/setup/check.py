from pathlib import Path
from PIL import Image
import numpy as np,sys
p=Path(__file__).parent
for n in sys.argv[1:]:
 a,b=[np.array(Image.open(p/f'{n}-{kind}.png').convert('RGB'),dtype=float) for kind in ['chrome','native']]
 d=np.abs(a-b)
 print(n,round(d.mean(),2),round(100*(d.max(axis=2)>8).mean(),2),'sky',np.round((b-a)[70:240,20:260].mean(axis=(0,1)),1),'bottom',np.round((b-a)[870:,25:240].mean(axis=(0,1)),1))
