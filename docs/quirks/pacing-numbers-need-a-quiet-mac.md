# Frame-pacing numbers need a quiet Mac

The 20-run pacing table in `docs/research/notch-and-motion.md` was measured while
other agents were building Swift, capturing the screen and running agent trials on
the same Mac. At review time the load average was about 10, with Spotlight and
`mediaanalysisd` indexing freshly written movies.

So the missed-slot counts there (recording 10, ink 72 over 19 warm runs) show that
pacing is not yet proven. They do not show how the app paces on an idle machine.

Before calling any animation done, re-run `Pace.py` with nothing else running, and
record the load average beside the result. Ink is the motion to watch: it had the
most missed slots and the most unconfirmed drawables.

Related: every recording written under `~/Movies` gets picked up by Spotlight and
`mediaanalysisd`. Whether that costs anything noticeable right after a recording
stops is untested.
