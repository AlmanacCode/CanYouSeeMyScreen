# Installed Gemini can still fail before inference

Tested. Gemini 0.72.0 exited 41. Explicit Google mode requested browser consent.

Reproduce. Run gemini -o stream-json -p hello without a selected authentication method.

Recommendation. Check a successful reply before measuring. Keep blocked runs out of accuracy scores.

[Pilot evidence](../research/agent-reading/pilot.md)
