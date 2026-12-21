import AVFoundation
import CoreMedia
import CoreGraphics
import CoreImage
import VideoToolbox

public struct Settings: Sendable, Equatable {
    public enum Resolution: Int, Sendable { case hd = 720, fullHD = 1080 }
    public enum Rate: Int32, Sendable { case low = 15, normal = 30, high = 60 }
    public let resolution: Resolution
    public let rate: Rate
    public let microphone: String?
    public var height: Int { resolution.rawValue }
    public var width: Int { height * 16 / 9 }
    public var fps: Int32 { rate.rawValue }
    let codec = AVVideoCodecType.h264
    var bitRate: Int {
        8_000_000 * width * height * Int(fps) / (1920 * 1080 * 30)
    }
    public init(resolution: Resolution = .fullHD, rate: Rate = .normal, microphone: String? = nil) {
        self.resolution = resolution
        self.rate = rate
        self.microphone = microphone
    }
    let sourcePixelFormat = kCVPixelFormatType_32BGRA
}

public enum CaptureError: Error {
    case streamStopped, busy, notRecording, screenPermission, microphonePermission, displayMissing
    case captureTimeout(String)
    case empty, writerFailed, cannotAddInput, cannotReadAudio, unsupportedSettings
}

final class Movie {
    let settings: Settings
    let writer: AVAssetWriter
    let video: AVAssetWriterInput
    let audio: AVAssetWriterInput?
    let pixels: AVAssetWriterInputPixelBufferAdaptor
    private var converter: AVAudioConverter?
    private let speechFormat = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    let onAudio: @Sendable ([Float], Double) -> Void
    var origin: CMTime?
    var lastVideo: CMTime?
    var lastAudioEnd: CMTime?
    var lostAudio = false
    var speechGap = false
    var finalImage: CVPixelBuffer?
    var error: Error?
    init(url: URL, settings: Settings, onAudio: @escaping @Sendable ([Float], Double) -> Void) throws {
        self.settings = settings
        self.onAudio = onAudio
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = false

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: settings.codec,
            AVVideoWidthKey: settings.width,
            AVVideoHeightKey: settings.height,
            AVVideoEncoderSpecificationKey: [
                kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: kCVImageBufferTransferFunction_sRGB as String,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: settings.bitRate,
                AVVideoExpectedSourceFrameRateKey: settings.fps,
                AVVideoMaxKeyFrameIntervalDurationKey: 1.0,
                AVVideoMaxKeyFrameIntervalKey: settings.fps,
                AVVideoAllowFrameReorderingKey: false
            ]
        ]
        video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        video.expectsMediaDataInRealTime = true
        pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: settings.sourcePixelFormat,
            kCVPixelBufferWidthKey as String: settings.width,
            kCVPixelBufferHeightKey as String: settings.height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard writer.canAdd(video) else { throw CaptureError.cannotAddInput }
        writer.add(video)
        do {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000
            ])
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else { throw CaptureError.cannotAddInput }
            writer.add(input)
            audio = input
        }
    }

    func begin(_ time: CMTime) throws {
        guard writer.startWriting() else { throw writer.error ?? CaptureError.writerFailed }
        writer.startSession(atSourceTime: time)
        origin = time
    }

    func frame(_ image: CVPixelBuffer, at pts: CMTime) {
        guard error == nil, pts.isNumeric, lastVideo.map({ pts > $0 }) ?? true else { return }
        do {
            if origin == nil { try begin(pts) }
            guard video.isReadyForMoreMediaData else {
                if lastVideo == nil { throw CaptureError.writerFailed }
                return
            }
            guard pixels.append(image, withPresentationTime: pts) else {
                throw writer.error ?? CaptureError.writerFailed
            }
            lastVideo = pts
            finalImage = image
        } catch { self.error = error }
    }

    func microphone(_ sample: CMSampleBuffer) {
        guard let audio, !lostAudio, error == nil else { return }
        let pts = sample.presentationTimeStamp
        guard pts.isNumeric else { return }
        do {
            if origin == nil { try begin(pts) }
            guard let origin, pts >= origin, audio.isReadyForMoreMediaData else {
                throw CaptureError.writerFailed
            }

            guard let description = sample.formatDescription,
                  let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(description),
                  let format = AVAudioFormat(streamDescription: asbd),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sample.numSamples))
            else { throw CaptureError.cannotReadAudio }
            buffer.frameLength = buffer.frameCapacity
            let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sample, at: 0, frameCount: Int32(sample.numSamples), into: buffer.mutableAudioBufferList
            )
            guard status == noErr else { throw CaptureError.cannotReadAudio }
            guard audio.append(sample) else { throw writer.error ?? CaptureError.writerFailed }
            lastAudioEnd = pts + sample.duration
            do { try feedSpeech(buffer, at: (pts - origin).seconds) }
            catch { speechGap = true }
        } catch {
            if writer.status == .failed { self.error = error }
            else { lostAudio = true }
        }
    }

    private func feedSpeech(_ source: AVAudioPCMBuffer, at time: Double) throws {
        let format = speechFormat
        if converter?.inputFormat != source.format {
            converter = AVAudioConverter(from: source.format, to: format)
            converter?.primeMethod = .none
        }
        let count = ceil(Double(source.frameLength) * format.sampleRate / source.format.sampleRate)
        guard let converter,
              let destination = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count) + 32)
        else { throw CaptureError.cannotReadAudio }
        var submitted = false
        var conversionError: NSError?
        let status = converter.convert(to: destination, error: &conversionError) { _, inputStatus in
            if submitted {
                inputStatus.pointee = .noDataNow
                return nil
            }
            submitted = true
            inputStatus.pointee = .haveData
            return source
        }
        if status == .error { throw conversionError ?? CaptureError.cannotReadAudio }
        if destination.frameLength > 0 {
            guard let samples = destination.floatChannelData?.pointee else { throw CaptureError.cannotReadAudio }
            onAudio(Array(UnsafeBufferPointer(start: samples, count: Int(destination.frameLength))), time)
        }
    }

    func finish(at end: CMTime) throws {
        guard lastVideo != nil else { throw CaptureError.empty }
        writer.endSession(atSourceTime: end)
        video.markAsFinished()
        audio?.markAsFinished()
    }
}

extension CaptureError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .streamStopped: "Screen sharing stopped unexpectedly."
        case .busy: "The last screen capture is still closing. If this continues, reopen the app."
        case .notRecording, .empty: "No video frames were recorded."
        case .screenPermission: "Allow screen recording in System Settings."
        case .microphonePermission: "Check microphone access in System Settings."
        case .displayMissing: "The display disconnected."
        case .captureTimeout("finish movie"): "The video took too long to save. Reopen the app to recover it."
        case .captureTimeout: "Screen capture took too long to respond."
        case .writerFailed: "The video stopped saving. Check available disk space."
        case .cannotAddInput, .unsupportedSettings: "Check the selected microphone and video settings."
        case .cannotReadAudio: "The microphone stopped sending usable audio."
        }
    }
}
