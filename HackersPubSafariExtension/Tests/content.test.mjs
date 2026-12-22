import assert from "node:assert/strict";
import test from "node:test";
import {
    activityLink,
    deferred,
    loadBackground,
    loadContentScript,
    settle,
} from "./support/fakes.mjs";

const POST = "https://social.example/@alice/1";
const NEXT_POST = "https://social.example/@alice/2";
const POST_AP = "https://social.example/notes/1";
const POST_DEEP_LINK =
    "hackerspub://activitypub?" + new URLSearchParams({ url: POST, ap_url: POST_AP });

function respondWith({ settings = {}, probe, guard, claim = { allowed: true } } = {}) {
    return (message) => {
        switch (message.type) {
            case "get_settings":
                return { settings: typeof settings === "function" ? settings() : settings };
            case "get_tab_guard_state":
                return guard ?? { dismissed: [], autoOpened: [] };
            case "claim_auto_open":
                return claim;
            case "probe_activitypub":
                return probe?.(message) ?? { status: "not_supported", pageUrl: message.url };
            default:
                return { ok: true };
        }
    };
}

async function openPage(options) {
    const content = loadContentScript({ respond: respondWith(), ...options });
    await settle();
    return content;
}

const openPost = (options) => openPage({ url: POST, links: [activityLink("/notes/1")], ...options });

test("a page without a fediverse link sends no native message", async () => {
    const background = await loadBackground({
        native: () => ({ ok: true, settings: { mode: "banner" } }),
    });
    const content = await openPage({
        url: "https://news.example/story",
        links: [{ rel: "stylesheet", type: "text/css", href: "/a.css" }],
        respond: (message) => background.send(message, 1),
    });
    await content.becomeVisible();
    await content.mutateHead("link");

    assert.deepEqual(background.nativeMessages, []);
    assert.equal(content.banner(), null);
    assert.equal(content.ofType("page_detection_update")[0].detection.status, "not_supported");
});

test("a page with a fediverse link loads native settings and obeys them", async () => {
    const background = await loadBackground({
        native: () => ({ ok: true, settings: { mode: "manual" } }),
    });
    const content = await openPost({ respond: (message) => background.send(message, 1) });

    assert.deepEqual(background.nativeMessages.map(({ message }) => message.type), ["get_settings"]);
    assert.equal(content.banner(), null);
});

test("no banner appears before the settings arrive", async () => {
    const settings = deferred();
    const content = await openPost({
        respond: (message) =>
            message.type === "get_settings" ? settings.promise : respondWith()(message),
    });
    assert.equal(content.banner(), null);

    settings.resolve({ settings: { mode: "banner" } });
    await settle();
    assert.ok(content.banner());
});

test("a page left while its settings load does not get the old banner", async () => {
    const settings = deferred();
    const content = await openPost({
        respond: (message) =>
            message.type === "get_settings" ? settings.promise : respondWith()(message),
    });
    await content.navigate("https://social.example/about", []);
    settings.resolve({ settings: { mode: "banner" } });
    await settle();
    assert.equal(content.banner(), null);
});

test("the banner opens the detected post in the app", async () => {
    const content = await openPost();
    content.openFromBanner();
    assert.deepEqual(content.navigations, [POST_DEEP_LINK]);
});

test("dismissing the banner is reported and lasts while the page stays open", async () => {
    const content = await openPost();
    content.dismissBanner();
    await content.becomeVisible();
    assert.equal(content.banner(), null);
    assert.equal(content.ofType("mark_banner_dismissed")[0].pageKey, POST);
});

test("a dismissal remembered by the background survives a reload", async () => {
    const content = await openPost({
        respond: respondWith({ guard: { dismissed: [POST], autoOpened: [] } }),
    });
    assert.equal(content.banner(), null);
});

test("a paused site shows no banner", async () => {
    const content = await openPost({
        respond: respondWith({ settings: { mode: "banner", disabledHosts: ["social.example"] } }),
    });
    assert.equal(content.banner(), null);
});

test("auto mode opens the app once, after the background allows it", async () => {
    const content = await openPost({ respond: respondWith({ settings: { mode: "auto" } }) });
    await content.becomeVisible();
    assert.deepEqual(content.navigations, [POST_DEEP_LINK]);
    assert.equal(content.ofType("claim_auto_open").length, 1);
});

test("auto mode stays on the page when the background refuses", async () => {
    const content = await openPost({
        respond: respondWith({ settings: { mode: "auto" }, claim: { allowed: false } }),
    });
    assert.deepEqual(content.navigations, []);
});

test("returning to a supported page applies settings changed in the app", async () => {
    let mode = "banner";
    const content = await openPost({ respond: respondWith({ settings: () => ({ mode }) }) });
    assert.ok(content.banner());
    mode = "manual";
    await content.becomeVisible();
    assert.equal(content.banner(), null);
});

test("settings pushed by the popup or storage apply without another load", async () => {
    const content = await openPost();
    await content.send({ type: "settings_updated", settings: { mode: "manual" } });
    await settle();
    assert.equal(content.banner(), null);

    content.changeStoredSettings({ mode: "banner" });
    await settle();
    assert.ok(content.banner());
    assert.equal(content.ofType("get_settings").length, 1);
});

test("a link added after load is detected and loads settings then", async () => {
    const content = await openPage({ url: POST });
    assert.equal(content.ofType("get_settings").length, 0);
    content.page.links = [activityLink("/notes/1")];
    await content.mutateHead("link");
    assert.ok(content.banner());
    assert.equal(content.ofType("get_settings").length, 1);
});

test("in-page navigation with a stale link probes the new URL once", async () => {
    const content = await openPost({
        respond: respondWith({
            probe: ({ url }) => ({ status: "supported", pageUrl: url, activityPubUrl: url }),
        }),
    });
    await content.navigate(NEXT_POST);
    await content.navigate(POST);
    await content.navigate(NEXT_POST);
    assert.deepEqual(content.ofType("probe_activitypub").map(({ url }) => url), [NEXT_POST]);
    assert.ok(content.banner());
});

test("in-page navigation never probes a URL with a query", async () => {
    const content = await openPost();
    await content.navigate("https://social.example/confirm?token=secret");
    assert.equal(content.ofType("probe_activitypub").length, 0);
    assert.equal(content.banner(), null);
});

test("in-page navigation on an ordinary site never probes", async () => {
    const content = await openPage({ url: "https://news.example/1" });
    await content.navigate("https://news.example/2");
    assert.equal(content.ofType("probe_activitypub").length, 0);
});

test("the popup can read the detection and open only app links", async () => {
    const content = await openPost({
        metas: [{ name: "fediverse:creator", content: "@alice@social.example" }],
    });
    const state = await content.send({ type: "get_detection_state" });
    assert.equal(state.activityPubUrl, POST_AP);
    assert.equal(state.creatorHandle, "@alice@social.example");

    await content.send({ type: "open_in_hackerspub", url: "https://evil.example/" });
    assert.deepEqual(content.navigations, []);
    await content.send({ type: "open_in_hackerspub", url: POST_DEEP_LINK });
    assert.deepEqual(content.navigations, [POST_DEEP_LINK]);
    assert.equal(content.send({ type: "unknown" }), undefined);
});

test("embedded frames are ignored", async () => {
    const content = await openPost({ isTopFrame: false });
    assert.deepEqual(content.messages, []);
});
