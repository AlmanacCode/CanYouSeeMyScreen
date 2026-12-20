import AVFoundation
import Capture
import CoreMedia

private final class AudioProbe: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "capture.microphone.probe")
    var gate: UInt64 = .max
    var first: Double?
    var count = 0

    func sample() {
        if first == nil, DispatchTime.now().uptimeNanoseconds >= gate { first = Spike.elapsed(gate) }
        count += 1
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        sample()
    }
}

func microphoneProbe(engine: Bool, warm: Bool) async throws {
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
        throw CaptureError.microphonePermission
    }
    let samples = AudioProbe()
    let graph = AVAudioEngine()
    let session = AVCaptureSession()
    if engine {
        let input = graph.inputNode
        input.installTap(onBus: 0, bufferSize: 256, format: nil) { _, _ in
            samples.queue.async { samples.sample() }
        }
        graph.prepare()
    } else {
        guard let device = AVCaptureDevice.default(for: .audio) else { throw CaptureError.cannotReadAudio }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(samples, queue: samples.queue)
        guard session.canAddInput(input), session.canAddOutput(output) else { throw CaptureError.cannotAddInput }
        session.addInput(input)
        session.addOutput(output)
    }
    if !warm { samples.queue.sync { samples.gate = DispatchTime.now().uptimeNanoseconds } }
    if engine { try graph.start() } else { session.startRunning() }
    defer { if engine { graph.stop() } else { session.stopRunning() } }
    if warm {
        try await Task.sleep(for: .seconds(1))
        samples.queue.sync { samples.gate = DispatchTime.now().uptimeNanoseconds }
    }
    try await Task.sleep(for: .seconds(1))
    samples.queue.sync { print("firstMicrophoneMs=\(samples.first.map(String.init(describing:)) ?? "none") buffers=\(samples.count)") }
}
