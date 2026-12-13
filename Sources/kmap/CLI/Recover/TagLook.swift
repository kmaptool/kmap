import Foundation

/// What a code shows: `device` is what the receiver draws for a number without a section.
enum TagLook: Equatable {
    case picture(XpmBlock)
    case clear
    case device

    var picture: XpmBlock? {
        if case .picture(let block) = self { return block }
        return nil
    }
}
