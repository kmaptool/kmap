import Foundation

/// The line types of `inc/contour_lines`: minor, medium, major.
enum ContourLines {
    static let codes: Set<Int> = [0x20, 0x21, 0x22]

    static var types: [String] { codes.sorted().map(TypeMeaning.hex) }
}
