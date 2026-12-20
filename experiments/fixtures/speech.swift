import AVFoundation
import Foundation

let utterance = AVSpeechUtterance(string: try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8))
utterance.voice = AVSpeechSynthesisVoice(identifier: CommandLine.arguments[3])
utterance.rate = 0.48
let speech = AVSpeechSynthesizer()
var file: AVAudioFile?
var complete = false
speech.write(utterance, toBufferCallback: { buffer in
    guard let pcm = buffer as? AVAudioPCMBuffer else { fatalError("Expected PCM") }
    if pcm.frameLength == 0 {
        file = nil
        complete = true
        return
    }
    if file == nil {
        file = try! AVAudioFile(forWriting: URL(fileURLWithPath: CommandLine.arguments[2]),
                                settings: pcm.format.settings,
                                commonFormat: pcm.format.commonFormat,
                                interleaved: pcm.format.isInterleaved)
        print("format \(pcm.format.sampleRate) \(pcm.format.streamDescription.pointee.mBytesPerFrame)")
    }
    try! file?.write(from: pcm)
}, toMarkerCallback: { markers in
    for marker in markers {
        print("\(marker.mark.rawValue) \(marker.textRange.location) \(marker.textRange.length) \(marker.byteSampleOffset)")
    }
})
let deadline = Date().addingTimeInterval(90)
while !complete && Date() < deadline {
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
}
if !complete { fatalError("Speech synthesis timed out") }
