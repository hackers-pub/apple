import { readFileSync } from "node:fs";
import vm from "node:vm";

const resources = new URL("../../Resources/", import.meta.url);
const coreSource = readFileSync(new URL("activitypub-core.js", resources), "utf8");
const contentSource = readFileSync(new URL("content.js", resources), "utf8");
const popupHtml = readFileSync(new URL("popup.html", resources), "utf8");

let moduleInstance = 0;

/** Imports a fresh instance of a shipped module. */
export function importResource(name) {
    moduleInstance += 1;
    const url = new URL(name, resources);
    url.searchParams.set("instance", String(moduleInstance));
    return import(url.href);
}

/** Lets every already-resolvable promise chain finish. */
export async function settle() {
    for (let round = 0; round < 10; round += 1) {
        await new Promise((resolve) => setImmediate(resolve));
    }
}

export function deferred() {
    let resolve;
    const promise = new Promise((fulfil) => {
        resolve = fulfil;
    });
    return { promise, resolve };
}

class FakeEvents {
    listeners = new Map();

    addEventListener(type, listener) {
        this.listeners.set(type, [...(this.listeners.get(type) ?? []), listener]);
    }

    emit(type, event = {}) {
        for (const listener of this.listeners.get(type) ?? []) listener(event);
    }
}

class FakeElement extends FakeEvents {
    nodeType = 1;
    children = [];
    parentNode = null;
    style = {};
    dataset = {};
    attributes = new Map();
    classList = { add: () => {} };
    hidden = false;
    checked = false;
    textContent = "";
    lang = "";

    constructor(tagName, attributes = {}) {
        super();
        this.tagName = tagName.toUpperCase();
        for (const [name, value] of Object.entries(attributes)) this.setAttribute(name, value);
    }

    get isConnected() {
        return this.parentNode !== null;
    }

    setAttribute(name, value) {
        this.attributes.set(name, value);
    }

    getAttribute(name) {
        return this.attributes.get(name) ?? null;
    }

    appendChild(child) {
        child.parentNode = this;
        this.children.push(child);
        return child;
    }

    removeChild(child) {
        this.children = this.children.filter((candidate) => candidate !== child);
        child.parentNode = null;
    }

    attachShadow() {
        this.shadow = new FakeElement("shadow");
        return this.shadow;
    }

    find(predicate) {
        for (const child of this.children) {
            const match = predicate(child) ? child : child.find(predicate);
            if (match) return match;
        }
        return null;
    }
}

export const activityLink = (href) => ({
    rel: "alternate",
    type: "application/activity+json",
    href,
});

/** Runs the shipped content script against a fake page. */
export function loadContentScript({ url, links = [], metas = [], respond, isTopFrame = true }) {
    const page = { url, links, metas };
    const messages = [];
    const navigations = [];
    const timers = new Map();
    const mutationCallbacks = [];
    const messageListeners = [];
    const storageListeners = [];
    let timerId = 0;

    const document = new FakeEvents();
    Object.assign(document, {
        documentElement: new FakeElement("html"),
        head: new FakeElement("head"),
        visibilityState: "visible",
        createElement: (tag) => new FakeElement(tag),
        createElementNS: (_namespace, tag) => new FakeElement(tag),
        querySelectorAll: (selector) =>
            selector.startsWith("link")
                ? page.links.map((link) => new FakeElement("link", link))
                : page.metas.map((meta) => new FakeElement("meta", meta)),
    });
    Object.defineProperty(document, "baseURI", { get: () => page.url });

    const window = new FakeEvents();
    window.top = isTopFrame ? window : {};
    window.location = {
        get href() {
            return page.url;
        },
        get protocol() {
            return new URL(page.url).protocol;
        },
        get hostname() {
            return new URL(page.url).hostname;
        },
        assign: (target) => navigations.push(target),
    };

    const context = vm.createContext({
        window,
        document,
        URL,
        URLSearchParams,
        Node: { ELEMENT_NODE: 1 },
        MutationObserver: class {
            constructor(callback) {
                mutationCallbacks.push(callback);
            }

            observe() {}
        },
        setTimeout: (callback) => {
            timerId += 1;
            timers.set(timerId, callback);
            return timerId;
        },
        clearTimeout: (id) => timers.delete(id),
        browser: {
            runtime: {
                sendMessage: async (message) => {
                    messages.push(message);
                    return respond?.(message);
                },
                onMessage: { addListener: (listener) => messageListeners.push(listener) },
            },
            storage: {
                local: { get: async () => ({}) },
                onChanged: { addListener: (listener) => storageListeners.push(listener) },
            },
        },
    });
    vm.runInContext(coreSource, context);
    vm.runInContext(contentSource, context);

    const banner = () => document.documentElement.children[0] ?? null;
    return {
        page,
        navigations,
        messages,
        banner,
        ofType: (type) => messages.filter((message) => message.type === type),
        dismissBanner: () =>
            banner().shadow.find((node) => node.className === "hp-dismiss").emit("click"),
        openFromBanner: () =>
            banner().shadow.find((node) => node.className === "hp-open").emit("click"),
        send: (message) => messageListeners[0](message),
        changeStoredSettings: (newValue) =>
            storageListeners[0]({ hackerspub_extension_settings: { newValue } }, "local"),
        becomeVisible: async () => {
            document.emit("visibilitychange");
            await settle();
        },
        mutateHead: async (tagName) => {
            const added = [new FakeElement(tagName)];
            for (const callback of mutationCallbacks) {
                callback([{ type: "childList", addedNodes: added, removedNodes: [] }]);
            }
            await runTimers();
        },
        navigate: async (nextUrl, nextLinks = page.links) => {
            page.url = nextUrl;
            page.links = nextLinks;
            window.emit("popstate");
            await runTimers();
        },
    };

    async function runTimers() {
        const pending = [...timers.values()];
        timers.clear();
        for (const callback of pending) callback();
        await settle();
    }
}

