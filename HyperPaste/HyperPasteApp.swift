import SwiftUI
import AppKit

@main
struct HyperPasteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView()
        }
    }
}

struct MenuBarMenuContent: View {
    static let latestReleaseURL = URL(string: "https://github.com/thequietmind/hyperpaste/releases/latest")!

    let appDelegate: AppDelegate

    private var marketingVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    var body: some View {
        Button {
            appDelegate.showHistory()
        } label: {
            Label("Show Clipboard History", systemImage: "clock.arrow.circlepath")
        }

        Divider()

        Button {
            appDelegate.requestClearHistory()
        } label: {
            Label("Clear Clipboard History…", systemImage: "trash")
        }

        Divider()

        SettingsLink {
            Label("Settings…", systemImage: "gearshape")
        }
        .buttonStyle(SettingsActivationButtonStyle(appDelegate: appDelegate))
        .keyboardShortcut(",", modifiers: .command)

        Divider()

        if let marketingVersion {
            Button("Version \(marketingVersion)") {}
                .disabled(true)
        }

        Button {
            NSWorkspace.shared.open(Self.latestReleaseURL)
        } label: {
            Label("Check for Updates…", systemImage: "arrow.down.circle")
        }

        Divider()

        Button {
            NSApp.terminate(nil)
        } label: {
            Label("Quit HyperPaste", systemImage: "power")
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}

private struct SettingsActivationButtonStyle: PrimitiveButtonStyle {
    let appDelegate: AppDelegate

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.trigger()
            appDelegate.bringSettingsWindowForward()
        } label: {
            configuration.label
        }
    }
}
