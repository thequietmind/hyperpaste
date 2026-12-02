import AppKit

/// Where the history panel opens.
enum PanelPositionMode: String, CaseIterable, Identifiable {
    /// Centered on the screen with the pointer.
    case centered
    /// On the screen with the pointer, where it was last moved on that screen.
    case perMonitor
    /// Where it was last moved with the same set of monitors connected.
    case perSetup

    static let `default`: PanelPositionMode = .perMonitor

    var id: Self { self }
}

/// A connected screen, reduced to what positioning needs.
struct PanelDisplay: Equatable {
    /// Stable across reconnects and rearranging (the display's UUID).
    let id: String
    let visibleFrame: NSRect
}

/// Remembers where the history panel was moved to, both per monitor and
/// per desk setup (combination of connected monitors), and works out where
/// it reopens for the chosen `PanelPositionMode`.
///
/// Spots are stored relative to the monitor the panel was on, so they
/// survive monitors being rearranged or reconnected.
struct PanelPositionStore {
    static let modeKey = "panelPositionMode"
    static let perMonitorPlacementsKey = "panelPlacementsPerMonitor"
    static let perSetupPlacementsKey = "panelPlacementsPerSetup"

    private struct Placement: Codable, Equatable {
        let displayID: String
        let offsetX: Double
        let offsetY: Double
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var mode: PanelPositionMode {
        defaults.string(forKey: Self.modeKey).flatMap(PanelPositionMode.init(rawValue:)) ?? .default
    }

    /// Records the panel's position after the user moved it, against the
    /// monitor it mostly sits on and against the current desk setup.
    func save(panelFrame: NSRect, displays: [PanelDisplay]) {
        guard mode != .centered,
              let display = Self.display(mostlyContaining: panelFrame, in: displays)
        else { return }

        let placement = Placement(
            displayID: display.id,
            offsetX: panelFrame.minX - display.visibleFrame.minX,
            offsetY: panelFrame.minY - display.visibleFrame.minY
        )
        update(Self.perMonitorPlacementsKey) { $0[display.id] = placement }
        update(Self.perSetupPlacementsKey) { $0[Self.setupID(for: displays)] = placement }
    }

    /// Where to reopen the panel, or nil to center it on `pointerDisplay`.
    func restoredOrigin(
        panelSize: NSSize,
        displays: [PanelDisplay],
        pointerDisplay: PanelDisplay?
    ) -> NSPoint? {
        let placement: Placement?
        switch mode {
        case .centered:
            return nil
        case .perMonitor:
            guard let pointerDisplay else { return nil }
            placement = placements(Self.perMonitorPlacementsKey)[pointerDisplay.id]
        case .perSetup:
            placement = placements(Self.perSetupPlacementsKey)[Self.setupID(for: displays)]
        }

        guard let placement,
              let display = displays.first(where: { $0.id == placement.displayID })
        else { return nil }

        let screen = display.visibleFrame
        return NSPoint(
            x: Self.clamp(screen.minX + placement.offsetX, screen.minX, screen.maxX - panelSize.width, keepingMax: false),
            // A panel taller than the screen keeps its top edge visible.
            y: Self.clamp(screen.minY + placement.offsetY, screen.minY, screen.maxY - panelSize.height, keepingMax: true)
        )
    }

    // MARK: - Helpers

    private static func setupID(for displays: [PanelDisplay]) -> String {
        displays.map(\.id).sorted().joined(separator: "+")
    }

    private static func display(mostlyContaining frame: NSRect, in displays: [PanelDisplay]) -> PanelDisplay? {
        let best = displays
            .map { ($0, area($0.visibleFrame.intersection(frame))) }
            .max { $0.1 < $1.1 }
        guard let best, best.1 > 0 else { return nil }
        return best.0
    }

    private static func area(_ rect: NSRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat, keepingMax: Bool) -> CGFloat {
        guard lower <= upper else { return keepingMax ? upper : lower }
        return min(max(value, lower), upper)
    }

    private func placements(_ key: String) -> [String: Placement] {
        guard let data = defaults.data(forKey: key),
              let placements = try? JSONDecoder().decode([String: Placement].self, from: data)
        else { return [:] }
        return placements
    }

    private func update(_ key: String, _ change: (inout [String: Placement]) -> Void) {
        var placements = placements(key)
        change(&placements)
        if let data = try? JSONEncoder().encode(placements) {
            defaults.set(data, forKey: key)
        }
    }
}

extension NSScreen {
    var panelDisplay: PanelDisplay {
        PanelDisplay(id: displayIdentifier, visibleFrame: visibleFrame)
    }

    /// The display's UUID, which stays the same across reconnects, so each
    /// physical monitor keeps its own remembered spot.
    private var displayIdentifier: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return localizedName
        }
        let displayID = CGDirectDisplayID(number.uint32Value)
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else {
            return String(displayID)
        }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
