import {
    ACTIVITYPUB_ACCEPT_HEADER,
    DEFAULT_SETTINGS,
    classifyActivityPubDocument,
    findActivityPubAlternateInLinkHeader,
    isActivityPubMediaType,
    normalizeHostname,
    normalizeHttpUrl,
    normalizePageKey,
    normalizeSettings,
} from "./detector.js";

const NATIVE_APP_ID = "pub.hackers.HackersPub.SafariExtension";
const SETTINGS_STORAGE_KEY = "hackerspub_extension_settings";
const PROBE_TIMEOUT_MS = 4000;
const MAX_PROBE_BODY_BYTES = 512 * 1024;
const MAX_GUARD_ENTRIES = 50;
const AUTO_OPEN_HOST_COOLDOWN_MS = 30_000;

const tabDetections = new Map();
const tabEpochs = new Map();
const tabProbeControllers = new Map();
const tabGuards = new Map();

function bumpTabEpoch(tabId) {
    const next = (tabEpochs.get(tabId) ?? 0) + 1;
    tabEpochs.set(tabId, next);
    return next;
}

function abortTabProbe(tabId) {
    const controller = tabProbeControllers.get(tabId);
    if (controller) {
        controller.abort();
        tabProbeControllers.delete(tabId);
    }
}

function getOrCreateTabGuard(tabId) {
    let guard = tabGuards.get(tabId);
    if (!guard) {
        guard = {
            dismissed: new Set(),
            autoOpened: new Set(),
            lastAutoOpenByHost: new Map(),
        };
        tabGuards.set(tabId, guard);
    }
    return guard;
}

function addBounded(set, value) {
    if (!value) return;
    set.add(value);
    if (set.size > MAX_GUARD_ENTRIES) {
        const oldest = set.values().next().value;
        if (oldest !== undefined) set.delete(oldest);
    }
}

async function updateBadge(tabId, detection) {
    if (typeof tabId !== "number" || !browser.action?.setBadgeText) return;
    try {
        if (detection?.status === "supported") {
            await browser.action.setBadgeText({ tabId, text: "AP" });
            if (browser.action.setBadgeBackgroundColor) {
                await browser.action.setBadgeBackgroundColor({ tabId, color: "#007AFF" });
            }
        } else {
            await browser.action.setBadgeText({ tabId, text: "" });
        }
    } catch {
        // Ignore badge updates for closed or non-modifiable tabs.
    }
}

async function loadSettings() {
    if (browser.runtime?.sendNativeMessage) {
        try {
            const response = await browser.runtime.sendNativeMessage(NATIVE_APP_ID, {
                type: "get_settings",
            });
            if (response?.ok && response.settings) {
                const normalized = normalizeSettings(response.settings);
                try {
                    await browser.storage.local.set({ [SETTINGS_STORAGE_KEY]: normalized });
                } catch {
                    // Ignore local cache mirror failures.
                }
                return normalized;
            }
        } catch {
            // Fall back to local extension storage if native messaging is unavailable.
        }
    }

    try {
        const stored = await browser.storage.local.get(SETTINGS_STORAGE_KEY);
        return normalizeSettings(stored?.[SETTINGS_STORAGE_KEY]);
    } catch {
        return DEFAULT_SETTINGS;
    }
}

async function saveSettings(rawSettings) {
    const normalized = normalizeSettings(rawSettings);

    try {
        await browser.storage.local.set({ [SETTINGS_STORAGE_KEY]: normalized });
    } catch {
        // Ignore local storage errors in restricted contexts.
    }

    if (browser.runtime?.sendNativeMessage) {
        try {
            await browser.runtime.sendNativeMessage(NATIVE_APP_ID, {
                type: "save_settings",
                settings: normalized,
            });
        } catch {
            // Keep extension storage updated even if native handler is unavailable.
        }
    }

    return normalized;
}

async function readBoundedText(response, maxBytes) {
    if (!response.body || typeof response.body.getReader !== "function") {
        const text = await response.text();
        return text.length > maxBytes ? null : text;
    }

    const reader = response.body.getReader();
    const chunks = [];
    let totalBytes = 0;

    try {
        while (true) {
            const { done, value } = await reader.read();
            if (done) break;
            totalBytes += value.byteLength;
            if (totalBytes > maxBytes) {
                await reader.cancel();
                return null;
            }
            chunks.push(value);
        }
    } catch {
        return null;
    }

    const combined = new Uint8Array(totalBytes);
    let offset = 0;
    for (const chunk of chunks) {
        combined.set(chunk, offset);
        offset += chunk.byteLength;
    }
    return new TextDecoder().decode(combined);
}

