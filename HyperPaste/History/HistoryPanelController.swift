import AppKit
import SwiftUI
import SwiftData

@MainActor
final class HistoryPanelController: NSObject {
    private let store: ClipboardStore
    private let autoPaster: AutoPaster
    private let onboardingPresenter: AutoPasteOnboardingPresenter
    private var panel: NSPanel?
    private var deleteKeyMonitor: Any?
    private var activationObserver: Any?
    private var lastExternalApplication: NSRunningApplication?
    private var previousApplication: NSRunningApplication?
    /// System uptime of the last time a press in the menu bar took key
    /// status from the panel and hid it.
    private var menuBarPressDismissalUptime: TimeInterval?
    private let positionStore: PanelPositionStore
    private let pastePreferences: PastePreferences
    /// True while the app moves the panel itself, so only the user's own
    /// moves are remembered.
    private var isPositioningPanel = false

    private static let panelSize = NSSize(width: 600, height: 600)

    init(
        store: ClipboardStore,
        autoPaster: AutoPaster,
        onboardingPresenter: AutoPasteOnboardingPresenter,
        positionStore: PanelPositionStore = PanelPositionStore(),
        pastePreferences: PastePreferences = PastePreferences()
    ) {
        self.store = store
        self.positionStore = positionStore
        self.pastePreferences = pastePreferences
        self.autoPaster = autoPaster
        self.onboardingPresenter = onboardingPresenter
        super.init()
        observeApplicationActivation()
    }

