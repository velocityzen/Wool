import SwiftUI
import WoolKit

@Observable class Wool {
    var lock = LockState()
}

@main
struct WoolApp: App {
    @NSApplicationDelegateAdaptor(WoolAppDelegate.self) var appDelegate
    @State private var updater = Updater()

    /// The delegate's lock state. The menu reads it, so the menu changes when
    /// the state changes.
    private var wool: Wool { appDelegate.wool }

    var body: some Scene {
        MenuBarExtra {
            Button(action: toggleScreenAndKeyboardLock) {
                Label(
                    "\(getLockLabel(wool.lock.isScreenLocked)) Screen & Keyboard",
                    systemImage: "lock"
                )
                .labelStyle(.titleAndIcon)
            }
            .keyboardShortcut("S")
            .disabled(!wool.lock.hasPermission)

            Button(action: toggleKeyboardLock) {
                Label(
                    "\(getLockLabel(wool.lock.isKeyboardLocked)) Keyboard",
                    systemImage: "keyboard"
                )
                .labelStyle(.titleAndIcon)
            }
            .keyboardShortcut("K")
            .disabled(!wool.lock.hasPermission)

            Divider()

            if !wool.lock.hasPermission {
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
        if wool.lock.isScreenLocked || wool.lock.isKeyboardLocked {
            return Image(.menuBarIconFill)
        }

        return Image(.menuBarIcon)
    }

    func getLockLabel(_ isLocked: Bool) -> String {
        return isLocked ? "Unlock" : "Lock"
    }

    func toggleScreenAndKeyboardLock() {
        appDelegate.perform(.screenAndKeyboard(nil))
    }

    func toggleKeyboardLock() {
        appDelegate.perform(.keyboard(nil))
    }

    func openAccessibilitySettings() {
        openSystemSettings(.privacyAccessibility)
        appDelegate.waitForAccessibilityPermission()
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }
}
