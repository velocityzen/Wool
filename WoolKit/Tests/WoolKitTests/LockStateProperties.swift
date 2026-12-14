import CoreGraphics
import HegelTesting
import Testing
import WoolKit

/// Wool's lock state with a model of its devices, driven by everything that
/// can change them: commands from the menu and deep links, the unlock
/// shortcut, the permission, a tap that fails to go on, and macOS turning the
/// tap off.
struct Lock {
    var state: LockState
    let devices: FakeDevices
}

/// Whether a command locks or unlocks, from the state before it.
private func locks(_ command: LockCommand, from state: LockState) -> Bool {
    switch command {
        case .screenAndKeyboard(let lock): lock ?? !state.isScreenLocked
        case .keyboard(let lock): lock ?? !state.isKeyboardLocked
    }
}

let lockMachine = StateMachine<Lock>()
    // The meaning of each command, checked right after it runs.
    .rule("command", weight: 4) { lock, tc in
        let command = try tc.draw(lockCommands, named: "command")
        let before = lock.state
        let lockWorks = before.isKeyboardLocked || lock.devices.nextLockWorks
        let callsBefore = lock.devices.calls
        lock.state.perform(command, with: lock.devices)

        guard locks(command, from: before) else {
            try tc.event("unlocked")
            if before.isScreenLocked && command == .keyboard(false) {
                try tc.event("unlocked the keyboard under a screen lock")
            }
            if !before.hasPermission && (before.isScreenLocked || before.isKeyboardLocked) {
                try tc.event("unlocked without permission")
            }
            #expect(!lock.state.isScreenLocked)
            #expect(!lock.state.isKeyboardLocked)
            #expect(lock.state.hasPermission == before.hasPermission)
            if !before.isScreenLocked && !before.isKeyboardLocked {
                #expect(lock.devices.calls == callsBefore)
            }
            return
        }

        guard before.hasPermission else {
            try tc.event("lock without permission")
            #expect(lock.state == before)
            #expect(lock.devices.calls == callsBefore)
            return
        }

        guard lockWorks else {
            try tc.event("the tap did not go on")
            #expect(lock.state == LockState(hasPermission: false))
            return
        }

        switch command {
            case .screenAndKeyboard:
                try tc.event("locked the screen")
                #expect(lock.state.isScreenLocked)
                #expect(lock.state.isKeyboardLocked)
            case .keyboard:
                try tc.event("locked the keyboard")
                #expect(lock.state.isKeyboardLocked)
                #expect(lock.state.isScreenLocked == before.isScreenLocked)
        }
        #expect(lock.state.hasPermission)
    }
    // A command with a state, done again, changes nothing and calls no
    // device: `wool://toggle-lock/on` twice shows the window once.
    .rule("the same command twice", weight: 2) { lock, tc in
        let state = try tc.draw(.bool(), named: "state")
        let command = try tc.draw(
            .element(of: [LockCommand.screenAndKeyboard(state), .keyboard(state)]),
            named: "command"
        )
        lock.state.perform(command, with: lock.devices)
        let once = lock.state
        let callsOnce = lock.devices.calls
        if lock.devices.isWindowShown { try tc.event("repeated a screen lock") }
        lock.state.perform(command, with: lock.devices)
        #expect(lock.state == once)
        #expect(lock.devices.calls == callsOnce)
    }
    // Command-Shift-S, which only an event tap that is on can see.
    .rule("press Command-Shift-S") { lock, tc in
        try tc.assume(lock.devices.isTapOn)
        let decision = KeyEventPolicy.decide(
            type: CGEventType.keyDown.rawValue,
            keyCode: 0x01,
            flags: [.maskCommand, .maskShift],
            subtype: nil
        )
        #expect(decision == .dropAndUnlock)
        lock.state.perform(.screenAndKeyboard(false), with: lock.devices)
        try tc.event("unlocked with the shortcut")
        #expect(!lock.state.isScreenLocked)
        #expect(!lock.state.isKeyboardLocked)
    }
    // The user turns Wool on in Privacy & Security > Accessibility. Wool
    // does not know it until its permission wait looks.
    .rule("trust Wool") { lock, _ in
        lock.devices.isTrusted = true
    }
    // The permission wait: once Wool is trusted, it makes the tap and has
    // the permission.
    .rule("the permission wait looks") { lock, _ in
        if lock.devices.isTrusted && lock.devices.makeTap() {
            lock.state.hasPermission = true
        }
    }
    // The user takes Wool out of Accessibility. A tap that exists goes on
    // working; Wool cannot make a new one.
    .rule("distrust Wool", weight: 0.5) { lock, _ in
        lock.devices.isTrusted = false
    }
    // `hasPermission` is public, so the app could clear it at any time.
    .rule("forget the permission", weight: 0.5) { lock, _ in
        lock.state.hasPermission = false
    }
    .rule("the tap will not go on", weight: 0.5) { lock, _ in
        lock.devices.failsNextLock = true
    }
    .rule("macOS turns the tap off") { lock, tc in
        try tc.assume(lock.devices.isTapOn)
        let decision = KeyEventPolicy.decide(
            type: CGEventType.tapDisabledByTimeout.rawValue,
            keyCode: 0,
            flags: [],
            subtype: nil
        )
        #expect(decision == .passAndReenableTap)
        let reenables = lock.devices.nextLockWorks
        lock.devices.turnTapOff()
        lock.state.tapTurnedOff(with: lock.devices)
        if reenables {
            try tc.event("tap back on")
        } else {
            try tc.event("tap stayed off")
            #expect(lock.state == LockState(hasPermission: false))
        }
    }
    // The tap is on exactly while the keyboard is locked.
    .invariant("tap follows the keyboard lock", everyStep: true) { lock, _ in
        #expect(lock.devices.isTapOn == lock.state.isKeyboardLocked)
    }
    // The window shows exactly while the screen is locked.
    .invariant("window follows the screen lock", everyStep: true) { lock, _ in
        #expect(lock.devices.isWindowShown == lock.state.isScreenLocked)
    }
    .invariant("a screen lock locks the keyboard", everyStep: true) { lock, _ in
        if lock.state.isScreenLocked {
            #expect(lock.state.isKeyboardLocked)
        }
    }
    // Command-Shift-S always gets the user out: while anything is locked, the
    // tap is on to see it, and it unlocks everything, with or without
    // permission.
    .invariant("the shortcut always unlocks", everyStep: true) { lock, _ in
        guard lock.state.isScreenLocked || lock.state.isKeyboardLocked else { return }
        #expect(lock.devices.isTapOn)
        var state = lock.state
        let devices = lock.devices.copy()
        state.perform(.screenAndKeyboard(false), with: devices)
        #expect(!state.isScreenLocked)
        #expect(!state.isKeyboardLocked)
        #expect(!devices.isTapOn)
        #expect(!devices.isWindowShown)
    }

