import AppKit
import Foundation
import Testing
@testable import HyperPaste

@Suite("PanelPositionStore")
struct PanelPositionStoreTests {
    private let panelSize = NSSize(width: 600, height: 600)

    // Home desk: three identical monitors side by side.
    private let left = PanelDisplay(id: "LEFT", visibleFrame: NSRect(x: -2560, y: 0, width: 2560, height: 1410))
    private let middle = PanelDisplay(id: "MIDDLE", visibleFrame: NSRect(x: 0, y: 0, width: 2560, height: 1410))
    private let right = PanelDisplay(id: "RIGHT", visibleFrame: NSRect(x: 2560, y: 0, width: 2560, height: 1410))
    // Other desk: a laptop with one external monitor.
    private let laptop = PanelDisplay(id: "LAPTOP", visibleFrame: NSRect(x: 0, y: 0, width: 1512, height: 920))
    private let deskMonitor = PanelDisplay(id: "DESK", visibleFrame: NSRect(x: 1512, y: 0, width: 2560, height: 1410))

    private var home: [PanelDisplay] { [left, middle, right] }
    private var otherDesk: [PanelDisplay] { [laptop, deskMonitor] }

    @Test("remembering per monitor is the default")
    func defaultMode() {
        #expect(PanelPositionStore(defaults: makeIsolatedDefaults()).mode == .perMonitor)
    }

    @Test("a monitor with no saved spot centers the panel")
    func nothingSaved() {
        let store = PanelPositionStore(defaults: makeIsolatedDefaults())
        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: middle) == nil)
    }

    @Test("per monitor: reopens at the spot saved on the monitor with the pointer")
    func perMonitorRestoresSpotOnPointerMonitor() {
        let store = PanelPositionStore(defaults: makeIsolatedDefaults())
        store.save(panelFrame: frame(x: -1460, y: 515), displays: home)
        store.save(panelFrame: frame(x: 300, y: 100), displays: home)

        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: left) == NSPoint(x: -1460, y: 515))
        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: middle) == NSPoint(x: 300, y: 100))
        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: right) == nil)
    }

    @Test("per monitor: a spot survives the monitors being rearranged")
    func perMonitorSurvivesRearranging() {
        let store = PanelPositionStore(defaults: makeIsolatedDefaults())
        store.save(panelFrame: frame(x: -1460, y: 515), displays: home)

        // The left monitor is moved to the far right of the arrangement.
        let moved = PanelDisplay(id: "LEFT", visibleFrame: NSRect(x: 5120, y: 0, width: 2560, height: 1410))

        let origin = store.restoredOrigin(panelSize: panelSize, displays: [middle, right, moved], pointerDisplay: moved)

        #expect(origin == NSPoint(x: 5120 + 1100, y: 515))
    }

    @Test("per desk setup: each combination of monitors keeps its own spot")
    func perSetupKeepsSeparateSpots() {
        let defaults = makeIsolatedDefaults()
        defaults.set(PanelPositionMode.perSetup.rawValue, forKey: PanelPositionStore.modeKey)
        let store = PanelPositionStore(defaults: defaults)

        store.save(panelFrame: frame(x: 3000, y: 200), displays: home)
        store.save(panelFrame: frame(x: 100, y: 100), displays: otherDesk)

        // The pointer's monitor does not matter in this mode.
        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: left) == NSPoint(x: 3000, y: 200))
        #expect(store.restoredOrigin(panelSize: panelSize, displays: otherDesk, pointerDisplay: deskMonitor) == NSPoint(x: 100, y: 100))
        #expect(store.restoredOrigin(panelSize: panelSize, displays: [laptop], pointerDisplay: laptop) == nil)
    }

    @Test("centered: moves are not saved and the panel is always centered")
    func centeredIgnoresPosition() {
        let defaults = makeIsolatedDefaults()
        defaults.set(PanelPositionMode.centered.rawValue, forKey: PanelPositionStore.modeKey)
        let store = PanelPositionStore(defaults: defaults)

        store.save(panelFrame: frame(x: 300, y: 100), displays: home)
        defaults.set(PanelPositionMode.perMonitor.rawValue, forKey: PanelPositionStore.modeKey)

        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: middle) == nil)
    }

    @Test("a spot is saved against the monitor holding most of the panel")
    func savesAgainstMostlyContainingMonitor() {
        let store = PanelPositionStore(defaults: makeIsolatedDefaults())
        // 400pt on the middle monitor, 200pt on the right one.
        store.save(panelFrame: frame(x: 2160, y: 100), displays: home)

        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: middle) == NSPoint(x: 1960, y: 100))
        #expect(store.restoredOrigin(panelSize: panelSize, displays: home, pointerDisplay: right) == nil)
    }

    @Test("a spot that no longer fits is pulled fully onto its monitor")
    func clampsOntoSmallerMonitor() {
        let store = PanelPositionStore(defaults: makeIsolatedDefaults())
        store.save(panelFrame: frame(x: 1500, y: 700), displays: [middle])

        // Same monitor, now at a lower resolution.
        let smaller = PanelDisplay(id: "MIDDLE", visibleFrame: NSRect(x: 0, y: 0, width: 1512, height: 920))

        #expect(store.restoredOrigin(panelSize: panelSize, displays: [smaller], pointerDisplay: smaller) == NSPoint(x: 912, y: 320))
    }

    private func frame(x: CGFloat, y: CGFloat) -> NSRect {
        NSRect(origin: NSPoint(x: x, y: y), size: panelSize)
    }

    private func makeIsolatedDefaults() -> UserDefaults {
        let suite = "PanelPositionStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}
