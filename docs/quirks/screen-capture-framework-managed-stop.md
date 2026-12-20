# A readable fragment does not establish a finished recording

The system-writer trial produced a file with 146 frames, but the first callback was from the observation stream and did not certify that the first frame had reached disk. Only its completion delegate certified final output. In the AVAssetWriter trials, one-second fragmentation added about 60 ms to finalization for the same 300 s synthetic workload.

Reproduce with `benchmark.py`. Measure file publication from key-up, verify the file from a separate process, and keep final path publication behind successful framework completion.
