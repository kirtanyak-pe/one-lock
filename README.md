# One Lock

A menu-bar app lock for the Mac, opened with a number PIN.

A locked app doesn't look locked. Its windows show "Unable to load ‹App› · Check your internet connection and try again." You type the PIN blind: faint boxes fill in, flash red when it's wrong, and the app opens by itself when it's right.

## Download

Get **One-Lock.dmg** from [Releases](../../releases/latest). If the DMG won't download, use **One-Lock-mac.zip**.

- Runs on any Mac, Apple silicon or Intel, with macOS 13 Ventura or later.
- Install: open the DMG and drag One Lock onto Applications.
- The first time you open it:
  - macOS 15 or later: System Settings → Privacy & Security → Open Anyway.
  - macOS 13–14: right-click the app → Open → Open.

## Use

- Click the lock in the menu bar, then Settings, then Add apps.
- **Lock again** after leaving the app (3 s grace), after 1 or 5 minutes, or only on sleep. Everything relocks when the Mac sleeps or the screen locks.
- 5 wrong tries pause PIN entry, starting at 30 s and doubling up to 15 min.
- **Forgot PIN** needs Touch ID or your Mac password.
- The PIN is stored as a salted PBKDF2 hash. Nothing leaves the Mac.

## Build

Needs Swift 5.9 or later. The Command Line Tools are enough; Xcode isn't needed.

```bash
./build.sh            # universal app in build/
./build.sh install    # copy to ~/Applications
./build.sh dmg        # build/One-Lock.dmg
```

`OneLock --selftest` runs the PIN-store checks.
