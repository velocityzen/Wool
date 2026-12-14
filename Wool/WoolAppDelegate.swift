import AppKit
import ApplicationServices
import SwiftUI

let ansiKeyCodeS: CGKeyCode = 0x01

// CGEventType has no case for system-defined events; raw value 14 = NX_SYSDEFINED.
// Used by media keys (play/pause, next, prev, volume, brightness, etc.).
let systemDefinedEventType: UInt32 = 14
let systemDefinedSubtypeAuxKey: Int16 = 8

@MainActor
class WoolAppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var eventTap: CFMachPort?
    var runLoopSource: CFRunLoopSource?
    private var permissionWait: Task<Void, Never>?

    var hasApplicationDidFinishLaunching: Bool = false
    var pendingDeepLink: URL?

    weak var wool: Wool?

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

        guard let wool else { return }
        wool.hasPermission = isAccessibilityTrusted(prompt: true)

        if let pendingDeepLink {
            handleDeepLink(pendingDeepLink)
            self.pendingDeepLink = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func handleDeepLink(_ url: URL) {
        switch url.host {
        case "toggle-lock":
            toggleScreenAndKeyboardLock(pathToBool(url.path))

        case "toggle-keyboard-lock":
            toggleKeyboardLock(pathToBool(url.path))

        default:
            return
        }
    }

    func toggleScreenAndKeyboardLock(_ state: Bool? = nil) {
        guard let wool else { return }

        if !wool.hasPermission {
            return
        }

        let state = state ?? !wool.isScreenLockEnabled

        if state {
            toggleKeyboardLock(true)

            // toggle keyboard can trigger permissions
            if !wool.hasPermission {
                return
            }

            showLockScreenWindow()
        } else {
            toggleKeyboardLock(false)
            hideLockScreenWindow()
        }

        wool.isScreenLockEnabled = state
    }

    func toggleKeyboardLock(_ state: Bool? = nil) {
        guard let wool else { return }

        if !wool.hasPermission {
            return
        }

        let state = state ?? !wool.isKeyboardLockEnabled

        if state {
            if !lockKeyboard() {
                return
            }
        } else {
            unlockKeyboard()
        }

        wool.isKeyboardLockEnabled = state
    }

    private func showLockScreenWindow() {
        if let window {
            window.makeKeyAndOrderFront(self)
            window.toggleFullScreen(self)
        } else {
            createLockWindow()
        }
    }

    private func hideLockScreenWindow() {
        if let window {
            window.close()
        }
    }

    private func createLockWindow() {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.frame

        let window = NSWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: NSScreen.main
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

    private func lockKeyboard() -> Bool {
        guard let eventTap = eventTap ?? makeEventTap() else { return false }
        CGEvent.tapEnable(tap: eventTap, enable: true)
        return true
    }

    private func unlockKeyboard() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
    }

    /// After macOS turns the tap off, it goes back on while the keyboard is locked.
    func reenableEventTapIfLocked() {
        guard let eventTap, wool?.isKeyboardLockEnabled == true else { return }
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    /// Wool's event tap drops key presses, and only a process that the user
    /// trusts in Privacy & Security > Accessibility can make such a tap.
    /// Input Monitoring is not enough: it allows only taps that listen.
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
        guard AXIsProcessTrusted() else { return false }
        return eventTap != nil || makeEventTap() != nil
    }

    /// Makes the event tap, off, on the main run loop. Wool makes it once and
    /// turns it on and off for each lock.
    private func makeEventTap() -> CFMachPort? {
        let eventMask =
            (1 << CGEventType.keyDown.rawValue)
            | (1 << systemDefinedEventType)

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
            wool?.hasPermission = false
            return nil
        }

        CGEvent.tapEnable(tap: eventTap, enable: false)
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)

        self.eventTap = eventTap
        runLoopSource = source
        wool?.hasPermission = true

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

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    // macOS turns the tap off when a callback is too slow, or after some user
    // input, and sends one of these. The tap's run loop source is on the main
    // run loop, so this runs on the main thread.
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let userInfo {
            let delegate = Unmanaged<WoolAppDelegate>.fromOpaque(userInfo)
                .takeUnretainedValue()

            MainActor.assumeIsolated {
                delegate.reenableEventTapIfLocked()
            }
        }
        return Unmanaged.passUnretained(event)
    }

    if type.rawValue == systemDefinedEventType {
        if NSEvent(cgEvent: event)?.subtype.rawValue == systemDefinedSubtypeAuxKey {
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    if type != .keyDown {
        return Unmanaged.passUnretained(event)
    }

    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let isCommand = event.flags.contains(.maskCommand)
    let isShift = event.flags.contains(.maskShift)

    if keyCode == ansiKeyCodeS && isCommand && isShift {
        if let userInfo {
            let delegate = Unmanaged<WoolAppDelegate>.fromOpaque(userInfo)
                .takeUnretainedValue()

            Task { @MainActor in
                delegate.toggleScreenAndKeyboardLock(false)
            }
        }
    }

    return nil
}

func pathToBool(_ path: String?) -> Bool? {
    guard let path else {
        return nil
    }

    switch path.replacingOccurrences(of: "/", with: "").lowercased() {
    case "true", "yes", "on", "1":
        return true

    case "false", "no", "off", "0":
        return false

    default:
        return nil
    }
}
