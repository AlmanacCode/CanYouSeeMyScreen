import AVFoundation
import CoreMedia
import CoreGraphics
import CoreImage
import VideoToolbox

public struct Settings {
    public var height = 1080
    public var fps: Int32 = 30
    public var hevc = false
    public var fragment = false
    public var bitrate: Int?
    public var microphone = false
    public var externalMicrophone = false
    public var microphoneID: String?
    public var clicks = false
    public var showsCursor = true
    public var collectFrameTimes = false
    public var comparisonDisplay: CGDirectDisplayID?
    public var color = "srgb"
    public var main10 = false
    public var range = "rgb"
    public var scale = "stream"
    public var sourcePixelFormat: OSType {
        switch range {
        case "full": return main10 ? kCVPixelFormatType_420YpCbCr10BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        case "video": return main10 ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        case "444": return kCVPixelFormatType_444YpCbCr8
        case "422": return kCVPixelFormatType_422YpCbCr10BiPlanarVideoRange
        default: return kCVPixelFormatType_32BGRA
        }
    }
    public var captureColorSpace: CGColorSpace {
        switch color {
        case "srgb": return CGColorSpace(name: CGColorSpace.sRGB)!
        case "p3": return CGColorSpace(name: CGColorSpace.displayP3)!
        default: return CGColorSpace(name: CGColorSpace.itur_709)!
        }
    }
    public var width: Int { height * 16 / 9 }

    public init() {}
}

public enum CaptureError: Error {
    case busy, notRecording, screenPermission, microphonePermission, displayMissing
    case captureTimeout(String)
    case empty, writerFailed, cannotAddInput, cannotReadAudio, unsupportedSettings
}

public struct Stats: Codable {
    public var firstFrameMs: Double?
    public var firstMicrophoneMs: Double?
    public var firstVideoPTS: Double?
    public var lastVideoPTS: Double?
    public var firstAudioPTS: Double?
    public var lastAudioEndPTS: Double?
    public var videoFrames = 0
    public var audioBuffers = 0
    public var audioSourceSeconds = 0.0
    public var sidecarSamples = 0
    public var idleFrames = 0
    public var droppedFrames = 0
    public var droppedAudio = 0
    public var stopCaptureMs: Double?
    public var finalizeMs: Double?
    public var stopMs: Double?
}

func ms(since start: UInt64) -> Double {
    Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
}

