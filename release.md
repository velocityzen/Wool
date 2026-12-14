# What is new in Wool since 1.1.0

## ✨ New features

- Wool updates itself: it checks for updates on its own, and Check for Updates… in the menu checks now
- A new app icon, and a new menu bar icon that is filled while the screen or the keyboard is locked

## 🔧 Improvements

- After you allow Wool in Privacy & Security → Accessibility, the lock items turn on, with no click in Wool's menu
- Wool runs with the full hardened runtime, and it no longer has the Apple Events entitlement

## 🐛 Fixes

- If macOS turns off Wool's key blocking for a moment, the keyboard stays locked
- If the screen is locked, unlocking the keyboard unlocks the screen too. Before, the lock screen stayed up, and Command-Shift-S did not close it
- If the keyboard lock fails, Wool unlocks everything, and every unlock works. Before, Wool stayed locked and ignored unlocks
- Wool asks for the Accessibility permission that its keyboard lock needs, not for Input Monitoring
- Finder and the update notice show the version 1.2.1. Wool 1.2.0 showed 1.1.0

## Changes to know about

- Wool 1.1.0 cannot update itself, so install this version by hand. Later versions update on their own
- A deep link with a state that Wool does not know, such as `wool://toggle-lock/of`, does nothing. Before, it toggled the lock
- A deep link with a query, a fragment, a port, an extra slash or an encoded slash does nothing too
