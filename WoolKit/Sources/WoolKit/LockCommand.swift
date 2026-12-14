import Foundation

/// A request to lock or unlock, from the menu, a deep link or the unlock shortcut.
public enum LockCommand: Equatable, Sendable {
    /// Locks or unlocks the screen and the keyboard. With `nil`, it unlocks
    /// them if the screen is locked, and locks them if not.
    case screenAndKeyboard(Bool?)
    /// Locks or unlocks the keyboard. With `nil`, it unlocks the keyboard if
    /// it is locked, and locks it if not.
    case keyboard(Bool?)
}

extension LockCommand {
    /// The command of a deep link, from the table in the README:
    /// `wool://toggle-lock` and `wool://toggle-keyboard-lock`, with no state,
    /// which toggles, or with the state `on` or `off`, as in
    /// `wool://toggle-lock/on`. `true` and `false`, `yes` and `no`, and `1` and
    /// `0` are the same as `on` and `off`.
    ///
    /// The scheme, the host and the state can be in any case of ASCII
    /// letters. Any character of the host and the state can be
    /// percent-encoded, and one slash can follow the host or the state.
    ///
    /// Any other URL is no command. So a link with a state that Wool does not
    /// know does nothing: it does not toggle. Nor does a link with a query, a
    /// fragment, a user, a port, another path, or a host or a state that is
    /// not ASCII once it is decoded.
    public init?(deepLink url: URL) {
        let text = url.absoluteString
        guard let separator = text.range(of: "://"),
            text[..<separator.lowerBound].lowercased() == "wool"
        else { return nil }

        let rest = text[separator.upperBound...]
        guard !rest.contains("?"), !rest.contains("#") else { return nil }

        let pathStart = rest.firstIndex(of: "/") ?? rest.endIndex
        guard let host = Self.decodedWord(rest[..<pathStart]),
            let state = Self.state(path: rest[pathStart...])
        else { return nil }

        switch host {
            case "toggle-lock":
                self = .screenAndKeyboard(state)
            case "toggle-keyboard-lock":
                self = .keyboard(state)
            default:
                return nil
        }
    }

    /// The state that a link's path gives: `.some(nil)` for no state, which
    /// toggles, and `nil` for a path that is no state. The path is still
    /// percent-encoded, so an encoded slash is part of a state, not a
    /// separator.
    private static func state(path: Substring) -> Bool?? {
        if path.isEmpty || path == "/" {
            return .some(nil)
        }

        var spelling = path.dropFirst()
        if spelling.hasSuffix("/") {
            spelling = spelling.dropLast()
        }
        guard !spelling.contains("/"), let word = decodedWord(spelling) else { return nil }

        switch word {
            case "on", "true", "yes", "1":
                return .some(true)
            case "off", "false", "no", "0":
                return .some(false)
            default:
                return nil
        }
    }

    /// Percent-decoded and lowercased text, or `nil` if it does not decode to
    /// ASCII. Lowercasing only ASCII keeps out letters that lowercase to ASCII,
    /// such as the Kelvin sign, which lowercases to `k`.
    private static func decodedWord(_ encoded: Substring) -> String? {
        guard let decoded = String(encoded).removingPercentEncoding,
            decoded.unicodeScalars.allSatisfy(\.isASCII)
        else { return nil }
        return decoded.lowercased()
    }
}
