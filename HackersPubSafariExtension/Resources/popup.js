import {
    buildHackersPubActivityPubURL,
    buildHackersPubProfileURL,
    extractActivityPubLinkFromLinks,
    extractFediverseCreator,
    isHostDisabled,
    normalizeHostname,
    normalizeHttpUrl,
    normalizeSettings,
    shouldAutoProbeInPopup,
} from "./detector.js";

const SETTINGS_STORAGE_KEY = "hackerspub_extension_settings";

const elements = {
    extensionTitle: document.getElementById("extension-title"),
    pageHost: document.getElementById("page-host"),
    statusIndicator: document.getElementById("status-indicator"),
    statusTitle: document.getElementById("status-title"),
    statusDetail: document.getElementById("status-detail"),
    openButton: document.getElementById("open-button"),
    probeButton: document.getElementById("probe-button"),
    creatorCard: document.getElementById("creator-card"),
    creatorLabel: document.getElementById("creator-label"),
    creatorOpenButton: document.getElementById("creator-open-button"),
    modeLabel: document.getElementById("mode-label"),
    modeHint: document.getElementById("mode-hint"),
    modeButtons: Array.from(document.querySelectorAll(".segment")),
    sitePauseRow: document.getElementById("site-pause-row"),
    sitePauseLabel: document.getElementById("site-pause-label"),
    sitePauseToggle: document.getElementById("site-pause-toggle"),
};

let activeTab = null;
let activeUrl = null;
let activeHostname = null;
let activeCreatorHandle = null;
let currentSettings = normalizeSettings(undefined);
let currentDeepLink = null;
let currentCreatorDeepLink = null;

function t(key, substitutions, fallback = "") {
    try {
        const message = browser.i18n?.getMessage(key, substitutions);
        if (message) return message;
    } catch {
        // Fallback below.
    }
    return fallback || key;
}

function applyStaticLabels() {
    // A message, unlike getUILanguage(), names the locale the labels actually resolved to.
    document.documentElement.lang = t("document_language", undefined, "en");
    elements.extensionTitle.textContent = t("extension_name", undefined, "Hackers' Pub");
    elements.openButton.textContent = t("popup_open_button", undefined, "Open in Hackers' Pub");
    elements.probeButton.textContent = t("popup_probe_button", undefined, "Check This Page");
    elements.creatorLabel.textContent = t("popup_creator_label", undefined, "Fediverse author found");
    elements.modeLabel.textContent = t("popup_settings_mode_label", undefined, "When ActivityPub is detected");
    document.getElementById("mode-banner").textContent = t("popup_mode_banner", undefined, "Banner");
    document.getElementById("mode-auto").textContent = t("popup_mode_auto", undefined, "Auto-Open");
    document.getElementById("mode-manual").textContent = t("popup_mode_manual", undefined, "Manual");
}

function setStatus({ indicator, title, detail, deepLink = null, showProbeButton = false }) {
    elements.statusIndicator.className = `indicator indicator-${indicator}`;
    elements.statusTitle.textContent = title;
    elements.statusDetail.textContent = detail || "";
    elements.statusDetail.hidden = !detail;

    currentDeepLink = deepLink;
    elements.openButton.hidden = !deepLink;
    elements.probeButton.hidden = !showProbeButton;
}

function renderCreator(creatorHandle) {
    const deepLink = creatorHandle ? buildHackersPubProfileURL(creatorHandle) : null;
    currentCreatorDeepLink = deepLink;
    if (!deepLink) {
        elements.creatorCard.hidden = true;
        return;
    }
    elements.creatorOpenButton.textContent = t(
        "popup_creator_open_button",
        [creatorHandle],
        `Open ${creatorHandle}`
    );
    elements.creatorCard.hidden = false;
}

