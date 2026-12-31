/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */
// Started from mobile/shared/components/extensions/ext-tabs.js in Firefox, changed for a window with many tabs (see window.js).

"use strict";

this.tabs = class extends ExtensionAPIPersistent {
  tabEventRegistrar({ event, listener }) {
    const { extension } = this;
    const { tabManager } = extension;
    return ({ fire }) => {
      const listener2 = (eventName, eventData, ...args) => {
        if (!tabManager.canAccessTab(eventData.nativeTab)) {
          return;
        }

        listener(fire, eventData, ...args);
      };

      tabTracker.on(event, listener2);
      return {
        unregister() {
          tabTracker.off(event, listener2);
        },
        convert(_fire) {
          fire = _fire;
        },
      };
    };
  }

  PERSISTENT_EVENTS = {
    onActivated: this.tabEventRegistrar({
      event: "tab-activated",
      listener: (fire, { tabId, windowId, previousTabId }) => fire.async({ tabId, windowId, previousTabId }),
    }),
    onHighlighted: this.tabEventRegistrar({
      event: "tab-activated",
      listener: (fire, { tabId, windowId }) => fire.async({ tabIds: [tabId], windowId }),
    }),
    onMoved: this.tabEventRegistrar({
      event: "tab-moved",
      listener: (fire, { nativeTab, fromIndex, toIndex }) => fire.async(nativeTab.id, { windowId: windowTracker.getId(nativeTab.window), fromIndex, toIndex }),
    }),
    onCreated: this.tabEventRegistrar({
      event: "tab-created",
      listener: (fire, event) => {
        const { tabManager } = this.extension;
        fire.async(tabManager.convert(event.nativeTab));
      },
    }),
    onRemoved: this.tabEventRegistrar({
      event: "tab-removed",
      listener: (fire, event) => {
        fire.async(event.tabId, {
          windowId: event.windowId,
          isWindowClosing: event.isWindowClosing,
        });
      },
    }),
    onUpdated({ fire }, [filter] = []) {
      const { tabManager } = this.extension;
      const restricted = ["url", "favIconUrl", "title"];
      const urls = filter?.urls && new MatchPatternSet(filter.urls);
      const wanted = tab =>
        !filter ||
        ((filter.tabId == null || tab.id === filter.tabId) &&
          (filter.windowId == null || tab.windowId === (filter.windowId === -2 ? windowTracker.getId(windowTracker.topWindow) : filter.windowId)) &&
          (!urls || (tab.hasTabPermission && urls.matches(tab._uri))));

      function sanitize(tab, changeInfo) {
        const result = {};
        let nonempty = false;
        for (const prop in changeInfo) {
          // In practice, changeInfo contains at most one property from
          // restricted. Therefore it is not necessary to cache the value
          // of tab.hasTabPermission outside the loop.
          if (!restricted.includes(prop) || tab.hasTabPermission) {
            nonempty = true;
            result[prop] = changeInfo[prop];
          }
        }
        return [nonempty, result];
      }

      const fireForTab = (tab, changed) => {
        if (filter?.properties) {
          changed = Object.fromEntries(Object.entries(changed).filter(([k]) => filter.properties.includes(k)));
        }
        const [needed, changeInfo] = sanitize(tab, changed);
        if (needed && tabManager.canAccessTab(tab.nativeTab) && wanted(tab)) {
          fire.async(tab.id, changeInfo, tab.convert());
        }
      };

      const names = { icon: "favIconUrl", sound: "audible", muted: "mutedInfo", pinned: "pinned", title: "title" };
      const listener = ({ detail: { tab: nativeTab, what } }) => {
        if (names[what]) {
          const tab = tabManager.getWrapper(nativeTab); // none for a private window the extension may not see
          if (tab) fireForTab(tab, { [names[what]]: tab[names[what]] });
        }
      };
      const statusListener = ({ browser, status, url }) => {
        const nativeTab = tabTracker.getTabForBrowser(browser);
        if (nativeTab) {
          fireForTab(tabManager.getWrapper(nativeTab), url ? { status, url } : { status });
        }
      };
      windowTracker.addListener("status", statusListener);
      windowTracker.addListener("TabChange", listener);

      return {
        unregister() {
          windowTracker.removeListener("status", statusListener);
          windowTracker.removeListener("TabChange", listener);
        },
        convert(_fire) {
          fire = _fire;
        },
      };
    },
  };

  getAPI(context) {
    const { extension } = context;
    const { tabManager } = extension;
    const extensionApi = this;
    const module = "tabs";

    function getTabOrActive(tabId) {
      if (tabId !== null) {
        return tabTracker.getTab(tabId);
      }
      return tabTracker.activeTab;
    }

    async function promiseTabWhenReady(tabId) {
      let tab;
      if (tabId !== null) {
        tab = tabManager.get(tabId);
      } else {
        tab = tabManager.getWrapper(tabTracker.activeTab);
      }
      if (!tab) {
        throw new ExtensionError(
          tabId == null ? "Cannot access activeTab" : `Invalid tab ID: ${tabId}`
        );
      }

      await tabTracker.awaitTabReady(tab.nativeTab);

      return tab;
    }

    function loadURIInTab(nativeTab, url) {
      const browser = nativeTab.linkedBrowser;

      let loadFlags = Ci.nsIWebNavigation.LOAD_FLAGS_NONE;
      let { principal } = context;
      const isAboutUrl = url.startsWith("about:");
      if (
        isAboutUrl ||
        (ExtensionUtils.isExtensionUrl(url) &&
          !context.checkLoadURL(url, { dontReportErrors: true }))
      ) {
        // Falling back to content here as about: requires it, however is safe.
        principal =
          Services.scriptSecurityManager.getLoadContextContentPrincipal(
            Services.io.newURI(url),
            browser.loadContext
          );
      }
      if (isAboutUrl) {
        // Make sure things like about:blank and other about: URIs never
        // inherit, and instead always get a NullPrincipal.
        loadFlags |= Ci.nsIWebNavigation.LOAD_FLAGS_DISALLOW_INHERIT_PRINCIPAL;
      }

      browser.fixupAndLoadURIString(url, {
        loadFlags,
        triggeringPrincipal: principal,
      });
    }

    return {
      tabs: {
        onActivated: new EventManager({
          context,
          module,
          event: "onActivated",
          extensionApi,
        }).api(),

        onCreated: new EventManager({
          context,
          module,
          event: "onCreated",
          extensionApi,
        }).api(),

        onHighlighted: new EventManager({
          context,
          module,
          event: "onHighlighted",
          extensionApi,
        }).api(),

        // Some events below are not be persisted because they are not implemented.
        // They do not have an "extensionApi" property with an entry in
        // PERSISTENT_EVENTS, but instead an empty "register" method.
        onAttached: new EventManager({
          context,
          name: "tabs.onAttached",
          register: () => {
            return () => {};
          },
        }).api(),

        onDetached: new EventManager({
          context,
          name: "tabs.onDetached",
          register: () => {
            return () => {};
          },
        }).api(),

        onRemoved: new EventManager({
          context,
          module,
          event: "onRemoved",
          extensionApi,
        }).api(),

        onReplaced: new EventManager({
          context,
          name: "tabs.onReplaced",
          register: () => {
            return () => {};
          },
        }).api(),

        onMoved: new EventManager({
          context,
          module,
          event: "onMoved",
          extensionApi,
        }).api(),

        onUpdated: new EventManager({
          context,
          module,
          event: "onUpdated",
          extensionApi,
        }).api(),

        async create({
          active,
          cookieStoreId,
          index,
          muted,
          openerTabId,
          pinned,
          url,
          windowId,
        } = {}) {
          if (active === null) {
            active = true;
          }

          if (url !== null) {
            url = context.uri.resolve(url);

            if (
              !ExtensionUtils.isExtensionUrl(url) &&
              !context.checkLoadURL(url, { dontReportErrors: true })
            ) {
              return Promise.reject({ message: `Illegal URL: ${url}` });
            }
          }

          if (cookieStoreId) {
            cookieStoreId = getUserContextIdForCookieStoreId(
              extension,
              cookieStoreId,
              false // TODO bug 1372178: support creation of private browsing tabs
            );
          }
          cookieStoreId = cookieStoreId ? cookieStoreId.toString() : undefined;

          const window =
            windowId === null || windowId === undefined
              ? windowTracker.getTopNormalWindow?.(context) ?? windowTracker.topWindow
              : windowTracker.getWindow(windowId, context);
          const nativeTab = window.Tabs.add(null, {
            active,
            index,
            pinned,
            opener: openerTabId ? tabTracker.getTab(openerTabId) : null,
            userContextId: cookieStoreId,
          });
          if (muted) {
            nativeTab.window.Tabs.mute(nativeTab, true);
          }
          url ??= "about:blank";
          loadURIInTab(nativeTab, url);
          tabTracker.addTabReadyBlocker(nativeTab);

          // We intentionally return as soon as possible after creating the
          // tab, without waiting for load completion. Some tabs APIs use
          // tabTracker.awaitTabReady to await load completion if needed.

          return tabManager.convert(nativeTab);
        },

        async remove(tabs) {
          if (!Array.isArray(tabs)) {
            tabs = [tabs];
          }

          for (const nativeTab of tabs.map(id => tabManager.get(id).nativeTab)) {
            nativeTab.window.Tabs.close(nativeTab);
          }
        },

        async move(tabIds, { index, windowId }) {
          const moved = [];
          for (const id of [].concat(tabIds)) {
            const { nativeTab } = tabManager.get(id);
            // shortcut: only inside one window, until the window can hand a tab over to another one
            if (windowId == null || windowId === windowTracker.getId(nativeTab.window)) {
              nativeTab.window.Tabs.move(nativeTab, index < 0 ? Infinity : index++);
              moved.push(tabManager.convert(nativeTab));
            }
          }
          return moved;
        },

        async update(
          tabId,
          { active, highlighted, muted, openerTabId, pinned, url } = {}
        ) {
          const nativeTab = getTabOrActive(tabId);
          const { window } = nativeTab;

          if (url !== null) {
            url = context.uri.resolve(url);

            if (
              !ExtensionUtils.isExtensionUrl(url) &&
              !context.checkLoadURL(url, { dontReportErrors: true })
            ) {
              return Promise.reject({ message: `Illegal URL: ${url}` });
            }
          }

          if (muted !== null && muted !== nativeTab.muted) {
            nativeTab.window.Tabs.mute(nativeTab, muted);
          }
          if (pinned !== null) {
            window.Tabs.pin(nativeTab, pinned);
          }
          if (openerTabId !== null) {
            nativeTab.opener = openerTabId === -1 ? null : tabTracker.getTab(openerTabId);
          }

          if (url !== null) {
            loadURIInTab(nativeTab, url);
          }

          if (active || highlighted) {
            window.Tabs.pick(nativeTab);
          }

          return tabManager.convert(nativeTab);
        },

        async reload(tabId, reloadProperties) {
          const nativeTab = getTabOrActive(tabId);

          let flags = Ci.nsIWebNavigation.LOAD_FLAGS_NONE;
          if (reloadProperties && reloadProperties.bypassCache) {
            flags |= Ci.nsIWebNavigation.LOAD_FLAGS_BYPASS_CACHE;
          }
          nativeTab.linkedBrowser.reloadWithFlags(flags);
        },

        async get(tabId) {
          return tabManager.get(tabId).convert();
        },

        async getCurrent() {
          if (context.tabId) {
            return tabManager.get(context.tabId).convert();
          }
        },

        async query(queryInfo) {
          return Array.from(tabManager.query(queryInfo, context), tab =>
            tab.convert()
          );
        },

        async captureTab(tabId, options) {
          const nativeTab = getTabOrActive(tabId);
          await tabTracker.awaitTabReady(nativeTab);

          const browser = nativeTab.linkedBrowser;
          const tab = tabManager.wrapTab(nativeTab);
          return tab.capture(context, browser.fullZoom, options);
        },

        async captureVisibleTab(windowId, options) {
          const window =
            windowId == null
              ? windowTracker.topWindow
              : windowTracker.getWindow(windowId, context);

          const tab = tabManager.getWrapper(window.Tabs.active);
          if (
            !extension.hasPermission("<all_urls>") &&
            !tab.hasActiveTabPermission
          ) {
            throw new ExtensionError("Missing activeTab permission");
          }
          await tabTracker.awaitTabReady(tab.nativeTab);
          const zoom = window.browsingContext.fullZoom;

          return tab.capture(context, zoom, options);
        },

        async detectLanguage(tabId) {
          const tab = await promiseTabWhenReady(tabId);
          const results = await tab.queryContent("DetectLanguage", {});
          return results[0];
        },

        async executeScript(tabId, details) {
          const tab = await promiseTabWhenReady(tabId);

          return tab.executeScript(context, details);
        },

        async insertCSS(tabId, details) {
          const tab = await promiseTabWhenReady(tabId);

          return tab.insertCSS(context, details);
        },

        async removeCSS(tabId, details) {
          const tab = await promiseTabWhenReady(tabId);

          return tab.removeCSS(context, details);
        },

        // shortcut: whole page zoom only, per tab, until the window has its own zoom settings
        async getZoom(tabId) {
          return getTabOrActive(tabId).linkedBrowser.fullZoom;
        },
        async setZoom(tabId, zoom) {
          getTabOrActive(tabId).linkedBrowser.fullZoom = zoom || 1;
        },

        goForward(tabId) {
          const { linkedBrowser: browser } = getTabOrActive(tabId);
          browser.goForward(false);
        },

        goBack(tabId) {
          const { linkedBrowser: browser } = getTabOrActive(tabId);
          browser.goBack(false);
        },
      },
    };
  }
};
