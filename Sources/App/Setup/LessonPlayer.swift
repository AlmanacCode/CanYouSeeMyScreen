import AppKit
import Coast

extension RecordingPlayer {
    func update(_ view: SetupView) {
        if !view.stage.replay {
            if superview != nil {
                removeFromSuperview()
                stop()
            }
            return
        }
        if superview == nil {
            frame = view.playerFrame
            view.addSubview(self)
        }
        view.playerPosition = progress
        alphaValue = view.opacity
    }
}
extension SetupView {
    var playerFrame: CGRect {
        var r = videoRect
        r.size.height += RecordingPlayer.Transport.waveform.metrics.height
        return r
    }
}
