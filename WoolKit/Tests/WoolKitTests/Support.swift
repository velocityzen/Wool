import CoreGraphics
import Foundation
import HegelTesting
import WoolKit

// MARK: - Deep links

/// The two hosts of the README's deep links, and the command each one makes.
let documentedHosts: [(host: String, command: @Sendable (Bool?) -> LockCommand)] = [
    ("toggle-lock", { .screenAndKeyboard($0) }),
    ("toggle-keyboard-lock", { .keyboard($0) }),
]

/// The README's spellings of a state.
let documentedStates: [(spelling: String, state: Bool)] = [
    ("on", true), ("off", false),
    ("true", true), ("false", false),
    ("yes", true), ("no", false),
    ("1", true), ("0", false),
]

extension Gen where Value == String {
    /// `text` with each letter in upper or lower case.
    static func anyCase(_ text: String) -> Gen<String> {
        Gen<[Bool]>.array(of: .bool(), count: text.count...text.count).map { upper in
            String(Swift.zip(text, upper).map { $1 ? Character($0.uppercased()) : $0 })
        }
    }

    /// `text` with some of its characters percent-encoded. The URL means the
    /// same thing, so a parser must give the same answer.
    static func someEncoded(_ text: String) -> Gen<String> {
        let encode = Gen<[Bool]>.array(of: .bool(probability: 0.2), count: text.count...text.count)
        return encode.map { encode in
            Swift.zip(text, encode).map { character, encode in
                guard encode else { return String(character) }
                return String(character).utf8.map { String(format: "%%%02X", $0) }.joined()
            }.joined()
        }
    }

    /// Text that can stand in a URL's host or path segment as it is: letters,
    /// digits, `-`, `.`, `_` and `~`. Empty text is allowed.
    static var urlWord: Gen<String> {
        .string(
            of: .characters(
                "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
            ),
            count: 0...12
        )
    }
}

// MARK: - Key events

/// Event types: the ones the tap asks for, a few it does not, and any other
/// `UInt32`. The tap gets only its own types, but the policy must not depend
/// on that.
let eventTypes: Gen<UInt32> = .oneOf(
    .element(of: [
        CGEventType.keyDown.rawValue,
        14,
        CGEventType.tapDisabledByTimeout.rawValue,
        CGEventType.tapDisabledByUserInput.rawValue,
        CGEventType.keyUp.rawValue,
        CGEventType.flagsChanged.rawValue,
        CGEventType.null.rawValue,
    ]),
    .integer(in: 0...40),
    .integer()
)

// The menus below spell the documented values, 0x01 for S, 14 for a
// system-defined event and 8 for a media key, instead of reading WoolKit's
// constants, so that a wrong constant cannot hide from the tests.

/// Key codes: S, which is 0x01, often, its neighbors, the codes a keyboard
/// sends, and any `Int64`, because the field is one.
let keyCodes: Gen<Int64> = .oneOf(
    .just(0x01),
    .element(of: [0, 2, 0x7F, -1, 0x101]),
    .integer(in: 0...127),
    .integer()
)

/// Modifier flags as a keyboard sets them: Command and Shift often, alone
/// and together, with or without other modifiers, and any other bits that a
/// device can set.
let eventFlags: Gen<CGEventFlags> = Hegel.zip(
    Gen<CGEventFlags>.element(of: [
        [.maskCommand, .maskShift], [], [.maskCommand], [.maskShift],
    ]),
    Gen<[CGEventFlags]>.array(
        of: .element(of: [
            CGEventFlags.maskCommand, .maskShift, .maskAlternate, .maskControl,
            .maskAlphaShift, .maskSecondaryFn, .maskNumericPad, .maskHelp,
            .maskNonCoalesced,
        ]),
        count: 0...4
    ),
    Gen<UInt64>.oneOf(.just(0), .integer())
).map { chord, masks, extra in
    masks.reduce(CGEventFlags(rawValue: extra).union(chord)) { $0.union($1) }
}

/// Subtypes of a system-defined event: the media keys' one often, its neighbors,
/// any other `Int16`, and none, when `NSEvent` cannot read the event.
let eventSubtypes: Gen<Int16?> = .optional(
    .oneOf(
        .just(8),
        .element(of: [7, 9, 0, -1]),
        .integer()
    )
)

/// Counts how often the policy reads each field of an event.
final class FieldReads {
    var keyCode = 0
    var flags = 0
    var subtype = 0

    func keyCode(_ value: Int64) -> Int64 {
        keyCode += 1
        return value
    }

    func flags(_ value: CGEventFlags) -> CGEventFlags {
        flags += 1
        return value
    }

    func subtype(_ value: Int16?) -> Int16? {
        subtype += 1
        return value
    }
}

// MARK: - Lock devices

/// A model of the app delegate's event tap and lock window. Wool can make
/// the tap only while it is trusted, and it makes the tap once. A test can
/// make the next attempt to turn the tap on fail, which the real tap never
/// does once it exists, but `LockDevices` allows.
final class FakeDevices: LockDevices {
    /// Whether macOS trusts Wool in Privacy & Security > Accessibility.
    var isTrusted: Bool
    /// Whether the next `lockKeyboard` fails, whatever else is so.
    var failsNextLock = false
    private(set) var tapExists = false
    private(set) var isTapOn = false
    private(set) var isWindowShown = false
    /// How many times `LockState` called the devices.
    private(set) var calls = 0
    /// How many times `LockState` showed the window. The real delegate makes
    /// a new window each time, on the screen with the pointer.
    private(set) var windowShows = 0

    init(isTrusted: Bool) {
        self.isTrusted = isTrusted
    }

    /// Whether the next `lockKeyboard` will turn the tap on.
    var nextLockWorks: Bool {
        !failsNextLock && (tapExists || isTrusted)
    }

    /// A copy that a check can change without changing this one.
    func copy() -> FakeDevices {
        let copy = FakeDevices(isTrusted: isTrusted)
        copy.failsNextLock = failsNextLock
        copy.tapExists = tapExists
        copy.isTapOn = isTapOn
        copy.isWindowShown = isWindowShown
        copy.calls = calls
        copy.windowShows = windowShows
        return copy
    }

    /// Makes the tap, off, as the permission wait does once Wool is trusted.
    func makeTap() -> Bool {
        if !tapExists {
            guard isTrusted else { return false }
            tapExists = true
        }
        return true
    }

    /// macOS turns the tap off, after a slow callback or some user input.
    func turnTapOff() {
        isTapOn = false
    }

    func lockKeyboard() -> Bool {
        calls += 1
        if failsNextLock {
            failsNextLock = false
            isTapOn = false
            return false
        }
        guard makeTap() else { return false }
        isTapOn = true
        return true
    }

    func unlockKeyboard() {
        calls += 1
        isTapOn = false
    }

    func showLockWindow() {
        calls += 1
        windowShows += 1
        isWindowShown = true
    }

    func hideLockWindow() {
        calls += 1
        isWindowShown = false
    }
}

/// Every command: the menu's two toggles, and the six deep links.
let lockCommands: Gen<LockCommand> = .element(of: [
    .screenAndKeyboard(nil), .screenAndKeyboard(true), .screenAndKeyboard(false),
    .keyboard(nil), .keyboard(true), .keyboard(false),
])
