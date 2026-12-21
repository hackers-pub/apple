import assert from "node:assert/strict";
import test from "node:test";
import {
    buildHackersPubActivityPubURL,
    buildHackersPubProfileURL,
    classifyActivityPubDocument,
    extractActivityPubLinkFromLinks,
    extractFediverseCreator,
    findActivityPubAlternateInLinkHeader,
    isActivityPubMediaType,
    isRelevantHeadMutation,
    isStaleSpaLink,
    normalizePageKey,
    normalizeSettings,
    shouldAutoOpen,
    shouldAutoProbeInPopup,
    shouldShowBanner,
} from "../Resources/detector.js";

test("isActivityPubMediaType accepts activity+json and ActivityStreams ld+json only", () => {
    assert.equal(isActivityPubMediaType("application/activity+json"), true);
    assert.equal(isActivityPubMediaType("APPLICATION/ACTIVITY+JSON; charset=utf-8"), true);
    assert.equal(
        isActivityPubMediaType(
            'application/ld+json; profile="https://www.w3.org/ns/activitystreams"'
        ),
        true
    );
    assert.equal(
        isActivityPubMediaType(
            'application/ld+json; profile="http://www.w3.org/ns/activitystreams"'
        ),
        true
    );
    assert.equal(
        isActivityPubMediaType(
            'application/ld+json; charset=utf-8; profile="https://example.org/other https://www.w3.org/ns/activitystreams"'
        ),
        true
    );

    // Must reject generic JSON-LD, RSS, Atom, HTML, wildcards
    assert.equal(isActivityPubMediaType("application/ld+json"), false);
    assert.equal(
        isActivityPubMediaType('application/ld+json; profile="https://schema.org"'),
        false
    );
    assert.equal(isActivityPubMediaType("application/json"), false);
    assert.equal(isActivityPubMediaType("application/rss+xml"), false);
    assert.equal(isActivityPubMediaType("application/atom+xml"), false);
    assert.equal(isActivityPubMediaType("text/html"), false);
    assert.equal(isActivityPubMediaType("*/*"), false);
});

test("extractActivityPubLinkFromLinks resolves relative URLs, prefers activity+json, and rejects unsafe schemes", () => {
    const base = "https://mastodon.social/@gargron";
    const result = extractActivityPubLinkFromLinks(
        [
            { rel: "canonical", type: "application/activity+json", href: "/users/wrong" },
            { rel: "alternate", type: "application/rss+xml", href: "/@gargron.rss" },
            { rel: "alternate", type: "application/activity+json", href: "javascript:alert(1)" },
            {
                rel: "alternate",
                type: 'application/ld+json; profile="https://www.w3.org/ns/activitystreams"',
                href: "/users/gargron-ld",
            },
            {
                rel: "alternate nofollow",
                type: "application/activity+json",
                href: "/users/gargron",
            },
        ],
        base
    );

    assert.deepEqual(result, {
        href: "https://mastodon.social/users/gargron",
        mediaType: "application/activity+json",
    });
});

test("extractActivityPubLinkFromLinks falls back to ld+json ActivityStreams when activity+json is absent", () => {
    const result = extractActivityPubLinkFromLinks(
        [
            {
                rel: "ALTERNATE",
                type: 'application/ld+json; profile="https://www.w3.org/ns/activitystreams"',
                href: "https://example.org/objects/1",
            },
        ],
        "https://example.org/post/1"
    );

    assert.equal(result?.href, "https://example.org/objects/1");
});

test("findActivityPubAlternateInLinkHeader parses RFC 8288 Link headers accurately", () => {
    const header = [
        '<https://hackers.pub/@dahlia/feed.xml>; rel="alternate"; type="application/atom+xml"',
        '</ap/notes/0194-uuid>; rel="alternate"; type="application/activity+json"',
        '<https://example.org/other>; rel="preload"',
    ].join(", ");

    const found = findActivityPubAlternateInLinkHeader(header, "https://hackers.pub/@dahlia/0194-uuid");
    assert.deepEqual(found, {
        href: "https://hackers.pub/ap/notes/0194-uuid",
        mediaType: "application/activity+json",
    });

    assert.equal(
        findActivityPubAlternateInLinkHeader(
            '<javascript:alert(1)>; rel="alternate"; type="application/activity+json"',
            "https://example.org/"
        ),
        null
    );
});

