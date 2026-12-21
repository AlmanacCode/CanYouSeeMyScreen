"""Run the same comparison on a logical 1x display without changing system scaling."""
from pathlib import Path
from tempfile import TemporaryDirectory
from subprocess import run
import numpy as np
from PIL import Image
path=Path('design/native/reference.py').resolve()
app=Path('.build/debug/CanYouSeeMyScreen').resolve()
dest=Path('design/native/setup/one-scale.md').resolve()
with TemporaryDirectory() as folder:
    __file__=str(path)
    code=path.read_text().replace('device_scale_factor=2','device_scale_factor=1')
    code=code.replace("outdir=root/'design/native/setup'","outdir=Path(folder)")
    exec(code)
    os.chdir(root)
    run([app,'--setup-state','all','--1x','--png',folder],check=True)
    with dest.open('w') as output:
        print('Logical 1× rendering, 800 × 484. Chrome device scale 1 and native offscreen 1×.\n\n|State|Mean error|Pixels over 8|\n|---|---:|---:|',file=output)
        for f in sorted(Path(folder).glob('*-chrome.png')):
            a,b=[np.asarray(Image.open(pth).convert('RGB'),dtype='int16') for pth in [f,f.with_name(f.name.replace('chrome','native'))]]
            assert a.shape==b.shape==(484,800,3)
            delta=np.abs(a-b)
            print(f'|{f.stem.split("-")[0]}|{delta.mean():.3f}|{100*(delta.max(2)>8).mean():.2f}%|',file=output)
