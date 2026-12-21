# Keycap comparison

Same 2× Chrome reference, before and after porting the five SVGs.
Each percentage counts pixels with any channel more than 8 levels off.
Only changed states appear. Both replay PNGs remained byte-identical.

|State|Mean before|Mean after|Before|After|
|---|---:|---:|---:|---:|
|copied|2.0349|2.0265|3.5116%|3.5069%|
|drawAsk|2.3737|2.3406|3.7344%|3.7087%|
|handsHeld|2.3942|2.3754|3.1225%|3.0992%|
|handsHold|2.4219|2.3923|3.1741%|3.1512%|
|handsStop|2.7164|2.6889|3.3323%|3.3144%|
|juniperHold|1.6863|1.6690|2.3774%|2.3640%|
|ready|2.3237|2.2842|4.3001%|4.2662%|
|tryHold|2.5445|2.5130|3.2054%|3.1825%|
|trySay|2.6627|2.6442|3.3651%|3.3438%|
|tryStop|2.4173|2.3987|3.0156%|2.9943%|
