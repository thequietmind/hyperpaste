import Foundation
import Testing
@testable import HyperPaste

@Suite("PastePreferences")
struct PastePreferencesTests {
    @Test("pasting automatically is on by default")
    func onByDefault() {
        #expect(PastePreferences(defaults: makeIsolatedDefaults()).pastesAutomatically)
    }

    @Test("the setting can be turned off")
    func canBeTurnedOff() {
        let defaults = makeIsolatedDefaults()
        defaults.set(false, forKey: PastePreferences.pasteAutomaticallyKey)
        #expect(!PastePreferences(defaults: defaults).pastesAutomatically)
    }

    @Test("with access granted, the item is pasted")
    func pastesWhenGranted() {
        #expect(PasteHandoff.resolve(pastesAutomatically: true, accessStatus: .granted) == .paste)
    }

    @Test("without access, Accessibility access is requested")
    func requestsAccessWhenDenied() {
        #expect(PasteHandoff.resolve(pastesAutomatically: true, accessStatus: .denied) == .requestAccess)
    }

    @Test("with the setting off, nothing is pasted or requested")
    func returnsOnlyWhenOff() {
        #expect(PasteHandoff.resolve(pastesAutomatically: false, accessStatus: .granted) == .returnToApp)
        #expect(PasteHandoff.resolve(pastesAutomatically: false, accessStatus: .denied) == .returnToApp)
    }

    private func makeIsolatedDefaults() -> UserDefaults {
        let suite = "PastePreferencesTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}