    deinit {
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
        }
        if let deleteKeyMonitor {
            NSEvent.removeMonitor(deleteKeyMonitor)
        }
    }

    func show(filter: HistoryFilter = .all) {
        try? store.pruneUnavailableFileItems()
        let panel = self.panel ?? makePanel()
        self.panel = panel
        previousApplication = Self.currentExternalFrontmostApplication() ?? lastExternalApplication

        let host = HistoryHostingController(
            rootView: HistoryView(
                attachmentStore: store.attachmentStore,
                initialFilter: filter,
                onDismiss: { [weak self] in self?.dismiss() },
                onCommit: { [weak self] in self?.commitAndDismiss() },
                onRequestDeleteItem: { [weak self] item in
                    self?.presentDeleteConfirmation(for: item)
                },
                onRequestDeleteItems: { [weak self] items in
                    self?.presentDeleteConfirmation(for: items)
                },
                onRequestTogglePin: { [weak self] item in
                    self?.togglePinned(for: item)
                }
            )
            .modelContainer(store.container)
        )
        isPositioningPanel = true
        panel.contentViewController = host
        panel.setFrame(NSRect(origin: panel.frame.origin, size: Self.panelSize), display: false)
        position(panel: panel)
        isPositioningPanel = false

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        installDeleteKeyMonitorIfNeeded()
    }

    func dismiss() {
        panel?.orderOut(nil)
    }

    /// Toggles the panel from the status item.
    ///
    /// The status item is hosted out of process: pressing it deactivates the
    /// app first, so `windowDidResignKey` hides the panel, and only then is
    /// the click replayed into the app (tens of milliseconds later, with a
    /// fresh timestamp). By the time this runs the panel already looks
    /// hidden; without this check the click would reopen it.
    func toggle() {
        if let panel, panel.isVisible {
            dismiss()
            return
        }
        if let dismissedAt = menuBarPressDismissalUptime {
            menuBarPressDismissalUptime = nil
            if ProcessInfo.processInfo.systemUptime - dismissedAt < Self.menuBarPressToggleWindow {
                return
            }
        }
        show()
    }

    private static let menuBarPressToggleWindow: TimeInterval = 0.5

    private func commitAndDismiss() {
        let target = previousApplication
        previousApplication = nil
        dismiss()

        switch PasteHandoff.resolve(
            pastesAutomatically: pastePreferences.pastesAutomatically,
            accessStatus: autoPaster.status
        ) {
        case .paste:
            Task { [autoPaster] in
                await autoPaster.handOffAndPaste(to: target)
            }
        case .requestAccess:
            autoPaster.requestAccessibilityAccess()
            target?.activate(options: [])
            onboardingPresenter.presentIfNeeded(autoPaster: autoPaster)
        case .returnToApp:
            target?.activate(options: [])
        }
    }

    private func installDeleteKeyMonitorIfNeeded() {
        guard deleteKeyMonitor == nil else { return }
        deleteKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let panel = self?.panel else { return event }
            let sheet = panel.attachedSheet
            guard event.window === panel || event.window === sheet else {
                return event
            }

            if Self.tabKeyCodes.contains(event.keyCode),
               event.modifierFlags.contains(.control),
               event.modifierFlags.intersection(Self.controlTabIgnoredModifierFlags).isEmpty {
                let command: HistoryPanelKeyCommand = event.modifierFlags.contains(.shift)
                    ? .selectPreviousFilter
                    : .selectNextFilter
                command.post(from: panel)
                return nil
            }

            if let sheet {
                if Self.returnKeyCodes.contains(event.keyCode),
                   Self.performDeleteButton(in: sheet) {
                    return nil
                }
                return event
            }

            if event.keyCode == Self.sKeyCode,
               Self.isCommandOnly(event.modifierFlags) {
                HistoryPanelKeyCommand.togglePin.post(from: panel)
                return nil
            }

            guard event.modifierFlags.intersection(Self.commandModifierFlags).isEmpty else { return event }

            if Self.deleteKeyCodes.contains(event.keyCode) {
                if let textEditor = panel.firstResponder as? NSText,
                   !textEditor.string.isEmpty {
                    return event
                }
                HistoryPanelKeyCommand.delete.post(from: panel)
                return nil
            }

            guard let command = HistoryPanelKeyCommand(keyCode: event.keyCode) else { return event }
            if command.isTextEditingNavigation, Self.isEditingText(in: panel) {
                return event
            }
            command.post(
                from: panel,
                extendsSelection: event.modifierFlags.contains(.shift)
            )
            return nil
        }
    }

    private static let deleteKeyCodes: Set<UInt16> = [51, 117]
    private static let returnKeyCodes: Set<UInt16> = [36, 76]
    private static let tabKeyCodes: Set<UInt16> = [48]
    private static let sKeyCode: UInt16 = 1
    private static let commandModifierFlags: NSEvent.ModifierFlags = [.command, .option, .control]
    private static let controlTabIgnoredModifierFlags: NSEvent.ModifierFlags = [.command, .option]

    private func observeApplicationActivation() {
        guard activationObserver == nil else { return }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier
            else { return }
            Task { @MainActor [weak self] in
                self?.lastExternalApplication = app
            }
        }
    }

    private static func isCommandOnly(_ flags: NSEvent.ModifierFlags) -> Bool {
        flags.contains(.command)
            && flags.intersection([.shift, .option, .control]).isEmpty
    }

    private static func isEditingText(in panel: NSPanel) -> Bool {
        if panel.firstResponder is NSText { return true }
        if let textInput = panel.firstResponder as? NSTextInputClient,
           textInput.hasMarkedText() {
            return true
        }
        return false
    }

    private static func performDeleteButton(in window: NSWindow) -> Bool {
        guard let button = deleteButton(in: window.contentView) else { return false }
        button.performClick(nil)
        return true
    }

    private static func deleteButton(in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton,
           button.title == String(localized: "Delete") {
            return button
        }
        for subview in view.subviews {
            if let button = deleteButton(in: subview) {
                return button
            }
        }
        return nil
    }

    private static func currentExternalFrontmostApplication() -> NSRunningApplication? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier
        else {
            return nil
        }
        return app
    }

    func requestClearHistory() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Clear history?")
        alert.informativeText = String(localized: "This will remove all unpinned clipboard items. Pinned items will be kept.")
        let clearButton = alert.addButton(withTitle: String(localized: "Clear"))
        clearButton.hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))

        if let panel, panel.isVisible {
            alert.beginSheetModal(for: panel) { [weak self] response in
                guard response == .alertFirstButtonReturn else { return }
                try? self?.store.clearUnpinned()
            }
            return
        }

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }
        try? store.clearUnpinned()
    }

    private func togglePinned(for item: ClipboardItem) {
        try? store.setPinned(item, pinned: item.pinnedAt == nil)
    }

    private func presentDeleteConfirmation(for item: ClipboardItem) {
        presentDeleteConfirmation(for: [item])
    }

    private func presentDeleteConfirmation(for items: [ClipboardItem]) {
        guard let panel, !items.isEmpty else { return }
        let alert = NSAlert()
        if items.count == 1 {
            alert.messageText = String(localized: "Delete item?")
            alert.informativeText = String(localized: "This will remove this item from your clipboard history.")
        } else {
            alert.messageText = String(localized: "Delete items?")
            alert.informativeText = String(localized: "This will remove the selected items from your clipboard history.")
        }
        let deleteButton = alert.addButton(withTitle: String(localized: "Delete"))
        deleteButton.hasDestructiveAction = true
        deleteButton.keyEquivalent = "\r"
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: panel) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            for item in items {
                ThumbnailCache.shared.evict(id: item.id)
            }
            try? self?.store.delete(items)
        }
    }

    // MARK: - Panel construction

    private func makePanel() -> NSPanel {
        let contentRect = NSRect(origin: .zero, size: Self.panelSize)
        let panel = HistoryPanel(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.becomesKeyOnlyIfNeeded = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        return panel
    }

    private func position(panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let pointerScreen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main
        if let origin = positionStore.restoredOrigin(
            panelSize: panel.frame.size,
            displays: NSScreen.screens.map(\.panelDisplay),
            pointerDisplay: pointerScreen?.panelDisplay
        ) {
            panel.setFrameOrigin(origin)
        } else {
            positionCentered(panel: panel, on: pointerScreen)
        }
    }

    private func positionCentered(panel: NSPanel, on screen: NSScreen?) {
        guard let visible = screen?.visibleFrame else { return }
        let panelSize = panel.frame.size
        let origin = NSPoint(
            x: visible.midX - panelSize.width / 2,
            y: visible.midY - panelSize.height / 2
        )
        panel.setFrameOrigin(origin)
    }
}

