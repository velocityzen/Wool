import AppKit
import ApplicationServices
import SwiftUI
import WoolKit

@MainActor
class WoolAppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var eventTap: CFMachPort?
    var runLoopSource: CFRunLoopSource?
    private var permissionWait: Task<Void, Never>?

    var hasApplicationDidFinishLaunching: Bool = false
    var pendingDeepLink: URL?

    /// The lock state that the menu shows. The delegate owns it, because
    /// SwiftUI makes the delegate once, before the menu, and the delegate
    /// needs it at launch.
    let wool = Wool()

    func application(_ application: NSApplication, open urls: [URL]) {
        if !hasApplicationDidFinishLaunching {
            pendingDeepLink = urls.first
            return
        }

        for url in urls {
            handleDeepLink(url)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hasApplicationDidFinishLaunching = true

        // If Wool is not trusted, macOS asks the user to trust it, and Wool
        // waits. So the lock items turn on when the user allows Wool in
        // System Settings, with no click in Wool's menu.
        isAccessibilityTrusted(prompt: true)
        if !takePermission() {
            waitForAccessibilityPermission()
        }

        if let pendingDeepLink {
            handleDeepLink(pendingDeepLink)
            self.pendingDeepLink = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func handleDeepLink(_ url: URL) {
        guard let command = LockCommand(deepLink: url) else { return }
        perform(command)
    }

    /// Does a command from the menu, a deep link or the unlock shortcut.
    func perform(_ command: LockCommand) {
        // A copy, so that nothing reads `wool.lock` while it changes.
        var lock = wool.lock
        lock.perform(command, with: self)
        wool.lock = lock
    }

    /// After macOS turns the tap off, it goes back on while the keyboard is locked.
    func reenableEventTapIfLocked() {
        var lock = wool.lock
        lock.tapTurnedOff(with: self)
        wool.lock = lock
    }

    /// Makes the lock window on the screen with the pointer, which
    /// `ScreenChoice` picks: for a lock from the menu, the screen where the
    /// user clicked.
    private func createLockWindow() {
        let screens = NSScreen.screens
        guard
            let index = ScreenChoice.index(
                for: NSEvent.mouseLocation,
                in: screens.map(\.frame)
            )
        else { return }
        let screen = screens[index]

        // The frame is in global screen coordinates, so the window takes no
        // `screen:`. With one, AppKit reads the frame from that screen's
        // corner, and the window of a screen away from (0, 0) is on no screen.
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isOpaque = true
        window.level = .mainMenu + 1
        window.title = "Lock for \(screen.localizedName)"
        window.isReleasedWhenClosed = false

        window.contentView = NSHostingView(
            rootView: LockScreenView(screenName: screen.localizedName)
        )
        window.orderFront(nil)

        self.window = window
    }

    /// Wool's event tap drops key presses, and only a process that the user
    /// trusts in Privacy & Security > Accessibility can make such a tap.
    /// Input Monitoring is not enough: it allows only taps that listen.
    @discardableResult
    private func isAccessibilityTrusted(prompt: Bool) -> Bool {
        // The value of kAXTrustedCheckOptionPrompt. Swift 6 imports that
        // constant as a mutable global var and refuses to read it.
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Waits for the user to trust Wool in Privacy & Security > Accessibility,
    /// and makes the event tap then. One wait at a time: a new one ends the one
    /// before, and a wait ends when the tap exists.
    func waitForAccessibilityPermission(interval: Duration = .seconds(2)) {
        permissionWait?.cancel()
        permissionWait = Task { [weak self] in
            while !Task.isCancelled {
                if let self, self.takePermission() {
                    self.permissionWait = nil
                    return
                }

                try? await Task.sleep(for: interval)
            }
        }
    }

    /// True once Wool is trusted and has its event tap.
    private func takePermission() -> Bool {
        guard AXIsProcessTrusted(), eventTap != nil || makeEventTap() != nil else {
            return false
        }

        wool.lock.hasPermission = true
        return true
    }

    /// Makes the event tap, off, on the main run loop. Wool makes it once and
    /// turns it on and off for each lock.
    private func makeEventTap() -> CFMachPort? {
        let eventMask =
            (1 << CGEventType.keyDown.rawValue)
            | (1 << KeyEventPolicy.systemDefinedEventType)

        // The delegate lives as long as the app, so the tap does not retain it.
        guard
            let eventTap = CGEvent.tapCreate(
                tap: .cghidEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: CGEventMask(eventMask),
                callback: eventTapCallback,
                userInfo: Unmanaged.passUnretained(self).toOpaque()
            )
        else {
            print("Failed to create event tap. Wool needs Accessibility permission.")
            return nil
        }

        CGEvent.tapEnable(tap: eventTap, enable: false)
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)

        self.eventTap = eventTap
        runLoopSource = source

        return eventTap
    }

    private func destroyEventTap() {
        permissionWait?.cancel()
        permissionWait = nil

        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        if let eventTap {
            CFMachPortInvalidate(eventTap)
        }

        runLoopSource = nil
        eventTap = nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        unlockKeyboard()
        destroyEventTap()
    }
}

/// The event tap and the lock window, which `LockState` turns on and off.
/// None of these reads or changes `wool.lock`.
extension WoolAppDelegate: @MainActor LockDevices {
    func lockKeyboard() -> Bool {
        guard let eventTap = eventTap ?? makeEventTap() else { return false }
        CGEvent.tapEnable(tap: eventTap, enable: true)
        return true
    }

    func unlockKeyboard() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
    }

    /// Each lock makes a new window, on the screen with the pointer at that
    /// moment. A window from an earlier lock stays on the screen of that lock.
    func showLockWindow() {
        window?.close()
        createLockWindow()
    }

    func hideLockWindow() {
        window?.close()
        window = nil
    }
}

/// Applies `KeyEventPolicy` to each event the tap gets. The tap's run loop
/// source is on the main run loop, so this runs on the main thread.
private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    let decision = KeyEventPolicy.decide(
        type: type.rawValue,
        keyCode: event.getIntegerValueField(.keyboardEventKeycode),
        flags: event.flags,
        subtype: NSEvent(cgEvent: event)?.subtype.rawValue
    )

    switch decision {
        case .pass:
            return Unmanaged.passUnretained(event)

        case .drop:
            return nil

        case .dropAndUnlock:
            if let userInfo {
                let delegate = Unmanaged<WoolAppDelegate>.fromOpaque(userInfo)
                    .takeUnretainedValue()

                Task { @MainActor in
                    delegate.perform(.screenAndKeyboard(false))
                }
            }
            return nil

        case .passAndReenableTap:
            // macOS turns the tap off when a callback is too slow, or after some
            // user input.
            if let userInfo {
                let delegate = Unmanaged<WoolAppDelegate>.fromOpaque(userInfo)
                    .takeUnretainedValue()

                MainActor.assumeIsolated {
                    delegate.reenableEventTapIfLocked()
                }
            }
            return Unmanaged.passUnretained(event)
    }
}
