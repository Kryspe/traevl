# browser (working title)

A light web browser for Linux with vertical tabs, ad blocking and Ask AI, where the AI is the one **you** choose. The pages are drawn by Chromium (through Qt WebEngine), the rest is written in Rust and QML.

It is a young project made by one person. Read "What it can't do" before you make it your only browser.

## What it does

- **Your own AI.** Ask about the page you are reading. Works with models on your computer (Ollama, LM Studio, llama.cpp) for free, with your key for Anthropic, OpenAI, Google Gemini, OpenRouter, Mistral, Groq, DeepSeek or xAI, with any server that speaks the OpenAI format, and with Claude Code if you have it installed and signed in.
- **Privacy from the start.** Blocks ads and trackers (uBlock Origin's lists and its fixes for sites) and cookies of other sites, sends Global Privacy Control, shows the real name of look-alike addresses (аpple.com with a Cyrillic а appears as xn--pple-43d.com), has private windows, and can forget everything when it closes.
- **Passwords.** Offers to save them in your system keyring, fills them in when you choose a login, suggests strong ones, and uses your Dashlane logins if you connect it. Security keys (FIDO2) work too.
- **Little memory.** Hidden tabs are paused after a quarter of an hour. The ten you used last stay loaded, also after a restart, and the others are unloaded after two hours, unless something is written in them. Both numbers are yours to choose in Settings → Tabs and toolbar, and so are sites that never sleep, such as a chat. With the same six news, wiki and code sites open, a test on 26 December 2026 showed about 880 MB (sites inside a page weren't kept apart yet, which adds about 15 %), against 815 MB for Chromium, 1360 MB for Firefox and 1520 MB for LibreWolf.
- **Settings for nearly everything,** with search. The common ones come first, the rest waits under *More settings*, and explanations behind an ⓘ. The accent colour comes from a colour wheel.
- **Reading and writing.** A click on the book in the address field (`Ctrl+Alt+R`) leaves only the article. Spelling is checked in the languages of your computer, with the dictionaries of LibreOffice, and nothing you write leaves it.
- **Two pages side by side.** `Ctrl+Alt+S`, or right-click a tab or a link. Each site also keeps its own size, with `Ctrl` and the wheel or `Ctrl++`.
- **Keys and mouse as you know them.** The usual ones of Chrome and Firefox work: `Ctrl+L`, `F6` or `Alt+D` for the address, `Ctrl+Tab` or `Ctrl+PgDn` for the next tab, `Ctrl+Shift+T` for the closed one, `Ctrl+N` for a window, `F3` for the next find, `Ctrl+S`, `Ctrl+U`, `Ctrl+F5`. `?` in front of the words always searches. A page gets most shortcuts first, so Ctrl+B is bold in an editor and the sidebar elsewhere. All of them can be changed. The side buttons of a mouse go back and forward, a right click on the arrows shows the list, and a hidden sidebar comes out at the edge of the window.
- **Your own scripts and styles.** Put a `.js` or `.css` file in a folder and it runs on the pages you choose.

## Install

You need Qt 6.10 or newer with Qt WebEngine (tested with 6.12), Rust, `lld` and `curl`. For saving passwords and AI keys also `libsecret` and a keyring (GNOME Keyring, KWallet, KeePassXC). Sites can learn your location, if you allow it, only when `geoclue` is installed.

Arch Linux:

    sudo pacman -S --needed qt6-webengine qt6-declarative rust lld curl libsecret sqlite
    cd packaging && makepkg -si

Other distributions, for your user only:

    packaging/install.sh          # installs into ~/.local
    packaging/install.sh remove   # and takes it away again

To only try it: `cargo run --release`.

## Connect an AI

Settings → Ask AI, click a service, paste a key if it needs one, choose a model. You can connect several and switch between them in the panel.

What is sent where: nothing until you ask. Then your question, and the text of the page if "Let it read this page" is on, go only to the service whose name you see in the panel. With a model on your computer nothing leaves it. The AI can only answer: it can't click, open pages or read files. Keys are kept in the system keyring, never in the settings file.

## Let an agent do it

Two ways to give an agent a job, and both look the same in the browser:

- **In the browser.** *Agents* at the side (`Ctrl+Shift+J`), write what you want, Enter. The Claude Code on your computer does it, with your account there. It gets this browser and nothing else: no files, no commands, no other connections.
- **In a terminal.** Any agent with browser-mcp, such as Claude Code. Its jobs appear in the same list. The browser connects by itself at every start.

Each job has its own tabs, grouped at the end of the sidebar. They run behind yours, signed in where you are, and leave the screen and the keyboard to you, unless you ask to be shown a tab. An agent can't see your tabs. It can search your history and bookmarks. Right-click one and choose *Give to …* to lend it; it is yours again when the job ends.

- **Pause, stop, take over.** On the job, and above the page when you look at a tab it works in.
- **When it needs you** the button in the toolbar says so, and the question stands above the page. The browser draws it, so a page can't fake it or answer it.
- **What it did** is kept step by step, without the texts it typed. Clearing the history clears it too.
- **When it asks first** is up to you, in Settings → Extensions and agents: *Never*, *Before risky steps* (pay, send, delete, sign in, give access, hand over a file, run code) or *Also on every new site*. With *Never*, a dishonest page could talk an agent into something. Put your bank on the list of sites it must never see.

Always, whatever you choose: only web addresses, never a blocked site, no saved passwords, no hidden files, nothing in private windows. An agent may give a page files from your download folder, and no others.

One thing to know: while *Let an agent run its own code on pages* is on, that code sees what the page itself sees. That includes most cookies of that site and what is typed into its fields. Turn it off if that is too much. Most jobs work without it.
 Risky steps are recognised by the words on the button in nine languages and by what the form contains, so an unusual button can slip through.

While a job given here runs, it costs one `claude` and one `node` process, together about 160 MB. They end with the job, with *Stop* and with the browser.

How it works: `src/agent.rs` keeps the connection to browser-mcp, `src/worker.rs` runs Claude Code, `ui/Agents.qml` holds the jobs, `ui/Agent.qml` does the work and decides what is allowed. The page scripts are read from the folder that browser-mcp prepares (`~/.local/share/browser-mcp/extension-chromium`), so they always fit the installed version. browser-mcp has to accept the origin `builtin-agent://browser`. Not there: real keys (they are yours), starting downloads, cookies. A real mouse click works on the page itself, not inside frames.

## Coming from another browser

Settings → General → *Bring bookmarks and history from another browser* and click the browser. It finds Firefox, LibreWolf, Zen, Floorp, Waterfox, Chrome, Chromium, Brave, Edge, Vivaldi and Opera, reads a copy of their files (with `sqlite3`) and changes nothing there. Folders come along. From any other browser, export the bookmarks to an HTML file and choose *A bookmarks file*.

Passwords: export them to a CSV file (Chrome, Firefox or Dashlane), then Settings → Passwords → Import. Delete the file afterwards, because anyone can read it.

## Passwords

They are kept in the system keyring under the site's name, never in a file of the browser. Click a field for the user name or password, the key in the address field, or press Ctrl+Shift+L, and choose a login. Nothing is filled in without that, and only on encrypted pages of the same registered domain (`accounts.example.com` and `www.example.com` share logins, `example.com.evil.net` gets nothing).

Dashlane works through its own command line program, which can only read. The browser never sees your master password:

1. Download `dcli-linux-x64` from [its releases](https://github.com/Dashlane/dashlane-cli/releases/latest) and compare `sha256sum ~/Downloads/dcli-linux-x64` with the sum shown next to the file there.
2. `install -Dm755 ~/Downloads/dcli-linux-x64 ~/.local/bin/dcli`
3. `~/.local/bin/dcli sync`, and sign in.

## Files

| Where | What |
|---|---|
| `~/.config/browser/settings.json` | settings that differ from the normal ones |
| `~/.config/browser/scripts/` | your scripts (`.js`) and styles (`.css`) |
| `~/.local/share/browser/` | bookmarks, history, tabs, data of sites |
| `~/.cache/browser/` | filter lists and saved parts of sites |

A script says where it runs in the same way as in Tampermonkey:

    // ==UserScript==
    // @match https://example.com/*
    // ==/UserScript==
    document.title = "Hello"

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
- Speak other languages than English in its menus.
- Run most Chrome extensions. Loading unpacked ones is experimental; those you add load by themselves at every start.
- Promise YouTube without ads. uBlock Origin's rules for it are used, but YouTube keeps changing and a few of uBlock's methods need a real extension.
- Open every page: with the PDF viewer on, the engine freezes on a few, such as adblock-tester.com. Close the tab, or turn PDF files off in Settings → Websites.
- Run on Windows or macOS. It is only tested on Linux.

Security updates of the engine come with your distribution's Qt WebEngine package, so keep it updated.

## Work on it

    cargo test
    cargo build --release
    tests/window/run.sh     # clicks through the real window on a hidden desktop, 30 suites, about 25 minutes

`src/ai.rs` talks to the AI services, `src/blocker.rs` blocks requests, `src/store.rs` keeps files, `src/vault.rs` and `src/logins.js` handle passwords, `Main.qml` is the window and `ui/` its parts. A new setting is one line in `ui/Cfg.qml` and one in `ui/SettingsPage.qml`.

## Made with

Qt WebEngine and Chromium, CXX-Qt, uBlock Origin with its filters (GPL 3.0), EasyList and EasyPrivacy (GPL 3.0 or CC BY-SA 3.0), Brave's adblock-rust (MPL 2.0), the Public Suffix List (MPL 2.0, through the `addr` crate), Mozilla's Readability (Apache 2.0), Tabler Icons (MIT) and Source Sans 3 (SIL OFL). Their licences are in `assets/licenses`. `assets/ublock.json` is made from uBlock Origin by `tools/ublock.mjs`, so a published version of the whole has to be under the GPL 3.0 as well.
