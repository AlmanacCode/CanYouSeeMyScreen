# A timestamp label can shift crop coordinates

Tested on the first frame of the vague-move fixture. The same native
350 × 250 crop at video x=500, y=180 produced identical pixels in Astra's
single-frame command and Neon's single-frame command. Opus returned a
350 × 280 image. Its crop became pixel-identical only after skipping the
30-pixel label bar. Neon's compare command returned a 704 × 276 image with a
26-pixel label top offset and a four-pixel gap between panels.

Use naked pixels for a coordinate-sensitive crop. Return its video origin
and time separately. Composites can show labels, but the CLI must report the
position, scale and source rectangle for every panel if a caller uses them
for coordinate follow-ups. Named inputs such as a stroke or pointer rest
avoid guessing the mapping.
