import AppKit
import Motion

let args = CommandLine.arguments
MotionSettings.reduce = args.contains("--reduce")
let app = NSApplication.shared
let delegate = App()
app.setActivationPolicy(args.contains("--space") ? .regular : .accessory)
app.delegate = delegate
app.run()
