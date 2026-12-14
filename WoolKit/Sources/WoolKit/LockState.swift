/// The parts of macOS that a lock changes. The app delegate is the real one:
/// its event tap and its lock window.
public protocol LockDevices: AnyObject {
    /// Turns the event tap on, and makes it first if there is none. Returns
    /// false if the tap is not on: Wool cannot make it without Accessibility
    /// permission.
    func lockKeyboard() -> Bool
    /// Turns the event tap off.
    func unlockKeyboard()
    /// Shows the window that covers the screen.
    func showLockWindow()
    /// Hides the window that covers the screen.
    func hideLockWindow()
}

/// What is locked, and whether Wool has the permission it needs to lock.
public struct LockState: Equatable, Sendable {
    public var isScreenLocked: Bool
    public var isKeyboardLocked: Bool
    /// True when Wool is trusted in Privacy & Security > Accessibility. Until
    /// then, no command locks.
    public var hasPermission: Bool

    public init(
        isScreenLocked: Bool = false,
        isKeyboardLocked: Bool = false,
        hasPermission: Bool = false
    ) {
        self.isScreenLocked = isScreenLocked
        self.isKeyboardLocked = isKeyboardLocked
        self.hasPermission = hasPermission
    }

    /// Does a command, with the devices that it changes.
    ///
    /// - A screen lock always locks the keyboard too, because only the event
    ///   tap sees Command-Shift-S while the lock window covers the menu bar.
    ///   So a command that unlocks the keyboard also unlocks the screen.
    /// - An unlock always works, with or without permission. When nothing is
    ///   locked, it does nothing.
    /// - Without permission, a lock does nothing.
    /// - If the event tap does not go on, Wool unlocks everything and has no
    ///   permission.
    /// - A command that asks for what is already so calls no device.
    public mutating func perform(_ command: LockCommand, with devices: some LockDevices) {
        switch command {
            case .screenAndKeyboard(let state):
                if state ?? !isScreenLocked {
                    lockScreen(with: devices)
                } else {
                    unlock(with: devices)
                }

            case .keyboard(let state):
                if state ?? !isKeyboardLocked {
                    lockKeyboard(with: devices)
                } else {
                    unlock(with: devices)
                }
        }
    }

    /// macOS turned the event tap off. While the keyboard is locked, the tap
    /// goes on again. If it does not, Wool unlocks everything and has no
    /// permission, as `perform(_:with:)` does.
    public mutating func tapTurnedOff(with devices: some LockDevices) {
        guard isKeyboardLocked else { return }
        if !devices.lockKeyboard() {
            fail(with: devices)
        }
    }

    private mutating func lockScreen(with devices: some LockDevices) {
        guard lockKeyboard(with: devices), !isScreenLocked else { return }
        devices.showLockWindow()
        isScreenLocked = true
    }

    @discardableResult
    private mutating func lockKeyboard(with devices: some LockDevices) -> Bool {
        guard hasPermission else { return false }
        guard !isKeyboardLocked else { return true }
        guard devices.lockKeyboard() else {
            fail(with: devices)
            return false
        }
        isKeyboardLocked = true
        return true
    }

    private mutating func unlock(with devices: some LockDevices) {
        if isKeyboardLocked {
            devices.unlockKeyboard()
            isKeyboardLocked = false
        }
        if isScreenLocked {
            devices.hideLockWindow()
            isScreenLocked = false
        }
    }

    private mutating func fail(with devices: some LockDevices) {
        unlock(with: devices)
        hasPermission = false
    }
}