/** Loads the shipped background module and exposes its listeners. */
export async function loadBackground({ native, stored } = {}) {
    const nativeMessages = [];
    const badges = [];
    const tabMessages = [];
    const listeners = {};
    const storage = stored ? { hackerspub_extension_settings: stored } : {};
    const event = (name) => ({
        addListener: (listener) => {
            listeners[name] = listener;
        },
    });

    globalThis.browser = {
        action: { setBadgeText: async ({ tabId, text }) => badges.push([tabId, text]) },
        runtime: {
            onMessage: event("message"),
            sendNativeMessage: async (application, message) => {
                nativeMessages.push({ application, message });
                if (!native) throw new Error("native handler unavailable");
                return native(message);
            },
        },
        storage: {
            local: {
                get: async () => ({ ...storage }),
                set: async (values) => Object.assign(storage, values),
            },
        },
        tabs: {
            onUpdated: event("updated"),
            onRemoved: event("removed"),
            sendMessage: async (tabId, message) => tabMessages.push([tabId, message]),
        },
    };
    await importResource("background.js");

    return {
        badges,
        nativeMessages,
        storage,
        tabMessages,
        send: (message, tabId) =>
            listeners.message(message, tabId === undefined ? {} : { tab: { id: tabId } }),
        updateTab: (tabId, changeInfo) => listeners.updated(tabId, changeInfo),
        removeTab: (tabId) => listeners.removed(tabId),
    };
}

/** Builds the popup's elements from the shipped HTML. */
export function makePopupDocument() {
    const elements = new Map();
    for (const [, tag, rawAttributes] of popupHtml.matchAll(/<([a-z][a-z0-9]*)\s([^>]*)>/g)) {
        const attributes = Object.fromEntries(
            [...rawAttributes.matchAll(/([a-z-]+)="([^"]*)"/g)].map(([, name, value]) => [name, value])
        );
        const element = new FakeElement(tag, attributes);
        element.hidden = /\shidden$/.test(rawAttributes);
        element.dataset.mode = attributes["data-mode"];
        if (attributes.id) elements.set(attributes.id, element);
        if (tag === "html") {
            element.lang = attributes.lang;
            elements.set("html", element);
        }
    }
    return {
        documentElement: elements.get("html"),
        getElementById: (id) => elements.get(id) ?? null,
        querySelectorAll: () =>
            [...elements.values()].filter((element) => element.getAttribute("class") === "segment"),
    };
}

/** Resolves messages the way WebExtensions do: UI locale first, then the default locale. */
export function makeI18n(uiLanguage) {
    const read = (locale) =>
        JSON.parse(readFileSync(new URL("_locales/" + locale + "/messages.json", resources), "utf8"));
    const messages = { ...read("en"), ...(uiLanguage === "ko" ? read("ko") : {}) };
    return {
        getUILanguage: () => uiLanguage,
        getMessage: (key, substitutions = []) => {
            const entry = messages[key];
            if (!entry) return "";
            return entry.message.replace(/\$([A-Z]+)\$/g, (_match, name) => {
                const position = Number(entry.placeholders[name].content.slice(1));
                return substitutions[position - 1] ?? "";
            });
        },
    };
}
