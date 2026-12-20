import AVFoundation
import Capture
import CoreMedia
import Foundation

private let testFrequency = 2_137.0
private let nominalClickDuration = 0.018

private final class AcousticProbe: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "capture.acoustic.reference")
    let lock = NSLock()
    private var samples: [(time: Double, rate: Double, values: [Float])] = []
    var inputClock: CMClock?
    var gate: CMTime?
    var forward: ((CMSampleBuffer) -> Void)?
    private var buffered: [CMSampleBuffer] = []

    func connect(_ sink: @escaping (CMSampleBuffer) -> Void) {
        queue.sync {
            forward = sink
            buffered.forEach(sink)
            buffered.removeAll()
        }
    }

    private func send(_ sample: CMSampleBuffer, since gate: CMTime) {
        guard let clock = inputClock, let description = sample.formatDescription,
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description) else { return }
        let pts = CMSyncConvertTime(sample.presentationTimeStamp, from: clock, to: CMClockGetHostTimeClock())
        let rate = format.pointee.mSampleRate
        guard pts.isNumeric, rate > 0 else { return }
        let offset = max(0, Int(ceil((gate - pts).seconds * rate)))
        guard offset < sample.numSamples else { return }
        var passing: CMSampleBuffer? = sample
        if offset > 0, CMSampleBufferCopySampleBufferForRange(
            allocator: nil, sampleBuffer: sample, sampleRange: CFRange(location: offset, length: sample.numSamples - offset),
            sampleBufferOut: &passing
        ) != noErr { return }
        guard let passing else { return }
        let duration = CMTime(value: 1, timescale: Int32(rate.rounded()))
        var timing = CMSampleTimingInfo(duration: duration,
                                        presentationTimeStamp: pts + CMTime(value: Int64(offset), timescale: duration.timescale),
                                        decodeTimeStamp: .invalid)
        var stamped: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: passing, sampleTimingEntryCount: 1,
                                                   sampleTimingArray: &timing, sampleBufferOut: &stamped) == noErr,
              let stamped else { return }
        if let forward { forward(stamped) }
        else if buffered.count < 64 { buffered.append(stamped) }
    }

    func append(_ buffer: AVAudioPCMBuffer, pts: CMTime) {
        let count = Int(buffer.frameLength)
        let stride = buffer.stride
        let values: [Float]
        if let channel = buffer.floatChannelData?.pointee {
            values = (0..<count).map { channel[$0 * stride] }
        } else if let channel = buffer.int16ChannelData?.pointee {
            values = (0..<count).map { Float(channel[$0 * stride]) / 32768 }
        } else { return }
        lock.lock()
        samples.append((pts.seconds, buffer.format.sampleRate, values))
        lock.unlock()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let gate { send(sample, since: gate); return }
        unpack(sample, pts: inputClock.map {
            CMSyncConvertTime(sample.presentationTimeStamp, from: $0, to: CMClockGetHostTimeClock())
        } ?? sample.presentationTimeStamp)
    }

    func unpack(_ sample: CMSampleBuffer, pts: CMTime) {
        guard let desc = sample.formatDescription,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc),
              let format = AVAudioFormat(streamDescription: asbd),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sample.numSamples))
        else { return }
        buffer.frameLength = buffer.frameCapacity
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(sample.numSamples),
                                                          into: buffer.mutableAudioBufferList) == noErr else { return }
        append(buffer, pts: pts)
    }

    func analyze(since chord: Double) -> (first: Double?, click: Double?, amplitude: Double, peak: Double) {
        lock.lock()
        let snapshot = samples
        lock.unlock()
        guard let rate = snapshot.first?.rate else { return (nil, nil, 0, 0) }
        var values = [Float]()
        var times = [Double]()
        for sample in snapshot where sample.rate == rate {
            for (i, value) in sample.values.enumerated() {
                values.append(value)
                times.append(sample.time + Double(i) / rate)
            }
        }
        let length = Int(rate * 0.006)
        let step = max(1, Int(rate * 0.001))
        guard times.count > length else { return (nil, nil, 0, 0) }
        let bases = (0..<length).map { i in
            let phase = Double(i) / rate * testFrequency * 2 * .pi
            return (cos(phase), sin(phase))
        }
        var observations: [(time: Double, amplitude: Double, coherence: Double)] = []
        for i in stride(from: 0, to: times.count - length, by: step) where
            times[i] >= chord && times[i] < chord + 0.22 && times[i + length - 1] - times[i] < 0.007 {
            var cosine = 0.0
            var sine = 0.0
            var power = 0.0
            for j in 0..<length {
                let v = Double(values[i + j])
                cosine += v * bases[j].0
                sine += v * bases[j].1
                power += v * v
            }
            let magnitude = hypot(cosine, sine)
            let amplitude = magnitude * 2 / Double(length)
            let coherence = magnitude / max(0.0000001, sqrt(power * Double(length) / 2))
            observations.append((times[i], amplitude, coherence))
        }
        let tone = observations.filter { $0.coherence > 0.72 }
        let amplitude = tone.map(\.amplitude).max() ?? 0
        let found = tone.first { $0.amplitude >= max(0.0004, amplitude * 0.35) }
        let first = times.first { $0 >= chord }
        return (first.map { ($0 - chord) * 1000 }, found.map { ($0.time - chord) * 1000 },
                amplitude, Double(values.map(abs).max() ?? 0))
    }
}

