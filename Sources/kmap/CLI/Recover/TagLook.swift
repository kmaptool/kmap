import Foundation

/// What a code shows on a map: a picture of the style's, nothing, or whatever the receiver draws
/// for a number the style has no section for.
enum TagLook: Equatable {
    case picture(XpmBlock)
    case clear
    case device

    var picture: XpmBlock? {
        if case .picture(let block) = self { return block }
        return nil
    }
}
