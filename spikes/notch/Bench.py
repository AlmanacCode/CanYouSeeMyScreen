import sys
import re, subprocess, time, statistics

for mode in sys.argv[1:] or ["idle", "wave"]:
    proc = subprocess.Popen(
        [".build/release/Notch", "--bench"] + (["--idle"] if mode == "idle" else []),
        stdout=subprocess.PIPE,
        text=True,
    )
    samples = []
    for i in range(60):
        time.sleep(1)
        if proc.poll() != None:
            break
        stats = subprocess.check_output(["ioreg", "-r", "-c", "AGXAccelerator", "-l"])
        samples.append(int(re.search(rb'"Device Utilization %"=([0-9]+)', stats)[1]))
    print(mode, proc.communicate(), len(samples), samples, flush=True)
    if samples:
        print(
            "system gpu",
            statistics.mean(samples),
            statistics.median(samples),
            flush=True,
        )
