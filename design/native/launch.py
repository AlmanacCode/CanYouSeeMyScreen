"""Both clocks use mach_absolute_time on this Mac."""
import time,os,statistics,subprocess
runs=[]
for i in range(10):
 load=os.getloadavg()
 start=time.monotonic()
 result=subprocess.check_output(['.build/debug/CanYouSeeMyScreen','--setup','--measure-setup'],text=True,timeout=8)
 runs.append((float(result.split()[-1])-start)*1000)
 print(f'{runs[-1]:.1f} ms  load {load[0]:.2f} {load[1]:.2f} {load[2]:.2f}')
print(f'Median {statistics.median(runs):.1f} ms, worst {max(runs):.1f} ms')
