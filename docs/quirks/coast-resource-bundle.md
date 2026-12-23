# Opening Settings can crash only after distribution

In 0.4.4, opening Settings from the notch could stop the app while drawing
the sidebar. Empty Recordings had the same problem. Both backgrounds are
JPEGs. Looking for a PNG first caused a call to SwiftPM's generated
`Bundle.module` before the JPEG lookup. That accessor stops the process if
it cannot find its bundle. A local build can hide this because SwiftPM also
checks an absolute path on the build machine.

The app built by [bundle.sh](../../scripts/bundle.sh) puts assets directly
in `Contents/Resources`. Choose that bundle once in the app. Use the SwiftPM
bundle when running from the build directory.

Tested on macOS 26.5 with Swift 6.3.3. Run `scripts/test-bundle.sh` to draw
both windows from a fresh build, move its build directory aside, then draw
them again from a temporary app. The original lookup stopped with
`Fatal error: could not load resource bundle` in both states. After the fix
the two comparisons printed:

```text
general matches the SwiftPM render
empty matches the SwiftPM render
```
