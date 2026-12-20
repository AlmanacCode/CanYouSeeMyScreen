# The pointer sits on the text the person is pointing at

Tested, by Neon and re-run by the coordinator. A crop taken at the moment someone points at small text has the pointer drawn over the exact characters in question. In `rec_40s`, the pointer covered the `20` in `Build 2026.12.20-f8a3c` and `paddingLeft` on line 48.

Reproduce. `experiments/probes/neon/cysms frame experiments/probes/neon/rec_40s_packed d3 --focus --clean`. The top half is the pointed moment, the bottom half is the same box about two seconds earlier with the text clear.

Recommendation. Any tool that crops around the pointer should also give the same box from just before the pointer arrived. If the app can record without the pointer baked in and draw it only on request, that is cleaner still; the capture study should say whether it can.

[Neon's design](../drafts/agent-reading/neon/design.md)
