# ZapTicket

**A Spotlight-style launcher for YouTrack.** Press **Left ⇧ + Right ⇧** anywhere on your Mac, type a few characters, hit Enter — and you're looking at the right issue, search, or freshly created ticket in your browser.

ZapTicket lives in the menu bar, keeps your YouTrack projects loaded in the background, and is built to feel instant: native SwiftUI + AppKit, Liquid Glass on macOS 26, no Electron, no web views.

**[⬇ Download ZapTicket for macOS](https://github.com/nikbjorken/zapticket/releases/latest/download/ZapTicket.dmg)** (always the latest version · [all releases](https://github.com/nikbjorken/zapticket/releases))

---

## What you can type

| You type | ZapTicket does |
|---|---|
| `pa` | Suggests matching projects (`PAY`). **Tab** or **Enter** completes it. |
| `IOS-1234` | Opens that issue. |
| `IOS` + Enter | Opens the project page. |
| `IOS ? login crash` | Searches inside the project, with results as you type. |
| `? login timeout` | Searches all of YouTrack, with results as you type. |
| `IOS Crash on start: Happens on iPad only` | Creates an issue — title before the colon, description after — then opens it. |
| `dash` | Opens one of **your own commands**, e.g. a team dashboard (see below). |
| `wiki onboarding` | Runs a custom command with text, e.g. a wiki search. |

**Navigating results:** ↑/↓ or hover to pick, Enter or click to open, Esc or click outside to dismiss.

### Writing longer issues

In create mode the input grows into a small editor:

- **⌥↩** adds a line break. The title ends at the first colon *or* line break; everything after is the description.
- **Paste multi-line text** and the editor expands to fit.
- **Paste or drop images** (screenshots, copied images, image files from Finder). They're uploaded as attachments and shown inline in the description.
- **Drafts survive.** Press Esc or click away mid-issue and your text and images are still there next time. They're cleared once the issue is created.

---

## Install

**Quickest:** paste this into Terminal. It downloads the latest release from GitHub, verifies its checksum, app ID and signature, installs it in Applications and opens it, with no macOS security dialog and no password ([read the script](site/install.sh)):

```bash
curl -fsSL https://zapticket.oknice.dev/install.sh | bash
```

**Or with the DMG:**

1. [Download **ZapTicket.dmg**](https://github.com/nikbjorken/zapticket/releases/latest/download/ZapTicket.dmg) and drag **ZapTicket** to **Applications**.
2. Open it. Because the build isn't notarized, macOS first says **"ZapTicket.app" Not Opened**. Click **Done**, not "Move to Trash". Then open **System Settings → Privacy & Security**, scroll down to **Security**, click **Open Anyway**, confirm with your password, and click **Open**. You only need to do this once; updates install from inside the app.
3. Click the ⚡ in the menu bar and fill in:
   - **YouTrack URL**, e.g. `https://yourcompany.youtrack.cloud`
   - **Permanent token**: create one in YouTrack under *Profile → Account Security → Tokens* (scope: YouTrack). Keep it in a secure password manager; ZapTicket stores it only in your macOS Keychain.
4. Allow **Input Monitoring** when asked. This is only needed for left + right modifier shortcuts, because it's how ZapTicket tells the two Shift keys apart.

Requires macOS 14 or later. Runs natively on Apple silicon and Intel.

## Settings

Everything lives in the menu bar popover:

- **Open tickets in**: any installed browser, or the system default.
- **Create issues directly**: create through the API and open the new issue (default), or open a prefilled *New Issue* form instead.
- **Launch at login**
- **Custom commands**: your own keywords for pages you open all the time. Each one has a keyword, an optional name, and a URL:
  - `dash` → `https://grafana.example.com/d/abc123/team` opens your dashboard.
  - `{query}` in the URL is filled with what you type after the keyword: `wiki` → `https://wiki.example.com/search?q={query}`, then type `wiki onboarding`.
  - URLs starting with `/` open on your YouTrack: `board` → `/agiles/123-4/current`.

  Keywords show up as suggestions while you type, with inline completion. A keyword that matches a project key takes priority, and Settings warns you about it.
- **Shortcut**: click the field and press any combination (⌥Space, ⌃⌘K, F13…) or both sides of a modifier (⇧ + ⇧, ⌘ + ⌘, ⌥ + ⌥, ⌃ + ⌃). ZapTicket warns about combinations that clash with macOS or other apps.

## Updates

ZapTicket checks GitHub for a new release at launch and every 6 hours. When one is out, a red dot appears on the ⚡ in the menu bar, and Settings shows **Install & Restart**. One click downloads the new app (a zip attached to the release, not the DMG), verifies it, swaps it in place, and relaunches. You can also check by hand under Settings → About → Updates.

Before replacing anything, the update must pass four checks:
- its SHA-256 matches the checksum published with the release
- it's the same app (bundle ID) and the version the release says
- its code signature is valid
- it's signed with the same certificate (or Apple team) as the copy you're running

If any check fails, nothing is changed and Settings says why.

ZapTicket has to be somewhere it can write to, such as Applications, to update itself. The first install from the DMG still needs the one-time *Open Anyway* step if the build isn't notarized.

## Privacy

- Your token never leaves your Mac except to talk to your own YouTrack server.
- No analytics, no telemetry, no third-party services. The only other request is the update check: GitHub's public "latest release" API, with no identifiers attached.
- The project list is cached in `~/Library/Application Support/ZapTicket` so suggestions are instant at launch.
- The Input Monitoring event tap is listen-only and only looks at modifier keys to detect the shortcut. Nothing is logged or stored.

---

## Building from source

Requires Xcode 16+ (Swift 6 toolchain).

```bash
swift test                      # parser and URL tests
scripts/build-app.sh            # → build/ZapTicket.app
scripts/build-app.sh --install  # copy to /Applications and launch
```

`build-app.sh` signs ad-hoc unless you set `SIGN_IDENTITY`. With ad-hoc signing, macOS may ask for Input Monitoring again after a rebuild.

### Publishing a release

```bash
scripts/publish.sh 1.1                # notes summarised from commits
scripts/publish.sh 1.1 notes/1.1.md   # or your own release notes
```

Every release's notes summarise what changed in that version, for users. Write them in `notes/<version>.md` and pass the file:

- one line on what kind of release it is ("A small fix release.")
- `## Improved`, `## Fixed` or `## New` sections, each item a bullet starting with a **bold one-line summary**, then what it means in practice
- from 1.2 on: "Coming from 1.2 or later? This update keeps your Input Monitoring permission."

The script appends the install and update help. Without a notes file it falls back to a `## What's new` list with one bullet per commit since the last release that changed the app (`Sources/` or `Support/`). It shows the notes before asking to continue either way.

It checks that you're on a clean, up-to-date `main`, bumps the version and build number in `Support/Info.plist`, builds the DMG, commits and pushes `Release v1.1`, and creates the GitHub release with these files attached:

- `ZapTicket-1.1.dmg`, the versioned file
- `ZapTicket.dmg`, so [`…/releases/latest/download/ZapTicket.dmg`](https://github.com/nikbjorken/zapticket/releases/latest/download/ZapTicket.dmg) always serves the newest version
- `ZapTicket.app.zip` and `ZapTicket.app.zip.sha256`, which running copies use to update themselves

Release builds are **ad-hoc signed** unless you choose a certificate you own: set `SIGN_IDENTITY`, or put it in `scripts/signing.local` (git-ignored; see `scripts/signing.local.example`).

Recommended: a **self-signed code-signing certificate**, e.g. "ZapTicket Code Signing" (Keychain Access → Certificate Assistant → Create a Certificate → Self-Signed Root, Code Signing). macOS then recognises every build as the same app, so Input Monitoring survives updates, and the in-app updater only accepts updates signed with that certificate. Back it up: export it from Keychain Access as a .p12 into your password manager. If you lose it, users must grant Input Monitoring once more and update manually. The scripts never pick a certificate from your keychain by themselves, because certificates there can belong to someone else's team, such as an employer. They also show who a certificate belongs to and ask before using it. A *Developer ID Application* certificate of your own gives a stable signature, which lets macOS keep the Input Monitoring permission across updates, and allows notarization.

To build the DMG without publishing, run `scripts/release.sh`. It builds a universal binary, renders the app icon and DMG background (drawn in code in `scripts/assets/draw.swift`), and lays out the DMG window with the app, an arrow, and the Applications folder.

To ship builds that open without the *Open Anyway* step, you need a **Developer ID Application** certificate and notarization:

```bash
xcrun notarytool store-credentials zapticket   # once; stores the app-specific password in your Keychain
NOTARY_PROFILE=zapticket scripts/publish.sh 1.1
```

### Project layout

```
Sources/
  ZapTicketCore/        command parser, YouTrack REST client, URL builders (unit-tested)
  ZapTicket/
    LauncherModel       what each command does: suggestions, search, create
    LauncherView        the floating launcher UI
    CommandField        single-line input that expands into an editor
    HotkeyMonitor       modifier-pair (event tap) and key-combo (Carbon) shortcuts
    HotkeyRecorder      click-to-record shortcut field
    MenuPopoverView     menu bar popover with all settings
Tests/                  swift-testing suite for ZapTicketCore
scripts/                build, release and artwork scripts
```

---

## History

ZapTicket started as a Jira ticket creator. That version is preserved on the [`archive/jira-version`](https://github.com/nikbjorken/zapticket/tree/archive/jira-version) branch.

## Author

Made by [OK, Nice!](https://oknice.dev) · [github.com/nikbjorken/zapticket](https://github.com/nikbjorken/zapticket)

## License

© 2026 [OK, Nice!](https://oknice.dev) · ZapTicket is released under the [MIT License](LICENSE).

You're free to use, copy, modify, and distribute it, including commercially, as long as the copyright notice and license text are kept with copies or substantial portions of the software.

ZapTicket is an independent project and is not affiliated with or endorsed by JetBrains. YouTrack is a trademark of JetBrains s.r.o.

## Disclaimer

ZapTicket is provided **"as is"**, without warranty of any kind, express or implied, including but not limited to the warranties of merchantability, fitness for a particular purpose, and non-infringement. There is no guarantee that it works correctly, keeps working with future versions of macOS or YouTrack, or is free of bugs. You use it at your own risk.

In no event shall the author be liable for any claim, damages, data loss, or other liability arising from, out of, or in connection with the software or its use, including issues created, changed, or opened in your YouTrack instance and credentials stored on your Mac. The [LICENSE](LICENSE) contains the full warranty disclaimer and limitation of liability.
