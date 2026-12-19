import Foundation
import Testing
@testable import HyperPaste

@MainActor
@Suite("Update check")
struct UpdateCheckTests {
    @Test("Check for Updates opens the latest GitHub release page")
    func latestReleaseURL() {
        let url = MenuBarMenuContent.latestReleaseURL

        #expect(url.absoluteString == "https://github.com/thequietmind/hyperpaste/releases/latest")
        #expect(url.query == nil)
    }
}
