# The coast depends on the lesson, even at the same sunrise time

Reproduce with the practice website and the bridge before it. Both use the
same sky altitude. The prototype removes a dark radial gradient when the
practice site or a replay is visible. Reusing the bridge sky for the practice
site put 17.72% of pixels outside an eight-level RGB tolerance on Hold.

Keep the shade and altitude separate in SkyFrame. Moving from the
bridge to the practice site removes the shade while keeping the same
altitude. With the native sky shader and pixel-aligned illustration,
the same measurement is 2.36%. See the
[table](../../design/native/setup/differences.md).
