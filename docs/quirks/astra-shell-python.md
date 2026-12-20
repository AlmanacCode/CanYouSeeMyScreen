# The same CLI found different Python installations

Tested. Codex reported ModuleNotFoundError for PIL while Claude rendered crops.

Reproduce. Compare tool-point-1 under both shells in trial.py.

Recommendation. Keep map independent of Pillow. Ship a self-contained Swift executable. Treat pilot tool timings as confounded.

[Pilot evidence](../research/agent-reading/pilot.md)
