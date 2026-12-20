import Foundation
let args = CommandLine.arguments
if args.count > 1, args[1] == "version" { print("cysms 0.0.0") } else { print("usage: cysms version") }
