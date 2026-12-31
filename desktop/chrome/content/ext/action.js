/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at http://mozilla.org/MPL/2.0/. */
// Started from mobile/shared/components/extensions/ext-browserAction.js in Firefox.
"use strict";
/* The toolbar button of an extension. Drawing and the popup itself are in window.js (Buttons). */
var { BrowserActionBase } = ChromeUtils.importESModule("resource://gre/modules/ExtensionActions.sys.mjs");
const actions = new WeakMap(), shown = new Set();
windowTracker.addOpenListener(window => { for (const a of shown) window.Buttons?.draw(a); });

class BrowserAction extends BrowserActionBase {
  constructor(extension, api) {
    const context = new TabContext(target => (target?.linkedBrowser ? context.get(target.window) : this.getContextData(null)));
    super(context, extension);
    this.api_ = api;
  }
  updateOnChange() { for (const w of windowTracker.browserWindows()) w.Buttons?.draw(this); }
  getTab(id) { return id === null ? null : tabTracker.getTab(id); }
  getWindow(id) { return id === null ? null : windowTracker.getWindow(id); }
  dispatchClick(tab, clickInfo) { this.api_.emit("click", tab, clickInfo); }
  isPanelShownBlockingOpenPopup(window) { return window.document.getElementById("popup").state !== "closed"; }
  click(window, event) {
    const tab = window.Tabs.active, url = this.triggerClickOrPopup(tab, { button: event?.button || 0, modifiers: event ? clickModifiersFromEvent(event) : [] });
    if (url) window.Buttons.open(this.extension, url);
  }
  triggerAction(window) { this.click(window); } // the extension's keyboard shortcut
}

this.browserAction = class extends ExtensionAPIPersistent {
  static for(extension) { return actions.get(extension); }
  async onManifestEntry() {
    const action = (this.action = new BrowserAction(this.extension, this));
    await action.loadIconData();
    actions.set(this.extension, action); shown.add(action);
    action.updateOnChange();
  }
  onShutdown() {
    this.action.onShutdown(); shown.delete(this.action); actions.delete(this.extension);
    for (const w of windowTracker.browserWindows()) w.Buttons?.drop(this.extension.id);
  }
  PERSISTENT_EVENTS = {
    onClicked({ fire }) {
      const listener = async (_event, tab, clickInfo) => {
        if (fire.wakeup) await fire.wakeup();
        fire.sync(this.extension.tabManager.convert(tab), clickInfo);
      };
      this.on("click", listener);
      return { unregister: () => this.off("click", listener), convert(f) { fire = f; } };
    },
    onUserSettingsChanged() { return { unregister() {}, convert() {} }; },
  };
  getAPI(context) {
    const { action } = this, event = (event, more) => new EventManager({ context, module: "browserAction", event, extensionApi: this, ...more }).api();
    return {
      [context.extension.manifestVersion < 3 ? "browserAction" : "action"]: {
        ...action.api(context),
        onClicked: event("onClicked", { inputHandling: true }),
        onUserSettingsChanged: event("onUserSettingsChanged"),
        getUserSettings: () => ({ isOnToolbar: true }),
        openPopup: async options => {
          const byUser = context.callContextData?.isHandlingUserInput;
          if (!byUser && !Services.prefs.getBoolPref("extensions.openPopupWithoutUserGesture.enabled", false)) throw new ExtensionError("openPopup requires a user gesture");
          const window = typeof options?.windowId === "number" ? windowTracker.getWindow(options.windowId, context) : windowTracker.getCurrentWindow(context), tab = window.Tabs.active;
          if (action.getPopupUrl(tab, true)) {
            action.throwIfOpenPopupIsBlockedByAnyAction(window);
            window.Buttons.open(context.extension, byUser ? action.triggerClickOrPopup(tab) : action.getPopupUrl(tab));
          }
        },
      },
    };
  }
};
global.browserActionFor = this.browserAction.for;