private final class SessionArm: @unchecked Sendable {
    let session: AVCaptureSession
    let probe: AcousticProbe
    let control = DispatchQueue(label: "capture.acoustic.session")

    init(_ session: AVCaptureSession, _ probe: AcousticProbe) {
        self.session = session
        self.probe = probe
    }

    func arm() {
        control.async {
            self.session.startRunning()
            self.probe.queue.sync { self.probe.inputClock = self.session.synchronizationClock }
        }
    }

    func close() async {
        await withCheckedContinuation { continuation in
            control.async {
                self.session.stopRunning()
                continuation.resume()
            }
        }
    }
}

private func decodeAudio(_ url: URL, sourcePTS: Double) async throws -> AcousticProbe {
    let asset = AVURLAsset(url: url)
    guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw CaptureError.cannotReadAudio }
    let trackStart = try await track.load(.timeRange).start
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false
    ])
    reader.add(output)
    guard reader.startReading() else { throw reader.error ?? CaptureError.cannotReadAudio }
    let audio = AcousticProbe()
    let anchor = CMTime(seconds: sourcePTS, preferredTimescale: 1_000_000_000)
    while let packet = output.copyNextSampleBuffer() {
        audio.unpack(packet, pts: anchor + packet.presentationTimeStamp - trackStart)
    }
    return audio
}

private func makeClick() throws -> AVAudioPlayer {
    let sampleRate: UInt32 = 48_000
    let count = Int(Double(sampleRate) * nominalClickDuration)
    var wave = Data()
    func label(_ string: String) { wave.append(contentsOf: string.utf8) }
    func integer<T: FixedWidthInteger>(_ value: T) {
        var bytes = value.littleEndian
        withUnsafeBytes(of: &bytes) { wave.append(contentsOf: $0) }
    }
    label("RIFF"); integer(UInt32(36 + count * 2)); label("WAVE")
    label("fmt "); integer(UInt32(16)); integer(UInt16(1)); integer(UInt16(1))
    integer(sampleRate); integer(sampleRate * 2); integer(UInt16(2)); integer(UInt16(16))
    label("data"); integer(UInt32(count * 2))
    for i in 0..<count {
        let ramp = min(1.0, Double(i) / 30, Double(count - i) / 30)
        let value = sin(Double(i) / Double(sampleRate) * testFrequency * 2 * .pi) * 0.55 * ramp
        integer(Int16(value * 32767))
    }
    return try AVAudioPlayer(data: wave)
}