async function probeActivityPub(rawUrl, externalSignal) {
    const pageUrl = normalizeHttpUrl(rawUrl);
    if (!pageUrl) {
        return { status: "unavailable", pageUrl: null };
    }

    const controller = new AbortController();
    const onExternalAbort = () => controller.abort();
    if (externalSignal) {
        if (externalSignal.aborted) {
            return { status: "aborted", pageUrl };
        }
        externalSignal.addEventListener("abort", onExternalAbort, { once: true });
    }
    const timeoutId = setTimeout(() => controller.abort(), PROBE_TIMEOUT_MS);

    try {
        const response = await fetch(pageUrl, {
            method: "GET",
            headers: {
                Accept: ACTIVITYPUB_ACCEPT_HEADER,
            },
            credentials: "omit",
            cache: "no-store",
            redirect: "follow",
            signal: controller.signal,
        });

        const effectiveUrl = normalizeHttpUrl(response.url) ?? pageUrl;

        const linkAlternate = findActivityPubAlternateInLinkHeader(
            response.headers.get("link"),
            effectiveUrl
        );
        if (linkAlternate) {
            return {
                status: "supported",
                source: "link_header",
                pageUrl,
                activityPubUrl: linkAlternate.href,
            };
        }

        const contentType = response.headers.get("content-type");
        if (response.ok && isActivityPubMediaType(contentType)) {
            const bodyText = await readBoundedText(response, MAX_PROBE_BODY_BYTES);
            if (!bodyText) {
                return { status: "not_supported", pageUrl };
            }

            let parsedJson;
            try {
                parsedJson = JSON.parse(bodyText);
            } catch {
                return { status: "not_supported", pageUrl };
            }

            const classified = classifyActivityPubDocument(parsedJson, effectiveUrl);
            if (classified.supported) {
                return {
                    status: "supported",
                    source: "content_negotiation",
                    pageUrl,
                    activityPubUrl: classified.id ?? effectiveUrl,
                    kind: classified.kind,
                    objectType: classified.objectType,
                    name: classified.name,
                };
            }

            if (classified.reason === "unsupported_type") {
                return {
                    status: "unsupported_type",
                    pageUrl,
                    objectType: classified.objectType,
                };
            }
        }

        return { status: "not_supported", pageUrl };
    } catch {
        if (externalSignal?.aborted) {
            return { status: "aborted", pageUrl };
        }
        return { status: "not_supported", pageUrl };
    } finally {
        clearTimeout(timeoutId);
        if (externalSignal) {
            externalSignal.removeEventListener("abort", onExternalAbort);
        }
    }
}

browser.runtime.onMessage.addListener((message, sender) => {
    if (!message || typeof message.type !== "string") return undefined;

    if (message.type === "get_settings") {
        return loadSettings().then((settings) => ({ settings }));
    }

    if (message.type === "save_settings") {
        return saveSettings(message.settings).then((settings) => ({ settings }));
    }

    if (message.type === "get_tab_guard_state") {
        const tabId = sender.tab?.id;
        if (typeof tabId !== "number") {
            return Promise.resolve({ dismissed: [], autoOpened: [] });
        }
        const guard = getOrCreateTabGuard(tabId);
        return Promise.resolve({
            dismissed: [...guard.dismissed],
            autoOpened: [...guard.autoOpened],
        });
    }

    if (message.type === "mark_banner_dismissed") {
        const tabId = sender.tab?.id;
        const pageKey = normalizePageKey(message.pageKey);
        if (typeof tabId === "number" && pageKey) {
            addBounded(getOrCreateTabGuard(tabId).dismissed, pageKey);
        }
        return Promise.resolve({ ok: true });
    }

    if (message.type === "claim_auto_open") {
        const tabId = sender.tab?.id;
        const pageKey = normalizePageKey(message.pageKey);
        const hostname = normalizeHostname(message.hostname);
        if (typeof tabId !== "number" || !pageKey) {
            return Promise.resolve({ allowed: false });
        }
        const guard = getOrCreateTabGuard(tabId);
        if (guard.autoOpened.has(pageKey)) {
            return Promise.resolve({ allowed: false });
        }
        const now = Date.now();
        if (hostname) {
            const lastAt = guard.lastAutoOpenByHost.get(hostname) ?? 0;
            if (now - lastAt < AUTO_OPEN_HOST_COOLDOWN_MS) {
                return Promise.resolve({ allowed: false });
            }
            guard.lastAutoOpenByHost.set(hostname, now);
        }
        addBounded(guard.autoOpened, pageKey);
        return Promise.resolve({ allowed: true });
    }

    if (message.type === "page_detection_update") {
        const tabId = sender.tab?.id;
        if (typeof tabId === "number") {
            bumpTabEpoch(tabId);
            abortTabProbe(tabId);
            tabDetections.set(tabId, message.detection ?? null);
            updateBadge(tabId, message.detection);
        }
        return Promise.resolve({ ok: true });
    }

    if (message.type === "probe_activitypub") {
        const tabId = message.tabId ?? sender.tab?.id;
        let epoch = null;
        let probeController = null;

        if (typeof tabId === "number") {
            abortTabProbe(tabId);
            epoch = tabEpochs.get(tabId) ?? 0;
            probeController = new AbortController();
            tabProbeControllers.set(tabId, probeController);
        }

        return probeActivityPub(message.url, probeController?.signal).then(async (result) => {
            if (typeof tabId === "number") {
                if (tabProbeControllers.get(tabId) === probeController) {
                    tabProbeControllers.delete(tabId);
                }
                const currentEpoch = tabEpochs.get(tabId) ?? 0;
                if (result.status === "aborted" || currentEpoch !== epoch) {
                    return { ...result, stale: true };
                }
                const previous = tabDetections.get(tabId);
                const merged = {
                    ...result,
                    creatorHandle: message.creatorHandle ?? previous?.creatorHandle ?? null,
                };
                tabDetections.set(tabId, merged);
                await updateBadge(tabId, merged);
                return merged;
            }
            return result;
        });
    }

    return undefined;
});

if (browser.tabs?.onUpdated) {
    browser.tabs.onUpdated.addListener((tabId, changeInfo) => {
        if (!changeInfo.url) return;
        bumpTabEpoch(tabId);
        abortTabProbe(tabId);
        tabDetections.delete(tabId);
        updateBadge(tabId, null);
        browser.tabs.sendMessage(tabId, {
            type: "page_url_changed",
            url: changeInfo.url,
        }).catch(() => {
            // Content script may not be injected on this tab.
        });
    });
}

if (browser.tabs?.onRemoved) {
    browser.tabs.onRemoved.addListener((tabId) => {
        abortTabProbe(tabId);
        tabDetections.delete(tabId);
        tabEpochs.delete(tabId);
        tabGuards.delete(tabId);
    });
}
