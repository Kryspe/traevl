<p align="right"><strong>English</strong> · <a href="README.cs.md">Česky</a></p>

<p align="center"><img src="packaging/traevl.svg" width="132" alt="Trævl: a knot tied from one teal thread"></p>

<h1 align="center">Trævl</h1>

<p align="center">A light web browser that blocks ads, keeps your tabs and talks to <strong>your own</strong> AI.<br>For Linux, Android and iPhone.</p>

<p align="center">
  <a href="#install"><strong>Install</strong></a> ·
  <a href="#on-the-phone">On the phone</a> ·
  <a href="#ask-ai">Ask AI</a> ·
  <a href="#agents">Agents</a> ·
  <a href="#everything-it-does">Everything it does</a> ·
  <a href="#what-it-cant-do">What it can't do</a>
</p>

*Trævl* is Danish for a thread or a fibre. Pages are drawn by Chromium through Qt WebEngine. Everything around them, from the tabs to the password list, is written in Rust and QML. The [phone versions](#on-the-phone) are apps of their own with the same look. There is no account, no telemetry and no company behind it.

It is a young project made by one person. Read [What it can't do](#what-it-cant-do) before you make it your only browser.

<p align="center">
  <img src=".github/readme/ask.webp" width="88%" alt="An article about ponds with the Ask AI panel beside it, which explains in four lines why ice begins at the top">
  <br><sub>Ask about the page you are reading. The AI is the one you connect, also one on your own computer.</sub>
</p>

<p align="center">
  <img src=".github/readme/agents.webp" width="44%" alt="The list of agents with a finished job: two laptops, the best one in bold, and what is still missing">
  <img src=".github/readme/split.webp" width="44%" alt="Two pages side by side, an article and a shop"><br>
  <img src=".github/readme/reader.webp" width="44%" alt="The reader: only the text of the article on a dark background">
  <img src=".github/readme/settings.webp" width="44%" alt="Settings with a search field and a few rows"><br>
  <sub>A job done by an agent, two pages side by side, the reader and the settings. All pages in the pictures are made up.</sub>
</p>

## Install

### Linux

You need Qt 6.10 or newer with Qt WebEngine (tested with 6.12), Rust, `lld` and `curl`. For saving passwords and AI keys also `libsecret` and a keyring (GNOME Keyring, KWallet or KeePassXC).

**Arch, CachyOS, EndeavourOS**

```sh
sudo pacman -S --needed git qt6-webengine qt6-declarative rust lld curl libsecret sqlite
git clone https://github.com/Kryspe/traevl
cd traevl/packaging && makepkg -si
```

**Other distributions**, for your user only and without root:

```sh
git clone https://github.com/Kryspe/traevl
cd traevl
packaging/install.sh          # installs into ~/.local
packaging/install.sh remove   # and takes it away again
```

To only try it, run `cargo run --release`.

<details>
<summary>What is worth adding</summary>

| Package | What for |
| --- | --- |
| `ollama` | an AI on your computer, free and offline |
| `libnotify` | notifications of sites |
| `xdg-desktop-portal` | file dialogs in a process of their own |
| `geoclue` | your location, for sites you allow it to |
| `libarchive` | protected video (Widevine) |

</details>

Security updates of the engine come with your distribution's Qt WebEngine package, so keep it updated.

### Android

Android 10 or newer. Download the app in the phone and open the file:

- **[traevl-android-arm64.apk](https://github.com/Kryspe/traevl/releases/latest/download/traevl-android-arm64.apk)** for nearly every phone of the last years
- [traevl-android-arm32.apk](https://github.com/Kryspe/traevl/releases/latest/download/traevl-android-arm32.apk) if the phone says that the first one doesn't fit

The phone asks once whether your present browser may install apps. For a new version download the file again, your tabs and bookmarks stay. The app doesn't look for new versions itself, so watch the [releases](https://github.com/Kryspe/traevl/releases): they also bring the security fixes of the engine.

### iPhone

iOS 18.6 or newer. It isn't in the App Store, so **[traevl-iphone.ipa](https://github.com/Kryspe/traevl/releases/latest/download/traevl-iphone.ipa)** has to be signed with your own Apple account. [AltStore](https://altstore.io) and [Sideloadly](https://sideloadly.io) do that from Windows and macOS, [xtool](https://github.com/xtool-org/xtool) from Linux too:

```sh
xtool install --usb traevl-iphone.ipa
```

With a free Apple account the signature lasts seven days, then install it again over the old one. Don't delete the app before that, or your tabs and bookmarks go with it.

## Coming from another browser

**Settings → General → Bring bookmarks and history from another browser** finds Firefox, LibreWolf, Zen, Floorp, Waterfox, Chrome, Chromium, Brave, Edge, Vivaldi and Opera. It reads a copy of their files and changes nothing there. Folders come along.

For passwords, export them to a CSV file (Chrome, Firefox or Dashlane), then use **Settings → Passwords → Import**. Delete the file afterwards, because anyone can read it.

## Ask AI

`Ctrl+J` opens a panel beside the page. In **Settings → Ask AI** you click a service, paste a key if it needs one and choose a model. You can connect several and switch between them.

| On your computer, free | With your key | With your subscription |
| --- | --- | --- |
| Ollama, LM Studio, llama.cpp and anything else that speaks the OpenAI format | Anthropic, OpenAI, Google Gemini, OpenRouter, Mistral, Groq, DeepSeek, xAI | Claude Code, if you have it installed and signed in |

Nothing is sent until you ask. The AI can only answer: it can't click, open pages or read files.

## Agents

Two ways to give an agent a job, and both look the same in the browser:

- **In the browser.** *Agents* at the side (`Ctrl+Shift+J`), write what you want, Enter. The Claude Code on your computer does it, with your account there. It gets this browser and nothing else: no files, no commands, no other connections.
- **In a terminal.** Any agent with [browser-mcp](https://github.com/Kryspe/browser-mcp), such as Claude Code. Its jobs appear in the same list. The browser connects by itself at every start.

Each job has its own tabs, grouped at the end of the sidebar. They run behind yours, signed in where you are, and leave the screen and the keyboard to you, unless you ask to be shown a tab. An agent can't see your tabs. It can search your history and bookmarks. Right-click one and choose *Give to …* to lend it; it is yours again when the job ends.

- **Pause, stop, take over.** On the job, and above the page when you look at a tab it works in.
- **When it needs you** the button in the toolbar says so, and the question stands above the page. The browser draws it, so a page can't fake it or answer it.
- **What it did** is kept step by step, without the texts it typed. Clearing the history clears it too.
- **When it asks first** is up to you, in Settings → Extensions and agents: *Never*, *Before risky steps* (the normal setting: pay, send, delete, sign in, give access, hand over a file, run code) or *Also on every new site*. With *Never*, a dishonest page could talk an agent into something. Put your bank on the list of sites it must never see.

Always, whatever you choose: only web addresses, never a blocked site, no saved passwords, no hidden files, nothing in private windows. An agent may give a page files from your download folder, and no others.

One thing to know: while *Let an agent run its own code on pages* is on, that code sees what the page itself sees. That includes most cookies of that site and what is typed into its fields. Turn it off if that is too much. Most jobs work without it.

Risky steps are recognised by the words on the button in nine languages and by what the form contains, so an unusual button can slip through.

While a job given here runs, it costs one `claude` and one `node` process, together about 160 MB. They end with the job, with *Stop* and with the browser.

<details>
<summary>How it works inside</summary>

`src/agent.rs` keeps the connection to browser-mcp, `src/worker.rs` runs Claude Code, `ui/Agents.qml` holds the jobs, `ui/Agent.qml` does the work and decides what is allowed. The page scripts are read from the folder that browser-mcp prepares (`~/.local/share/browser-mcp/extension-chromium`), so they always fit the installed version. browser-mcp has to accept the origin `builtin-agent://browser`. Not there: real keys (they are yours), starting downloads, cookies. A real mouse click works on the page itself, not inside frames.

</details>

## On the phone

<p align="center">
  <img src=".github/readme/phone.webp" width="96%" alt="Four phone screens: the start page with the knot, an answer of the AI about ice, the menu over an article, and the settings"><br>
  <sub>Three times iPhone, and Android on the right</sub>
</p>

| | Android | iPhone |
| --- | --- | --- |
| Engine | Firefox (GeckoView) | Safari (WebKit), as Apple wants |
| Blocking | the complete uBlock Origin | uBlock Origin Lite |
| Ask AI | your key, or a server in your network | the same |
| Tabs, private tabs, bookmarks, history, find, downloads | yes | yes |
| Opens links from other apps | yes, as the main browser | no, Apple has to approve every such app |

The address bar is at the bottom, where the thumb is. Agents, split view, the reader and the password list are only on the computer, and nothing is synchronised between your devices. The iPhone app takes a moment at its very first start, because it prepares the blocking lists before it opens any page.

## Everything it does

This is the version for the computer.

<details>
<summary><b>Privacy and blocking</b> · 10</summary>

- **Ads and trackers** are blocked with the lists of uBlock Origin and its fixes for sites. You can add lists and rules of your own.
- **Cookies of other sites** are blocked.
- **Global Privacy Control** tells sites not to sell your data.
- **Look-alike addresses** show their real name: аpple.com with a Cyrillic а appears as `xn--pple-43d.com`.
- **Harder to recognise:** pictures and sound that sites measure come out slightly different on every site and after every start. Sites see only common fonts, 8 processors, a full battery and a general graphics card.
- **Private windows** are programs of their own and share nothing with the normal one.
- **Forget everything** at each start, if you want.
- **Sites are kept apart** in processes of their own, also when one sits inside another.
- **Typed addresses are encrypted.** One is never opened without encryption just because the history has it that way.
- **Local pages** get no other files from your disk until you allow their folder.

</details>

<details>
<summary><b>Tabs and windows</b> · 12</summary>

- **Vertical tabs** at the side, pinned ones on top. The hidden sidebar comes out at the edge of the window.
- **Everything is back after a restart**, with Back and Forward of every tab.
- **A second window** with `Ctrl+N`, or from the menu of a link or a tab.
- **Two pages side by side** with `Ctrl+Alt+S`.
- **Workspaces**, such as School and Work, each with its own list of tabs. Switch with a click above the tabs or with `Ctrl+Alt+W`. Nothing is closed, the hidden tabs rest like any other.
- **As smooth as your screen:** pages are drawn up to 240 times a second and more, where Qt WebEngine alone stays at 60. When you only watch, and on battery, it slows down to 60 by itself. You can also choose full speed, 120 or 60 for always. On a touchpad the page follows your fingers closely and glides on when you lift them. Where a site shows one video at a time, one swipe is one video. Two fingers to the side go back and forward, as in Firefox.
- **Little memory:** hidden tabs are paused after a quarter of an hour. The ten you used last stay loaded, the others are unloaded after two hours, unless something is written in them. Both numbers are yours to choose.
- **Sites that never sleep**, such as a chat.
- **Downloads in the toolbar:** how much is done, how fast it goes and how long it will take.
- **Each site keeps its own size.**
- **When a page doesn't load**, it says why in plain words, and one click finds out whether it is your connection or the site.
- **Closed tabs** come back with `Ctrl+Shift+T`, also after a restart.

</details>

<details>
<summary><b>Passwords</b> · 6</summary>

- **Saved in your system keyring**, never in a file of the browser.
- **Filled in by one click on the field** when the site has just one login. With more of them you choose from a list, and a page never gets anything by itself. It works only on encrypted pages of the same registered domain, or of the same company for a few such as Google and Microsoft. When a site asks for the password on the next step, it follows by itself. `example.com.evil.net` gets nothing.
- **Strong new ones** are suggested and saved at once, so they can't get lost.
- **Dashlane** works through its own command line program, which can only read. See [below](#questions).
- **Import** from Chrome, Firefox or Dashlane.
- **Security keys** (FIDO2) work too.

</details>

<details>
<summary><b>Reading and writing</b> · 5</summary>

- **Reader:** a click on the book in the address field, or `Ctrl+Alt+R`, leaves only the article.
- **Spelling** is checked in the languages of your computer, with the dictionaries of LibreOffice. Nothing you write leaves it.
- **Find in page**, zoom, full screen, PDF viewer, save as PDF.
- **Dark pages:** make all sites dark, if you like.
- **Your own scripts and styles** for the pages you choose, see [Files](#files).

</details>

<details>
<summary><b>Look and control</b> · 7</summary>

- **Accent colour** from a wheel, light and dark look, three densities.
- **Settings with search.** The common ones come first, the rest waits under *More settings*.
- **Addresses complete themselves** from your history. What you use often and lately comes first.
- **Search shortcuts:** `yt lofi` searches YouTube, `gh rust` GitHub and `w ponds` Wikipedia. You can add your own.
- **The shortcuts you know** from Chrome and Firefox, and all of them can be changed. A page gets most of them first, so `Ctrl+B` is bold in an editor and the sidebar elsewhere.
- **Side buttons of the mouse** go back and forward, a right click on the arrows shows the list.
- **Undo** for closed tabs, deleted history, removed bookmarks and settings.

</details>

### How much memory?

The same six news, wiki and code sites open, measured on 26 December 2026 on one laptop:

| Browser | Memory |
| --- | --- |
| Chromium | 815 MB |
| **Trævl** | **880 MB** |
| Firefox | 1360 MB |
| LibreWolf | 1520 MB |

Since then sites inside a page are kept apart, which adds about 15 %.

## Questions

<details>
<summary>What stays on my computer, and what goes where?</summary>

| What you do | What stays with you | What goes where |
| --- | --- | --- |
| Browse | history, bookmarks, tabs, cookies | Sites see you as with any browser. Block lists are downloaded from their authors. |
| Type in the address field | suggestions come only from your history and bookmarks | Nothing, until you press Enter. Then your words go to the search service you chose. |
| Ask AI | keys, in the system keyring | Your question, and the text of the page if *Let it read this page* is on, go to the service whose name stands in the panel. With a model on your computer nothing leaves it. |
| Give an agent a job | the steps it took | What it reads goes to the maker of the agent, for Claude Code to Anthropic. |
| Save a password | the password, in the system keyring | Nothing. |

Trævl itself sends no statistics and no reports.

</details>

<details>
<summary>How do I connect Dashlane?</summary>

1. Download `dcli-linux-x64` from [its releases](https://github.com/Dashlane/dashlane-cli/releases/latest) and compare `sha256sum ~/Downloads/dcli-linux-x64` with the sum shown next to the file there.
2. Run `install -Dm755 ~/Downloads/dcli-linux-x64 ~/.local/bin/dcli`.
3. Run `~/.local/bin/dcli sync` and sign in.

The browser never sees your master password. It can read your logins, not add new ones. Because Dashlane's program takes a second or more, the logins of a site are fetched as soon as its sign-in form is there. They wait in memory for ten minutes at most, never in a file.

</details>

<details>
<summary>Netflix or Spotify doesn't play</summary>

Turn on **Settings → Websites → Protected video**. It downloads Google's Widevine and needs `bsdtar` from libarchive. Some services still refuse browsers they don't know.

</details>

<details>
<summary>Why not simply use Firefox or Chromium?</summary>

You can, they are good. Trævl is for people who want vertical tabs, blocking and an AI of their own choice without adding five extensions, and who like a program small enough to read.

</details>

## Files

| Where | What |
| --- | --- |
| `~/.config/traevl/settings.json` | settings that differ from the normal ones |
| `~/.config/traevl/scripts/` | your scripts (`.js`) and styles (`.css`) |
| `~/.local/share/traevl/` | bookmarks, history, tabs, data of sites |
| `~/.cache/traevl/` | filter lists and saved parts of sites |

A script says where it runs in the same way as in Tampermonkey:

```js
// ==UserScript==
// @match https://example.com/*
// ==/UserScript==
document.title = "Hello"
```

A style does it with `/* @match https://example.com/* */`, and without it runs everywhere.

## What it can't do

- Play protected video right away. Turn on *Protected video* in Settings → Websites, which downloads Google's Widevine (needs `bsdtar` from libarchive). Some services still refuse browsers they don't know.
- Catch the mouse for games: Qt WebEngine refuses it on Wayland.
- Sync between devices, use passkeys from a password manager, or save new logins into Dashlane.
- Fill in logins inside frames, such as a sign-in window of another site within a page.
- Print directly. It saves the page as a PDF, which you print from a PDF viewer.
- Move a tab to another window without loading it again. Agents and their tabs stay in the first window.
- Notice that its window is out of sight, on another workspace for example: the open page goes on as if you were looking.
- Hide everything from other accounts on the same computer. While a notification is shown or a password is saved, its text, or the site and the user name (never the password), stand in the list of processes.
- Make you anonymous. Sites still see your IP address, time zone and languages, and a script in a worker of its own file can see the real graphics card. Use Tor Browser for that.
- Speak other languages than English in its menus.
- Run most Chrome extensions. Loading unpacked ones is experimental; those you add load by themselves at every start.
- Promise YouTube without ads. uBlock Origin's rules for it are used, but YouTube keeps changing and a few of uBlock's methods need a real extension.
- Open every page: with the PDF viewer on, the engine freezes on a few, such as adblock-tester.com. Close the tab, or turn PDF files off in Settings → Websites.
- Run on Windows or macOS. The desktop version is only tested on Linux.
- On phones: the apps were tested on emulated phones, not yet on real ones.

## Work on it

```sh
cargo test
cargo build --release
tests/window/run.sh     # clicks through the real window on a hidden desktop, 30 suites, about 25 minutes
```

`src/ai.rs` talks to the AI services, `src/blocker.rs` blocks requests, `src/store.rs` keeps files, `src/vault.rs` and `src/logins.js` handle passwords, `Main.qml` is the window and `ui/` its parts. A new setting is one line in `ui/Cfg.qml` and one in `ui/SettingsPage.qml`.

The phone apps are in `android/` (Kotlin, Jetpack Compose) and `ios/` (Swift, SwiftUI). GitHub builds both after every change and uses them on an emulated phone:

```sh
android/ublock.sh && gradle -p android assembleArm64Debug           # needs the Android SDK and Gradle 9.9
ios/ublock.sh && xcodegen generate --spec ios/project.yml           # needs a Mac with Xcode 26
```

## Licences

Trævl is free software under the [GNU GPL 3.0](LICENSE), because `assets/ublock.json` is made from uBlock Origin. As an additional permission under section 7 of that licence, the Android app may be combined with Google's Play services libraries.

Qt WebEngine and Chromium, CXX-Qt, uBlock Origin with its filters (GPL 3.0), EasyList and EasyPrivacy (GPL 3.0 or CC BY-SA 3.0), Brave's adblock-rust (MPL 2.0), the Public Suffix List (MPL 2.0, through the `addr` crate), Mozilla's Readability (Apache 2.0), Tabler Icons (MIT) and Source Sans 3 (SIL OFL). Their licences are in `assets/licenses`. `tools/ublock.mjs` makes `assets/ublock.json`.

The Android app holds GeckoView (MPL 2.0), uBlock Origin (GPL 3.0), AndroidX and Kotlin (Apache 2.0), and `play-services-fido` from Google, which isn't free software: GeckoView needs it for security keys. The iPhone app holds uBlock Origin Lite (GPL 3.0). Both blockers are the unchanged releases of their author, taken at build time by `android/ublock.sh` and `ios/ublock.sh`.
