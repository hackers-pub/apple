import assert from "node:assert/strict";
import test from "node:test";
import { importResource, makeI18n, makePopupDocument, settle } from "./support/fakes.mjs";

const POST = "https://social.example/@alice/1";
const QUERY_URL = "https://social.example/confirm?token=secret";
const HANDLE = "@alice@social.example";

async function openPopup({
    url = POST,
    language = "en",
    detection = { status: "not_supported", pageUrl: url, creatorHandle: null },
    probe = { status: "not_supported", pageUrl: url },
    settings = { mode: "banner" },
    scripting,
} = {}) {
    const messages = [];
    const tabMessages = [];
    globalThis.document = makePopupDocument();
    globalThis.window = { close() {}, location: { assign() {} } };
    globalThis.browser = {
        i18n: makeI18n(language),
        runtime: {
            sendMessage: async (message) => {
                messages.push(message);
                if (message.type === "probe_activitypub") return probe;
                return { settings: message.settings ?? settings };
            },
        },
        scripting,
        storage: { local: { get: async () => ({}), set: async () => {} } },
        tabs: {
            query: async () => [{ id: 7, url }],
            sendMessage: async (tabId, message) => {
                tabMessages.push([tabId, message]);
                if (detection === null) throw new Error("no content script");
                return detection;
            },
        },
    };
    await importResource("popup.js");
    await settle();
    return {
        element: (id) => globalThis.document.getElementById(id),
        language: () => globalThis.document.documentElement.lang,
        messages,
        probes: () => messages.filter(({ type }) => type === "probe_activitypub"),
        tabMessages,
    };
}

test("the document language matches the language of the labels", async () => {
    const korean = await openPopup({ language: "ko" });
    assert.equal(korean.language(), "ko");
    assert.equal(korean.element("mode-banner").textContent, "배너");

    const untranslated = await openPopup({ language: "ja" });
    assert.equal(untranslated.language(), "en");
    assert.equal(untranslated.element("mode-banner").textContent, "Banner");
});

test("a detected page can be opened without a probe", async () => {
    const popup = await openPopup({
        detection: { status: "supported", pageUrl: POST, activityPubUrl: POST },
    });
    assert.equal(popup.probes().length, 0);
    assert.equal(popup.element("open-button").hidden, false);

    popup.element("open-button").emit("click");
    await settle();
    assert.deepEqual(popup.tabMessages.at(-1), [
        7,
        {
            type: "open_in_hackerspub",
            url: "hackerspub://activitypub?" + new URLSearchParams({ url: POST }),
        },
    ]);
});

test("a clean URL is probed once when the popup opens", async () => {
    const popup = await openPopup({
        probe: { status: "supported", kind: "post", pageUrl: POST, activityPubUrl: POST },
    });
    assert.deepEqual(popup.probes().map(({ tabId, url }) => [tabId, url]), [[7, POST]]);
    assert.equal(popup.element("open-button").hidden, false);
});

test("a URL with a query is probed only when the button is tapped", async () => {
    const popup = await openPopup({ url: QUERY_URL });
    assert.equal(popup.probes().length, 0);
    assert.equal(popup.element("probe-button").hidden, false);

    popup.element("probe-button").emit("click");
    await settle();
    assert.deepEqual(popup.probes().map(({ url }) => url), [QUERY_URL]);
    assert.equal(popup.element("probe-button").hidden, true);
});

test("a page that is not HTTP is never contacted", async () => {
    const popup = await openPopup({ url: "about:blank" });
    assert.equal(popup.probes().length, 0);
    assert.equal(popup.tabMessages.length, 0);
    assert.equal(popup.element("status-title").textContent, "Cannot inspect this page");
    assert.equal(popup.element("site-pause-row").hidden, true);
});

test("an author is offered when the page itself is unsupported", async () => {
    const popup = await openPopup({
        url: QUERY_URL,
        detection: { status: "not_supported", pageUrl: QUERY_URL, creatorHandle: HANDLE },
    });
    assert.equal(popup.element("creator-card").hidden, false);
    assert.equal(popup.element("creator-open-button").textContent, "Open " + HANDLE);
});

test("the page is inspected directly when the content script is missing", async () => {
    const popup = await openPopup({
        detection: null,
        scripting: {
            executeScript: async () => [{
                result: {
                    pageUrl: POST,
                    baseURI: POST,
                    links: [{ rel: "alternate", type: "application/activity+json", href: "/notes/1" }],
                    metas: [],
                },
            }],
        },
    });
    assert.equal(popup.probes().length, 0);
    assert.equal(popup.element("status-detail").textContent, "https://social.example/notes/1");
});

test("choosing a mode and pausing the site save the settings", async () => {
    const popup = await openPopup();
    const saved = () => popup.messages.filter(({ type }) => type === "save_settings").at(-1).settings;

    popup.element("mode-auto").emit("click");
    await settle();
    assert.equal(saved().mode, "auto");
    assert.equal(popup.element("mode-auto").getAttribute("aria-checked"), "true");

    const toggle = popup.element("site-pause-toggle");
    toggle.checked = true;
    toggle.emit("change");
    await settle();
    assert.deepEqual(saved().disabledHosts, ["social.example"]);
    assert.equal(saved().mode, "auto");
});
