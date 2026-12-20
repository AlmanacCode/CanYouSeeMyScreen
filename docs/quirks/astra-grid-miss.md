# A 16-tile grid missed a real state

Tested. Claude missed RETRY 42 in the broad grid, then recovered it in a smaller range.

Reproduce. Run the original tool-flash-1 pilot with 16 samples across 2.9 seconds.

Recommendation. Keep local change peaks independently of evenly sampled frames.

[Pilot evidence](../research/agent-reading/pilot.md)
