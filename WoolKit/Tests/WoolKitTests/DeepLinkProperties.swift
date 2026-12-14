import Foundation
import HegelTesting
import Testing
import WoolKit

@Suite(.hegel)
struct DeepLinkProperties {
    /// Every link in the README's table gives its command, in any case, with
    /// any characters percent-encoded, and with or without a slash at the end.
    @Test
    func documentedLinksGiveTheirCommand() throws {
        try property(reaching: ["toggle", "state", "percent-encoded"]) { tc in
            let target = try tc.draw(.element(of: [0, 1]), named: "target")
            let (host, command) = documentedHosts[target]
            let stateIndex = try tc.draw(
                .optional(.int(in: 0..<documentedStates.count)),
                named: "stateIndex"
            )
            let state = stateIndex.map { documentedStates[$0] }

            let scheme = try tc.draw(.anyCase("wool"), named: "scheme")
            let hostCase = try tc.draw(.anyCase(host), named: "host")
            let hostText = try tc.draw(.someEncoded(hostCase), named: "hostText")
            var link = "\(scheme)://\(hostText)"
            if let state {
                let spelling = try tc.draw(.anyCase(state.spelling), named: "spelling")
                let spellingText = try tc.draw(.someEncoded(spelling), named: "spellingText")
                link += "/\(spellingText)"
                try tc.event("state")
                if spellingText.contains("%") { try tc.event("percent-encoded") }
            } else {
                try tc.event("toggle")
            }
            if try tc.draw(.bool(), named: "trailingSlash") {
                link += "/"
            }

            let url = try #require(URL(string: link))
            #expect(LockCommand(deepLink: url) == command(state?.state))
        }
    }

    /// A link with a scheme other than `wool` is no command, whatever its
    /// host and path.
    @Test
    func otherSchemesGiveNoCommand() throws {
        try property { tc in
            let scheme = try tc.draw(
                .oneOf(
                    .element(of: ["http", "https", "file", "woo", "wools", "wool2", "w00l"]),
                    .string(of: .characters("abcdefghijklmnopqrstuvwxyz+-."), count: 1...8)
                ),
                named: "scheme"
            )
            try tc.assume(scheme.lowercased() != "wool" && scheme.first?.isLetter == true)
            let (host, _) = documentedHosts[try tc.draw(.element(of: [0, 1]), named: "target")]
            let path = try tc.draw(.element(of: ["", "/", "/on", "/off"]), named: "path")

            let url = try #require(URL(string: "\(scheme)://\(host)\(path)"))
            #expect(LockCommand(deepLink: url) == nil)
        }
    }

    /// A `wool` link with a host other than the two in the README is no
    /// command.
    @Test
    func otherHostsGiveNoCommand() throws {
        try property { tc in
            let host = try tc.draw(
                .oneOf(
                    .element(of: [
                        "", "toggle", "togglelock", "toggle-lock-", "toggle-screen-lock",
                        "lock", "toggle-keyboard", "toggle-lock.",
                    ]),
                    .urlWord
                ),
                named: "host"
            )
            try tc.assume(!documentedHosts.contains { $0.host == host.lowercased() })
            let path = try tc.draw(.element(of: ["", "/", "/on", "/off"]), named: "path")

            guard let url = URL(string: "wool://\(host)\(path)") else {
                try tc.event("not a URL")
                return
            }
            #expect(LockCommand(deepLink: url) == nil)
        }
    }

    /// A link with a state that the README does not list is no command. It
    /// does not toggle, so a mistyped `off` never locks.
    @Test
    func unknownStatesGiveNoCommand() throws {
        try property(reaching: ["near miss"]) { tc in
            let (host, _) = documentedHosts[try tc.draw(.element(of: [0, 1]), named: "target")]
            let word = try tc.draw(
                .oneOf(
                    .element(of: [
                        "offf", "of", "onn", "o", "2", "-1", "01", "00", "y", "n", "tru",
                        "enable", "lock", "unlock", "on.", "~on",
                    ]),
                    .urlWord
                ),
                named: "word"
            )
            try tc.assume(!word.isEmpty)
            try tc.assume(!documentedStates.contains { $0.spelling == word.lowercased() })
            let lowered = word.lowercased()
            let isNearMiss = documentedStates.contains {
                $0.spelling.hasPrefix(lowered) || lowered.hasPrefix($0.spelling)
            }
            if isNearMiss { try tc.event("near miss") }

            let url = try #require(URL(string: "wool://\(host)/\(word)"))
            #expect(LockCommand(deepLink: url) == nil)
        }
    }

    /// A path of two or more segments is no command, even when the segments
    /// spell a state together, as `/o/n` does, or one of them is a state.
    @Test
    func pathsOfManySegmentsGiveNoCommand() throws {
        try property { tc in
            let (host, _) = documentedHosts[try tc.draw(.element(of: [0, 1]), named: "target")]
            let words = Gen<String>.oneOf(
                .element(of: documentedStates.map(\.spelling) + ["o", "n", "of", "f"]),
                .urlWord.filter { !$0.isEmpty }
            )
            let segments = try tc.draw(.array(of: words, count: 2...5), named: "segments")

            let url = try #require(URL(string: "wool://\(host)/\(segments.joined(separator: "/"))"))
            #expect(LockCommand(deepLink: url) == nil)
        }
    }

