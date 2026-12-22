import AVFoundation
import Synchronization
import Testing
@testable import Capture

@Test func microphoneBeforeFirstPictureReachesSpeechAndMovie() async throws {
    let url = URL.temporaryDirectory.appending(path: UUID().uuidString + ".mp4")
    defer { try? FileManager.default.removeItem(at: url) }
    let sink = Samples()
    let speech = Mutex(0)
    let start = CMTime(value: 100, timescale: 1)
    let settings = Settings()
    sink.open(at: start, url: url, settings: settings) { samples, _ in
        speech.withLock { $0 += samples.count }
    }
    let movie = try #require(sink.movie)
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
    let pcm = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480))
    pcm.frameLength = 480
    for i in 0..<480 { pcm.floatChannelData![0][i] = sin(Float(i) * .pi / 24) }
    // A 700 ms hold finishes while the first screenshot is still in flight.
    for i in 0..<70 {
        var sample: CMSampleBuffer?
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 48000),
                                        presentationTimeStamp: start + CMTime(value: Int64(i), timescale: 100),
                                        decodeTimeStamp: .invalid)
        let created = CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: false,
            makeDataReadyCallback: nil, refcon: nil, formatDescription: format.formatDescription,
            sampleCount: 480, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
            sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sample)
        try #require(created == noErr)
        let block = try #require(sample)
        try #require(CMSampleBufferSetDataBufferFromAudioBufferList(block, blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil, flags: 0, bufferList: pcm.audioBufferList) == noErr)
        try #require(CMSampleBufferSetDataReady(block) == noErr)
        movie.microphone(block)
    }
    #expect(speech.withLock { $0 } > 11000)
    var image: CVPixelBuffer?
    let pool = try #require(movie.pixels.pixelBufferPool)
    try #require(CVPixelBufferPoolCreatePixelBuffer(nil, pool, &image) == kCVReturnSuccess)
    movie.frame(try #require(image), at: start)
    let result = try await sink.close(at: start + CMTime(value: 7, timescale: 10), discard: false)
    #expect(result.audioEndedAt == nil)
    #expect(!result.speechGap)
    let asset = AVURLAsset(url: url)
    for type in [AVMediaType.audio, .video] {
        let track = try await #require(asset.loadTracks(withMediaType: type).first)
        let range = try await track.load(.timeRange)
        #expect(abs(range.duration.seconds - 0.7) < 1 / Double(settings.fps))
    }
}
