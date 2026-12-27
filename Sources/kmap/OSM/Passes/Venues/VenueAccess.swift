/// Who a place is for, as far as a label shows it.
enum VenueAccess {
    case open, customers, permit, closed

    init(_ value: VenueWord?) {
        switch value {
        case .customers: self = .customers
        case .permit: self = .permit
        case .closed, .no: self = .closed
        default: self = .open
        }
    }
}
