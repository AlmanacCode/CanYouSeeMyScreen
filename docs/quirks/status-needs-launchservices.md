# Check the installed app through LaunchServices

Tested with the same code in a trusted terminal and a signed development
bundle. The shell reported Accessibility, Screen Recording and Microphone
granted. LaunchServices reported missing, missing and not requested.

Run scripts/status.sh. It launches a separate --status instance with open,
waits for the report and reads only its stdout. Running a binary from a terminal is
not a reliable way to measure the app's permission state.
