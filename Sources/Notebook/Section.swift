import Foundation

/// Paragraph positions in the full Markdown page. The title is followed by
/// exactly bodyCount paragraphs, regardless of indentation or blank lines.
public struct PadSection: Codable, Equatable {
    public let title: Int
    public var bodyCount: Int
    public var folded: Bool
    public init(title: Int, bodyCount: Int = 0, folded: Bool = false) {
        self.title = title
        self.bodyCount = bodyCount
        self.folded = folded
    }
}
