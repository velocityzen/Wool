import Carbon.HIToolbox
import CoreGraphics
import IOKit.hidsystem
import HegelTesting
import Testing
import WoolKit

@Suite(.hegel)
struct KeyEventPolicyProperties {
    /// When macOS turns the tap off, the event passes and the tap goes on
    /// again, and the policy reads no field of the event.
    @Test
    func tapTurnedOffReenablesTheTap() throws {
        try property { tc in
            let type = try tc.draw(
                .element(of: [
                    CGEventType.tapDisabledByTimeout.rawValue,
                    CGEventType.tapDisabledByUserInput.rawValue,
                ]),
                named: "type"
            )
            let keyCode = try tc.draw(keyCodes, named: "keyCode")
            let flags = try tc.draw(eventFlags, named: "flags")
            let subtype = try tc.draw(eventSubtypes, named: "subtype")

            let reads = FieldReads()
            let decision = KeyEventPolicy.decide(
                type: type,
                keyCode: reads.keyCode(keyCode),
                flags: reads.flags(flags),
                subtype: reads.subtype(subtype)
            )
            #expect(decision == .passAndReenableTap)
            #expect(reads.keyCode == 0)
            #expect(reads.flags == 0)
            #expect(reads.subtype == 0)
        }
    }

    /// While the keyboard is locked, no key press reaches an app.
    @Test
    func everyKeyPressIsDropped() throws {
        try property(reaching: ["unlocks", "drops"]) { tc in
            let keyCode = try tc.draw(keyCodes, named: "keyCode")
            let flags = try tc.draw(eventFlags, named: "flags")
            let subtype = try tc.draw(eventSubtypes, named: "subtype")

            let decision = KeyEventPolicy.decide(
                type: CGEventType.keyDown.rawValue,
                keyCode: keyCode,
                flags: flags,
                subtype: subtype
            )
            switch decision {
                case .drop:
                    try tc.event("drops")
                case .dropAndUnlock:
                    try tc.event("unlocks")
                case .pass, .passAndReenableTap:
                    Issue.record("a key press got through: \(decision)")
            }
        }
    }

    /// A key press unlocks exactly when it is S with Command and Shift held,
    /// whatever other modifiers are held too.
    @Test
    func onlyCommandShiftSUnlocks() throws {
        let reaching = ["S with Command and Shift", "S without both", "other key"]
        try property(reaching: reaching) { tc in
            let keyCode = try tc.draw(keyCodes, named: "keyCode")
            let flags = try tc.draw(eventFlags, named: "flags")

            let decision = KeyEventPolicy.decide(
                type: CGEventType.keyDown.rawValue,
                keyCode: keyCode,
                flags: flags,
                subtype: nil
            )
            let isS = keyCode == 0x01
            let hasCommandAndShift =
                flags.rawValue & CGEventFlags.maskCommand.rawValue != 0
                && flags.rawValue & CGEventFlags.maskShift.rawValue != 0
            if isS && hasCommandAndShift {
                try tc.event("S with Command and Shift")
                #expect(decision == .dropAndUnlock)
            } else {
                try tc.event(isS ? "S without both" : "other key")
                #expect(decision == .drop)
            }
        }
    }

    /// Holding more modifiers never stops Command-Shift-S from unlocking, and
    /// never makes another key press unlock.
    @Test
    func moreModifiersChangeNothing() throws {
        try property(reaching: ["unlocks"]) { tc in
            // S more often than `keyCodes` draws it: the claim is about S.
            let keyCode = try tc.draw(.oneOf(.just(0x01), keyCodes), named: "keyCode")
            let flags = try tc.draw(eventFlags, named: "flags")
            let more = try tc.draw(eventFlags, named: "more")

            let decision = KeyEventPolicy.decide(
                type: CGEventType.keyDown.rawValue,
                keyCode: keyCode,
                flags: flags,
                subtype: nil
            )
            let withMore = KeyEventPolicy.decide(
                type: CGEventType.keyDown.rawValue,
                keyCode: keyCode,
                flags: flags.union(more),
                subtype: nil
            )
            if decision == .dropAndUnlock {
                try tc.event("unlocks")
                #expect(withMore == .dropAndUnlock)
            }
            if keyCode != 0x01 {
                #expect(withMore == .drop)
            }
        }
    }