final class Movie {
    private let settings: Settings
    private lazy var scaleContext = CIContext(options: [.cacheIntermediates: false])
    let writer: AVAssetWriter
    let video: AVAssetWriterInput
    let audio: AVAssetWriterInput?
    let pixels: AVAssetWriterInputPixelBufferAdaptor
    let url: URL
    let partial: URL
    let sidecarURL: URL
    var sidecar: AVAudioFile?
    private var converter: AVAudioConverter?
    private static let speechFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                                    sampleRate: 16_000, channels: 1, interleaved: true)!
    var onMicrophonePCM: ((AVAudioPCMBuffer, CMTime) -> Void)?
    var origin: CMTime?
    var lastVideo: CMTime?
    var lastAudioEnd: CMTime?
    var finalImage: CVPixelBuffer?
    var error: Error?
    var stats = Stats()

    init(url: URL, settings: Settings, realtime: Bool) throws {
        self.url = url
        self.settings = settings
        partial = url.deletingLastPathComponent().appendingPathComponent(".writing.mp4")
        sidecarURL = url.deletingLastPathComponent().appendingPathComponent("audio.caf")
        writer = try AVAssetWriter(outputURL: partial, fileType: .mp4)
        writer.movieFragmentInterval = settings.fragment ? CMTime(seconds: 1, preferredTimescale: 600) : .invalid
        writer.shouldOptimizeForNetworkUse = false

        let bitrate = settings.bitrate ?? (settings.height == 1080 ? 8_000_000 : 4_000_000)
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: bitrate,
            AVVideoExpectedSourceFrameRateKey: settings.fps,
            AVVideoMaxKeyFrameIntervalDurationKey: 1.0,
            AVVideoMaxKeyFrameIntervalKey: settings.fps,
            AVVideoAllowFrameReorderingKey: false
        ]
        if settings.range == "422" {
            compression[AVVideoProfileLevelKey] = kVTProfileLevel_HEVC_Main42210_AutoLevel
        } else if settings.main10 {
            compression[AVVideoProfileLevelKey] = kVTProfileLevel_HEVC_Main10_AutoLevel
        }
        let primaries = settings.color == "p3" ? AVVideoColorPrimaries_P3_D65 : AVVideoColorPrimaries_ITU_R_709_2
        let transfer = settings.color == "709" ? AVVideoTransferFunction_ITU_R_709_2 :
            kCVImageBufferTransferFunction_sRGB as String
        var videoSettings: [String: Any] = [
            AVVideoCodecKey: settings.hevc ? AVVideoCodecType.hevc : .h264,
            AVVideoWidthKey: settings.width,
            AVVideoHeightKey: settings.height,
            AVVideoEncoderSpecificationKey: [
                kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: primaries,
                AVVideoTransferFunctionKey: transfer,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: compression
        ]
        if settings.scale == "encoder" {
            videoSettings[AVVideoScalingModeKey] = AVVideoScalingModeResizeAspect
        }
        video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        video.expectsMediaDataInRealTime = realtime
        pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: settings.sourcePixelFormat,
            kCVPixelBufferWidthKey as String: settings.width,
            kCVPixelBufferHeightKey as String: settings.height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard writer.canAdd(video) else { throw CaptureError.cannotAddInput }
        writer.add(video)
        if settings.microphone || settings.externalMicrophone {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000
            ])
            input.expectsMediaDataInRealTime = realtime
            guard writer.canAdd(input) else { throw CaptureError.cannotAddInput }
            writer.add(input)
            audio = input
        } else {
            audio = nil
        }
    }

    func begin(_ time: CMTime) throws {
        guard writer.startWriting() else { throw writer.error ?? CaptureError.writerFailed }
        writer.startSession(atSourceTime: time)
        origin = time
    }

    func frame(_ image: CVPixelBuffer, at pts: CMTime, start: UInt64) {
        guard error == nil, pts.isNumeric, lastVideo.map({ pts > $0 }) ?? true else { return }
        do {
            if origin == nil { try begin(pts) }
            guard video.isReadyForMoreMediaData else {
                stats.droppedFrames += 1
                return
            }
            let outputImage = settings.scale == "post" ? try scaled(image) : image
            guard pixels.append(outputImage, withPresentationTime: pts) else {
                throw writer.error ?? CaptureError.writerFailed
            }
            if stats.firstFrameMs == nil {
                stats.firstFrameMs = ms(since: start)
                stats.firstVideoPTS = pts.seconds
            }
            lastVideo = pts
            stats.lastVideoPTS = pts.seconds
            stats.videoFrames += 1
        } catch { self.error = error }
    }

    private func scaled(_ image: CVPixelBuffer) throws -> CVPixelBuffer {
        guard let pool = pixels.pixelBufferPool else { throw CaptureError.writerFailed }
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
              let buffer else { throw CaptureError.writerFailed }
        let source = CIImage(cvPixelBuffer: image)
        let target = CGRect(x: 0, y: 0, width: settings.width, height: settings.height)
        let factor = min(target.width / source.extent.width, target.height / source.extent.height)
        let resized = source.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: factor])
        let centered = resized.transformed(by: CGAffineTransform(
            translationX: (target.width - resized.extent.width) / 2,
            y: (target.height - resized.extent.height) / 2
        ))
        let matte = CIImage(color: .black).cropped(to: target)
        scaleContext.render(centered.composited(over: matte), to: buffer, bounds: target,
                            colorSpace: settings.captureColorSpace)
        CVBufferSetAttachment(buffer, kCVImageBufferCGColorSpaceKey, settings.captureColorSpace, .shouldPropagate)
        return buffer
    }

    func microphone(_ sample: CMSampleBuffer, start: UInt64) {
        guard let audio, error == nil else { return }
        let pts = sample.presentationTimeStamp
        guard pts.isNumeric else { return }
        if stats.firstMicrophoneMs == nil { stats.firstMicrophoneMs = ms(since: start) }
        do {
            if origin == nil { try begin(pts) }
            guard let origin, pts >= origin, audio.isReadyForMoreMediaData else {
                stats.droppedAudio += 1
                return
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
            try writeSpeechCopy(buffer)
            onMicrophonePCM?(buffer, pts)
            guard audio.append(sample) else { throw writer.error ?? CaptureError.writerFailed }
            if stats.firstAudioPTS == nil { stats.firstAudioPTS = pts.seconds }
            let sourceSeconds = Double(sample.numSamples) / format.sampleRate
            stats.audioSourceSeconds += sourceSeconds
            lastAudioEnd = pts + CMTime(seconds: sourceSeconds, preferredTimescale: 480_000)
            stats.lastAudioEndPTS = lastAudioEnd?.seconds
            stats.audioBuffers += 1
        } catch { self.error = error }
    }

    private func writeSpeechCopy(_ source: AVAudioPCMBuffer) throws {
        let format = Self.speechFormat
        if converter?.inputFormat != source.format {
            converter = AVAudioConverter(from: source.format, to: format)
            converter?.primeMethod = .none
        }
        if sidecar == nil {
            sidecar = try AVAudioFile(forWriting: sidecarURL, settings: format.settings,
                                      commonFormat: format.commonFormat, interleaved: format.isInterleaved)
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
            try sidecar?.write(from: destination)
            stats.sidecarSamples += Int(destination.frameLength)
        }
    }

    func finish(at end: CMTime?) async throws -> URL {
        defer { sidecar = nil }
        if let error { throw error }
        guard stats.videoFrames > 0 else { throw CaptureError.empty }
        if let end { writer.endSession(atSourceTime: end) }
        video.markAsFinished()
        audio?.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? CaptureError.writerFailed }
        try FileManager.default.moveItem(at: partial, to: url)
        return url
    }

    func discard() {
        if writer.status == .writing { writer.cancelWriting() }
        sidecar = nil
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