extension HistoryPanelController: NSWindowDelegate {
    func windowDidMove(_ notification: Notification) {
        guard !isPositioningPanel, let panel, panel.isVisible else { return }
        positionStore.save(
            panelFrame: panel.frame,
            displays: NSScreen.screens.map(\.panelDisplay)
        )
    }

    func windowDidResignKey(_ notification: Notification) {
        if panel?.attachedSheet != nil { return }
        guard panel?.isVisible == true else { return }
        menuBarPressDismissalUptime = Self.isPressingInMenuBar()
            ? ProcessInfo.processInfo.systemUptime
            : nil
        dismiss()
    }
}

extension HistoryPanelController {
    /// Whether the left mouse button is down inside a screen's menu bar.
    fileprivate static func isPressingInMenuBar() -> Bool {
        guard NSEvent.pressedMouseButtons & 1 != 0 else { return false }
        let location = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: {
            NSMouseInRect(location, $0.frame, false)
        }) else { return false }
        let menuBarHeight = max(
            screen.frame.maxY - screen.visibleFrame.maxY,
            NSStatusBar.system.thickness
        )
        return location.y >= screen.frame.maxY - menuBarHeight
    }
}

private final class HistoryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

extension Notification.Name {
    static let historyPanelKeyCommand = Notification.Name("HyperPaste.historyPanelKeyCommand")
}

enum HistoryPanelKeyCommand: String {
    case moveUp
    case moveDown
    case selectPreviousFilter
    case selectNextFilter
    case commit
    case escape
    case delete
    case togglePin

    private static let userInfoKey = "command"
    private static let extendsSelectionUserInfoKey = "extendsSelection"

    init?(keyCode: UInt16) {
        switch keyCode {
        case 126:
            self = .moveUp
        case 125:
            self = .moveDown
        case 123:
            self = .selectPreviousFilter
        case 124:
            self = .selectNextFilter
        case 36, 76:
            self = .commit
        case 53:
            self = .escape
        default:
            return nil
        }
    }

    init?(notification: Notification) {
        guard let rawValue = notification.userInfo?[Self.userInfoKey] as? String else { return nil }
        self.init(rawValue: rawValue)
    }

    var isTextEditingNavigation: Bool {
        switch self {
        case .selectPreviousFilter, .selectNextFilter:
            return true
        case .moveUp, .moveDown, .commit, .escape, .delete, .togglePin:
            return false
        }
    }

    static func extendsSelection(_ notification: Notification) -> Bool {
        notification.userInfo?[Self.extendsSelectionUserInfoKey] as? Bool == true
    }

    func post(from panel: NSPanel, extendsSelection: Bool = false) {
        NotificationCenter.default.post(
            name: .historyPanelKeyCommand,
            object: panel,
            userInfo: [
                Self.userInfoKey: rawValue,
                Self.extendsSelectionUserInfoKey: extendsSelection
            ]
        )
    }
}

private final class HistoryHostingController<Content: View>: NSHostingController<Content> {
    override func loadView() {
        view = FirstMouseHostingView(rootView: rootView)
    }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        focusRingType = .none
    }

    @MainActor @preconcurrency required dynamic init?(coder: NSCoder) {
        super.init(coder: coder)
        focusRingType = .none
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
