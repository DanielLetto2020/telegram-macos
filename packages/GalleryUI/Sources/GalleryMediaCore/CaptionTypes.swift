
public struct CaptionWord: Codable, Equatable {
    public var text: String
    public var start: Double
    public var end: Double

    public init(text: String, start: Double, end: Double) {
        self.text = text
        self.start = start
        self.end = end
    }
}

public struct CaptionsPhrase: Equatable {
    public let words: Range<Int>
    public let start: Double
    public let end: Double

    public init(words: Range<Int>, start: Double, end: Double) {
        self.words = words
        self.start = start
        self.end = end
    }
}
