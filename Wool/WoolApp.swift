import SwiftUI

@Observable class Wool {
    var isScreenLockEnabled: Bool = false
    var isKeyboardLockEnabled: Bool = false
    var hasPermission: Bool = false
}

@main
struct WoolApp: App {
    @NSApplicationDelegateAdaptor(WoolAppDelegate.self) var appDelegate
    @State private var wool: Wool = .init()
    @State private var updater = Updater()

    init() {
        appDelegate.wool = wool
    }

    var body: some Scene {
        MenuBarExtra {
            Button(action: toggleScreenAndKeyboardLock) {
                Label(
                    "\(getLockLabel(wool.isScreenLockEnabled)) Screen & Keyboard",
                    systemImage: "lock"
                )
                .labelStyle(.titleAndIcon)
            }
            .keyboardShortcut("S")
            .disabled(!wool.hasPermission)

            Button(action: toggleKeyboardLock) {
                Label(
                    "\(getLockLabel(wool.isKeyboardLockEnabled)) Keyboard",
                    systemImage: "keyboard"
                )
                .labelStyle(.titleAndIcon)
            }
            .keyboardShortcut("K")
            .disabled(!wool.hasPermission)

            Divider()

            if !wool.hasPermission {
                Button(action: openAccessibilitySettings) {
                    Label(
                        "Open Security & Privacy > Accessibility > Keyboard",
                        systemImage: "exclamationmark.triangle"
                    )
                    .labelStyle(.titleAndIcon)
                }

                Divider()
            }

            Button("Check for Updates…", action: updater.checkForUpdates)
                .disabled(!updater.canCheckForUpdates)

            Divider()

            Button("Quit") {
                quit()
            }
            .keyboardShortcut("Q")
        } label: {
            menuBarIcon
                .accessibilityLabel("Wool")
        }
    }

    var menuBarIcon: Image {
        if wool.isScreenLockEnabled || wool.isKeyboardLockEnabled {
            return Image(.menuBarIconFill)
        }

        return Image(.menuBarIcon)
    }

    func getLockLabel(_ isLocked: Bool) -> String {
        return isLocked ? "Unlock" : "Lock"
    }

    func toggleScreenAndKeyboardLock() {
        appDelegate.toggleScreenAndKeyboardLock()
    }

    func toggleKeyboardLock() {
        appDelegate.toggleKeyboardLock()
    }

    func openAccessibilitySettings() {
        openSystemSettings(.privacyAccessibility)
        appDelegate.waitForAccessibilityPermission()
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }
}
