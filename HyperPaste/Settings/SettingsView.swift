import SwiftUI
import AppKit
import KeyboardShortcuts

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView()
                    .frame(width: 480, height: 365)
            }
            Tab("Tabs", systemImage: "rectangle.3.group") {
                TabsSettingsView()
                    .frame(width: 480, height: 330)
            }
        }
        .background(SettingsWindowConfigurator())
    }
}

private struct SettingsWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        configureAfterWindowAttachment(for: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configureAfterWindowAttachment(for: nsView)
    }

    private func configureAfterWindowAttachment(for view: NSView) {
        Task { @MainActor in
            await Task.yield()
            view.window?.collectionBehavior.insert(.moveToActiveSpace)
        }
    }
}

private struct GeneralSettingsView: View {
    @State private var startsAtLogin = false
    @State private var pasteStatus: AutoPasterStatus = .denied
    @AppStorage(PanelPositionStore.modeKey) private var panelPositionMode: PanelPositionMode = .default
    @AppStorage(PastePreferences.pasteAutomaticallyKey) private var pastesAutomatically = true

    private let loginItemService = LoginItemService()
    private let autoPaster = AutoPaster()

    var body: some View {
        Form {
            switchRow(
                "Start at login",
                detail: "Launch HyperPaste automatically when you log in.",
                isOn: Binding(
                    get: { startsAtLogin },
                    set: updateStartAtLogin
                )
            )

            LabeledContent {
                Picker("Window position", selection: $panelPositionMode) {
                    Text("Centered").tag(PanelPositionMode.centered)
                    Text("Remember per monitor").tag(PanelPositionMode.perMonitor)
                    Text("Remember per desk setup").tag(PanelPositionMode.perSetup)
                }
                .labelsHidden()
                .fixedSize()
            } label: {
                Text("Window position")
                Text(panelPositionDetail)
            }

            LabeledContent("Activation Shortcut") {
                shortcutRecorder(for: .toggleHistory)
            }

            LabeledContent {
                shortcutRecorder(for: .showPinnedHistory)
            } label: {
                Text("Pinned Items Shortcut")
                Text("Opens HyperPaste with the Pinned tab selected.")
            }

            switchRow(
                "Paste automatically",
                detail: "Paste the chosen item into the app you were using. When off, it’s copied to the clipboard for you to paste.",
                isOn: $pastesAutomatically
            )

            if pastesAutomatically {
                LabeledContent("Paste") {
                    pasteStatusContent
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { refreshStatus() }
        .task {
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) {
                refreshStatus()
            }
        }
    }

    private func switchRow(
        _ title: LocalizedStringKey,
        detail: LocalizedStringKey,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 16)

            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private func shortcutRecorder(for name: KeyboardShortcuts.Name) -> some View {
        KeyboardShortcuts.Recorder(for: name)
            .shortcutValidation { shortcut in
                guard let conflict = name.conflict(with: shortcut) else { return .allow }
                return .disallow(reason: Self.conflictReason(for: conflict))
            }
    }

    private static func conflictReason(for name: KeyboardShortcuts.Name) -> String {
        name == .showPinnedHistory
            ? String(localized: "This shortcut is already used by the Pinned Items Shortcut.")
            : String(localized: "This shortcut is already used by the Activation Shortcut.")
    }

    private var panelPositionDetail: LocalizedStringKey {
        switch panelPositionMode {
        case .centered:
            "Opens centered on the screen with the pointer."
        case .perMonitor:
            "Opens on the screen with the pointer, where you last moved it on that screen."
        case .perSetup:
            "Remembers a separate spot for each combination of connected monitors."
        }
    }

    @ViewBuilder
    private var pasteStatusContent: some View {
        switch pasteStatus {
        case .granted:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Paste from HyperPaste is enabled")
                    .foregroundStyle(.secondary)
            }
        case .denied:
            VStack(alignment: .trailing, spacing: 4) {
                Button("Open System Settings…") {
                    autoPaster.openAccessibilitySettings()
                }
                Text("Allow HyperPaste in Accessibility to paste selected history items automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private func updateStartAtLogin(_ enabled: Bool) {
        startsAtLogin = enabled
        if loginItemService.setEnabled(enabled) {
            refreshStatus()
        } else {
            startsAtLogin = loginItemService.isEnabled
        }
    }

    private func refreshStatus() {
        startsAtLogin = loginItemService.isEnabled
        pasteStatus = autoPaster.status
    }
}

private struct TabsSettingsView: View {
    @AppStorage(HistoryFilterOrder.userDefaultsKey) private var storedOrder = ""

    private var movableFilters: [HistoryFilter] {
        HistoryFilterOrder.movableFilters(from: storedOrder)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Drag to reorder the tabs in the history panel. All always comes first.")
                .font(.callout)
                .foregroundStyle(.secondary)

            List {
                ForEach(movableFilters, id: \.self) { filter in
                    HStack(spacing: 10) {
                        Image(systemName: filter.systemImage)
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                        Text(filter.titleKey)
                        Spacer()
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 4)
                }
                .onMove(perform: move)
            }
            .listStyle(.bordered(alternatesRowBackgrounds: false))
            .scrollDisabled(true)

            HStack {
                Spacer()
                Button("Restore Default Order") {
                    storedOrder = ""
                }
                .disabled(storedOrder.isEmpty)
            }
        }
        .padding(20)
    }

    private func move(from source: IndexSet, to destination: Int) {
        var filters = movableFilters
        filters.move(fromOffsets: source, toOffset: destination)
        storedOrder = HistoryFilterOrder.storedValue(for: filters)
    }
}

#Preview {
    SettingsView()
}
