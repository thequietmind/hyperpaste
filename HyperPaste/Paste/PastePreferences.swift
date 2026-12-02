import Foundation

/// Whether choosing an item pastes it for you or only puts it on the
/// clipboard. Paste automatically is on by default.
struct PastePreferences {
    static let pasteAutomaticallyKey = "pasteAutomatically"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var pastesAutomatically: Bool {
        defaults.object(forKey: Self.pasteAutomaticallyKey) as? Bool ?? true
    }
}

/// What happens after the chosen item is on the clipboard and the panel
/// has closed.
enum PasteHandoff: Equatable {
    /// Switch back to the previous app and paste into it.
    case paste
    /// Switch back, and ask for the Accessibility access pasting needs.
    case requestAccess
    /// Switch back and leave the item on the clipboard for the user.
    case returnToApp

    static func resolve(pastesAutomatically: Bool, accessStatus: AutoPasterStatus) -> PasteHandoff {
        guard pastesAutomatically else { return .returnToApp }
        return accessStatus == .granted ? .paste : .requestAccess
    }
}