    /// A media key is dropped, and every other system-defined event passes.
    @Test
    func mediaKeysAreDropped() throws {
        try property(reaching: ["media key", "other subtype", "no subtype"]) { tc in
            let subtype = try tc.draw(eventSubtypes, named: "subtype")
            let keyCode = try tc.draw(keyCodes, named: "keyCode")
            let flags = try tc.draw(eventFlags, named: "flags")

            let decision = KeyEventPolicy.decide(
                type: 14,
                keyCode: keyCode,
                flags: flags,
                subtype: subtype
            )
            switch subtype {
                case 8:
                    try tc.event("media key")
                    #expect(decision == .drop)
                case nil:
                    try tc.event("no subtype")
                    #expect(decision == .pass)
                default:
                    try tc.event("other subtype")
                    #expect(decision == .pass)
            }
        }
    }

    /// An event of any other type passes, and the policy reads no field of it.
    @Test
    func otherEventsPass() throws {
        try property { tc in
            let type = try tc.draw(eventTypes, named: "type")
            try tc.assume(
                ![
                    CGEventType.keyDown.rawValue, 14,
                    CGEventType.tapDisabledByTimeout.rawValue,
                    CGEventType.tapDisabledByUserInput.rawValue,
                ].contains(type)
            )
            let keyCode = try tc.draw(keyCodes, named: "keyCode")
            let flags = try tc.draw(eventFlags, named: "flags")
            let subtype = try tc.draw(eventSubtypes, named: "subtype")

            let reads = FieldReads()
            let decision = KeyEventPolicy.decide(
                type: type,
                keyCode: reads.keyCode(keyCode),
                flags: reads.flags(flags),
                subtype: reads.subtype(subtype)
            )
            #expect(decision == .pass)
            #expect(reads.keyCode == 0)
            #expect(reads.flags == 0)
            #expect(reads.subtype == 0)
        }
    }

    /// The policy reads the key code and the flags only for a key press, and
    /// the subtype only for a system-defined event, each at most once. Reading
    /// the subtype makes an `NSEvent`, so a key press makes no object.
    @Test
    func readsOnlyTheFieldsItNeeds() throws {
        try property(reaching: ["key press", "system-defined"]) { tc in
            let type = try tc.draw(eventTypes, named: "type")
            let keyCode = try tc.draw(keyCodes, named: "keyCode")
            let flags = try tc.draw(eventFlags, named: "flags")
            let subtype = try tc.draw(eventSubtypes, named: "subtype")

            let reads = FieldReads()
            _ = KeyEventPolicy.decide(
                type: type,
                keyCode: reads.keyCode(keyCode),
                flags: reads.flags(flags),
                subtype: reads.subtype(subtype)
            )
            #expect(reads.keyCode <= 1)
            #expect(reads.flags <= 1)
            #expect(reads.subtype <= 1)
            if type == CGEventType.keyDown.rawValue {
                try tc.event("key press")
                #expect(reads.subtype == 0)
            } else {
                #expect(reads.keyCode == 0)
                #expect(reads.flags == 0)
            }
            if type == 14 {
                try tc.event("system-defined")
            } else {
                #expect(reads.subtype == 0)
            }
        }
    }
}

/// WoolKit's constants against the SDK headers that define them.
struct KeyEventPolicyConstants {
    /// `NX_SYSDEFINED`, from IOKit's IOLLEvent.h.
    @Test
    func systemDefinedEventType() {
        #expect(KeyEventPolicy.systemDefinedEventType == UInt32(NX_SYSDEFINED))
        // CGEventType has no case for it, and none of the cases the policy
        // names has its value.
        let named: [CGEventType] = [.keyDown, .tapDisabledByTimeout, .tapDisabledByUserInput]
        #expect(!named.map(\.rawValue).contains(KeyEventPolicy.systemDefinedEventType))
    }

    /// `NX_SUBTYPE_AUX_CONTROL_BUTTONS`, from IOKit's IOLLEvent.h.
    @Test
    func mediaKeySubtype() {
        #expect(KeyEventPolicy.auxControlButtonsSubtype == Int16(NX_SUBTYPE_AUX_CONTROL_BUTTONS))
    }

    /// `kVK_ANSI_S`, from Carbon's Events.h.
    @Test
    func keyCodeS() {
        #expect(KeyEventPolicy.keyCodeS == Int64(kVK_ANSI_S))
    }
}
