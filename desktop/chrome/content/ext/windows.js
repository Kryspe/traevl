/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at http://mozilla.org/MPL/2.0/. */
"use strict";
/* browser.windows for extensions. */
this.windows = class extends ExtensionAPIPersistent {
  PERSISTENT_EVENTS = Object.fromEntries(Object.entries({ onCreated: "domwindowopened", onRemoved: "domwindowclosed" }).map(([name, type]) => [name, ({ fire }) => {
    const listener = window => { if (this.extension.canAccessWindow(window)) fire.async(name === "onCreated" ? this.extension.windowManager.convert(window) : windowTracker.getId(window)); };
    windowTracker.addListener(type, listener);
    return { unregister() { windowTracker.removeListener(type, listener); }, convert(f) { fire = f; } };
  }]).concat([["onFocusChanged", ({ fire }) => {
    let last = -1;
    const listener = () => Promise.resolve().then(() => {
      const w = Services.focus.activeWindow, id = w && windowTracker.isBrowserWindow(w) && this.extension.canAccessWindow(w) ? windowTracker.getId(w) : -1;
      if (id !== last) fire.async((last = id));
    });
    for (const t of ["focus", "blur"]) windowTracker.addListener(t, listener);
    return { unregister() { for (const t of ["focus", "blur"]) windowTracker.removeListener(t, listener); }, convert(f) { fire = f; } };
  }]]));
  getAPI(context) {
    const { windowManager } = context.extension, event = event => new EventManager({ context, module: "windows", event, extensionApi: this }).api();
    const get = (window, info) => { if (!window || !context.canAccessWindow(window)) throw new ExtensionError("Invalid window"); return windowManager.convert(window, info); };
    return {
      windows: {
        onCreated: event("onCreated"), onRemoved: event("onRemoved"), onFocusChanged: event("onFocusChanged"),
        get: async (id, info) => get(windowTracker.getWindow(id, context), info),
        getCurrent: async info => get(context.currentWindow || windowTracker.topWindow, info),
        getLastFocused: async info => get(windowTracker.topWindow, info),
        getAll: async info => Array.from(windowManager.getAll(context)).filter(w => !info?.windowTypes || info.windowTypes.includes(w.type)).map(w => w.convert(info)),
        create: async ({ url, focused, incognito, state, width, height, left, top, tabId } = {}) => {
          // shortcut: always a normal window, until the browser has private ones and small popup windows
          if (incognito) throw new ExtensionError("Private windows are not supported yet");
          if (tabId != null) throw new ExtensionError("Moving a tab into a new window is not supported yet");
          const urls = [].concat(url ?? "about:blank").map(u => context.uri.resolve(u));
          for (const u of urls) if (!ExtensionUtils.isExtensionUrl(u) && !context.checkLoadURL(u, { dontReportErrors: true })) throw new ExtensionError(`Illegal URL: ${u}`);
          const size = [["width", width], ["height", height], ["left", left], ["top", top]].filter(([, v]) => v != null).map(([k, v]) => `${k}=${v}`), args = { urls };
          args.wrappedJSObject = args;
          const window = Services.ww.openWindow(null, "chrome://traevl/content/window.xhtml", "_blank", ["chrome,all,dialog=no,resizable", ...size].join(), args);
          await new Promise(r => window.addEventListener("load", r, { once: true }));
          if (state && state !== "normal") windowManager.getWrapper(window).state = state;
          return windowManager.convert(window, { populate: true });
        },
        update: async (id, { focused, state, width, height, left, top }) => {
          const window = windowTracker.getWindow(id, context), w = windowManager.getWrapper(window);
          if (focused) window.focus();
          if (state != null) w.state = state;
          if (width != null || height != null) window.resizeTo(width ?? window.outerWidth, height ?? window.outerHeight);
          if (left != null || top != null) window.moveTo(left ?? window.screenX, top ?? window.screenY);
          return w.convert();
        },
        remove: async id => { windowTracker.getWindow(id, context).close(); },
      },
    };
  }
};