/// Failures that Hegel and the review found, kept as plain tests: a state
/// machine cannot take explicit examples.
struct LockStateRegressions {
    /// `wool://toggle-lock`, then `wool://toggle-keyboard-lock`, used to leave
    /// the lock window up with the tap off, so Command-Shift-S could not
    /// unlock the screen.
    @Test
    func unlockingTheKeyboardUnlocksALockedScreen() {
        let devices = FakeDevices(isTrusted: true)
        var state = LockState(hasPermission: true)
        state.perform(.screenAndKeyboard(nil), with: devices)
        state.perform(.keyboard(nil), with: devices)

        #expect(!state.isScreenLocked)
        #expect(!state.isKeyboardLocked)
        #expect(!devices.isWindowShown)
        #expect(!devices.isTapOn)
    }

    /// A tap that did not go on again used to keep the lock and drop the
    /// permission, and then every unlock did nothing.
    @Test
    func aTapThatStaysOffReleasesEverything() {
        let devices = FakeDevices(isTrusted: true)
        var state = LockState(hasPermission: true)
        state.perform(.screenAndKeyboard(true), with: devices)
        devices.failsNextLock = true
        devices.turnTapOff()
        state.tapTurnedOff(with: devices)

        #expect(state == LockState(hasPermission: false))
        #expect(!devices.isTapOn)
        #expect(!devices.isWindowShown)
    }
}

@Suite(.hegel)
struct LockStateProperties {
    /// Under any sequence of commands, shortcuts, permission changes, failing
    /// taps and taps that macOS turns off, each command does what the README
    /// says, the tap and the window follow the state, and Command-Shift-S
    /// always unlocks.
    @Test
    func lockStateKeepsItsPromises() throws {
        try property(
            reaching: [
                "locked the screen", "locked the keyboard", "unlocked",
                "unlocked the keyboard under a screen lock", "unlocked with the shortcut",
                "lock without permission", "the tap did not go on", "tap back on",
                "repeated a screen lock",
            ],
            reachingAfter: [
                "unlocked without permission": 500,
                "tap stayed off": 500,
            ]
        ) { tc in
            let trusted = try tc.draw(.bool(), named: "trustedAtLaunch")
            let devices = FakeDevices(isTrusted: trusted)
            // At launch, Wool has the permission if it is trusted, and makes
            // the tap only at the first lock.
            _ = try lockMachine.run(
                tc,
                from: Lock(state: LockState(hasPermission: trusted), devices: devices)
            )
        }
    }
}
