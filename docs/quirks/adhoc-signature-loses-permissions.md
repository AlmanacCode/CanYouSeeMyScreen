# An ad hoc build loses every permission, and can break the good one

macOS saves each privacy grant against the app's designated requirement. For
an ad hoc signature, the requirement is the code hash. After any code change,
the rebuilt app no longer matches it, so Screen Recording, Microphone,
Accessibility, Input Monitoring and Speech Recognition are all asked for
again. A Developer ID signature's requirement is the bundle identifier, the
Apple anchor and the team. A rebuilt app still matches it
([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)).

The second part was found by accident (tested on 2026-12-20, macOS 27.2.1):

1. The speech spike had a Speech Recognition grant from a Developer ID build.
2. One rebuild was signed ad hoc with the same bundle identifier, because the
   environment variable was not set in that shell. It waited on a new prompt.
3. After that, Developer ID builds waited on the prompt too. No prompt was
   answered, so the spike hung with no output.

The cause is unknown: the tccd log lines are redacted. Our guess is that the
pending prompt for the ad hoc copy blocks later requests for the same
identifier.

Reproduce: `spikes/foundations/app-spm/scripts/requirement-survives-rebuild.sh`.
Run it with `CYSMS_ADHOC=1` (prints FAILS) and with `CYSMS_SIGN_IDENTITY` set
(prints SATISFIES).

Avoid: sign every build, development builds included, with one stable
identity. Give development builds their own bundle identifier. The bundle
script stops when no identity is set. To recover, answer the waiting prompt,
or run `tccutil reset SpeechRecognition <bundle id>` and grant again.
