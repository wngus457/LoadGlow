<!-- sparkle-sign-warning:
IMPORTANT: This file was signed by Sparkle. Any modifications to this file requires updating signatures in appcasts that reference this file! This will involve re-running generate_appcast or sign_update.
-->
<p align="center">
  <img src="docs/icon.png" width="128" alt="LoadGlow app icon">
</p>

<h1 align="center">LoadGlow</h1>

<p align="center">English | <a href="README.ko.md">한국어</a> | <a href="README.ja.md">日本語</a></p>

A macOS menu bar app that shows CPU, memory, and AI usage at a glance. The heavier the use, the further color spreads from the middle of each menu bar icon.

**[Download for macOS](https://github.com/wngus457/LoadGlow/releases/latest/download/LoadGlow.dmg)** (Apple silicon and Intel)

> This is an unofficial app. It is not made, endorsed, or supported by Anthropic or OpenAI.

## Screens

### Menu bar

<img src="docs/menubar.png" width="720" alt="Menu bar icons when idle, at medium load, and busy, from left to right. The busier it is, the wider the color spreads">

From left to right: idle, medium load, and busy. The top row is a dark menu bar and the bottom row a light one.

- **CPU (pink) and memory (blue):** the higher the usage, the wider the color spreads from the middle. Updated every 2 seconds.
- **Claude (spark in a circle, orange) and Codex (spark in brackets, white or black):** the more tokens used in the last minute, the further color spreads outward from the spark. The number beside it is how much of a limit is used. For each AI, you choose the 5-hour or the weekly limit. Color and number measure different things, so icons with the same number can have different colors, as in the picture.
- Choose which items to show at the bottom of the panel. With all of them off, only a chip icon stays. An AI that is not connected is not shown.

### When you click the menu bar

| Dark mode | Light mode |
|---|---|
| <img src="docs/panel-dark-en.png" width="330" alt="Panel in dark mode, with the five apps using the most CPU and memory, and the accounts and tokens per session of Claude and Codex"> | <img src="docs/panel-light-en.png" width="330" alt="Panel in light mode, with the same content as dark mode"> |

From top to bottom:

1. **Apps using the most CPU and memory:** five of each, which you can quit right there. If an app has not quit after 5 seconds, a Force Quit button appears.
2. **Claude and Codex:** the connected account and how much of its 5-hour and weekly limits is used. Click `5h` or `Week` to change that AI's number in the menu bar. Accounts without a 5-hour limit show only the weekly number, with no buttons. To connect, click `Copy Login Command`, paste the command into Terminal, and log in. The account appears within a minute. To switch accounts, log out and connect again.
3. **AI sessions:** tokens in the last minute and in total, for sessions used in the last 5 minutes. The faster a session uses tokens, the longer its color stretches.
4. **App settings:** turn menu bar items on and off. The ones filled with color are shown. You can also launch LoadGlow at login, check for updates, or quit it.

The app usage, accounts, and sessions in the screenshots are sample data.

### Languages

LoadGlow is available in English, Korean, and Japanese. It uses Korean or Japanese when that is your Mac's first language, and English otherwise. After changing the language, reopen LoadGlow.

## Requirements

- macOS 13 or later (tested on macOS 15.1 with Apple silicon)
- To build it yourself: Xcode 15 or later (tested with 16.2)
- For AI usage (optional): [Claude Code](https://code.claude.com/docs) or [Codex CLI](https://github.com/openai/codex)

## Install

[Download LoadGlow.dmg](https://github.com/wngus457/LoadGlow/releases/latest/download/LoadGlow.dmg), open it, and drag LoadGlow to the Applications folder. Then open LoadGlow from Applications. It runs on both Apple silicon and Intel Macs and is notarized by Apple.

LoadGlow checks for a new version once a day. When there is one, an update button appears at the bottom of the panel. Version 1.0.0 cannot do this, so replace it with the latest version yourself once.

### Homebrew

```sh
brew tap wngus457/loadglow https://github.com/wngus457/LoadGlow
brew install --cask wngus457/loadglow/loadglow
```

### Build it yourself

```sh
git clone https://github.com/wngus457/LoadGlow.git
cd LoadGlow
./build-app.sh
open build/LoadGlow.app
```

To keep using it, move `build/LoadGlow.app` to your Applications folder and open it from there. An app you build is signed only for the Mac that built it, so macOS may block it if you copy it to another Mac.

## What the numbers mean

| Shown | Meaning |
|---|---|
| CPU in the menu bar | Usage across all cores (0–100%) |
| CPU in the app list | One core is 100%, as in Activity Monitor, so it can go above 100% |
| Claude and Codex in the menu bar | How much of the chosen limit is used. The weekly limit at first |
| 5h | The 5-hour limit. Accounts without one show the weekly limit |
| Week | The weekly limit. For Claude, all models combined. Codex's free plan shows its 30-day limit instead |
| Last min | Tokens the session used in the last minute |
| Total | Tokens the session has used since it started |

Tokens are input, output, and cache writes added together. Cache reads are left out, so the numbers can be lower than in other tools.

## Good to know

- LoadGlow has its own logins, separate from Terminal. **Connecting or logging out here does not change your Claude Code and Codex logins in Terminal.** `claude` and `codex` handle the login and store it in the app's own folder (`~/Library/Application Support/LoadGlow`) or in the keychain.
- Tokens per session and icon colors cover every session on this Mac, whichever account is connected.
- Tokens go up when an AI's response is recorded, so they do not move while a long answer is being written.
- A new session can take up to 30 seconds to appear.
- Tokens are read from the logs that Claude Code and Codex leave. The format is not officially supported, so an update to either tool may make them unreadable.

## Privacy

LoadGlow reads session logs only on this Mac and sends them nowhere. It checks limits and login state with the installed `claude` and `codex` commands, which talk to their own servers when it does. To look for updates, it connects to GitHub once a day.

## Development

```sh
swift test
```

## License

[MIT](LICENSE). Updates use [Sparkle](https://sparkle-project.org), which has its own [license](https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE).

Claude and Codex are trademarks of Anthropic and OpenAI. This app uses the names only to say whose usage is shown. The spark icons were drawn for this app and are not either company's logo.
