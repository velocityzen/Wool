import SparkleUI
import SwiftUI
import WoolKit

@Observable class Wool {
    var lock = LockState()
}

@main
struct WoolApp: App {
    @NSApplicationDelegateAdaptor(WoolAppDelegate.self) var appDelegate
    /// Sparkle's updater. A new version makes the menu bar icon shine, and
    /// its item at the top of the menu opens the release notes.
    @State private var updates = Updates(presentation: .menuBar)

    /// The delegate's lock state. The menu reads it, so the menu changes when
    /// the state changes.
    private var wool: Wool { appDelegate.wool }

    var body: some Scene {
        MenuBarExtra {
            if updates.state != .idle {
                UpdateStatusMenuItem(updates: updates)

                Divider()
            }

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

            CheckForUpdatesButton(updates: updates)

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

    /// The icon is filled while the screen or the keyboard is locked. It
    /// shines while an update waits.
    var menuBarIcon: Image {
        let isLocked = wool.lock.isScreenLocked || wool.lock.isKeyboardLocked
        return updates.menuBarIcon(NSImage(resource: isLocked ? .menuBarIconFill : .menuBarIcon))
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
