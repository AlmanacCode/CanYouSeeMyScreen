# Video extraction can require an unavailable approval

Tested. Claude found the recording but could not run ffmpeg. Both bare tool questions went unanswered.

Reproduce. Run python3 trial.py tool with its restricted allowedTools.

Recommendation. Include selected images readable with Read. Test approval policy separately.

[Pilot evidence](../research/agent-reading/pilot.md)
