import Foundation

public enum SPCardReaderParser {
    public static func parse(_ data: Data) -> Bool? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    /// true when a reader is listed, false when the type returned no items, nil when the type is absent.
    public static func parse(_ document: SystemProfilerDocument) -> Bool? {
        document.items(.cardReader).map { !$0.isEmpty }
    }
}
