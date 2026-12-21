import {
    ACTIVITYPUB_ACCEPT_HEADER,
    classifyActivityPubDocument,
    findActivityPubAlternateInLinkHeader,
    isActivityPubMediaType,
    normalizeHttpUrl,
} from "./detector.js";

const PROBE_TIMEOUT_MS = 4000;
const MAX_PROBE_BODY_BYTES = 512 * 1024;
const tabDetections = new Map();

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

async function probeActivityPub(rawUrl) {
    const pageUrl = normalizeHttpUrl(rawUrl);
    if (!pageUrl) {
        return { status: "unavailable", pageUrl: null };
    }

    const controller = new AbortController();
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
        return { status: "not_supported", pageUrl };
    } finally {
        clearTimeout(timeoutId);
    }
}

browser.runtime.onMessage.addListener((message, sender) => {
    if (!message || typeof message.type !== "string") return undefined;

    if (message.type === "page_detection_update") {
        const tabId = sender.tab?.id;
        if (typeof tabId === "number") {
            tabDetections.set(tabId, message.detection ?? null);
            updateBadge(tabId, message.detection);
        }
        return Promise.resolve({ ok: true });
    }

    if (message.type === "get_tab_detection") {
        const tabId = message.tabId ?? sender.tab?.id;
        return Promise.resolve({
            detection: typeof tabId === "number" ? (tabDetections.get(tabId) ?? null) : null,
        });
    }

    if (message.type === "probe_activitypub") {
        const tabId = message.tabId ?? sender.tab?.id;
        return probeActivityPub(message.url).then(async (result) => {
            if (typeof tabId === "number") {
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
        tabDetections.delete(tabId);
    });
}
