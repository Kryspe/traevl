/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at http://mozilla.org/MPL/2.0/. */
// Started from mobile/shared/components/extensions in Firefox, rewritten for a window with many tabs (see window.js).
"use strict";
/* What extensions know about our windows and tabs. A native tab is an object of `Tabs` in window.js. */

ChromeUtils.importESModule("resource://gre/modules/ActorManagerParent.sys.mjs"); // before the first page of an extension
ChromeUtils.defineESModuleGetters(this, { PrivateBrowsingUtils: "resource://gre/modules/PrivateBrowsingUtils.sys.mjs" });
var { ExtensionError } = ExtensionUtils;
var { defineLazyGetter } = ExtensionCommon;

const ours = window => window?.document?.documentElement.getAttribute("windowtype") === "navigator:browser" && window.Tabs;

class WindowTracker extends WindowTrackerBase {
  addProgressListener(window, listener) { window.Tabs.listeners.add(listener); }
  removeProgressListener(window, listener) { window.Tabs.listeners.delete(listener); }
}

class TabTracker extends TabTrackerBase {
  init() {
    if (this.initialized) return;
    this.initialized = true;
    const on = (type, f) => windowTracker.addListener(type, e => f(e.detail, e.target.ownerGlobal ?? e.currentTarget));
    on("TabOpen", ({ tab }) => this.emit("tab-created", { nativeTab: tab }));
    on("TabClose", ({ tab }) => this.gone(tab, false));
    on("TabSelect", ({ tab, before }) => this.emit("tab-activated", { nativeTab: tab, tabId: tab.id, windowId: windowTracker.getId(tab.window), previousTabId: before?.id, isPrivate: PrivateBrowsingUtils.isBrowserPrivate(tab.linkedBrowser) }));
    on("TabMove", ({ tab, from }) => this.emit("tab-moved", { nativeTab: tab, fromIndex: from, toIndex: tab.index }));
    windowTracker.addCloseListener(window => { for (const tab of window.Tabs?.all ?? []) this.gone(tab, true); });
  }
  gone(tab, isWindowClosing) { this.emit("tab-removed", { nativeTab: tab, tabId: tab.id, windowId: windowTracker.getId(tab.window), isWindowClosing }); }
  getId(nativeTab) { return nativeTab.id; }
  getTab(id, default_ = undefined) {
    for (const window of windowTracker.browserWindows()) {
      const tab = window.Tabs?.all.find(t => t.id === id);
      if (tab) return tab;
    }
    if (default_ !== undefined) return default_;
    throw new ExtensionError(`Invalid tab ID: ${id}`);
  }
  getTabForBrowser(browser) { return ours(browser.documentGlobal)?.of(browser) ?? null; }
  getBrowserData(browser) {
    const window = browser.documentGlobal;
    if (!ours(window)) return { tabId: -1, windowId: -1 };
    return { tabId: this.getTabForBrowser(browser)?.id ?? -1, windowId: windowTracker.getId(window) }; // -1: a popup
  }
  get activeTab() { return windowTracker.topWindow?.Tabs?.active ?? null; }
}

const windowTracker = new WindowTracker();
const tabTracker = new TabTracker();
Object.assign(global, { tabTracker, windowTracker });

class Tab extends TabBase {
  get _favIconUrl() { return this.nativeTab.icon || undefined; }
  get attention() { return false; }
  get audible() { return this.nativeTab.sound; }
  get autoDiscardable() { return true; }
  get browser() { return this.nativeTab.linkedBrowser; }
  get discarded() { return !!this.nativeTab.asleep; }
  get cookieStoreId() { return getCookieStoreIdForTab(this, this.nativeTab); }
  get openerTabId() { return this.nativeTab.opener?.id; }
  get height() { return this.browser.clientHeight; }
  get width() { return this.browser.clientWidth; }
  get incognito() { return PrivateBrowsingUtils.isBrowserPrivate(this.browser); }
  get index() { return this.nativeTab.index; }
  get mutedInfo() { return { muted: this.nativeTab.muted }; }
  get lastAccessed() { return this.active ? Date.now() : this.nativeTab.used; }
  get pinned() { return this.nativeTab.pinned; }
  get active() { return this.nativeTab.window.Tabs.active === this.nativeTab; }
  get highlighted() { return this.active; }
  get status() { return !this.nativeTab.asleep && this.browser.webProgress?.isLoadingDocument ? "loading" : "complete"; }
  get successorTabId() { return -1; }
  get groupId() { return -1; }
  get splitViewId() { return -1; }
  get window() { return this.nativeTab.window; }
  get windowId() { return windowTracker.getId(this.window); }
  get isArticle() { return this.nativeTab.article; }
  get isInReaderMode() { return this.nativeTab.url.startsWith("about:reader"); }
  get hidden() { return false; }
  get sharingState() { const c = this.nativeTab.capture; return { screen: c === "screen" ? "Screen" : undefined, microphone: c === "microphone", camera: c === "camera" }; }
}

