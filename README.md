<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Wool">
</p>

# Wool

Wool is a macOS menu bar app that locks your screen and keyboard while you clean them. While the keyboard is locked, a key press does nothing, so you can wipe the keys without typing.

## Install

Wool runs on macOS 26 or later. You can install it with Homebrew or from the GitHub releases page.

To install Wool with [Homebrew](https://brew.sh), run this command in Terminal:

```bash
brew install --cask velocityzen/tap/wool
```

To install Wool from the releases page:

1. Download `Wool.dmg` from the [latest release](https://github.com/velocityzen/Wool/releases/latest).
2. Open `Wool.dmg`, and drag Wool to the Applications folder.
3. Open Wool from the Applications folder. Its icon shows in the menu bar.

## Updates

Wool looks for updates on its own. To look for an update now, choose Check for Updates… in its menu.

Because Wool updates itself, `brew upgrade` does not update it. To update Wool with Homebrew anyway, run:

```bash
brew upgrade --cask --greedy wool
```

## Permission

Wool must have permission to block the keyboard. Until it has permission, the lock items in its menu are dimmed. The menu shows the item "Open Security & Privacy > Accessibility > Keyboard" in their place. Choose it to open Privacy & Security > Accessibility in System Settings, then turn on Wool there. Wool looks for the permission every 2 seconds, so you do not restart it.

## Cleaning the Screen and Keyboard

Wool locks in two ways, and you choose one in its menu.

Lock Screen & Keyboard covers one screen with a dark window, the menu bar included, and blocks the keyboard. It covers the screen where you choose the item in Wool's menu, and your other screens stay visible. The window shows the name of the screen and how to unlock. While the menu is open, Command-S chooses this item.

Lock Keyboard blocks only the keyboard, and the screen stays visible. While the menu is open, Command-K chooses this item.

A lock blocks every key press and the media keys, such as play, volume, and brightness. The mouse and the trackpad still work. While Wool is locked, its menu bar icon is filled.

To unlock, press Command-Shift-S. This shortcut ends both kinds of lock. If only the keyboard is locked, you can also choose Unlock Keyboard in the menu.

## Deep Links

A deep link is a URL that tells Wool what to do. To use a deep link, open it with the `open` command in Terminal:

```bash
open wool://toggle-lock/on
```

| Deep link | What Wool does |
|-----------|----------------|
| `wool://toggle-lock` | If the screen is locked, unlocks the screen and keyboard. Otherwise, locks them |
| `wool://toggle-lock/on` | Locks the screen and keyboard |
| `wool://toggle-lock/off` | Unlocks the screen and keyboard |
| `wool://toggle-keyboard-lock` | If the keyboard is locked, unlocks it. Otherwise, locks it |
| `wool://toggle-keyboard-lock/on` | Locks the keyboard |
| `wool://toggle-keyboard-lock/off` | Unlocks the keyboard |

In place of `on` and `off`, you can use `true` and `false`, `yes` and `no`, or `1` and `0`. If Wool is not open, a deep link opens it first. A deep link does nothing until Wool has permission.

A link that locks the screen covers the screen with the pointer. A screen lock always locks the keyboard too, so that Command-Shift-S can unlock it. If the screen is locked, a link that unlocks the keyboard also unlocks the screen. A link with any other state, for example `wool://toggle-lock/of`, does nothing.

## Building

To build Wool, you need Xcode 26 or later. Open `Wool.xcodeproj` in Xcode. Then build the `Wool` scheme.

The lock logic is in the `WoolKit` package: the deep links, the rules of the event tap, and the lock state. The event tap is the macOS hook that drops key presses while the keyboard is locked. The tests of `WoolKit` include property tests, which run the code with many generated inputs and sequences of commands. The property tests use [hegel-swift](https://github.com/velocityzen/hegel-swift). To run all the tests, you need Swift 6.3 or later:

```bash
swift test --package-path WoolKit
```