function renderSettings() {
    for (const button of elements.modeButtons) {
        const selected = button.dataset.mode === currentSettings.mode;
        button.setAttribute("aria-checked", selected ? "true" : "false");
    }

    const hintKey = `popup_mode_${currentSettings.mode}_hint`;
    elements.modeHint.textContent = t(hintKey);

    if (activeHostname) {
        elements.sitePauseRow.hidden = false;
        elements.sitePauseLabel.textContent = t(
            "popup_site_pause_label",
            [activeHostname],
            `Pause on ${activeHostname}`
        );
        elements.sitePauseToggle.checked = isHostDisabled(activeHostname, currentSettings);
    } else {
        elements.sitePauseRow.hidden = true;
    }
}

async function loadSettings() {
    try {
        const response = await browser.runtime.sendMessage({ type: "get_settings" });
        if (response?.settings) {
            currentSettings = normalizeSettings(response.settings);
            return;
        }
    } catch {
        // Fall back to direct extension storage read.
    }

    try {
        const stored = await browser.storage.local.get(SETTINGS_STORAGE_KEY);
        currentSettings = normalizeSettings(stored?.[SETTINGS_STORAGE_KEY]);
    } catch {
        currentSettings = normalizeSettings(undefined);
    }
}

async function saveSettings(next) {
    currentSettings = normalizeSettings(next);
    renderSettings();
    try {
        const response = await browser.runtime.sendMessage({
            type: "save_settings",
            settings: currentSettings,
        });
        if (response?.settings) {
            currentSettings = normalizeSettings(response.settings);
            renderSettings();
            return;
        }
    } catch {
        // Fall back to direct extension storage write.
    }

    try {
        await browser.storage.local.set({ [SETTINGS_STORAGE_KEY]: currentSettings });
    } catch {
        // Ignore storage write errors in restricted browsing modes.
    }
}

async function openDeepLink(deepLink) {
    if (!deepLink || !deepLink.startsWith("hackerspub://")) return;

    if (activeTab?.id != null) {
        try {
            await browser.tabs.sendMessage(activeTab.id, {
                type: "open_in_hackerspub",
                url: deepLink,
            });
            window.close();
            return;
        } catch {
            // Fall through to tabs.update when content script is not injected.
        }

        try {
            await browser.tabs.update(activeTab.id, { url: deepLink });
            window.close();
            return;
        } catch {
            // Fall through to window.location.
        }
    }

    window.location.assign(deepLink);
}

async function inspectActiveTabDomViaScripting(tabId) {
    if (!browser.scripting?.executeScript) return null;
    try {
        const results = await browser.scripting.executeScript({
            target: { tabId },
            func: () => {
                const links = Array.from(document.querySelectorAll("link[rel][href]")).map((el) => ({
                    rel: el.getAttribute("rel"),
                    type: el.getAttribute("type"),
                    href: el.getAttribute("href"),
                }));
                const metas = Array.from(document.querySelectorAll("meta[name][content]")).map((el) => ({
                    name: el.getAttribute("name"),
                    content: el.getAttribute("content"),
                }));
                return {
                    pageUrl: window.location.href,
                    baseURI: document.baseURI || window.location.href,
                    links,
                    metas,
                };
            },
        });

        const payload = results?.[0]?.result;
        if (!payload) return null;

        const pageUrl = normalizeHttpUrl(payload.pageUrl);
        if (!pageUrl) return null;

        const alternate = extractActivityPubLinkFromLinks(payload.links, payload.baseURI);
        const creatorHandle = extractFediverseCreator(payload.metas);

        if (alternate) {
            return {
                status: "supported",
                source: "dom_link",
                pageUrl,
                activityPubUrl: alternate.href,
                creatorHandle,
            };
        }
        return {
            status: "not_supported",
            pageUrl,
            creatorHandle,
        };
    } catch {
        return null;
    }
}

