<p align="right"><a href="README.md">English</a> · <strong>Česky</strong></p>

<p align="center"><img src="packaging/traevl.svg" width="132" alt="Trævl: uzel uvázaný z jedné tyrkysové nitky"></p>

<h1 align="center">Trævl</h1>

<p align="center">Lehký webový prohlížeč, který blokuje reklamy, drží vaše karty pohromadě a mluví s <strong>vaší vlastní</strong> AI.<br>Pro Linux, Android a iPhone.</p>

<p align="center">
  <a href="#instalace"><strong>Instalace</strong></a> ·
  <a href="#v-telefonu">V telefonu</a> ·
  <a href="#zeptat-se-ai">Zeptat se AI</a> ·
  <a href="#agenti">Agenti</a> ·
  <a href="#co-všechno-umí">Co všechno umí</a> ·
  <a href="#co-neumí">Co neumí</a>
</p>

*Trævl* je dánsky nitka nebo vlákno. Stránky vykresluje Chromium přes Qt WebEngine. Všechno kolem nich, od karet po seznam hesel, je napsané v Rustu a QML. [Verze pro telefony](#v-telefonu) jsou samostatné aplikace se stejným vzhledem. Nepotřebujete žádný účet, nic se nikam nehlásí a nestojí za tím žádná firma.

Je to mladý projekt jednoho člověka. Než si z něj uděláte jediný prohlížeč, přečtěte si, [co neumí](#co-neumí). Rozhraní je zatím jen v angličtině.

<p align="center">
  <img src=".github/readme/ask.webp" width="88%" alt="Článek o rybnících a vedle něj panel AI, který ve čtyřech řádcích vysvětluje, proč led vzniká nahoře">
  <br><sub>Zeptejte se na stránku, kterou právě čtete. Odpovídá AI, kterou si sami připojíte, třeba i ta ve vašem počítači.</sub>
</p>

<p align="center">
  <img src=".github/readme/agents.webp" width="44%" alt="Seznam agentů s hotovou prací: dva notebooky, nejlepší je tučně, a co ještě chybí">
  <img src=".github/readme/split.webp" width="44%" alt="Dvě stránky vedle sebe, článek a obchod"><br>
  <img src=".github/readme/reader.webp" width="44%" alt="Čtečka: jen text článku na tmavém pozadí">
  <img src=".github/readme/settings.webp" width="44%" alt="Nastavení s vyhledáváním a několika řádky"><br>
  <sub>Práce hotová od agenta, dvě stránky vedle sebe, čtečka a nastavení. Všechny stránky na obrázcích jsou vymyšlené.</sub>
</p>

## Instalace

### Linux

Potřebujete Qt 6.10 nebo novější s Qt WebEngine (vyzkoušeno s 6.12), Rust, `lld` a `curl`. K ukládání hesel a klíčů k AI také `libsecret` a klíčenku (GNOME Keyring, KWallet nebo KeePassXC).

**Arch, CachyOS, EndeavourOS**

```sh
sudo pacman -S --needed git qt6-webengine qt6-declarative rust lld curl libsecret sqlite
git clone https://github.com/Kryspe/traevl
cd traevl/packaging && makepkg -si
```

**Ostatní distribuce**, jen pro vašeho uživatele a bez roota:

```sh
git clone https://github.com/Kryspe/traevl
cd traevl
packaging/install.sh          # nainstaluje do ~/.local
packaging/install.sh remove   # a zase odebere
```

Jen na vyzkoušení stačí `cargo run --release`.

<details>
<summary>Co se vyplatí přidat</summary>

| Balíček | K čemu je |
| --- | --- |
| `ollama` | AI ve vašem počítači, zdarma a bez internetu |
| `libnotify` | oznámení ze stránek |
| `xdg-desktop-portal` | výběr souborů v samostatném procesu |
| `geoclue` | poloha pro stránky, kterým ji povolíte |
| `libarchive` | chráněné video (Widevine) |

</details>

Bezpečnostní opravy jádra přicházejí s balíčkem Qt WebEngine z vaší distribuce, proto ho aktualizujte.

### Android

Android 10 nebo novější. Stáhněte aplikaci v telefonu a soubor otevřete:

- **[traevl-android-arm64.apk](https://github.com/Kryspe/traevl/releases/latest/download/traevl-android-arm64.apk)** pro téměř každý telefon z posledních let
- [traevl-android-arm32.apk](https://github.com/Kryspe/traevl/releases/latest/download/traevl-android-arm32.apk), pokud telefon napíše, že první soubor není kompatibilní

Telefon se jednou zeptá, jestli váš dosavadní prohlížeč smí instalovat aplikace. Novou verzi nainstalujete stejně, karty a záložky zůstanou. Aplikace nové verze sama nehledá, proto sledujte [vydání](https://github.com/Kryspe/traevl/releases): přinášejí i bezpečnostní opravy jádra.

### iPhone

iOS 18.6 nebo novější. V App Storu aplikace není, takže **[traevl-iphone.ipa](https://github.com/Kryspe/traevl/releases/latest/download/traevl-iphone.ipa)** musíte podepsat vlastním účtem Apple. Z Windows a macOS to umí [AltStore](https://altstore.io) a [Sideloadly](https://sideloadly.io), i z Linuxu [xtool](https://github.com/xtool-org/xtool):

```sh
xtool install --usb traevl-iphone.ipa
```

S bezplatným účtem Apple platí podpis sedm dní, potom aplikaci nainstalujte znovu přes tu starou. Předtím ji nemažte, přišli byste o karty a záložky.

## Přechod z jiného prohlížeče

**Settings → General → Bring bookmarks and history from another browser** najde Firefox, LibreWolf, Zen, Floorp, Waterfox, Chrome, Chromium, Brave, Edge, Vivaldi a Operu. Čte kopii jejich souborů a nic v nich nemění. Složky záložek se přenesou taky.

Hesla vyexportujte do souboru CSV (Chrome, Firefox nebo Dashlane) a načtěte je přes **Settings → Passwords → Import**. Soubor pak smažte, protože si ho může přečíst kdokoli.

## Zeptat se AI

`Ctrl+J` otevře vedle stránky panel. V **Settings → Ask AI** klepněte na službu, vložte klíč, pokud ho potřebuje, a vyberte model. Připojit jich můžete několik a přepínat mezi nimi.

| Ve vašem počítači, zdarma | S vaším klíčem | S vaším předplatným |
| --- | --- | --- |
| Ollama, LM Studio, llama.cpp a cokoli dalšího, co mluví formátem OpenAI | Anthropic, OpenAI, Google Gemini, OpenRouter, Mistral, Groq, DeepSeek, xAI | Claude Code, pokud ho máte nainstalovaný a jste v něm přihlášení |

Dokud se nezeptáte, nic se neodesílá. AI umí jen odpovídat: na nic neklepne, neotevře stránku a nečte soubory.

## Agenti

Práci můžete agentovi zadat dvěma způsoby. V prohlížeči vypadají oba stejně:

- **V prohlížeči.** Vlevo *Agents* (`Ctrl+Shift+J`), napište, co chcete, a stiskněte Enter. Práci udělá Claude Code ve vašem počítači pod vaším účtem. Dostane jen tenhle prohlížeč a nic dalšího: žádné soubory, příkazy ani jiná připojení.
- **V terminálu.** Libovolný agent s [browser-mcp](https://github.com/Kryspe/browser-mcp), například Claude Code. Jeho práce se objeví ve stejném seznamu. Prohlížeč se připojí při každém startu sám.

Každá práce má vlastní karty na konci postranního panelu. Běží za vašimi, přihlášené tam, kde jste přihlášení vy, a obrazovku i klávesnici nechávají vám. Vaše karty agent nevidí, může ale hledat v historii a záložkách. Když mu chcete některou kartu půjčit, klepněte na ni pravým tlačítkem a zvolte *Give to …*. Po skončení práce je zase vaše.

- **Pozastavit, zastavit, převzít** jde u práce v seznamu i nad stránkou, na které agent pracuje.
- **Když vás potřebuje**, ukáže to tlačítko na liště a otázka se objeví nad stránkou. Kreslí ji prohlížeč, takže ji stránka nemůže napodobit ani na ni odpovědět.
- **Co udělal**, zůstává zapsané krok za krokem, bez textů, které napsal. Smaže se spolu s historií.
- **Kdy se má ptát**, určujete vy v Settings → Extensions and agents: *Never* (nikdy), *Before risky steps* (před rizikovými kroky, to je výchozí: platba, odeslání, smazání, přihlášení, udělení přístupu, předání souboru, spuštění kódu) nebo *Also on every new site* (i na každém novém webu). Při volbě *Never* může nepoctivá stránka agenta k něčemu přemluvit. Banku si dejte na seznam webů, které nesmí nikdy vidět.

Vždy platí: jen webové adresy, žádný zakázaný web, žádná uložená hesla, žádné skryté soubory a nic v soukromých oknech. Soubory může agent stránce předat jen ze složky se staženými soubory.

Dokud je zapnuté *Let an agent run its own code on pages*, vidí kód agenta totéž co stránka sama, tedy i většinu jejích cookies a text v polích. Většina prací se bez toho obejde, takže to můžete vypnout.

Rizikové kroky se poznávají podle slov na tlačítku v devíti jazycích a podle obsahu formuláře. Neobvyklé tlačítko tedy může proklouznout.

## V telefonu

<p align="center">
  <img src=".github/readme/phone.webp" width="96%" alt="Čtyři obrazovky telefonu: úvodní stránka s uzlem, odpověď AI o ledu, nabídka nad článkem a nastavení"><br>
  <sub>Třikrát iPhone, vpravo Android</sub>
</p>

| | Android | iPhone |
| --- | --- | --- |
| Jádro | Firefox (GeckoView) | Safari (WebKit), jak to chce Apple |
| Blokování | úplný uBlock Origin | uBlock Origin Lite |
| Zeptat se AI | s vaším klíčem nebo serverem ve vaší síti | stejně |
| Karty, soukromé karty, záložky, historie, hledání na stránce, stahování | ano | ano |
| Otevírání odkazů z jiných aplikací | ano, jako hlavní prohlížeč | ne, každou takovou aplikaci musí schválit Apple |

Adresní řádek je dole, kam dosáhne palec. Agenti, dvě stránky vedle sebe, čtečka a seznam hesel jsou jen v počítači a mezi zařízeními se nic nesynchronizuje. Aplikaci v iPhonu chvíli trvá úplně první spuštění, protože si před otevřením první stránky připraví seznamy pro blokování.

## Co všechno umí

Tohle je verze pro počítač.

<details>
<summary><b>Soukromí a blokování</b> · 10</summary>

- **Reklamy a sledování** blokuje podle seznamů uBlock Originu včetně jeho oprav pro jednotlivé weby. Můžete přidat vlastní seznamy a pravidla.
- **Cookies cizích webů** jsou blokované.
- **Global Privacy Control** říká webům, aby vaše údaje neprodávaly.
- **Podvržené adresy** ukáže pravým jménem: аpple.com s azbukovým а vypadá jako `xn--pple-43d.com`.
- **Hůř rozpoznatelný počítač:** obrázky a zvuk, které si weby měří, vycházejí na každém webu a po každém spuštění trochu jinak. Weby vidí jen běžná písma, 8 procesorů, plnou baterii a obecnou grafickou kartu.
- **Soukromá okna** jsou samostatné programy a s běžným oknem nic nesdílejí.
- **Všechno zapomenout** může při každém startu, když budete chtít.
- **Weby jsou oddělené** ve vlastních procesech, i když je jeden vložený do druhého.
- **Napsané adresy se otevírají šifrovaně.** Nikdy se neotevřou bez šifrování jen proto, že jsou tak v historii.
- **Místní stránky** nedostanou z disku žádný další soubor, dokud nepovolíte jejich složku.

</details>

<details>
<summary><b>Karty a okna</b> · 12</summary>

- **Svislé karty** na boku, připnuté nahoře. Skrytý panel vyjede u okraje okna.
- **Po restartu je všechno zpátky**, včetně Zpět a Vpřed u každé karty.
- **Druhé okno** přes `Ctrl+N` nebo z nabídky odkazu či karty.
- **Dvě stránky vedle sebe** přes `Ctrl+Alt+S`.
- **Pracovní prostory**, třeba Škola a Práce, každý s vlastním seznamem karet. Přepnete je klepnutím nad kartami nebo přes `Ctrl+Alt+W`. Nic se nezavírá, skryté karty odpočívají jako všechny ostatní.
- **Plynulý jako váš displej:** stránky se kreslí i 240krát za sekundu a víc, samotný Qt WebEngine zůstává na 60. Když se jen díváte, a také na baterii, sám zpomalí na 60. Napořád jde vybrat i plná rychlost, 120 nebo 60. Na touchpadu se stránka drží prstů a po jejich zvednutí plynule dojede. Kde web ukazuje jedno video po druhém, jedno přejetí je jedno video. Dva prsty do strany vrací zpět a posouvají vpřed jako ve Firefoxu.
- **Málo paměti:** skryté karty se po čtvrthodině pozastaví. Deset naposledy použitých zůstává načtených, ostatní se po dvou hodinách uvolní, pokud v nich není nic rozepsaného. Obě čísla si můžete změnit.
- **Weby, které nikdy neusnou**, třeba chat.
- **Stahování v horní liště:** kolik je hotovo, jak rychle to jde a jak dlouho ještě potrvá.
- **Každý web si pamatuje vlastní velikost.**
- **Když se stránka nenačte**, prohlížeč srozumitelně řekne proč a jedním klepnutím zjistí, jestli je chyba u vás, nebo u webu.
- **Zavřené karty** vrátí `Ctrl+Shift+T`, i po restartu.

</details>

<details>
<summary><b>Hesla</b> · 6</summary>

- **Ukládají se do systémové klíčenky**, nikdy do souboru prohlížeče.
- **Vyplní se jedním kliknutím do pole**, když máte pro web jen jedno přihlášení. Jinak si vyberete ze seznamu a stránka sama od sebe nikdy nic nedostane. Funguje to pouze na šifrovaných stránkách stejné domény, u několika firem jako Google a Microsoft i na jejich dalších doménách. Když se web zeptá na heslo až v dalším kroku, doplní se samo. `example.com.evil.net` nedostane nic.
- **Silná nová hesla** prohlížeč navrhne a hned uloží, takže se neztratí.
- **Dashlane** funguje přes vlastní program pro příkazovou řádku, který umí jen číst. Postup je [níže](#otázky).
- **Import** z Chromu, Firefoxu nebo Dashlane.
- **Bezpečnostní klíče** (FIDO2) fungují taky.

</details>

<details>
<summary><b>Čtení a psaní</b> · 5</summary>

- **Čtečka:** klepnutím na knihu v adresním řádku nebo přes `Ctrl+Alt+R` zůstane jen článek.
- **Pravopis** kontroluje v jazycích vašeho počítače se slovníky LibreOffice. Nic z toho, co píšete, počítač neopustí.
- **Hledání na stránce**, zvětšení, celá obrazovka, prohlížeč PDF a uložení do PDF.
- **Tmavé stránky:** ztmavit jde všechny weby.
- **Vlastní skripty a styly** pro stránky, které si vyberete, viz [Soubory](#soubory).

</details>

<details>
<summary><b>Vzhled a ovládání</b> · 7</summary>

- **Barva zvýraznění** z kola, světlý i tmavý vzhled, tři hustoty.
- **Nastavení s hledáním.** Nejdřív to běžné, zbytek čeká pod *More settings*.
- **Adresy se doplňují samy** z vaší historie. První je to, co používáte často a v poslední době.
- **Zkratky pro hledání:** `yt lofi` hledá na YouTube, `gh rust` na GitHubu a `w rybník` na Wikipedii. Můžete si přidat vlastní.
- **Zkratky, které znáte** z Chromu a Firefoxu, a všechny se dají změnit. Většinu dostane nejdřív stránka, takže `Ctrl+B` je v editoru tučné písmo a jinde postranní panel.
- **Boční tlačítka myši** listují zpět a vpřed, pravé tlačítko na šipkách ukáže seznam.
- **Vrátit zpět** jde zavřené karty, smazanou historii, odebrané záložky i nastavení.

</details>

### Kolik zabere paměti?

Stejných šest otevřených webů (zprávy, wiki, kód), změřeno 26. prosince 2026 na jednom notebooku:

| Prohlížeč | Paměť |
| --- | --- |
| Chromium | 815 MB |
| **Trævl** | **880 MB** |
| Firefox | 1360 MB |
| LibreWolf | 1520 MB |

Od té doby se oddělují i weby vložené do stránky, což přidá asi 15 %.

## Otázky

<details>
<summary>Co zůstává v mém počítači a co kam odchází?</summary>

| Co děláte | Co zůstává u vás | Co kam odchází |
| --- | --- | --- |
| Prohlížíte weby | historie, záložky, karty, cookies | Weby o vás vědí totéž co u každého jiného prohlížeče. Seznamy k blokování se stahují od jejich autorů. |
| Píšete do adresního řádku | návrhy pocházejí jen z vaší historie a záložek | Nic, dokud nestisknete Enter. Potom jdou slova vyhledávači, který jste si vybrali. |
| Ptáte se AI | klíče v systémové klíčence | Vaše otázka, a pokud je zapnuté *Let it read this page*, i text stránky jdou službě, jejíž jméno vidíte v panelu. S modelem ve vašem počítači neodchází nic. |
| Zadáte práci agentovi | kroky, které udělal | Co přečte, jde výrobci agenta, u Claude Code společnosti Anthropic. |
| Uložíte heslo | heslo v systémové klíčence | Nic. |

Trævl sám neposílá žádné statistiky ani hlášení.

</details>

<details>
<summary>Jak připojím Dashlane?</summary>

1. Stáhněte `dcli-linux-x64` z [vydání](https://github.com/Dashlane/dashlane-cli/releases/latest) a porovnejte výstup `sha256sum ~/Downloads/dcli-linux-x64` se součtem uvedeným u souboru.
2. Spusťte `install -Dm755 ~/Downloads/dcli-linux-x64 ~/.local/bin/dcli`.
3. Spusťte `~/.local/bin/dcli sync` a přihlaste se.

Prohlížeč vaše hlavní heslo nikdy neuvidí. Přihlašovací údaje umí číst, nové přidávat neumí. Protože programu od Dashlane trvá odpověď sekundu i déle, údaje pro daný web se načtou, jakmile se objeví přihlašovací formulář. Čekají nejvýš deset minut v paměti, nikdy v souboru.

</details>

<details>
<summary>Nehraje Netflix nebo Spotify</summary>

Zapněte **Settings → Websites → Protected video**. Stáhne se Widevine od Googlu, k čemuž je potřeba `bsdtar` z balíčku libarchive. Některé služby prohlížeče, které neznají, i tak odmítnou.

</details>

<details>
<summary>Proč nepoužít prostě Firefox nebo Chromium?</summary>

Klidně můžete, jsou dobré. Trævl je pro lidi, kteří chtějí svislé karty, blokování a AI podle vlastního výběru bez pěti rozšíření a mají rádi program, který se dá celý přečíst.

</details>

## Soubory

| Kde | Co |
| --- | --- |
| `~/.config/traevl/settings.json` | nastavení, která se liší od výchozích |
| `~/.config/traevl/scripts/` | vaše skripty (`.js`) a styly (`.css`) |
| `~/.local/share/traevl/` | záložky, historie, karty, data webů |
| `~/.cache/traevl/` | seznamy k blokování a uložené části webů |

Skript říká, kde má běžet, stejně jako v Tampermonkey:

```js
// ==UserScript==
// @match https://example.com/*
// ==/UserScript==
document.title = "Ahoj"
```

U stylu slouží stejně `/* @match https://example.com/* */`. Bez něj platí všude.

## Co neumí

- Přehrát chráněné video hned po instalaci, viz [Otázky](#otázky).
- Zamknout kurzor pro hry. Qt WebEngine to na Waylandu odmítá.
- Synchronizovat mezi zařízeními, používat passkeys ze správce hesel nebo ukládat nová přihlášení do Dashlane.
- Vyplnit přihlášení uvnitř rámců, například v přihlašovacím okně jiného webu vloženém do stránky.
- Tisknout přímo. Stránku uloží jako PDF a to vytisknete z prohlížeče PDF.
- Přesunout kartu do jiného okna bez nového načtení. Agenti a jejich karty zůstávají v prvním okně.
- Poznat, že jeho okno není vidět, například na jiné ploše. Otevřená stránka běží dál.
- Skrýt všechno před jinými účty v témže počítači. Během oznámení nebo ukládání hesla je v seznamu procesů vidět text oznámení, případně web a uživatelské jméno, nikdy ne heslo.
- Zajistit anonymitu. Weby dál vidí vaši IP adresu, časové pásmo a jazyky a skript ve workeru z vlastního souboru uvidí skutečnou grafickou kartu. Na to použijte Tor Browser.
- Mluvit v nabídkách jinak než anglicky.
- Spustit většinu rozšíření z Chromu. Načítání rozbalených je pokusné.
- Slíbit YouTube bez reklam. Pravidla uBlock Originu používá, ale YouTube se pořád mění.
- Otevřít úplně každou stránku. Se zapnutým prohlížečem PDF jádro na několika zamrzne, třeba na adblock-tester.com.
- Běžet na Windows nebo macOS. Verze pro počítač je vyzkoušená jen na Linuxu.
- V telefonech: aplikace jsou vyzkoušené na emulovaných telefonech, na skutečných zatím ne.

## Vývoj

```sh
cargo test
cargo build --release
tests/window/run.sh     # prokliká skutečné okno na skryté ploše, 30 sad, asi 25 minut
```

Co je v kterém souboru, popisuje [anglická verze](README.md#work-on-it).

## Licence

Trævl je svobodný software pod licencí [GNU GPL 3.0](LICENSE), protože `assets/ublock.json` vychází z uBlock Originu. Použité projekty a jejich licence najdete v [anglické verzi](README.md#licences) a ve složce `assets/licenses`.