@MainActor func onsetProbe(mode: String, trials: Int, root: URL, lead: Int) async throws {
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { throw CaptureError.microphonePermission }
    for index in 1...trials {
        do {
            let audio = AcousticProbe()
            let player = try makeClick()
            player.prepareToPlay()
            let chord: Double
            var firstCallback: Double?
            if mode.hasPrefix("sck") {
                var settings = Settings()
                settings.microphone = true
                settings.microphoneID = "BuiltInMicrophoneDevice"
                let recorder = Recorder(settings: settings)
                recorder.onMicrophonePCM = audio.append
                try await recorder.prepare(displayID: CGMainDisplayID())
                if mode == "sck-warm" {
                    try await recorder.warm()
                    try await Task.sleep(for: .milliseconds(lead))
                }
                chord = CMClockGetTime(CMClockGetHostTimeClock()).seconds
                player.play()
                try await recorder.start(in: root)
                try await Task.sleep(for: .milliseconds(420))
                _ = try await recorder.stop()
                firstCallback = recorder.stats.firstMicrophoneMs
            } else {
                let session = AVCaptureSession()
                let device = AVCaptureDevice(uniqueID: "BuiltInMicrophoneDevice") ?? AVCaptureDevice.default(for: .audio)
                guard let device else { throw CaptureError.cannotReadAudio }
                let input = try AVCaptureDeviceInput(device: device)
                let output = AVCaptureAudioDataOutput()
                if mode == "av-mux" {
                    output.audioSettings = [
                        AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
                        AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false
                    ]
                }
                guard session.canAddInput(input), session.canAddOutput(output) else { throw CaptureError.cannotAddInput }
                session.addInput(input)
                session.addOutput(output)
                output.setSampleBufferDelegate(audio, queue: audio.queue)
                if mode == "av-mux" {
                    var settings = Settings()
                    settings.externalMicrophone = true
                    let recorder = Recorder(settings: settings)
                    try await recorder.prepare(displayID: CGMainDisplayID())
                    let controller = SessionArm(session, audio)
                    let armTime = CMClockGetTime(CMClockGetHostTimeClock()).seconds
                    controller.arm()
                    try await Task.sleep(for: .milliseconds(lead))
                    let stamp = CMClockGetTime(CMClockGetHostTimeClock())
                    audio.queue.sync { audio.gate = stamp }
                    player.play()
                    let finished: URL
                    do {
                        try await recorder.start(in: root, externalGate: stamp) {
                            audio.connect(recorder.appendExternalMicrophone)
                        }
                        try await Task.sleep(for: .milliseconds(360))
                        finished = try await recorder.stop()
                    } catch {
                        await controller.close()
                        throw error
                    }
                    await controller.close()
                    guard let sourcePTS = recorder.stats.firstAudioPTS else { throw CaptureError.cannotReadAudio }
                    let decoded = try await decodeAudio(finished, sourcePTS: sourcePTS)
                    let result = decoded.analyze(since: stamp.seconds)
                    var row: [String: Any] = [
                        "mode": mode, "trial": index, "amplitude": result.amplitude, "peak": result.peak,
                        "leadMs": (stamp.seconds - armTime) * 1_000
                    ]
                    row["recordedStartMs"] = result.first
                    row["speakerClickMs"] = result.click
                    row["firstCallbackMs"] = recorder.stats.firstMicrophoneMs
                    print(String(decoding: try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), as: UTF8.self))
                    continue
                }
                if mode == "av-warm" {
                    session.startRunning()
                    try await Task.sleep(for: .milliseconds(lead))
                }
                chord = CMClockGetTime(CMClockGetHostTimeClock()).seconds
                player.play()
                if mode == "av-cold" { session.startRunning() }
                try await Task.sleep(for: .milliseconds(360))
                session.stopRunning()
                audio.queue.sync {}
            }
            let result = audio.analyze(since: chord)
            var row: [String: Any] = ["mode": mode, "trial": index, "amplitude": result.amplitude, "peak": result.peak]
            row["recordedStartMs"] = result.first
            row["speakerClickMs"] = result.click
            row["firstCallbackMs"] = firstCallback
            print(String(decoding: try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), as: UTF8.self))
        } catch {
            print("onset \(mode) trial \(index): \(error)")
        }
    }
}
