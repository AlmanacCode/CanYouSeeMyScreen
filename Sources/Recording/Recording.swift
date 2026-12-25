import Foundation

public struct Manifest: Codable, Sendable, Equatable {
    public var interruption: String?
    public var audioEndedAt: Double?
    public var partial: Bool?
    public var date: Date
    public var duration: Double
    public var width: Int
    public var height: Int
    public init(date: Date, duration: Double, width: Int, height: Int) {
        self.date = date
        self.duration = duration
        self.width = width
        self.height = height
    }
}

public struct Word: Codable, Sendable, Equatable {
    public var text: String
    public var start: Double
    public var end: Double
    public var interpolated: Bool?
    public init(text: String, start: Double, end: Double, interpolated: Bool? = nil) {
        self.interpolated = interpolated
        self.text = text
        self.start = start
        self.end = end
    }
}

public struct Transcript: Codable, Sendable, Equatable {
    public var text: String
    /// When joining an existing dictation, text covers the full message.
    /// Only words transcribed from the movie's own audio have video times.
    public var joinedDictation: Bool?
    public var videoText: String {
        joinedDictation == true ? words.map(\.text).joined(separator: " ") : text
    }
    public var words: [Word]
    public var engine: String?
    public var partial: Bool?
    public var issue: String?
    public init(text: String, words: [Word], engine: String? = nil, issue: String? = nil) {
        self.engine = engine
        self.issue = issue
        self.text = text
        self.words = words
    }
}

public struct Point: Codable, Sendable, Equatable {
    public var time: Double
    public var display: UInt32
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public init(time: Double, display: UInt32, x: Double, y: Double, width: Double, height: Double) {
        self.time = time
        self.display = display
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct Click: Codable, Sendable, Equatable {
    public var point: Point
    public var button: Int
    public var down: Bool
    public init(point: Point, button: Int, down: Bool) {
        self.point = point
        self.button = button
        self.down = down
    }
}

public struct Stroke: Codable, Sendable, Equatable {
    public var points: [Point]
    public init(points: [Point]) {
        self.points = points
    }
}

/// The app in front from this time on, and the title of its front window.
public struct AppSwitch: Codable, Sendable, Equatable {
    public var time: Double
    public var app: String
    public var window: String?
    public init(time: Double, app: String, window: String? = nil) {
        self.time = time
        self.app = app
        self.window = window
    }
}

/// Something the person did in this app while recording, and whether it worked.
public struct AppAction: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable { case copy }
    public var time: Double
    public var action: Kind
    public var verified: Bool
    public init(time: Double, action: Kind, verified: Bool) {
        self.time = time
        self.action = action
        self.verified = verified
    }
}

public struct Events: Codable, Sendable, Equatable {
    public var pointer: [Point]
    public var clicks: [Click]
    public var strokes: [Stroke]
    /// Missing from recordings made by 0.3 and earlier.
    public var apps: [AppSwitch]?
    /// Missing when nothing was done.
    public var actions: [AppAction]?
    public init(pointer: [Point], clicks: [Click], strokes: [Stroke]) {
        self.pointer = pointer
        self.clicks = clicks
        self.strokes = strokes
    }
}

public struct Recording: Codable, Sendable, Equatable {
    public var manifest: Manifest
    public var transcript: Transcript
    public var events: Events
    public init(manifest: Manifest, transcript: Transcript, events: Events) {
        self.manifest = manifest
        self.transcript = transcript
        self.events = events
    }
}

