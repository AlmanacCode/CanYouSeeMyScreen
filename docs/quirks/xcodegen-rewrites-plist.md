# XcodeGen rewrites the Info.plist and entitlements it is given

In `project.yml`, the target keys `info: { path: … }` and
`entitlements: { path: … }` tell XcodeGen to **generate** those files. On every
`xcodegen generate`, it overwrote our shared `Support/Info.plist` with a
template (`CFBundleExecutable` became `$(EXECUTABLE_NAME)`) and emptied the
entitlements. The SwiftPM-built app then failed to open with "The application
cannot be opened because its executable is missing". This was tested with
XcodeGen 2.49.1 on 2026-12-20.

Avoid: point the target at the files with build settings, which XcodeGen does
not touch:

```yaml
settings:
  base:
    INFOPLIST_FILE: Support/Info.plist
    CODE_SIGN_ENTITLEMENTS: Support/App.entitlements
```

Reproduce: `spikes/foundations/xcodegen/project.yml` documents the fix. Put the
`info:` key back and run `xcodegen generate`, then `git diff` the plist.
