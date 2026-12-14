// The system prompt is asynchronous. A false return from the initial request
// says nothing about the user's eventual choice in System Settings.
enum LabelAccess: Equatable {
    case off, requesting, enabled, denied

    var checked: Bool { self == .enabled || self == .requesting }

    mutating func choose(_ value: Bool, request: () -> Bool) {
        if !value { self = .off; return }
        self = request() ? .enabled : .requesting
    }

    mutating func check(trusted: Bool, finished: Bool) {
        switch self {
        case .requesting:
            if trusted { self = .enabled }
            else if finished { self = .denied }
        case .enabled:
            if !trusted { self = .denied }
        case .off, .denied:
            break
        }
    }
}
