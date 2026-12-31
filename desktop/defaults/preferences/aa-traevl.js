// Named aa-: the engine reads this folder from the end of the alphabet, and the last one read wins over firefox.js.
// Firefox's own starter opens the window: chrome.manifest puts ours in its place.
pref("browser.startup.homepage_override.mstone", "ignore");
pref("startup.homepage_welcome_url", "");
pref("startup.homepage_welcome_url.additional", "");
pref("browser.shell.checkDefaultBrowser", false);
pref("browser.profiles.enabled", false);
pref("browser.dom.window.dump.enabled", true);
pref("devtools.console.stdout.chrome", true);
pref("devtools.toolbox.host", "window");
pref("browser.link.open_newwindow.restriction", 0); // windows of pages with a size open as a tab too: a whole new window of ours would not know who opened it
pref("print.prefer_system_dialog", true); // Firefox's own print page needs a place inside its window that ours does not have
pref("devtools.selfxss.count", 0); // how often something was run in their console; pasting is warned about at first
pref("extensions.autoDisableScopes", 14); // extensions laid into the profile by bin/traevl are on, any others still ask
pref("spellchecker.dictionary_path", "/usr/share/hunspell"); // the dictionaries of the system, as Arch sets it for Firefox
pref("intl.locale.requested", "");
// the pace of drawing is ours (pace.sys.mjs), which works only with the engine's own clock
pref("widget.wayland.vsync.enabled", false);
pref("layout.frame_rate", 60);
pref("signon.rememberSignons", false); // passwords are ours too (vault.sys.mjs)
