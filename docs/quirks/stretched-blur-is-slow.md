# Drawing a small blur large is as slow as a photograph

Tested on this Mac with a release build, drawing the Recordings window 20 times
into a 1752 x 1240 bitmap. A quarter-size blurred picture stretched over the
window took 17 ms each time, and a 60 point shadow took 26 ms. Lower
interpolation quality only brought the blur to 11 ms.

Make the finished layer once, opaque and at the size it is shown, including its
shadow. Copying it then took 0.4 ms. See `Haze` in
`Sources/App/Recordings/Pictures.swift`.
