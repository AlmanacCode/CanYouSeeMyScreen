# Prototype image commands need Pillow on the agent's PATH

The Astra prototype starts with `#!/usr/bin/env python3`. Invoking the
bench by an absolute virtual-environment Python path can still leave the
prototype using a different Python. On this Mac that Python raised
`ModuleNotFoundError: No module named 'PIL'`. Prepend the bench environment's
bin directory to each trial's PATH. The Swift product CLI has no Pillow
dependency.
