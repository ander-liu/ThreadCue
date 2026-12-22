<div align="center">
  <p><strong>English</strong> · <a href="README_zh.md">简体中文</a></p>
  <img src="Assets/cover_en.png" width="100%" alt="ThreadCue — Pick up where you left off. A sample Codex thread shows a fix in progress and three updates since the reader last checked in.">
  <p><strong>macOS 14+</strong> &nbsp; · &nbsp; SwiftUI &nbsp; · &nbsp; Local and SSH sessions &nbsp; · &nbsp; <a href="LICENSE">MIT</a></p>
  <p><a href="#quick-start">Quick start</a> &nbsp; · &nbsp; <a href="#using-threadcue">Using ThreadCue</a> &nbsp; · &nbsp; <a href="#privacy">Privacy</a> &nbsp; · &nbsp; <a href="#development">Development</a></p>
</div>

# ThreadCue

**See what changed while you were away.** ThreadCue is a macOS menu bar app that follows the active thread in the Codex desktop app. When you switch threads, a floating card shows the original goal, your latest request, and what Codex is working on or how it wrapped up.

Leave a test suite running in one thread while you work on the UI in another. When you switch back, click the update count to catch up on just the steps you missed. The card then collapses into a small status bar.

> [!NOTE]
> The preview above is an English illustration with sample data. The app currently uses Simplified Chinese for its interface and generated summaries. The [Chinese guide](README_zh.md) includes the exact menu labels.

## Quick start

Find versioned builds on the [Releases page](https://github.com/ander-liu/ThreadCue/releases). To build from source, follow the steps below.

You'll need macOS 14 or later, the Codex desktop app, Xcode Command Line Tools, and Python 3. If you're upgrading, quit ThreadCue first.

```bash
git clone https://github.com/ander-liu/ThreadCue.git
cd ThreadCue
./test.sh
./build.sh
open ThreadCue.app
```

Open an existing thread in Codex, then switch to another one. The card should follow. If it's hidden, click the **T** in the menu bar and choose the first item to show it again.

## Using ThreadCue

| To… | Do this |
| --- | --- |
| Catch up on a thread | Click the update count or open the history in the lower-right corner. |
| Keep the card open | Click the pin. An unpinned card normally collapses after about 13 seconds. |
| Check another thread | Pick a recent local thread from the menu. Use the return arrow to resume following Codex. |
| Watch progress in another app | Enable the option to keep the card visible when switching apps. Hide it before sharing your screen. |

### Optional Codex summaries

By default, the card shows excerpts and status updates. To generate summaries, sign in to the Codex CLI and enable summaries in the **T** menu. Leave the card expanded for about two seconds. ThreadCue starts a separate, temporary Codex session and leaves the original conversation untouched.

The CLI must support ephemeral sessions, read-only execution, and structured output. See [Brief.swift](Sources/Brief.swift) for the invocation. If a summary fails, you can retry from the card.

### SSH sessions

Switch to an SSH thread in Codex, then grant read-only access to that host from the menu. You'll need an SSH alias, a verified host key, and noninteractive login. The remote host needs Python 3 and compatible Codex session logs.

Remote summaries require a second opt-in for each host. Enable summaries first, then allow them for that host. This permission covers other threads on the same host and expires when you quit ThreadCue.

## Privacy

**Online summaries are off by default.** Enabling them sends the thread title, goal, latest request, status, and excerpts from recent replies to Codex through your local CLI. This counts toward your Codex usage. The CLI may be signed in to a different account from the desktop app.

ThreadCue filters common secrets, but names and project details can still appear in excerpts. It caches summaries in memory, saves preferences locally, and can show original messages in the history view. Read the [full privacy notes](PRIVACY.md) and [security policy](SECURITY.md) in Chinese before working with sensitive material.

## Known limitations

- ThreadCue reads the desktop app's local navigation state and SQLite databases. Format changes can break tracking. With multiple windows open, the last thread you navigated to may differ from the one in front.
- The recent threads menu shows up to 24 local threads when ThreadCue can identify the current account and user. If an SSH connection fails, ThreadCue won't substitute a local thread with the same name.
- Long threads, rotated logs, and remote read limits can leave gaps in the timeline and tool counts. Check the original conversation before relying on a summary.

## Development

| Command | What it does |
| --- | --- |
| `./test.sh` | Runs tests with synthetic threads, temporary SQLite databases, and a mock CLI. No live SSH or model access is required. |
| `./build.sh` | Builds the app, generates the icon, checks the bundle contents, and applies an ad hoc signature. |
| `./Assets/render.sh` | Renders the [logo](Sources/Brand.swift) and both README covers using sample data. |
| `python3 package.py` | Creates a source ZIP with the documentation, artwork, and license. Excludes the app bundle, local settings, and Git history. |

Please use synthetic examples in bug reports. Keep private messages, credentials, and raw session logs out of public issues.

## License

ThreadCue is available under the [MIT License](LICENSE).

---

<p align="center"><img src="Assets/logo.png" width="40" alt=""><br><strong>Pick up where you left off.</strong></p>
