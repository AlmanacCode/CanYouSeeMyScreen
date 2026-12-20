import AVFoundation
import Accelerate
import os

/// Only the spike needs an input tap. The app can feed the same level from capture.
final class Meter {
  private let queue = DispatchQueue(label: "notch.meter")
  private let rms = OSAllocatedUnfairLock<Double?>(initialState: nil)
  private var engine: AVAudioEngine?
  func value(at time: Double) -> Double {
    rms.withLock { $0 } ?? (0.45 + 0.55 * abs(sin(time * 2.6)))
  }
  func start() {
    queue.async { [self] in
      guard engine == nil, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
        return
      }
      let input = AVAudioEngine()
      let node = input.inputNode
      let format = node.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else { return }
      node.installTap(onBus: 0, bufferSize: 512, format: format) { [rms] buffer, _ in
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
        var amplitude: Float = 0
        vDSP_rmsqv(channel, 1, &amplitude, vDSP_Length(buffer.frameLength))
        let value = min(1, max(0, (20 * log10(Double(max(amplitude, 0.00001))) + 60) / 48))
        _ = rms.withLockIfAvailable { $0 = value }
      }
      do {
        try input.start()
        engine = input
      } catch {
        node.removeTap(onBus: 0)
        print("Mic unavailable", error)
      }
    }
  }
  func stop() {
    queue.async { [self] in
      engine?.inputNode.removeTap(onBus: 0)
      engine?.stop()
      engine = nil
      rms.withLock { $0 = nil }
    }
  }
  var receiving: Bool { rms.withLock { $0 != nil } }
}
