import Foundation

public struct Manifest: Codable, Sendable, Equatable {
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
    public var words: [Word]
    public var engine: String?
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

public struct Key: Codable, Sendable, Equatable {
    public var time: Double
    public var code: UInt16
    public var down: Bool
    public var flags: UInt64
    public init(time: Double, code: UInt16, down: Bool, flags: UInt64) {
        self.time = time
        self.code = code
        self.down = down
        self.flags = flags
    }
}

public struct Stroke: Codable, Sendable, Equatable {
    public var points: [Point]
    public init(points: [Point]) {
        self.points = points
    }
}

public struct Events: Codable, Sendable, Equatable {
    public var pointer: [Point]
    public var clicks: [Click]
    public var keys: [Key]
    public var strokes: [Stroke]
    public init(pointer: [Point], clicks: [Click], keys: [Key], strokes: [Stroke]) {
        self.pointer = pointer
        self.clicks = clicks
        self.keys = keys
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

