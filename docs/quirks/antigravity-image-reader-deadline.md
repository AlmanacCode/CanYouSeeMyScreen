# A completed image tool call can precede a Neon answer by a minute

On Antigravity CLI 1.5.32, the native image reader completed the 2560×1440
PNG read around seven seconds. Gemini Neon High had still not returned a
transcription when the 65-second host deadline expired. The run emitted no
size or file error. This is a response timeout. Measuring legibility from
that empty answer would make it appear that the pixels were unavailable.

The probe preserves timed-out attempts and accepts a longer deadline on
retry. Code-task runs keep their original common wall-time limit.
