(() => {
    "use strict";

    const ACTIVITY_STREAMS_PROFILES = new Set([
        "https://www.w3.org/ns/activitystreams",
        "http://www.w3.org/ns/activitystreams",
    ]);

    const SUPPORTED_ACTOR_TYPES = new Set([
        "Person",
        "Group",
        "Organization",
        "Application",
        "Service",
    ]);

    const SUPPORTED_POST_TYPES = new Set([
        "Note",
        "Article",
        "Question",
    ]);

    const HACKERSPUB_HOSTS = new Set([
        "hackers.pub",
        "www.hackers.pub",
    ]);

    const DEFAULT_SETTINGS = Object.freeze({
        mode: "banner", // "banner" | "auto" | "manual"
        disabledHosts: [],
        excludeHackersPubFromAutoOpen: true,
    });

    const ACTIVITYPUB_ACCEPT_HEADER =
        'application/activity+json, application/ld+json; profile="https://www.w3.org/ns/activitystreams"';

    function splitHeaderValue(value, delimiter) {
        const parts = [];
        let start = 0;
        let escaped = false;
        let quoted = false;
        let angleDepth = 0;

        for (let index = 0; index < value.length; index++) {
            const ch = value[index];
            if (escaped) {
                escaped = false;
                continue;
            }
            if (quoted && ch === "\\") {
                escaped = true;
                continue;
            }
            if (ch === '"') {
                quoted = !quoted;
                continue;
            }
            if (quoted) continue;
            if (ch === "<") {
                angleDepth++;
            } else if (ch === ">" && angleDepth > 0) {
                angleDepth--;
            } else if (ch === delimiter && angleDepth === 0) {
                const slice = value.slice(start, index).trim();
                if (slice !== "") parts.push(slice);
                start = index + 1;
            }
        }

        const tail = value.slice(start).trim();
        if (tail !== "") parts.push(tail);
        return parts;
    }

    function unquote(value) {
        if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
            return value.slice(1, -1).replace(/\\(.)/g, "$1");
        }
        return value;
    }

    function parseMediaType(raw) {
        if (typeof raw !== "string" || raw.trim() === "") return null;
        const [essence, ...rawParams] = splitHeaderValue(raw, ";");
        if (!essence) return null;

        const segments = essence.toLowerCase().split("/");
        if (segments.length !== 2) return null;
        const [type, subtype] = segments.map((s) => s.trim());
        if (!type || !subtype || type === "*" || subtype === "*") return null;

        const parameters = new Map();
        for (const param of rawParams) {
            const sep = param.indexOf("=");
            if (sep < 1) return null;
            const name = param.slice(0, sep).trim().toLowerCase();
            if (!name || parameters.has(name)) return null;
            parameters.set(name, unquote(param.slice(sep + 1).trim()));
        }

        return { type, subtype, parameters };
    }

    function isActivityPubMediaType(raw) {
        const parsed = parseMediaType(raw);
        if (!parsed) return false;

        if (parsed.type === "application" && parsed.subtype === "activity+json") {
            return true;
        }

        if (parsed.type === "application" && parsed.subtype === "ld+json") {
            const profile = parsed.parameters.get("profile");
            if (!profile) return false;
            const profiles = profile.split(/\s+/).filter(Boolean);
            return profiles.some((entry) => ACTIVITY_STREAMS_PROFILES.has(entry));
        }

        return false;
    }

    function normalizeHttpUrl(raw, baseUrl) {
        if (typeof raw !== "string") return null;
        const trimmed = raw.trim();
        if (!trimmed) return null;

        try {
            const parsed = baseUrl ? new URL(trimmed, baseUrl) : new URL(trimmed);
            if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
                return null;
            }
            if (!parsed.hostname) return null;
            return parsed.href;
        } catch {
            return null;
        }
    }

    function normalizePageKey(rawUrl) {
        const normalized = normalizeHttpUrl(rawUrl);
        if (!normalized) return null;
        try {
            const parsed = new URL(normalized);
            parsed.hash = "";
            return parsed.href;
        } catch {
            return null;
        }
    }

    function normalizeHostname(rawHost) {
        if (typeof rawHost !== "string") return null;
        const trimmed = rawHost.trim().toLowerCase();
        return trimmed || null;
    }

    function isHackersPubHost(hostname) {
        const normalized = normalizeHostname(hostname);
        return normalized != null && HACKERSPUB_HOSTS.has(normalized);
    }

    function hasAlternateRel(rel) {
        if (typeof rel !== "string") return false;
        return rel
            .toLowerCase()
            .split(/\s+/)
            .includes("alternate");
    }

    function extractActivityPubLinkFromLinks(linkDescriptors, baseUrl) {
        if (!linkDescriptors) return null;
        let ldJsonFallback = null;

        for (const descriptor of linkDescriptors) {
            if (!descriptor || !hasAlternateRel(descriptor.rel)) continue;
            if (!isActivityPubMediaType(descriptor.type)) continue;

            const href = normalizeHttpUrl(descriptor.href, baseUrl);
            if (!href) continue;

            const parsedMediaType = parseMediaType(descriptor.type);
            const candidate = { href, mediaType: descriptor.type.trim() };

            if (parsedMediaType && parsedMediaType.subtype === "activity+json") {
                return candidate;
            }
            if (!ldJsonFallback) {
                ldJsonFallback = candidate;
            }
        }

        return ldJsonFallback;
    }

    function extractFediverseCreator(metaDescriptors) {
        if (!metaDescriptors) return null;
        for (const descriptor of metaDescriptors) {
            if (!descriptor || typeof descriptor.name !== "string") continue;
            if (descriptor.name.trim().toLowerCase() !== "fediverse:creator") continue;
            const handle = normalizeFediverseHandle(descriptor.content);
            if (handle) return handle;
        }
        return null;
    }

    function normalizeFediverseHandle(raw) {
        if (typeof raw !== "string") return null;
        const trimmed = raw.trim();
        if (!trimmed) return null;
        const withoutLeadingAt = trimmed.startsWith("@") ? trimmed.slice(1) : trimmed;
        const parts = withoutLeadingAt.split("@");
        if (parts.length !== 2) return null;

        const [username, host] = parts;
        if (!username || !host) return null;
        if (/[\s/?#\\@:]/.test(username) || /[\s/?#\\@:]/.test(host)) return null;
        if (!host.includes(".")) return null;

        try {
            const parsedHost = new URL(`https://${host}`).hostname.toLowerCase();
            if (!parsedHost || !parsedHost.includes(".")) return null;
            return `@${username}@${parsedHost}`;
        } catch {
            return null;
        }
    }

    function findActivityPubAlternateInLinkHeader(linkHeader, baseUrl) {
        if (typeof linkHeader !== "string" || linkHeader.trim() === "") return null;
        let ldJsonFallback = null;

        for (const entry of splitHeaderValue(linkHeader, ",")) {
            const match = /^<([^>]*)>(.*)$/.exec(entry);
            if (!match) continue;

            const parameters = new Map();
            for (const rawParam of splitHeaderValue(match[2], ";")) {
                const sep = rawParam.indexOf("=");
                if (sep < 1) continue;
                const key = rawParam.slice(0, sep).trim().toLowerCase();
                if (!key || parameters.has(key)) continue;
                parameters.set(key, unquote(rawParam.slice(sep + 1).trim()));
            }

            if (!hasAlternateRel(parameters.get("rel"))) continue;
            const mediaType = parameters.get("type");
            if (!isActivityPubMediaType(mediaType)) continue;

            const href = normalizeHttpUrl(match[1], baseUrl);
            if (!href) continue;

            const parsedMediaType = parseMediaType(mediaType);
            const candidate = { href, mediaType: mediaType.trim() };

            if (parsedMediaType && parsedMediaType.subtype === "activity+json") {
                return candidate;
            }
            if (!ldJsonFallback) {
                ldJsonFallback = candidate;
            }
        }

        return ldJsonFallback;
    }

    function hasActivityStreamsContext(context) {
        if (typeof context === "string") {
            return ACTIVITY_STREAMS_PROFILES.has(context.trim());
        }
        if (Array.isArray(context)) {
            return context.some((item) => hasActivityStreamsContext(item));
        }
        if (context && typeof context === "object") {
            if (typeof context["@vocab"] === "string" &&
                ACTIVITY_STREAMS_PROFILES.has(context["@vocab"].trim())) {
                return true;
            }
            return Object.values(context).some(
                (val) => typeof val === "string" && ACTIVITY_STREAMS_PROFILES.has(val.trim())
            );
        }
        return false;
    }

    function extractObjectTypes(rawType) {
        if (typeof rawType === "string" && rawType.trim()) {
            return [rawType.trim()];
        }
        if (Array.isArray(rawType)) {
            return rawType
                .filter((item) => typeof item === "string" && item.trim())
                .map((item) => item.trim());
        }
        return [];
    }

    function classifyActivityPubDocument(json, fallbackUrl) {
        if (!json || typeof json !== "object" || Array.isArray(json)) {
            return { supported: false, reason: "invalid_document" };
        }

        const types = extractObjectTypes(json.type);
        if (types.length === 0) {
            return { supported: false, reason: "invalid_document" };
        }

        const hasContext = hasActivityStreamsContext(json["@context"]);
        const normalizedId = normalizeHttpUrl(json.id, fallbackUrl);
        const actorType = types.find((type) => SUPPORTED_ACTOR_TYPES.has(type));
        const postType = types.find((type) => SUPPORTED_POST_TYPES.has(type));

        if (!hasContext) {
            return { supported: false, reason: "missing_context", objectType: types[0] };
        }

        const displayName =
            typeof json.name === "string" && json.name.trim()
                ? json.name.trim()
                : typeof json.preferredUsername === "string" && json.preferredUsername.trim()
                    ? json.preferredUsername.trim()
                    : null;

        if (actorType) {
            return {
                supported: true,
                kind: "actor",
                objectType: actorType,
                id: normalizedId ?? normalizeHttpUrl(fallbackUrl),
                name: displayName,
            };
        }

        if (postType) {
            return {
                supported: true,
                kind: "post",
                objectType: postType,
                id: normalizedId ?? normalizeHttpUrl(fallbackUrl),
                name: displayName,
            };
        }

        return {
            supported: false,
            reason: "unsupported_type",
            objectType: types[0],
            id: normalizedId,
        };
    }

    function isStaleSpaLink({
        initialPageKey,
        currentPageKey,
        initialAlternateHref,
        currentAlternateHref,
    }) {
        if (!initialPageKey || !currentPageKey || initialPageKey === currentPageKey) {
            return false;
        }
        if (!initialAlternateHref || !currentAlternateHref) {
            return false;
        }
        return initialAlternateHref === currentAlternateHref;
    }

    function buildHackersPubActivityPubURL(pageUrl, activityPubUrl) {
        const normalizedPage = normalizeHttpUrl(pageUrl);
        if (!normalizedPage) return null;

        const normalizedAP = activityPubUrl ? normalizeHttpUrl(activityPubUrl) : null;
        if (activityPubUrl && !normalizedAP) return null;

        const params = new URLSearchParams();
        params.set("url", normalizedPage);
        if (normalizedAP && normalizedAP !== normalizedPage) {
            params.set("ap_url", normalizedAP);
        }

        return `hackerspub://activitypub?${params.toString()}`;
    }

    function buildHackersPubProfileURL(handle) {
        const normalized = normalizeFediverseHandle(handle);
        if (!normalized) return null;
        const params = new URLSearchParams();
        params.set("handle", normalized);
        return `hackerspub://profile?${params.toString()}`;
    }

    function normalizeSettings(raw) {
        const mode =
            raw && (raw.mode === "banner" || raw.mode === "auto" || raw.mode === "manual")
                ? raw.mode
                : DEFAULT_SETTINGS.mode;
        const disabledHosts = Array.isArray(raw?.disabledHosts)
            ? [...new Set(raw.disabledHosts.map(normalizeHostname).filter(Boolean))]
            : [];
        const excludeHackersPubFromAutoOpen =
            typeof raw?.excludeHackersPubFromAutoOpen === "boolean"
                ? raw.excludeHackersPubFromAutoOpen
                : DEFAULT_SETTINGS.excludeHackersPubFromAutoOpen;

        return { mode, disabledHosts, excludeHackersPubFromAutoOpen };
    }

    function isHostDisabled(hostname, settings) {
        const normalized = normalizeHostname(hostname);
        if (!normalized) return false;
        return normalizeSettings(settings).disabledHosts.includes(normalized);
    }

    function shouldShowBanner({ detection, settings, hostname, dismissedInSession }) {
        if (!detection || detection.status !== "supported") return false;
        if (dismissedInSession) return false;
        const normalizedSettings = normalizeSettings(settings);
        if (normalizedSettings.mode !== "banner") return false;
        if (isHostDisabled(hostname, normalizedSettings)) return false;
        return true;
    }

    function shouldAutoOpen({ detection, settings, hostname, alreadyAttemptedInSession }) {
        if (!detection || detection.status !== "supported") return false;
        if (alreadyAttemptedInSession) return false;
        const normalizedSettings = normalizeSettings(settings);
        if (normalizedSettings.mode !== "auto") return false;
        if (isHostDisabled(hostname, normalizedSettings)) return false;
        if (normalizedSettings.excludeHackersPubFromAutoOpen && isHackersPubHost(hostname)) {
            return false;
        }
        return true;
    }

    function shouldAutoProbeInPopup(rawUrl) {
        const normalized = normalizeHttpUrl(rawUrl);
        if (!normalized) return false;
        try {
            const parsed = new URL(normalized);
            return parsed.search === "";
        } catch {
            return false;
        }
    }

    function isRelevantHeadMutation(mutation) {
        if (!mutation || typeof mutation !== "object") return false;
        if (mutation.type === "attributes") {
            const tag = typeof mutation.targetTagName === "string"
                ? mutation.targetTagName.toUpperCase()
                : "";
            return tag === "LINK" || tag === "META";
        }
        if (mutation.type === "childList") {
            const added = Array.isArray(mutation.addedTagNames) ? mutation.addedTagNames : [];
            const removed = Array.isArray(mutation.removedTagNames) ? mutation.removedTagNames : [];
            return [...added, ...removed].some((raw) => {
                if (typeof raw !== "string") return false;
                const tag = raw.toUpperCase();
                return tag === "LINK" || tag === "META";
            });
        }
        return false;
    }

    globalThis.__hackersPubDetector = Object.freeze({
        ACTIVITYPUB_ACCEPT_HEADER,
        DEFAULT_SETTINGS,
        SUPPORTED_ACTOR_TYPES,
        SUPPORTED_POST_TYPES,
        parseMediaType,
        isActivityPubMediaType,
        normalizeHttpUrl,
        normalizePageKey,
        normalizeHostname,
        isHackersPubHost,
        extractActivityPubLinkFromLinks,
        extractFediverseCreator,
        normalizeFediverseHandle,
        findActivityPubAlternateInLinkHeader,
        classifyActivityPubDocument,
        isStaleSpaLink,
        buildHackersPubActivityPubURL,
        buildHackersPubProfileURL,
        normalizeSettings,
        isHostDisabled,
        shouldShowBanner,
        shouldAutoOpen,
        shouldAutoProbeInPopup,
        isRelevantHeadMutation,
    });
})();
