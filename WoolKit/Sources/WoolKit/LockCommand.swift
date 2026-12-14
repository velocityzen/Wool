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
            let command = Self.parse(host: host, path: rest[pathStart...])
        else { return nil }

        self = command
    }

    /// The command that a link's decoded host and its path give, or `nil` if
    /// they give no command. The host selects the case, and the path gives
    /// its state: no state, which toggles, or `on` or `off`. The path is still
    /// percent-encoded, so an encoded slash is part of a state, not a
    /// separator.
    private static func parse(host: String, path: Substring) -> LockCommand? {
        let command: (Bool?) -> LockCommand
        switch host {
            case "toggle-lock":
                command = LockCommand.screenAndKeyboard
            case "toggle-keyboard-lock":
                command = LockCommand.keyboard
            default:
                return nil
        }

        if path.isEmpty || path == "/" {
            return command(nil)
        }

        var spelling = path.dropFirst()
        if spelling.hasSuffix("/") {
            spelling = spelling.dropLast()
        }

        guard !spelling.contains("/"), let word = decodedWord(spelling) else {
            return nil
        }

        switch word {
            case "on", "true", "yes", "1":
                return command(true)
            case "off", "false", "no", "0":
                return command(false)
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
