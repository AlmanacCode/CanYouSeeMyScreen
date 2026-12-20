import CYSMSCore
import Foundation

// Minimal CLI linked into the bundle at Contents/Helpers/cysms.
let args = CommandLine.arguments.dropFirst()
switch args.first {
case "--version", nil:
    print("cysms 0.0.0-spike")
case "root":
    print(RecordingStore.root.path)
default:
    FileHandle.standardError.write(Data("unknown command\n".utf8))
    exit(64)
}