    /// A documented link changed in a way that a URL parser could quietly
    /// drop or decode is no command: a query, a fragment, a user, a port,
    /// extra or encoded slashes, dot segments, brackets, a trailing dot, and
    /// letters or bytes that are not ASCII.
    @Test
    func changedLinksGiveNoCommand() throws {
        let changes: [(name: String, change: @Sendable (String, String) -> String)] = [
            ("query", { "wool://\($0)\($1)?off" }),
            ("empty query", { "wool://\($0)\($1)?" }),
            ("fragment", { "wool://\($0)\($1)#off" }),
            ("user", { "wool://user@\($0)\($1)" }),
            ("user and password", { "wool://user:secret@\($0)\($1)" }),
            ("port", { "wool://\($0):99\($1)" }),
            ("empty port", { "wool://\($0):\($1)" }),
            ("brackets", { "wool://[\($0)]\($1)" }),
            ("trailing dot", { "wool://\($0).\($1)" }),
            ("extra slash", { "wool://\($0)/\($1.isEmpty ? "/" : $1)" }),
            ("two slashes after", { "wool://\($0)\($1)//" }),
            ("dot segment", { "wool://\($0)/.\($1)" }),
            ("dot-dot segment", { "wool://\($0)/..\($1)" }),
            ("encoded slash", { "wool://\($0)\($1)%2F" }),
            ("encoded slash alone", { host, _ in "wool://\(host)/%2F" }),
            ("invalid UTF-8", { "wool://\($0)\($1)%FF" }),
            ("invalid UTF-8 alone", { host, _ in "wool://\(host)/%FF" }),
            ("overlong slash", { host, _ in "wool://\(host)/%C0%AF" }),
            (
                "Kelvin sign",
                { host, path in
                    "wool://\(host.replacingOccurrences(of: "k", with: "%E2%84%AA"))\(path)"
                }
            ),
            ("dotted capital I", { host, _ in "wool://\(host)/%C4%B0" }),
            ("fullwidth digit", { host, _ in "wool://\(host)/%EF%BC%91" }),
            ("space", { "wool://\($0)\($1)%20" }),
            ("no slashes", { "wool:\($0)\($1)" }),
            ("one slash", { "wool:/\($0)\($1)" }),
            ("three slashes", { "wool:///\($0)\($1)" }),
        ]
        try property { tc in
            let (host, _) = documentedHosts[try tc.draw(.element(of: [0, 1]), named: "target")]
            let path = try tc.draw(
                .element(of: ["", "/on", "/off", "/1", "/0", "/yes"]),
                named: "path"
            )
            let index = try tc.draw(.int(in: 0..<changes.count), named: "change")
            let change = changes[index]
            tc.note("change: \(change.name)")

            let link = change.change(host, path)
            guard let url = URL(string: link) else {
                try tc.event("not a URL")
                return
            }
            #expect(LockCommand(deepLink: url) == nil, "\(change.name): \(link)")
        }
    }

    /// Any text that `URL` accepts is parsed without a crash. A command comes
    /// only from a `wool` URL with one of the README's hosts and no query or
    /// fragment, and it toggles only when the URL has no path.
    @Test
    func anyURLIsSafeToParse() throws {
        try property(reaching: ["a command", "no command"]) { tc in
            let text = try tc.draw(
                .oneOf(
                    .element(of: [
                        "wool://toggle-lock", "wool://toggle-keyboard-lock/on",
                        "WOOL://Toggle-Lock/Off/",
                    ]),
                    .url,
                    .string(),
                    Gen<String>.string().map { "wool://\($0)" },
                    Gen<String>.string().map { "wool://toggle-lock/\($0)" },
                    Gen<String>.string().map { "wool://toggle-keyboard-lock\($0)" }
                ),
                named: "text"
            )
            guard let url = URL(string: text) else {
                try tc.event("not a URL")
                return
            }

            guard let command = LockCommand(deepLink: url) else {
                try tc.event("no command")
                return
            }
            try tc.event("a command")
            #expect(url.scheme?.lowercased() == "wool")
            switch command {
                case .screenAndKeyboard(let state):
                    #expect(url.host(percentEncoded: false)?.lowercased() == "toggle-lock")
                    if state == nil {
                        #expect(["", "/"].contains(url.path(percentEncoded: true)))
                    }
                case .keyboard(let state):
                    #expect(url.host(percentEncoded: false)?.lowercased() == "toggle-keyboard-lock")
                    if state == nil {
                        #expect(["", "/"].contains(url.path(percentEncoded: true)))
                    }
            }
            #expect(url.query(percentEncoded: true) == nil)
            #expect(url.fragment(percentEncoded: true) == nil)
        }
    }
}

/// The README's table, link by link.
struct DeepLinkTable {
    @Test(arguments: [
        ("wool://toggle-lock", LockCommand.screenAndKeyboard(nil)),
        ("wool://toggle-lock/on", .screenAndKeyboard(true)),
        ("wool://toggle-lock/off", .screenAndKeyboard(false)),
        ("wool://toggle-keyboard-lock", .keyboard(nil)),
        ("wool://toggle-keyboard-lock/on", .keyboard(true)),
        ("wool://toggle-keyboard-lock/off", .keyboard(false)),
    ])
    func documentedLink(link: String, command: LockCommand) throws {
        let url = try #require(URL(string: link))
        #expect(LockCommand(deepLink: url) == command)
    }
}