function renderDetection(detection) {
    if (!detection || detection.status === "unavailable") {
        setStatus({
            indicator: "neutral",
            title: t("popup_status_unavailable"),
            detail: t("popup_status_unavailable_detail"),
        });
        renderCreator(null);
        return;
    }

    if (detection.status === "supported") {
        const titleKey =
            detection.kind === "actor"
                ? "popup_status_supported_actor"
                : detection.kind === "post"
                    ? "popup_status_supported_post"
                    : "popup_status_supported";
        const deepLink = buildHackersPubActivityPubURL(
            detection.pageUrl,
            detection.activityPubUrl
        );
        setStatus({
            indicator: "supported",
            title: t(titleKey),
            detail: detection.name || detection.activityPubUrl || detection.pageUrl,
            deepLink,
        });
        renderCreator(null);
        return;
    }

    if (detection.status === "unsupported_type") {
        setStatus({
            indicator: "warning",
            title: t("popup_status_unsupported_type"),
            detail: t("popup_status_unsupported_type_detail", [detection.objectType || "Object"]),
        });
        renderCreator(detection.creatorHandle);
        return;
    }

    setStatus({
        indicator: "neutral",
        title: t("popup_status_not_supported"),
        detail: t("popup_status_not_supported_detail"),
    });
    renderCreator(detection.creatorHandle);
}

async function runProbe() {
    if (!activeTab || !activeUrl) return;
    setStatus({
        indicator: "loading",
        title: t("popup_status_checking"),
        detail: activeUrl,
    });
    try {
        const probed = await browser.runtime.sendMessage({
            type: "probe_activitypub",
            tabId: activeTab.id,
            url: activeUrl,
            creatorHandle: activeCreatorHandle,
        });
        renderDetection(probed);
    } catch {
        renderDetection({
            status: "not_supported",
            pageUrl: activeUrl,
            creatorHandle: activeCreatorHandle,
        });
    }
}

async function init() {
    applyStaticLabels();
    await loadSettings();

    const tabs = await browser.tabs.query({ active: true, currentWindow: true });
    activeTab = tabs?.[0] ?? null;
    activeUrl = normalizeHttpUrl(activeTab?.url);
    activeHostname = activeUrl ? normalizeHostname(new URL(activeUrl).hostname) : null;

    elements.pageHost.textContent = activeHostname || "";
    renderSettings();

    if (!activeTab || !activeUrl) {
        renderDetection({ status: "unavailable" });
        return;
    }

    setStatus({
        indicator: "loading",
        title: t("popup_status_checking"),
        detail: activeUrl,
    });

    let domState = null;
    try {
        domState = await browser.tabs.sendMessage(activeTab.id, { type: "get_detection_state" });
    } catch {
        domState = await inspectActiveTabDomViaScripting(activeTab.id);
    }

    activeCreatorHandle = domState?.creatorHandle ?? null;

    if (domState?.status === "supported") {
        renderDetection(domState);
        return;
    }

    // Automatically probe clean URLs (Misskey, Threads, Ghost, etc.), while avoiding
    // unsolicited GET replays on query-bearing URLs that may carry one-time tokens.
    if (shouldAutoProbeInPopup(activeUrl)) {
        await runProbe();
        return;
    }

    setStatus({
        indicator: "neutral",
        title: t("popup_status_not_supported"),
        detail: t("popup_status_query_probe_hint"),
        showProbeButton: true,
    });
    renderCreator(activeCreatorHandle);
}

elements.openButton.addEventListener("click", () => openDeepLink(currentDeepLink));
elements.probeButton.addEventListener("click", () => runProbe());
elements.creatorOpenButton.addEventListener("click", () => openDeepLink(currentCreatorDeepLink));

for (const button of elements.modeButtons) {
    button.addEventListener("click", () => {
        const nextMode = button.dataset.mode;
        if (nextMode === currentSettings.mode) return;
        saveSettings({ ...currentSettings, mode: nextMode });
    });
}

elements.sitePauseToggle.addEventListener("change", () => {
    if (!activeHostname) return;
    const nextHosts = new Set(currentSettings.disabledHosts);
    if (elements.sitePauseToggle.checked) {
        nextHosts.add(activeHostname);
    } else {
        nextHosts.delete(activeHostname);
    }
    saveSettings({
        ...currentSettings,
        disabledHosts: [...nextHosts],
    });
});

init();
