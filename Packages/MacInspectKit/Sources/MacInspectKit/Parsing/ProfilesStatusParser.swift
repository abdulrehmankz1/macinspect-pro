import Foundation

public struct EnrollmentStatus: Sendable, Hashable {
    public var depEnrolled: Bool?
    public var mdmEnrolled: Bool?
    public var mdmUserApproved: Bool?

    public init(depEnrolled: Bool? = nil, mdmEnrolled: Bool? = nil, mdmUserApproved: Bool? = nil) {
        self.depEnrolled = depEnrolled; self.mdmEnrolled = mdmEnrolled; self.mdmUserApproved = mdmUserApproved
    }
}

public enum ProfilesStatusParser {
    /// Parses `profiles status -type enrollment`, e.g. "Enrolled via DEP: No" and "MDM enrollment: Yes (User Approved)".
    public static func parse(_ output: String) -> EnrollmentStatus? {
        var status = EnrollmentStatus()
        var matched = false
        for line in output.split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let label = line[..<colon].lowercased().trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: colon)...].lowercased().trimmingCharacters(in: .whitespaces)
            let answer: Bool? = value.hasPrefix("yes") ? true : (value.hasPrefix("no") ? false : nil)
            if label.contains("dep") {
                status.depEnrolled = answer
                matched = true
            } else if label.contains("mdm enrollment") {
                status.mdmEnrolled = answer
                if answer == true { status.mdmUserApproved = value.contains("user approved") }
                matched = true
            }
        }
        return matched ? status : nil
    }
}