test("classifyActivityPubDocument distinguishes supported Actor/Post types from unsupported AP types and plain JSON", () => {
    const person = classifyActivityPubDocument(
        {
            "@context": "https://www.w3.org/ns/activitystreams",
            id: "https://mastodon.social/users/gargron",
            type: "Person",
            preferredUsername: "gargron",
            name: "Eugen Rochko",
        },
        "https://mastodon.social/@gargron"
    );
    assert.deepEqual(person, {
        supported: true,
        kind: "actor",
        objectType: "Person",
        id: "https://mastodon.social/users/gargron",
        name: "Eugen Rochko",
    });

    const article = classifyActivityPubDocument(
        {
            "@context": ["https://www.w3.org/ns/activitystreams", { toot: "http://joinmastodon.org/ns#" }],
            id: "https://blog.example/2026/hello",
            type: "Article",
            name: "Hello Fediverse",
        },
        "https://blog.example/2026/hello"
    );
    assert.equal(article.supported, true);
    assert.equal(article.kind, "post");
    assert.equal(article.objectType, "Article");

    const question = classifyActivityPubDocument(
        {
            "@context": "https://www.w3.org/ns/activitystreams",
            id: "https://example.org/polls/1",
            type: "Question",
        },
        "https://example.org/polls/1"
    );
    assert.equal(question.supported, true);
    assert.equal(question.kind, "post");

    const collection = classifyActivityPubDocument(
        {
            "@context": "https://www.w3.org/ns/activitystreams",
            id: "https://example.org/users/alice/outbox",
            type: "OrderedCollection",
        },
        "https://example.org/users/alice/outbox"
    );
    assert.deepEqual(collection, {
        supported: false,
        reason: "unsupported_type",
        objectType: "OrderedCollection",
        id: "https://example.org/users/alice/outbox",
    });

    const plainJson = classifyActivityPubDocument(
        { type: "Person", id: "https://example.org/not-ap" },
        "https://example.org/not-ap"
    );
    assert.equal(plainJson.supported, false);
    assert.equal(plainJson.reason, "missing_context");
});

test("extractFediverseCreator validates handles and rejects invalid values", () => {
    assert.equal(
        extractFediverseCreator([
            { name: "description", content: "blog" },
            { name: "fediverse:creator", content: "@alice@mastodon.social" },
        ]),
        "@alice@mastodon.social"
    );
    assert.equal(
        extractFediverseCreator([{ name: "fediverse:creator", content: "alice@example.org" }]),
        "@alice@example.org"
    );
    assert.equal(
        extractFediverseCreator([{ name: "fediverse:creator", content: "not-a-handle" }]),
        null
    );
    assert.equal(
        extractFediverseCreator([{ name: "fediverse:creator", content: "@alice@localhost" }]),
        null
    );
});

test("isStaleSpaLink detects unchanged alternate link across SPA navigation", () => {
    assert.equal(
        isStaleSpaLink({
            initialPageKey: "https://mastodon.social/@gargron",
            currentPageKey: "https://mastodon.social/@gargron/113456",
            initialAlternateHref: "https://mastodon.social/users/gargron",
            currentAlternateHref: "https://mastodon.social/users/gargron",
        }),
        true
    );

    assert.equal(
        isStaleSpaLink({
            initialPageKey: "https://mastodon.social/@gargron",
            currentPageKey: "https://mastodon.social/@gargron/113456",
            initialAlternateHref: "https://mastodon.social/users/gargron",
            currentAlternateHref: "https://mastodon.social/users/gargron/statuses/113456",
        }),
        false
    );

    // Same page with different hash is not stale
    assert.equal(
        normalizePageKey("https://mastodon.social/@gargron#bio"),
        normalizePageKey("https://mastodon.social/@gargron")
    );
});

test("buildHackersPubActivityPubURL builds valid custom scheme URLs and rejects unsafe schemes", () => {
    assert.equal(
        buildHackersPubActivityPubURL(
            "https://mastodon.social/@gargron",
            "https://mastodon.social/users/gargron"
        ),
        "hackerspub://activitypub?url=https%3A%2F%2Fmastodon.social%2F%40gargron&ap_url=https%3A%2F%2Fmastodon.social%2Fusers%2Fgargron"
    );

    // Deduplicates identical ap_url
    assert.equal(
        buildHackersPubActivityPubURL(
            "https://example.org/post/1",
            "https://example.org/post/1"
        ),
        "hackerspub://activitypub?url=https%3A%2F%2Fexample.org%2Fpost%2F1"
    );

    // Rejects non-web schemes
    assert.equal(buildHackersPubActivityPubURL("javascript:alert(1)", null), null);
    assert.equal(
        buildHackersPubActivityPubURL("https://example.org/1", "shortcuts://run"),
        null
    );
    assert.equal(
        buildHackersPubProfileURL("@alice@mastodon.social"),
        "hackerspub://profile?handle=%40alice%40mastodon.social"
    );
});

