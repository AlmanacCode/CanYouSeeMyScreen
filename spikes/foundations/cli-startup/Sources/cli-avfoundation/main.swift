import AVFoundation
import Foundation
import ImageIO

// Links AVFoundation and ImageIO (what frame extraction needs) but only prints
// the version on the fast path, to measure what linking them costs at launch.
let args = CommandLine.arguments
if args.count > 1, args[1] == "version" {
    print("cysms 0.0.0")
} else if args.count > 2, args[1] == "frame" {
    let gen = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: args[2])))
    print(gen)
    _ = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "/dev/null") as CFURL, "public.jpeg" as CFString, 1, nil)
}
