import AVFoundation
import AppKit
import Coast

/// AVFoundation owns decoding and presentation. Setup only draws the transport.
@MainActor final class Replay {
  let player = AVPlayer()
  private lazy var video = AVPlayerLayer(player: player)

  func open(_ url: URL, paused: Bool, end: Bool) async throws {
    let asset = AVURLAsset(url: url)
    let duration = try await asset.load(.duration)
    guard duration.seconds > 0 else { throw CocoaError(.fileReadCorruptFile) }
    player.replaceCurrentItem(with: AVPlayerItem(asset: asset))
    if end {
      await player.seek(to: CMTime(seconds: max(0, duration.seconds - 0.05), preferredTimescale: 600))
    }
    if !paused { player.play() }
  }

  func update(_ view: SetupView) {
    guard let item = player.currentItem else { return }
    guard view.stage.replay else {
      player.replaceCurrentItem(with: nil)
      video.removeFromSuperlayer()
      return
    }
    if item.status == .failed {
      view.notice = "Couldn’t play this recording. Check the movie in Recordings."
      view.needsDisplay = true
      return
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if video.superlayer == nil {
      view.wantsLayer = true
      video.cornerRadius = Coast.corner
      video.masksToBounds = true
      video.videoGravity = .resizeAspect
      view.layer?.addSublayer(video)
    }
    video.frame = view.videoRect
    video.opacity = Float(view.opacity)
    CATransaction.commit()
    let seconds = player.currentTime().seconds
    if item.duration.seconds > 0 && item.duration.seconds.isFinite && seconds.isFinite {
      let progress = seconds / item.duration.seconds
      if progress != view.playback || view.paused != (player.rate == 0) {
        view.duration = item.duration.seconds
        view.playback = progress
        view.paused = player.rate == 0
        view.needsDisplay = true
      }
    }
  }

  func seek(_ progress: Double) {
    guard let duration = player.currentItem?.duration, duration.isNumeric else { return }
    player.seek(
      to: CMTimeMultiplyByFloat64(duration, multiplier: progress), toleranceBefore: .zero,
      toleranceAfter: .zero)
  }
}