test("shouldShowBanner and shouldAutoOpen enforce default banner mode, dismissal, host exclusion, and loop guards", () => {
    const supported = { status: "supported", pageUrl: "https://mastodon.social/@gargron" };
    const creatorOnly = { status: "not_supported", creatorHandle: "@alice@mastodon.social" };
    const defaultSettings = normalizeSettings(undefined);

    assert.equal(defaultSettings.mode, "banner");
    assert.equal(
        shouldShowBanner({
            detection: supported,
            settings: defaultSettings,
            hostname: "mastodon.social",
            dismissedInSession: false,
        }),
        true
    );
    assert.equal(
        shouldShowBanner({
            detection: supported,
            settings: defaultSettings,
            hostname: "mastodon.social",
            dismissedInSession: true,
        }),
        false
    );
    assert.equal(
        shouldShowBanner({
            detection: creatorOnly,
            settings: defaultSettings,
            hostname: "blog.example",
            dismissedInSession: false,
        }),
        false
    );
    assert.equal(
        shouldAutoOpen({
            detection: supported,
            settings: defaultSettings,
            hostname: "mastodon.social",
            alreadyAttemptedInSession: false,
        }),
        false
    );

    const autoSettings = normalizeSettings({
        mode: "auto",
        disabledHosts: ["skip.example"],
        excludeHackersPubFromAutoOpen: true,
    });
    assert.equal(
        shouldAutoOpen({
            detection: supported,
            settings: autoSettings,
            hostname: "mastodon.social",
            alreadyAttemptedInSession: false,
        }),
        true
    );
    assert.equal(
        shouldAutoOpen({
            detection: supported,
            settings: autoSettings,
            hostname: "mastodon.social",
            alreadyAttemptedInSession: true,
        }),
        false
    );
    assert.equal(
        shouldAutoOpen({
            detection: supported,
            settings: autoSettings,
            hostname: "skip.example",
            alreadyAttemptedInSession: false,
        }),
        false
    );
    assert.equal(
        shouldAutoOpen({
            detection: supported,
            settings: autoSettings,
            hostname: "hackers.pub",
            alreadyAttemptedInSession: false,
        }),
        false
    );
});

test("isRelevantHeadMutation only matches link and meta changes", () => {
    assert.equal(
        isRelevantHeadMutation({ type: "attributes", targetTagName: "LINK" }),
        true
    );
    assert.equal(
        isRelevantHeadMutation({ type: "attributes", targetTagName: "meta" }),
        true
    );
    assert.equal(
        isRelevantHeadMutation({ type: "childList", addedTagNames: ["LINK"], removedTagNames: [] }),
        true
    );
    assert.equal(
        isRelevantHeadMutation({ type: "childList", addedTagNames: [], removedTagNames: ["META"] }),
        true
    );

    // Must ignore title unread counters, style sheets, scripts, and text mutations
    assert.equal(
        isRelevantHeadMutation({ type: "childList", addedTagNames: [], removedTagNames: [] }),
        false
    );
    assert.equal(
        isRelevantHeadMutation({ type: "childList", addedTagNames: ["TITLE", "STYLE", "SCRIPT"], removedTagNames: [] }),
        false
    );
    assert.equal(
        isRelevantHeadMutation({ type: "attributes", targetTagName: "STYLE" }),
        false
    );
});

test("shouldAutoProbeInPopup auto-probes clean URLs and skips query-bearing URLs", () => {
    assert.equal(shouldAutoProbeInPopup("https://misskey.io/notes/9abcdef"), true);
    assert.equal(shouldAutoProbeInPopup("https://www.threads.net/@zuck"), true);
    assert.equal(shouldAutoProbeInPopup("https://hollo.social/@hongminhee/01a294bc#section"), true);

    assert.equal(shouldAutoProbeInPopup("https://oauth.example/callback?code=secret&state=1"), false);
    assert.equal(shouldAutoProbeInPopup("https://example.org/unsubscribe?token=abc"), false);
    assert.equal(shouldAutoProbeInPopup("javascript:alert(1)"), false);
});