class Window extends WindowBase {
  get focused() { return this.window.document.hasFocus(); }
  get top() { return this.window.screenY; }
  get left() { return this.window.screenX; }
  get width() { return this.window.outerWidth; }
  get height() { return this.window.outerHeight; }
  get incognito() { return PrivateBrowsingUtils.isWindowPrivate(this.window); }
  get alwaysOnTop() { return false; }
  get isLastFocused() { return this.window === windowTracker.topWindow; }
  get state() {
    const w = this.window;
    return w.fullScreen ? "fullscreen" : ({ [w.STATE_MAXIMIZED]: "maximized", [w.STATE_MINIMIZED]: "minimized" })[w.windowState] ?? "normal";
  }
  set state(to) {
    const w = this.window;
    if (to === "fullscreen") w.fullScreen = true;
    else { w.fullScreen = false; ({ maximized: () => w.maximize(), minimized: () => w.minimize(), normal: () => w.restore() })[to]?.(); }
  }
  *getTabs() { for (const t of this.window.Tabs.all) if (this.extension.tabManager.canAccessTab(t)) yield this.extension.tabManager.getWrapper(t); }
  *getHighlightedTabs() { yield this.activeTab; }
  get activeTab() { const t = this.window.Tabs.active; return t && this.extension.tabManager.canAccessTab(t) ? this.extension.tabManager.getWrapper(t) : undefined; }
  getTabAtIndex(i) { const t = this.window.Tabs.all[i]; return t && this.extension.tabManager.canAccessTab(t) ? this.extension.tabManager.getWrapper(t) : undefined; }
}

/* Values an extension sets for one tab only (its button's badge, icon, popup). They go when the tab shows another page. */
class TabContext extends EventEmitter {
  constructor(getDefaultPrototype) { super(); this.getDefaultPrototype = getDefaultPrototype; this.tabData = new WeakMap(); windowTracker.addListener("progress", this); windowTracker.addListener("TabSelect", this); }
  get(key) {
    if (!this.tabData.has(key)) this.tabData.set(key, Object.create(this.getDefaultPrototype(key)));
    return this.tabData.get(key);
  }
  clear(key) { this.tabData.delete(key); }
  handleEvent(event) { this.emit("tab-select", event.detail.tab); }
  onLocationChange(browser, webProgress, request, uri, flags) {
    const tab = tabTracker.getTabForBrowser(browser);
    if (webProgress.isTopLevel && tab) this.emit("location-change", tab, !(flags & Ci.nsIWebProgressListener.LOCATION_CHANGE_SAME_DOCUMENT));
  }
  shutdown() { windowTracker.removeListener("progress", this); windowTracker.removeListener("TabSelect", this); }
}
Object.assign(global, { Tab, TabContext, Window });

class TabManager extends TabManagerBase {
  get(tabId, default_ = undefined) {
    const t = tabTracker.getTab(tabId, default_);
    if (!t) return default_;
    if (!this.canAccessTab(t)) throw new ExtensionError(`Invalid tab ID: ${tabId}`);
    return this.getWrapper(t);
  }
  addActiveTabPermission(nativeTab = tabTracker.activeTab) { return super.addActiveTabPermission(nativeTab); }
  revokeActiveTabPermission(nativeTab = tabTracker.activeTab) { return super.revokeActiveTabPermission(nativeTab); }
  canAccessTab(nativeTab) { return this.extension.privateBrowsingAllowed || !PrivateBrowsingUtils.isBrowserPrivate(nativeTab.linkedBrowser); }
  wrapTab(nativeTab) { return new Tab(this.extension, nativeTab, nativeTab.id); }
}

class WindowManager extends WindowManagerBase {
  get(windowId, context) { return this.getWrapper(windowTracker.getWindow(windowId, context)); }
  *getAll(context) { for (const w of windowTracker.browserWindows()) if (w.Tabs && this.canAccessWindow(w, context)) yield this.getWrapper(w); }
  wrapWindow(window) { return new Window(this.extension, window, windowTracker.getId(window)); }
}

extensions.on("startup", (type, extension) => {
  defineLazyGetter(extension, "tabManager", () => new TabManager(extension));
  defineLazyGetter(extension, "windowManager", () => new WindowManager(extension));
});
extensions.on("page-shutdown", (type, context) => {
  if (context.viewType !== "tab" || context.extension.id !== context.xulBrowser.contentPrincipal.addonId) return;
  const tab = tabTracker.getTabForBrowser(context.xulBrowser);
  if (tab && context.extension.hasShutdown) tab.window.Tabs.close(tab);
});

global.openOptionsPage = async extension => {
  const window = windowTracker.topWindow, page = extension.optionsPageProperties;
  if (!window) throw new ExtensionError("No browser window available");
  if (!page) throw new ExtensionError("No options page");
  const open = window.Tabs.all.find(t => t.linkedBrowser.currentURI.spec.split("#")[0] === page.page.split("#")[0]);
  if (open) window.Tabs.pick(open); else window.Tabs.add(page.page, { principal: extension.principal });
};
global.makeWidgetId = id => id.toLowerCase().replace(/[^a-z0-9_-]/g, "_");
global.clickModifiersFromEvent = event => Object.entries({ shiftKey: "Shift", altKey: "Alt", metaKey: "Command", ctrlKey: "Ctrl" }).filter(([k]) => event[k]).map(([, v]) => v);
