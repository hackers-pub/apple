import assert from "node:assert/strict";
import test from "node:test";
import { loadBackground, settle } from "./support/fakes.mjs";

const POST = "https://social.example/@alice/1";
const note = (extra = {}) => ({
    "@context": "https://www.w3.org/ns/activitystreams",
    type: "Note",
    id: "https://social.example/notes/1",
    ...extra,
});

function stubFetch(t, handler) {
    return t.mock.method(globalThis, "fetch", handler);
}

const activityResponse = (body) =>
    new Response(body, { headers: { "content-type": "application/activity+json" } });

/** A request that ends only when it is aborted. */
const hangingFetch = (_url, { signal }) =>
    new Promise((_resolve, reject) => {
        signal.addEventListener("abort", () => reject(signal.reason));
    });

test("settings come from the native handler and are mirrored locally", async () => {
    const background = await loadBackground({
        native: () => ({ ok: true, settings: { mode: "auto", disabledHosts: [" A.example "] } }),
    });
    const { settings } = await background.send({ type: "get_settings" });
    assert.equal(settings.mode, "auto");
    assert.deepEqual(settings.disabledHosts, ["a.example"]);
    assert.deepEqual(background.storage.hackerspub_extension_settings, settings);
});

test("settings fall back to local storage without the native handler", async () => {
    const background = await loadBackground({ stored: { mode: "manual" } });
    const { settings } = await background.send({ type: "get_settings" });
    assert.equal(settings.mode, "manual");
});

test("saved settings are normalized and sent to both stores", async () => {
    const background = await loadBackground({ native: () => ({ ok: true }) });
    const { settings } = await background.send({
        type: "save_settings",
        settings: { mode: "bogus", disabledHosts: ["A.example", "a.example"] },
    });
    assert.deepEqual(settings, {
        mode: "banner",
        disabledHosts: ["a.example"],
        excludeHackersPubFromAutoOpen: true,
    });
    assert.deepEqual(background.storage.hackerspub_extension_settings, settings);
    assert.deepEqual(background.nativeMessages[0].message, { type: "save_settings", settings });
});

test("unknown and malformed messages are left unanswered", async () => {
    const background = await loadBackground();
    assert.equal(background.send({ type: "unknown" }), undefined);
    assert.equal(background.send(null), undefined);
    assert.equal(background.send({}), undefined);
});

test("a probe sends no credentials and does not wake the native handler", async (t) => {
    const fetch = stubFetch(t, async () => activityResponse(JSON.stringify(note())));
    const background = await loadBackground();
    const result = await background.send({ type: "probe_activitypub", url: POST }, 1);

    assert.equal(result.status, "supported");
    assert.equal(result.kind, "post");
    assert.equal(result.activityPubUrl, "https://social.example/notes/1");
    assert.equal(fetch.mock.callCount(), 1);
    const [url, options] = fetch.mock.calls[0].arguments;
    assert.equal(url, POST);
    assert.equal(options.method, "GET");
    assert.equal(options.credentials, "omit");
    assert.deepEqual(background.nativeMessages, []);
    assert.deepEqual(background.badges, [[1, "AP"]]);
});

test("a probe refuses URLs that are not HTTP", async (t) => {
    const fetch = stubFetch(t, async () => new Response(""));
    const background = await loadBackground();
    const result = await background.send({ type: "probe_activitypub", url: "file:///etc/hosts" }, 1);
    assert.equal(result.status, "unavailable");
    assert.equal(fetch.mock.callCount(), 0);
});

test("a probe accepts a Link header without reading the body", async (t) => {
    const response = new Response("<html>", {
        headers: { link: '</notes/1>; rel="alternate"; type="application/activity+json"' },
    });
    stubFetch(t, async () => response);
    const background = await loadBackground();
    const result = await background.send({ type: "probe_activitypub", url: POST }, 1);
    assert.equal(result.source, "link_header");
    assert.equal(result.activityPubUrl, "https://social.example/notes/1");
    assert.equal(response.bodyUsed, false);
});

test("a probe reports an unsupported object type", async (t) => {
    stubFetch(t, async () => activityResponse(JSON.stringify(note({ type: "OrderedCollection" }))));
    const background = await loadBackground();
    const result = await background.send({ type: "probe_activitypub", url: POST }, 1);
    assert.equal(result.status, "unsupported_type");
    assert.equal(result.objectType, "OrderedCollection");
});

test("a probe accepts a body at 512 KiB and stops reading above it", async (t) => {
    const limit = 512 * 1024;
    const fits = JSON.stringify(note()).padEnd(limit, " ");
    let cancelled = false;
    let body = fits;
    stubFetch(t, async () => activityResponse(body));
    const background = await loadBackground();
    const probe = () => background.send({ type: "probe_activitypub", url: POST }, 1);
    assert.equal((await probe()).status, "supported");

    const bytes = new TextEncoder().encode(fits + " ");
    body = new ReadableStream({
        pull(controller) {
            controller.enqueue(bytes);
        },
        cancel() {
            cancelled = true;
        },
    });
    assert.equal((await probe()).status, "not_supported");
    assert.equal(cancelled, true);
});

test("a probe gives up after four seconds", async (t) => {
    t.mock.timers.enable({ apis: ["setTimeout"] });
    const fetch = stubFetch(t, hangingFetch);
    const background = await loadBackground();
    const pending = background.send({ type: "probe_activitypub", url: POST }, 1);
    t.mock.timers.tick(3999);
    assert.equal(fetch.mock.calls[0].arguments[1].signal.aborted, false);
    t.mock.timers.tick(1);
    assert.equal((await pending).status, "not_supported");
});

test("a tab runs one probe at a time, and navigation cancels it", async (t) => {
    stubFetch(t, hangingFetch);
    const background = await loadBackground();
    const first = background.send({ type: "probe_activitypub", url: POST }, 1);
    const second = background.send({ type: "probe_activitypub", url: POST }, 1);
    assert.equal((await first).stale, true);

    background.updateTab(1, { url: "https://social.example/2" });
    assert.equal((await second).stale, true);
    await settle();
    assert.equal(background.badges.some(([, text]) => text === "AP"), false);
    assert.equal(background.tabMessages[0][1].type, "page_url_changed");
});

test("dismissals are kept per tab and dropped when it closes", async () => {
    const background = await loadBackground();
    await background.send({ type: "mark_banner_dismissed", pageKey: POST + "#top" }, 1);
    const dismissed = async (tabId) =>
        (await background.send({ type: "get_tab_guard_state" }, tabId)).dismissed;
    assert.deepEqual(await dismissed(1), [POST]);
    assert.deepEqual(await dismissed(2), []);
    background.removeTab(1);
    assert.deepEqual(await dismissed(1), []);
});

test("auto-open is allowed once per page and once per host in 30 seconds", async (t) => {
    t.mock.timers.enable({ apis: ["Date"], now: 1_000_000 });
    const background = await loadBackground();
    const claim = async (path) =>
        (await background.send({
            type: "claim_auto_open",
            pageKey: "https://social.example" + path,
            hostname: "social.example",
        }, 1)).allowed;
    assert.equal(await claim("/1"), true);
    assert.equal(await claim("/2"), false);
    t.mock.timers.tick(30_000);
    assert.equal(await claim("/1"), false);
    assert.equal(await claim("/2"), true);
});
