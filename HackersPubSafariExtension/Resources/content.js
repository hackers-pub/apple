(() => {
    "use strict";

    if (window.top !== window) return;
    if (window.location.protocol !== "http:" && window.location.protocol !== "https:") return;

    const detector = globalThis.__hackersPubDetector;
    if (!detector) return;

    const SETTINGS_STORAGE_KEY = "hackerspub_extension_settings";
    const BANNER_HOST_ID = "hackerspub-activitypub-banner-host";
    const MAX_PROBE_CACHE_ENTRIES = 30;

    let settings = detector.DEFAULT_SETTINGS;
    let settingsLoad = null;
    let tabGuardLoad = null;
    let currentDetection = null;
    let confirmedActivityPubOrigin = false;
    let evaluationVersion = 0;
    let evaluationTimer = null;
    let bannerHost = null;
    let renderedBannerDeepLink = null;
    let isInputFocused = false;

    const dismissedPageKeys = new Set();
    const autoOpenedPageKeys = new Set();
    const probeCache = new Map();
    const inFlightProbes = new Map();

    let lastEvaluatedSnapshot = {
        pageKey: null,
        alternateHref: null,
        creatorHandle: null,
    };

    const initialPageKey = detector.normalizePageKey(window.location.href);
    const initialDomAlternate = readDomAlternateLink();
    const initialAlternateHref = initialDomAlternate?.href ?? null;
    if (initialAlternateHref) {
        confirmedActivityPubOrigin = true;
    }

    function t(key, fallback) {
        try {
            const localized = browser.i18n?.getMessage(key);
            if (localized) return localized;
        } catch {
            // Fall back to default copy.
        }
        return fallback;
    }

    function setProbeCache(pageKey, detection) {
        if (!pageKey || !detection) return;
        probeCache.set(pageKey, detection);
        if (probeCache.size > MAX_PROBE_CACHE_ENTRIES) {
            const oldestKey = probeCache.keys().next().value;
            if (oldestKey !== undefined) probeCache.delete(oldestKey);
        }
    }

    function readDomAlternateLink() {
        const links = Array.from(document.querySelectorAll("link[rel][href]")).map((el) => ({
            rel: el.getAttribute("rel"),
            type: el.getAttribute("type"),
            href: el.getAttribute("href"),
        }));
        return detector.extractActivityPubLinkFromLinks(links, document.baseURI || window.location.href);
    }

    function readDomCreatorHandle() {
        const metas = Array.from(document.querySelectorAll("meta[name][content]")).map((el) => ({
            name: el.getAttribute("name"),
            content: el.getAttribute("content"),
        }));
        return detector.extractFediverseCreator(metas);
    }

    async function loadSettings() {
        try {
            const response = await browser.runtime.sendMessage({ type: "get_settings" });
            if (response?.settings) {
                settings = detector.normalizeSettings(response.settings);
                return;
            }
        } catch {
            // Fall back to direct extension storage read.
        }

        try {
            const stored = await browser.storage.local.get(SETTINGS_STORAGE_KEY);
            settings = detector.normalizeSettings(stored?.[SETTINGS_STORAGE_KEY]);
        } catch {
            settings = detector.DEFAULT_SETTINGS;
        }
    }

    async function loadTabGuardState() {
        try {
            const state = await browser.runtime.sendMessage({ type: "get_tab_guard_state" });
            if (Array.isArray(state?.dismissed)) {
                for (const key of state.dismissed) dismissedPageKeys.add(key);
            }
            if (Array.isArray(state?.autoOpened)) {
                for (const key of state.autoOpened) autoOpenedPageKeys.add(key);
            }
        } catch {
            // Keep local in-memory sets if background is temporarily unavailable.
        }
    }

    // Settings come from the native handler, so only pages with a supported detection may load them.
    function ensurePresentationState() {
        settingsLoad ??= loadSettings();
        tabGuardLoad ??= loadTabGuardState();
        return Promise.all([settingsLoad, tabGuardLoad]);
    }

    function isEditableElement(node) {
        if (!node || node.nodeType !== Node.ELEMENT_NODE) return false;
        const tag = node.tagName;
        if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return true;
        return Boolean(node.isContentEditable);
    }

    function removeBanner() {
        if (bannerHost && bannerHost.parentNode) {
            bannerHost.parentNode.removeChild(bannerHost);
        }
        bannerHost = null;
        renderedBannerDeepLink = null;
    }

    function updateBannerKeyboardVisibility() {
        if (!bannerHost) return;
        bannerHost.style.opacity = isInputFocused ? "0" : "1";
        bannerHost.style.visibility = isInputFocused ? "hidden" : "visible";
    }

    function openInHackersPub(targetUrl) {
        if (typeof targetUrl !== "string" || !targetUrl.startsWith("hackerspub://")) return;
        window.location.assign(targetUrl);
    }

    function createBannerIconSvg() {
        const ns = "http://www.w3.org/2000/svg";
        const svg = document.createElementNS(ns, "svg");
        svg.setAttribute("viewBox", "0 0 90.311 90.311");
        svg.setAttribute("width", "18");
        svg.setAttribute("height", "18");
        svg.setAttribute("aria-hidden", "true");
        svg.classList.add("hp-icon");

        const orbit = document.createElementNS(ns, "path");
        orbit.setAttribute(
            "d",
            "M0 0c-40.67-5.905-86.332-3.947-87.722 9.462-1.39 13.41 44.839 28.046 85.367 34.87 42.335 7.128 84.834 9.614 91.551-4.536C95.882 25.711 43.811 6.361 0 0m-1.113 49.115c-62.293-10.207-101.872-26.739-103.24-46.504C-105.44-13.102-71.692-27.693 4.48-16.742 85.081-5.155 117.682 23.272 110.642 38.93 103.446 54.934 63.004 59.621-1.113 49.115"
        );
        orbit.setAttribute("transform", "matrix(.35278 0 0 -.35278 43.887 64.73)");

        const star = document.createElementNS(ns, "path");
        star.setAttribute(
            "d",
            "M0 0c-14.536 13.347-10.437 29.2-24.855 29.2-14.009 0-9.908-14.486-24.804-29.2-9.977-10.706-38.951-2.233-38.951-19.428 0-14.784 21.831-12.227 36.901-26.538 11.922-11.322 11.376-32.715 26.854-32.715 14.145 0 14.419 24.242 25.352 35.175 15.306 14.214 36.078 9.244 36.078 24.078C36.575-3.599 12.797-10.433 0 0"
        );
        star.setAttribute("transform", "matrix(.35278 0 0 -.35278 53.575 28.632)");

        svg.appendChild(orbit);
        svg.appendChild(star);
        return svg;
    }

    function renderBanner(detection) {
        const deepLink = detector.buildHackersPubActivityPubURL(
            detection.pageUrl,
            detection.activityPubUrl
        );
        if (!deepLink) {
            removeBanner();
            return;
        }

        // Idempotent mount: keep existing banner intact when target has not changed.
        if (bannerHost && bannerHost.isConnected && renderedBannerDeepLink === deepLink) {
            updateBannerKeyboardVisibility();
            return;
        }

        removeBanner();

        const host = document.createElement("div");
        host.id = BANNER_HOST_ID;
        host.style.cssText = [
            "position: fixed",
            "left: 50%",
            "transform: translateX(-50%)",
            "bottom: calc(14px + env(safe-area-inset-bottom, 0px))",
            "z-index: 2147483647",
            "width: max-content",
            "max-width: calc(100vw - 32px)",
            "pointer-events: auto",
            "transition: opacity 180ms ease",
        ].join(";");

        const shadow = host.attachShadow({ mode: "closed" });

        const style = document.createElement("style");
        style.textContent = `
            .hp-pill {
                pointer-events: auto;
                display: inline-flex;
                align-items: center;
                max-width: min(340px, 100%);
                border-radius: 9999px;
                background: rgba(255, 255, 255, 0.92);
                color: #111827;
                border: 1px solid rgba(15, 23, 42, 0.10);
                box-shadow: 0 8px 24px rgba(0, 0, 0, 0.14), 0 1px 3px rgba(0, 0, 0, 0.08);
                backdrop-filter: blur(18px);
                -webkit-backdrop-filter: blur(18px);
                font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
                font-size: 14px;
                line-height: 1.25;
                overflow: hidden;
                animation: hp-enter 200ms cubic-bezier(0.22, 1, 0.36, 1) both;
            }
            @media (prefers-color-scheme: dark) {
                .hp-pill {
                    background: rgba(28, 28, 30, 0.90);
                    color: #F2F2F7;
                    border-color: rgba(255, 255, 255, 0.14);
                    box-shadow: 0 10px 28px rgba(0, 0, 0, 0.42);
                }
            }
            @media (prefers-reduced-motion: reduce) {
                .hp-pill {
                    animation: none;
                }
            }
            @keyframes hp-enter {
                from {
                    opacity: 0;
                    transform: translateY(10px) scale(0.98);
                }
                to {
                    opacity: 1;
                    transform: translateY(0) scale(1);
                }
            }
            .hp-open {
                appearance: none;
                border: 0;
                background: transparent;
                color: inherit;
                display: inline-flex;
                align-items: center;
                gap: 8px;
                padding: 10px 10px 10px 14px;
                margin: 0;
                font: inherit;
                font-weight: 600;
                cursor: pointer;
                white-space: nowrap;
                -webkit-tap-highlight-color: transparent;
            }
            .hp-open:active {
                opacity: 0.7;
            }
            .hp-icon {
                flex-shrink: 0;
                fill: currentColor;
            }
            .hp-divider {
                width: 1px;
                height: 18px;
                background: rgba(128, 128, 128, 0.25);
                flex-shrink: 0;
            }
            .hp-dismiss {
                appearance: none;
                border: 0;
                background: transparent;
                color: inherit;
                opacity: 0.65;
                display: inline-flex;
                align-items: center;
                justify-content: center;
                width: 36px;
                height: 36px;
                padding: 0;
                margin: 0 2px 0 0;
                font-size: 18px;
                line-height: 1;
                cursor: pointer;
                -webkit-tap-highlight-color: transparent;
            }
            .hp-dismiss:active {
                opacity: 1;
            }
        `;

        const pill = document.createElement("div");
        pill.className = "hp-pill";
        pill.setAttribute("role", "region");
        pill.setAttribute("aria-label", t("extension_name", "Hackers' Pub"));

        const openButton = document.createElement("button");
        openButton.type = "button";
        openButton.className = "hp-open";
        openButton.appendChild(createBannerIconSvg());

        const label = document.createElement("span");
        label.textContent = t("banner_open_button", "Open in Hackers' Pub");
        openButton.appendChild(label);

        openButton.addEventListener("click", () => {
            openInHackersPub(deepLink);
        });

        const divider = document.createElement("span");
        divider.className = "hp-divider";
        divider.setAttribute("aria-hidden", "true");

        const dismissButton = document.createElement("button");
        dismissButton.type = "button";
        dismissButton.className = "hp-dismiss";
        dismissButton.setAttribute("aria-label", t("banner_dismiss_aria", "Dismiss banner"));
        dismissButton.textContent = "×";
        dismissButton.addEventListener("click", () => {
            const pageKey = detector.normalizePageKey(window.location.href);
            if (pageKey) {
                dismissedPageKeys.add(pageKey);
                browser.runtime.sendMessage({
                    type: "mark_banner_dismissed",
                    pageKey,
                }).catch(() => {});
            }
            removeBanner();
        });

        pill.appendChild(openButton);
        pill.appendChild(divider);
        pill.appendChild(dismissButton);
        shadow.appendChild(style);
        shadow.appendChild(pill);

        document.documentElement.appendChild(host);
        bannerHost = host;
        renderedBannerDeepLink = deepLink;
        updateBannerKeyboardVisibility();
    }

    async function applyPresentationPolicy(detection, expectedVersion) {
        if (!detection || detection.status !== "supported") {
            removeBanner();
            return;
        }

        await ensurePresentationState();
        if (expectedVersion !== evaluationVersion) return;

        const pageKey = detector.normalizePageKey(window.location.href);
        const hostname = window.location.hostname;
        const alreadyAutoOpened = Boolean(pageKey && autoOpenedPageKeys.has(pageKey));
        if (
            detector.shouldAutoOpen({
                detection,
                settings,
                hostname,
                alreadyAttemptedInSession: alreadyAutoOpened,
            })
        ) {
            const deepLink = detector.buildHackersPubActivityPubURL(
                detection.pageUrl,
                detection.activityPubUrl
            );
            if (deepLink && pageKey) {
                autoOpenedPageKeys.add(pageKey);
                let allowed = true;
                try {
                    const claim = await browser.runtime.sendMessage({
                        type: "claim_auto_open",
                        pageKey,
                        hostname,
                    });
                    if (claim && typeof claim.allowed === "boolean") {
                        allowed = claim.allowed;
                    }
                } catch {
                    // Fall back to local in-memory guard if background is unavailable.
                }
                if (expectedVersion !== evaluationVersion) return;
                if (allowed) {
                    removeBanner();
                    openInHackersPub(deepLink);
                    return;
                }
            }
        }

        const dismissed = Boolean(pageKey && dismissedPageKeys.has(pageKey));
        if (
            detector.shouldShowBanner({
                detection,
                settings,
                hostname,
                dismissedInSession: dismissed,
            })
        ) {
            renderBanner(detection);
        } else {
            removeBanner();
        }
    }

    async function reportDetection(detection) {
        try {
            await browser.runtime.sendMessage({
                type: "page_detection_update",
                detection,
            });
        } catch {
            // Background script may be asleep or unavailable.
        }
    }

    function probeUrlDeduplicated(pageKey, pageUrl, creatorHandle) {
        if (probeCache.has(pageKey)) {
            return Promise.resolve(probeCache.get(pageKey));
        }

        const existing = inFlightProbes.get(pageKey);
        if (existing) {
            return existing;
        }

        const promise = browser.runtime
            .sendMessage({
                type: "probe_activitypub",
                url: pageUrl,
                creatorHandle,
            })
            .then((probed) => {
                if (probed && !probed.stale && probed.status !== "aborted") {
                    setProbeCache(pageKey, probed);
                }
                return probed;
            })
            .finally(() => {
                if (inFlightProbes.get(pageKey) === promise) {
                    inFlightProbes.delete(pageKey);
                }
            });

        inFlightProbes.set(pageKey, promise);
        return promise;
    }

    async function evaluatePage({ allowSpaProbe = true, force = false } = {}) {
        const pageUrl = detector.normalizeHttpUrl(window.location.href);
        const currentPageKey = detector.normalizePageKey(window.location.href);
        const creatorHandle = readDomCreatorHandle();
        const domAlternate = readDomAlternateLink();
        const alternateHref = domAlternate?.href ?? null;

        const pageKeyChanged = currentPageKey !== lastEvaluatedSnapshot.pageKey;
        const snapshotUnchanged =
            !force &&
            !pageKeyChanged &&
            alternateHref === lastEvaluatedSnapshot.alternateHref &&
            creatorHandle === lastEvaluatedSnapshot.creatorHandle &&
            currentDetection !== null;

        if (snapshotUnchanged) {
            await applyPresentationPolicy(currentDetection, evaluationVersion);
            return currentDetection;
        }

        const version = ++evaluationVersion;
        lastEvaluatedSnapshot = {
            pageKey: currentPageKey,
            alternateHref,
            creatorHandle,
        };

        if (!pageUrl || !currentPageKey) {
            currentDetection = { status: "unavailable", pageUrl: null, creatorHandle: null };
            removeBanner();
            await reportDetection(currentDetection);
            return currentDetection;
        }

        if (pageKeyChanged) {
            removeBanner();
        }

        const isStale = detector.isStaleSpaLink({
            initialPageKey,
            currentPageKey,
            initialAlternateHref,
            currentAlternateHref: alternateHref,
        });

        if (domAlternate && !isStale) {
            confirmedActivityPubOrigin = true;
            currentDetection = {
                status: "supported",
                source: "dom_link",
                pageUrl,
                activityPubUrl: domAlternate.href,
                creatorHandle,
            };
            await reportDetection(currentDetection);
            await applyPresentationPolicy(currentDetection, version);
            return currentDetection;
        }

        // Query strings may carry one-time tokens, so those URLs are only probed on request.
        if (
            allowSpaProbe &&
            confirmedActivityPubOrigin &&
            detector.shouldAutoProbeInPopup(pageUrl) &&
            (isStale || currentPageKey !== initialPageKey)
        ) {
            try {
                const probed = await probeUrlDeduplicated(currentPageKey, pageUrl, creatorHandle);
                if (version !== evaluationVersion) return currentDetection;
                if (probed && !probed.stale && probed.status !== "aborted") {
                    currentDetection = probed;
                    await applyPresentationPolicy(currentDetection, version);
                    return currentDetection;
                }
            } catch {
                if (version !== evaluationVersion) return currentDetection;
            }
        }

        currentDetection = {
            status: "not_supported",
            pageUrl,
            creatorHandle,
            staleLink: isStale,
        };
        await reportDetection(currentDetection);
        await applyPresentationPolicy(currentDetection, version);
        return currentDetection;
    }

    function scheduleEvaluation(delayMs = 120) {
        if (evaluationTimer !== null) {
            clearTimeout(evaluationTimer);
        }
        evaluationTimer = setTimeout(() => {
            evaluationTimer = null;
            evaluatePage();
        }, delayMs);
    }

    function toMutationDescriptor(record) {
        if (record.type === "attributes") {
            return {
                type: "attributes",
                targetTagName: record.target?.nodeType === Node.ELEMENT_NODE ? record.target.tagName : "",
            };
        }
        if (record.type === "childList") {
            const toTags = (nodes) =>
                Array.from(nodes)
                    .filter((node) => node.nodeType === Node.ELEMENT_NODE)
                    .map((node) => node.tagName);
            return {
                type: "childList",
                addedTagNames: toTags(record.addedNodes),
                removedTagNames: toTags(record.removedNodes),
            };
        }
        return { type: record.type };
    }

    const headObserver = new MutationObserver((records) => {
        const currentPageKey = detector.normalizePageKey(window.location.href);
        const urlChanged = currentPageKey !== lastEvaluatedSnapshot.pageKey;
        const relevantMutation = records.some((record) =>
            detector.isRelevantHeadMutation(toMutationDescriptor(record))
        );
        if (!urlChanged && !relevantMutation) return;
        scheduleEvaluation(120);
    });
    if (document.head) {
        headObserver.observe(document.head, {
            childList: true,
            subtree: true,
            attributes: true,
            attributeFilter: ["href", "rel", "type", "content"],
        });
    }

    window.addEventListener("popstate", () => scheduleEvaluation(150));
    document.addEventListener("visibilitychange", () => {
        if (document.visibilityState !== "visible") return;
        // The app may have changed the settings; reload them the next time they are needed.
        settingsLoad = null;
        applyPresentationPolicy(currentDetection, evaluationVersion);
    });
    window.addEventListener("focusin", (event) => {
        isInputFocused = isEditableElement(event.target);
        updateBannerKeyboardVisibility();
    });
    window.addEventListener("focusout", () => {
        setTimeout(() => {
            isInputFocused = isEditableElement(document.activeElement);
            updateBannerKeyboardVisibility();
        }, 60);
    });

    if (browser.storage?.onChanged) {
        browser.storage.onChanged.addListener((changes, areaName) => {
            if (areaName !== "local" || !changes[SETTINGS_STORAGE_KEY]) return;
            settings = detector.normalizeSettings(changes[SETTINGS_STORAGE_KEY].newValue);
            applyPresentationPolicy(currentDetection, evaluationVersion);
        });
    }

    browser.runtime.onMessage.addListener((message) => {
        if (!message || typeof message.type !== "string") return undefined;

        if (message.type === "page_url_changed") {
            scheduleEvaluation(180);
            return Promise.resolve({ ok: true });
        }

        if (message.type === "settings_updated" && message.settings) {
            settings = detector.normalizeSettings(message.settings);
            applyPresentationPolicy(currentDetection, evaluationVersion);
            return Promise.resolve({ ok: true });
        }

        if (message.type === "get_detection_state") {
            const currentKey = detector.normalizePageKey(window.location.href);
            const cachedKey = currentDetection?.pageUrl
                ? detector.normalizePageKey(currentDetection.pageUrl)
                : null;
            if (!currentDetection || currentKey !== cachedKey) {
                return evaluatePage({ allowSpaProbe: false });
            }
            return Promise.resolve(currentDetection);
        }

        if (message.type === "open_in_hackerspub") {
            openInHackersPub(message.url);
            return Promise.resolve({ ok: true });
        }

        return undefined;
    });

    evaluatePage({ allowSpaProbe: false, force: true });
})();
