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

*Trævl* je dánsky nitka nebo vlákno. V počítači je to vlastní okno nad jádrem Firefoxu, který máte nainstalovaný: Firefox vykresluje stránky a spouští rozšíření, všechno kolem je Trævl. [Verze pro telefony](#v-telefonu) jsou samostatné aplikace se stejným vzhledem. Nepotřebujete žádný účet, nic se nikam nehlásí a nestojí za tím žádná firma.

Je to mladý projekt jednoho člověka. Než si z něj uděláte jediný prohlížeč, přečtěte si, [co neumí](#co-neumí). Rozhraní je zatím jen v angličtině. Mozilla projekt nevytvořila ani neschválila.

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

Potřebujete Firefox 162 nebo novější z vaší distribuce nebo od Mozilly (ne jako Snap nebo Flatpak), `curl` a `unzip`. K ukládání hesel a klíčů k AI také `secret-tool` z balíčku `libsecret` a klíčenku (GNOME Keyring, KWallet nebo KeePassXC). Nic se nekompiluje.

```sh
sudo pacman -S --needed git firefox curl unzip libsecret   # Arch, CachyOS, EndeavourOS
git clone https://github.com/Kryspe/traevl
cd traevl
packaging/install.sh          # jen pro vašeho uživatele, bez roota; po `git pull` stejně aktualizujete
packaging/install.sh remove   # zase odebere, vaše data zůstanou
```

Instalace přidá uBlock Origin z obchodu Mozilly. Váš Firefox a jeho data zůstanou, jak jsou, Trævl má vlastní profil. Bezpečnostní opravy jádra přicházejí s vaším Firefoxem, proto ho aktualizujte a Trævl potom spusťte znovu.

<details>
<summary>Co se vyplatí přidat</summary>

| Balíček | K čemu je |
| --- | --- |
| `ollama` | AI ve vašem počítači, zdarma a bez internetu |
| `hunspell-en_us` a další | pravopis ve vašich jazycích |
| `libnotify` | oznámení ze stránek |
| `xdg-desktop-portal` | okna vašeho prostředí pro výběr souborů a tisk |

</details>

<details>
<summary>Máte Trævl 0.3 nebo starší?</summary>

Do prosince 2026 vykreslovalo stránky v počítači Chromium přes Qt WebEngine. Tato verze zůstává ve větvi [`qt`](https://github.com/Kryspe/traevl/tree/qt). Nová má vedle ní vlastní profil: **Settings → General → Bring bookmarks and history from another browser** převezme záložky, historii, otevřené karty, nastavení i skripty. Uložená hesla jsou společná, protože jsou ve vaší klíčence.

</details>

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
<summary><b>Soukromí a blokování</b> · 13</summary>

- **Reklamy a sledování** blokuje úplný uBlock Origin se všemi seznamy, vašimi pravidly a tlačítkem na liště. Vedle něj fungují seznamy Firefoxu a z adres se odstraňují sledovací kódy. Kdo chce rychlejší start, najde v Nastavení → Privacy → Ad blocker lehkou variantu: blokování přímo ve Firefoxu se seznamy EasyList a EasyPrivacy. Start je poloviční a ušetří se 100 až 200 MB paměti, ale zastaví se jen stahování, takže prázdné rámečky a reklamy uvnitř videí mohou zůstat.
- **Cookies cizích webů** jsou oddělené: firma, která je na mnoha webech, dostane na každém z nich novou sklenici.
- **Stránka, kterou čtete,** zůstává mezi vámi a webem. Ostatní se dozvědí jen to, z jakého webu přicházíte, i když by jim stránka řekla víc, a z odkazů mizí sledovací kódy jako `utm_source`, `fbclid` nebo `igshid` z Instagramu.
- **Global Privacy Control** říká webům, aby vaše údaje neprodávaly.
- **Podvržené adresy** ukáže pravým jménem: аpple.com s azbukovým а vypadá jako `xn--pple-43d.com`.
- **Vypadáte jako všichni ostatní.** Weby vidí obyčejný počítač: zaokrouhlené rozměry stránky, pár běžných písem, obecnou grafickou kartu, islandský čas a místo čitelného plátna (canvas) šum. Je to ochrana z prohlížečů Tor a Mullvad a platí v každém okně. Když kvůli ní nějaký web nefunguje, zámkem v adresním řádku ji pro něj vypnete. Jen tmavý nebo světlý vzhled zůstává na vás.
- **Domácí síť je zavřená.** Web se musí zeptat, než se dostane k programům ve vašem počítači, k routeru nebo k tiskárně.
- **Soukromá okna** si po zavření nic nenechají.
- **Nouzové tlačítko.** `Ctrl+Alt+Shift+K` prohlížeč okamžitě zavře a smaže historii, přihlášení, otevřené karty, povolení i všechno, co si weby uložily. Záložky, uložená hesla, rozšíření a nastavení zůstanou. Když se počítač v půlce vypne, mazání dokončí příští spuštění.
- **Všechno zapomenout** může při každém zavření, když budete chtít.
- **Weby jsou oddělené** ve vlastních procesech, i když je jeden vložený do druhého.
- **Jen šifrovaně.** Stránka bez šifrovaného spojení se otevře až po vašem souhlasu. Šifrovaně se vyhledávají i adresy webů, a to u služby Quad9 místo u vašeho poskytovatele internetu. Obojí se dá vypnout v Settings → Privacy, například když to blokuje hotelová síť.

</details>

<details>
<summary><b>Karty a okna</b> · 14</summary>

- **Svislé karty** na boku, nebo řada nahoře. Připnuté jsou první. Skrytý panel vyjede u okraje okna.
- **Skupiny** se jménem a barvou. Karty do nich přetáhnete a zase vytáhnete, klepnutím na jméno skupinu sbalíte a přesunout ji jde i celou. Odkaz z karty ve skupině se otevře ve skupině.
- **Několik karet najednou:** vyberete je klepnutím s klávesou `Ctrl` nebo `Shift` a pak je společně seskupíte, přesunete nebo zavřete.
- **Po restartu je všechno zpátky**, včetně skupin a tlačítek Zpět a Vpřed u každé karty.
- **Druhé okno** přes `Ctrl+N` nebo z nabídky odkazu či karty.
- **Dvě stránky vedle sebe** přes `Ctrl+Alt+S`.
- **Pracovní prostory**, třeba Škola a Práce, každý s vlastním seznamem karet. Přepnete je klepnutím nad kartami nebo přes `Ctrl+Alt+W`. Nic se nezavírá, skryté karty odpočívají jako všechny ostatní.
- **Plynulý jako váš displej** a šetrný k baterii: když posouváte stránku, hýbete myší nebo píšete, kreslí se tolik snímků za sekundu, kolik displej ukáže. Když se jen díváte, a také na baterii, jen 60. Napořád jde vybrat i plná rychlost, 120 nebo 60. Víc než 60 funguje jen s vypnutou volbou „Look like everybody else“, protože rychlost displeje by vás prozradila. Dva prsty do strany vracejí zpět a posouvají vpřed.
- **Málo paměti:** skryté karty se po čtvrthodině pozastaví. Deset naposledy použitých zůstává načtených, ostatní se po dvou hodinách uvolní, pokud v nich není nic rozepsaného. Obě čísla si můžete změnit.
- **Weby, které nikdy neusnou**, třeba chat.
- **Stahování v horní liště:** kolik je hotovo, jak rychle to jde a jak dlouho ještě potrvá.
- **Každý web si pamatuje vlastní velikost.**
- **Když se stránka nenačte**, prohlížeč srozumitelně řekne proč a jedním klepnutím zjistí, jestli je chyba u vás, nebo u webu.
- **Zavřené karty** vrátí `Ctrl+Shift+T`, i po restartu.

</details>

<details>
<summary><b>Rozšíření a nástroje pro vývojáře</b> · 4</summary>

- **Skutečná rozšíření** z [obchodu Mozilly](https://addons.mozilla.org/firefox/) včetně tlačítek, nabídek a zkratek: otevřete tam stránku rozšíření a klepněte na *Přidat do Firefoxu*. Musí být podepsaná Mozillou, stejně jako ve Firefoxu.
- **Vývojářské nástroje Firefoxu** přes `F12`, ve vlastním okně.
- **Vlastní skripty a styly** pro stránky, které si vyberete, viz [Soubory](#soubory).
- **Agenti** mohou prohlížeč ovládat přes [browser-mcp](#agenti).

</details>

<details>
<summary><b>Hesla</b> · 6</summary>

- **Ukládají se do systémové klíčenky**, nikdy do souboru prohlížeče.
- **Vyplní se jedním klepnutím do pole**, když máte pro web jen jedno přihlášení. Jinak si vyberete ze seznamu a stránka sama od sebe nikdy nic nedostane. Funguje to pouze na šifrovaných stránkách stejné domény, u několika firem jako Google a Microsoft i na jejich dalších doménách. Když se web zeptá na heslo až v dalším kroku, doplní se samo. `example.com.evil.net` nedostane nic.
- **Silná nová hesla** prohlížeč navrhne a hned uloží, takže se neztratí.
- **Váš správce hesel** funguje jako rozšíření. Nabídky k uložení od Trævlu může vypnout.
- **Import** z Chromu, Firefoxu nebo Dashlane.
- **Bezpečnostní klíče** (FIDO2) fungují taky.

</details>

<details>
<summary><b>Čtení a psaní</b> · 5</summary>

- **Čtečka:** klepnutím na knihu v adresním řádku nebo přes `Ctrl+Alt+R` zůstane jen článek.
- **Pravopis** kontroluje se slovníky vašeho systému. Nic z toho, co píšete, počítač neopustí.
- **Hledání na stránce**, zvětšení, celá obrazovka a prohlížeč PDF.
- **Tisk** na papír přes `Ctrl+Alt+P`, uložení stránky do PDF přes `Ctrl+P`.
- **Tmavé stránky:** ztmavit jde všechny weby.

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

### Kolik zabere paměti a jak je rychlý?

Stejných šest otevřených skutečných webů, všechny prohlížeče s blokováním reklam, změřeno jednou 30. prosince 2026 na jednom notebooku. Speedometer 3.1 říká, jak rychle běží webové aplikace, víc je líp. Trævl byl změřený s vypnutou volbou „Look like everybody else“, protože se zapnutou nedostanou stránky přesný čas a Speedometer nemá podle čeho počítat:

| Prohlížeč | Paměť | Speedometer |
| --- | --- | --- |
| Chrome | 0,97 GB | 25,2 |
| **Trævl** | **1,15 GB** | **21,7** |
| LibreWolf | 1,42 GB | 17,9 |
| Firefox | 1,55 GB | 21,2 |
| Zen | 1,64 GB | 20,8 |

Měří to `desktop/measure/cost.py`.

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
<summary>Jak přidám Dashlane, Bitwarden nebo jiné rozšíření?</summary>

Otevřete jeho stránku na [addons.mozilla.org](https://addons.mozilla.org/firefox/) a klepněte na *Přidat do Firefoxu*. Trævl ukáže, co rozšíření chce dělat, a zeptá se vás. Spravujete ho v **Settings → Extensions and agents**.

</details>

<details>
<summary>Nehraje Netflix nebo Spotify</summary>

Zkontrolujte, že je zapnuté **Settings → Websites → Protected video**. První taková služba stáhne Widevine od Googlu, což chvíli trvá, potom stránku načtěte znovu. Některé služby prohlížeče, které neznají, i tak odmítnou.

</details>

<details>
<summary>Proč nepoužít prostě Firefox nebo Chromium?</summary>

Klidně můžete, jsou dobré. Trævl je pro lidi, kterým vyhovuje jádro a rozšíření Firefoxu, ale chtějí svislé karty, pracovní prostory, agenty a AI podle vlastního výběru v malém okně bez čehokoli navíc.

</details>

## Soubory

| Kde | Co |
| --- | --- |
| `~/.local/share/traevl-profile/` | všechno: nastavení, záložky, historie, karty, rozšíření, data webů |
| `~/.local/share/traevl-profile/scripts/` | vaše skripty (`.js`) a styly (`.css`) |
| `~/.local/lib/traevl/` | program sám |

Skript říká, kde má běžet, stejně jako v Tampermonkey:

```js
// ==UserScript==
// @match https://example.com/*
// ==/UserScript==
document.title = "Ahoj"
```

U stylu slouží stejně `/* @match https://example.com/* */`. Bez něj platí všude.

## Co neumí

- Fungovat bez Firefoxu. Velká nová verze Firefoxu navíc může změnit něco, na čem okno stojí. Když po aktualizaci Firefoxu něco nevypadá dobře, aktualizujte i Trævl.
- Synchronizovat mezi zařízeními.
- Přesunout kartu do jiného okna bez nového načtení.
- Ukázat skupiny karet rozšířením.
- Zajistit anonymitu. Weby dál vidí vaši IP adresu a Trævl používá málo lidí, takže se mezi nimi neschováte. Na to použijte Tor Browser.
- Mluvit v nabídkách jinak než anglicky.
- Spustit rozšíření určená jen pro Chrome.
- Běžet na Windows nebo macOS.
- V telefonech: aplikace jsou vyzkoušené na emulovaných telefonech, na skutečných zatím ne.

## Vývoj

Verze pro počítač je ve složce `desktop/`: JavaScript a CSS nad jádrem Firefoxu, bez kompilace a bez balíčků. `desktop/bin/traevl` ji spustí přímo ze složky.

```sh
python3 desktop/test/tabs.py      # prokliká skutečné okno na skryté ploše
```

Co je v kterém souboru, popisuje [anglická verze](README.md#work-on-it).

## Licence

Trævl je svobodný software pod licencí [GNU GPL 3.0](LICENSE). Výjimkou jsou soubory v `desktop/chrome/content/ext/`, které vycházejí z Firefoxu pro Android a zůstávají pod [Mozilla Public License 2.0](https://www.mozilla.org/MPL/2.0/). Použité projekty a jejich licence najdete v [anglické verzi](README.md#licences). Firefox je ochranná známka Mozilla Foundation.
