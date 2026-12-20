# The output transfer tag affects dark colours

A live chart rendered in sRGB on the 4K display decoded the (16,16,16) patch as (26,28,26) with Rec.709 capture and transfer. The sRGB stream and sRGB transfer file decoded it as (15,15,15). The two colour spaces share primaries and do not share their transfer curve. Use `colour.py --displays` to compare the tagged movie and exported PNG under the same colour-managed decoder.

A one-pixel red line can become a gray-red blur in 4:2:0 output. Keep drawing widths large enough at the output resolution, and retain stroke data independently if the agent needs unobscured pixels. A direct screenshot can also soften a one-pixel line when the display raster is resized.
