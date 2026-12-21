from PIL import Image,ImageOps
from pathlib import Path
import sys
files=list(map(Path,sys.argv[1:]))
img=Image.new('RGB',(1200,242*((len(files)+2)//3)))
for i,f in enumerate(files):
 a=Image.open(f);a.thumbnail((400,242));img.paste(a,(400*(i%3),242*(i//3)))
img.save('/tmp/coast-view.jpg',quality=94)
