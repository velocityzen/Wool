import CoreGraphics

/// What the event tap does with an event it gets. The tap is on only while
/// the keyboard is locked.
public enum KeyEventDecision: Equatable, Sendable {
    /// The event goes on to the apps.
    case pass
    /// The event is dropped.
    case drop
    /// The event is dropped, and Wool unlocks the screen and the keyboard.
    case dropAndUnlock
    /// macOS turned the tap off. The event goes on, and Wool turns the tap on
    /// again if the keyboard is still locked.
    case passAndReenableTap
}

/// The rules of Wool's event tap. The tap gets key presses, system-defined
/// events and the events that tell it that macOS turned it off.
public enum KeyEventPolicy {
    /// The raw `CGEventType` of a system-defined event, `NX_SYSDEFINED`.
    /// `CGEventType` has no case for it. Media keys send these events.
    public static let systemDefinedEventType: UInt32 = 14

    /// The subtype of a system-defined event from a media key, such as play,
    /// volume or brightness: `NX_SUBTYPE_AUX_CONTROL_BUTTONS`.
    public static let auxControlButtonsSubtype: Int16 = 8

    /// The virtual key code of the S key on an ANSI keyboard.
    public static let keyCodeS: Int64 = 0x01

    /// Decides what happens to one event:
    ///
    /// - When macOS turned the tap off, the event passes and the tap goes on again.
    /// - Every key press is dropped. Command-Shift-S, with or without other
    ///   modifiers, also unlocks.
    /// - A system-defined event from a media key is dropped. Other
    ///   system-defined events pass.
    /// - Every other event passes.
    ///
    /// The key code and the flags are read only for a key press, and the
    /// subtype only for a system-defined event, each at most once. Reading the
    /// subtype makes an `NSEvent`, so other events make no object.
    public static func decide(
        type: UInt32,
        keyCode: @autoclosure () -> Int64,
        flags: @autoclosure () -> CGEventFlags,
        subtype: @autoclosure () -> Int16?
    ) -> KeyEventDecision {
        switch type {
            case CGEventType.tapDisabledByTimeout.rawValue,
                CGEventType.tapDisabledByUserInput.rawValue:
                return .passAndReenableTap

            case CGEventType.keyDown.rawValue:
                guard keyCode() == keyCodeS else { return .drop }
                let flags = flags()
                if flags.contains(.maskCommand) && flags.contains(.maskShift) {
                    return .dropAndUnlock
                }
                return .drop

            case systemDefinedEventType:
                return subtype() == auxControlButtonsSubtype ? .drop : .pass

            default:
                return .pass
        }
    }
}
