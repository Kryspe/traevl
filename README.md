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

*Trævl* is Danish for a thread or a fibre. On the computer it is a window of its own on the engine of the Firefox you have installed: Firefox draws the pages and runs the extensions, everything around them is Trævl. The [phone versions](#on-the-phone) are apps of their own with the same look. There is no account, no telemetry and no company behind it.

It is a young project made by one person. Read [What it can't do](#what-it-cant-do) before you make it your only browser. It isn't made or approved by Mozilla.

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

You need Firefox 162 or newer from your distribution or from Mozilla (not as Snap or Flatpak), `curl` and `unzip`. For saving passwords and AI keys also `secret-tool` from `libsecret` and a keyring (GNOME Keyring, KWallet or KeePassXC). There is nothing to compile.

```sh
sudo pacman -S --needed git firefox curl unzip libsecret   # Arch, CachyOS, EndeavourOS
git clone https://github.com/Kryspe/traevl
cd traevl
packaging/install.sh          # for your user only, without root. Again after `git pull` it updates
packaging/install.sh remove   # takes it away again, your data stays
```

It brings uBlock Origin from Mozilla's shop with it. Your Firefox and its data stay as they are, Trævl has a profile of its own. Security updates of the engine come with your Firefox, so keep it updated and start Trævl again after that.

<details>
<summary>What is worth adding</summary>

| Package | What for |
| --- | --- |
| `ollama` | an AI on your computer, free and offline |
| `hunspell-en_us` and others | spelling in your languages |
| `libnotify` | notifications of sites |
| `xdg-desktop-portal` | the file and print dialogs of your desktop |

</details>

<details>
<summary>Coming from Trævl 0.3 or older?</summary>

Until December 2026 the desktop version was drawn by Chromium through Qt WebEngine. It is still in the branch [`qt`](https://github.com/Kryspe/traevl/tree/qt). The new one has its own profile next to it: **Settings → General → Bring bookmarks and history from another browser** takes over bookmarks, history, open tabs, settings and scripts. Saved passwords are shared, because they are in your keyring.

</details>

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

Each job has its own tabs, together at the end of the sidebar. They run behind yours, signed in where you are, and leave the screen and the keyboard to you, unless you ask to be shown a tab. An agent can't see your tabs. It can search your history and bookmarks. Right-click one and choose *Give to …* to lend it; it is yours again when the job ends.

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

In `desktop/chrome/content/`, `link.sys.mjs` keeps the connection to browser-mcp, `jobs.sys.mjs` holds the jobs, runs Claude Code and decides what is allowed, `tools.sys.mjs` does the work and `agents.js` shows it. The page scripts are read from the folder that browser-mcp prepares (`~/.local/share/browser-mcp/extension`), so they always fit the installed version. browser-mcp has to accept the origin `builtin-agent://browser`.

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
<summary><b>Privacy and blocking</b> · 13</summary>

- **Ads and trackers** are blocked by the complete uBlock Origin, with all its lists, your own rules and its button in the toolbar. The tracker lists of Firefox work beside it and tracking codes are taken off addresses. If you'd rather have a faster start, Settings → Privacy → Ad blocker has a light one: the blocker inside Firefox with the lists EasyList and EasyPrivacy. It halves the start and saves 100 to 200 MB, but it only stops requests, so empty boxes and ads inside videos can stay.
- **Cookies of other sites** are kept apart: a company that is on many sites gets a new jar on each of them.
- **The page you are reading** stays between you and the site. Others learn only which site you come from, even where the page would tell them more, and tracking codes like `utm_source`, `fbclid` and Instagram's `igshid` are taken off links.
- **Global Privacy Control** tells sites not to sell your data.
- **Look-alike addresses** show their real name: аpple.com with a Cyrillic а appears as `xn--pple-43d.com`.
- **You look like everybody else.** Sites see a common computer: even page sizes, a few common fonts, a general graphics card, Iceland's clock and noise instead of a readable canvas. It is the protection of Tor and Mullvad Browser, and it is on in every window. Where a site breaks, the lock in the address field turns it off for that site. Only dark or light stays your choice.
- **Your home network is closed.** A site has to ask before it reaches programs on your computer, your router or your printer.
- **Private windows** keep nothing after they are closed.
- **A kill switch.** `Ctrl+Alt+Shift+K` closes the browser at once and deletes history, sign-ins, open tabs, permissions and all that sites stored. Bookmarks, saved passwords, extensions and settings stay. If the computer goes off halfway, the next start finishes it.
- **Forget everything** at each close, if you want.
- **Sites are kept apart** in processes of their own, also when one sits inside another.
- **Encrypted only.** A page without an encrypted connection opens only after you agree. Names of sites are looked up encrypted too, at Quad9 instead of your internet provider. Settings → Privacy turns either off, for example where a hotel network blocks it.

</details>

<details>
<summary><b>Tabs and windows</b> · 14</summary>

- **Vertical tabs** at the side, or a row at the top. Pinned ones come first. The hidden sidebar comes out at the edge of the window.
- **Groups** with a name and a colour. Drag tabs in and out, fold a group with a click on its name, move it as a whole. A link from a tab in a group opens in the group.
- **Several tabs at once:** choose them with `Ctrl` or `Shift` and a click, then group, move or close them together.
- **Everything is back after a restart**, with groups and with Back and Forward of every tab.
- **A second window** with `Ctrl+N`, or from the menu of a link or a tab.
- **Two pages side by side** with `Ctrl+Alt+S`.
- **Workspaces**, such as School and Work, each with its own list of tabs. Switch with a click above the tabs or with `Ctrl+Alt+W`. Nothing is closed, the hidden tabs rest like any other.
- **As smooth as your screen**, and easy on the battery: while you scroll, point or type, as many pictures a second are drawn as the screen shows. When you only watch, and on battery, 60. You can also choose full speed, 120 or 60 for always. More than 60 needs “Look like everybody else” turned off, because the speed of your screen would give you away. Two fingers to the side go back and forward.
- **Little memory:** hidden tabs are paused after a quarter of an hour. The ten you used last stay loaded, the others are unloaded after two hours, unless something is written in them. Both numbers are yours to choose.
- **Sites that never sleep**, such as a chat.
- **Downloads in the toolbar:** how much is done, how fast it goes and how long it will take.
- **Each site keeps its own size.**
- **When a page doesn't load**, it says why in plain words, and one click finds out whether it is your connection or the site.
- **Closed tabs** come back with `Ctrl+Shift+T`, also after a restart.

</details>

<details>
<summary><b>Extensions and tools for developers</b> · 4</summary>

- **Real extensions** from [Mozilla's shop](https://addons.mozilla.org/firefox/), with their buttons, menus and shortcuts: open a page there and click *Add to Firefox*. They have to be signed by Mozilla, as in Firefox.
- **The developer tools of Firefox** with `F12`, in a window of their own.
- **Your own scripts and styles** for the pages you choose, see [Files](#files).
- **Agents** can use the browser through [browser-mcp](#agents).

</details>

<details>
<summary><b>Passwords</b> · 6</summary>

- **Saved in your system keyring**, never in a file of the browser.
- **Filled in by one click on the field** when the site has just one login. With more of them you choose from a list, and a page never gets anything by itself. It works only on encrypted pages of the same registered domain, or of the same company for a few such as Google and Microsoft. When a site asks for the password on the next step, it follows by itself. `example.com.evil.net` gets nothing.
- **Strong new ones** are suggested and saved at once, so they can't get lost.
- **Your password manager** works as an extension. It can turn off Trævl's own offers to save.
- **Import** from Chrome, Firefox or Dashlane.
- **Security keys** (FIDO2) work too.

</details>

<details>
<summary><b>Reading and writing</b> · 5</summary>

- **Reader:** a click on the book in the address field, or `Ctrl+Alt+R`, leaves only the article.
- **Spelling** is checked with the dictionaries of your system. Nothing you write leaves the computer.
- **Find in page**, zoom, full screen, PDF viewer.
- **Print** on paper with `Ctrl+Alt+P`, or save the page as a PDF with `Ctrl+P`.
- **Dark pages:** make all sites dark, if you like.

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

### How much memory, and how fast?

The same six real sites open, all browsers with ad blocking, measured once on 30 December 2026 on one laptop. Speedometer 3.1 says how fast web apps run, more is better. Trævl was measured with “Look like everybody else” off, because with it on pages get no exact clock and Speedometer can't count:

| Browser | Memory | Speedometer |
| --- | --- | --- |
| Chrome | 0.97 GB | 25.2 |
| **Trævl** | **1.15 GB** | **21.7** |
| LibreWolf | 1.42 GB | 17.9 |
| Firefox | 1.55 GB | 21.2 |
| Zen | 1.64 GB | 20.8 |

`desktop/measure/cost.py` measures it.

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
<summary>How do I add Dashlane, Bitwarden or another extension?</summary>

Open its page on [addons.mozilla.org](https://addons.mozilla.org/firefox/) and click *Add to Firefox*. Trævl shows what it wants to do and asks you. Manage it in **Settings → Extensions and agents**.

</details>

<details>
<summary>Netflix or Spotify doesn't play</summary>

Look at **Settings → Websites → Protected video**, it has to be on. The first such service downloads Google's Widevine, which takes a moment, then load the page again. Some services still refuse browsers they don't know.

</details>

<details>
<summary>Why not simply use Firefox or Chromium?</summary>

You can, they are good. Trævl is for people who like Firefox's engine and extensions, but want vertical tabs, workspaces, agents and an AI of their own choice in a small window without anything extra.

</details>

## Files

| Where | What |
| --- | --- |
| `~/.local/share/traevl-profile/` | everything: settings, bookmarks, history, tabs, extensions, data of sites |
| `~/.local/share/traevl-profile/scripts/` | your scripts (`.js`) and styles (`.css`) |
| `~/.local/lib/traevl/` | the program itself |

A script says where it runs in the same way as in Tampermonkey:

```js
// ==UserScript==
// @match https://example.com/*
// ==/UserScript==
document.title = "Hello"
```

A style does it with `/* @match https://example.com/* */`, and without it runs everywhere.

## What it can't do

- Run without Firefox. A big new version of Firefox can also change something the window stands on. If something looks wrong after an update of Firefox, update Trævl too.
- Sync between devices.
- Move a tab to another window without loading it again.
- Show your tab groups to extensions.
- Make you anonymous. Sites still see your IP address, and few people use Trævl, so its users are a small crowd to hide in. Use Tor Browser for that.
- Speak other languages than English in its menus.
- Run extensions made only for Chrome.
- Run on Windows or macOS.
- On phones: the apps were tested on emulated phones, not yet on real ones.

## Work on it

The desktop version is in `desktop/`: JavaScript and CSS on the engine of Firefox, no build and no packages. `desktop/bin/traevl` starts it right from the folder.

- `chrome/content/window.js` is the window, `tabs.js` the tabs, `settings.js` the settings, `ai.sys.mjs` talks to the AI services and `vault.sys.mjs` to the keyring. A new setting is one line in `cfg.sys.mjs` and one in `settings.js`.
- `chrome/content/ext/` tells extensions about the windows, tabs and buttons. Their menus and shortcuts are Firefox's own files, used from where Firefox has them.
- `bin/traevl-gecko` takes Firefox's defaults from Firefox. **Never start the window without it:** pages would have no sandbox.

```sh
python3 desktop/test/tabs.py      # clicks through the real window on a hidden desktop
```

The tests need `gamescope`. There are about twenty, run them one at a time. Some want `ublock-origin.xpi` and `dashlane.xpi` from Mozilla's shop in `desktop/ext/`.

The phone apps are in `android/` (Kotlin, Jetpack Compose) and `ios/` (Swift, SwiftUI). GitHub builds both after every change and uses them on an emulated phone:

```sh
android/ublock.sh && gradle -p android assembleArm64Debug           # needs the Android SDK and Gradle 9.9
ios/ublock.sh && xcodegen generate --spec ios/project.yml           # needs a Mac with Xcode 26
```

## Licences

Trævl is free software under the [GNU GPL 3.0](LICENSE), with one exception: the files in `desktop/chrome/content/ext/` started from Firefox for Android and stay under the [Mozilla Public License 2.0](https://www.mozilla.org/MPL/2.0/). As an additional permission under section 7 of that licence, the Android app may be combined with Google's Play services libraries.

The desktop version uses the engine and parts of the installed Firefox (MPL 2.0), Tabler Icons (MIT) and Source Sans 3 (SIL OFL), whose licences are next to the fonts. The installer brings the unchanged uBlock Origin (GPL 3.0) from Mozilla's shop. Firefox is a trademark of the Mozilla Foundation.

The Android app holds GeckoView (MPL 2.0), uBlock Origin (GPL 3.0), AndroidX and Kotlin (Apache 2.0), and `play-services-fido` from Google, which isn't free software: GeckoView needs it for security keys. The iPhone app holds uBlock Origin Lite (GPL 3.0). Both blockers are the unchanged releases of their author, taken at build time by `android/ublock.sh` and `ios/ublock.sh`.
