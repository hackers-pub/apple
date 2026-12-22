@testable import HackersPub
import JavaScriptCore
import Testing

/// Runs the injected script against a small stand-in for the DOM, so the tests
/// check what it does instead of how it is written.
struct HTMLWebViewScriptBuilderTests {
    @Test
    func reportsOneHeightMessagePerFrameWithTheGenerationAndMeasuredWidth() throws {
        let page = try ScriptPage(renderGeneration: 987)
        try page.run("fire(window, 'load'); fire(window, 'resize');")

        #expect(try page.string("JSON.stringify(heights)") == "[]")
        try page.run("flushFrames();")

        // Tallest of the content measurements, plus body padding and 8 points.
        #expect(
            try page.string("JSON.stringify(heights)")
                == #"[{"generation":987,"width":320.5,"height":139,"anchors":[{"id":"intro","top":12}]}]"#
        )

        try page.run("contentRoot.scrollHeight = 300; fire(window, 'resize'); flushFrames();")
        #expect(try page.string("String(heights.length) + ':' + heights[1].height") == "2:314")
    }

    @Test
    func resetsTheScrollPositionOnLoad() throws {
        let page = try ScriptPage()

        #expect(try page.string("JSON.stringify(scrolls)") == "[[0,0]]")
        #expect(try page.string("document.documentElement.scrollTop + ':' + document.body.scrollTop") == "0:0")
    }

    @Test(arguments: ["load", "error"])
    func imagesAddedLaterReportHeightWhenTheyFinish(event: String) throws {
        let page = try ScriptPage()
        try page.run("""
        flushFrames();
        var direct = element('IMG');
        var nested = element('IMG');
        var wrapper = element('DIV', { images: [nested] });
        mutate([{ addedNodes: [direct, wrapper, { nodeType: 3 }] }]);
        mutate([{ addedNodes: [direct] }]);
        flushFrames();
        heights = [];
        """)

        for image in ["initialImage", "direct", "nested"] {
            try page.run("heights = []; fire(\(image), '\(event)'); flushFrames();")
            #expect(try page.string("String(heights.length)") == "1", "\(image)")
        }
        #expect(try page.string("String(direct.listeners.\(event).length)") == "1")
    }

    @Test
    func attributeChangesSuchAsOpeningDetailsReportHeight() throws {
        let page = try ScriptPage()
        try page.run("flushFrames(); heights = []; mutate([{ addedNodes: [] }]); flushFrames();")

        #expect(try page.string("String(observed.attributes && observed.subtree)") == "true")
        #expect(try page.string("String(heights.length)") == "1")
    }

    @Test(arguments: ["touchstart", "pointerdown", "mousedown"])
    func pressesReportTheEnclosingLinkOrAnEmptyString(event: String) throws {
        let page = try ScriptPage()
        try page.run("fire(document, '\(event)', linkedText); fire(document, '\(event)', plainText);")

        #expect(try page.string("JSON.stringify(presses)") == #"["https://example.com/a",""]"#)
    }

    @Test(arguments: [true, false])
    func clicksKeepTheirDefaultAction(suppressLongPressInteractions: Bool) throws {
        let page = try ScriptPage(suppressLongPressInteractions: suppressLongPressInteractions)

        #expect(try page.string("String(fire(document, 'click', plainText).prevented)") == "false")
        #expect(try page.string("String(fire(document, 'click', linkedText).prevented)") == "false")
    }

    @Test(arguments: [true, false])
    func selectionIsPreventedOutsideLinksOnlyWhenRequested(suppressLongPressInteractions: Bool) throws {
        let page = try ScriptPage(suppressLongPressInteractions: suppressLongPressInteractions)

        #expect(
            try page.string("String(fire(document, 'selectstart', plainText).prevented)")
                == String(suppressLongPressInteractions)
        )
        #expect(try page.string("String(fire(document, 'selectstart', linkedText).prevented)") == "false")
    }
}

private struct ScriptPage {
    private struct ScriptError: Error, CustomStringConvertible {
        let description: String
    }

    private let context: JSContext

    init(suppressLongPressInteractions: Bool = false, renderGeneration: UInt64 = 1) throws {
        context = try #require(JSContext())
        try run(Self.standInDOM)
        try run(HTMLWebViewScriptBuilder.source(
            suppressLongPressInteractions: suppressLongPressInteractions,
            renderGeneration: renderGeneration
        ))
    }

    func run(_ source: String) throws {
        _ = try evaluate(source)
    }

    func string(_ source: String) throws -> String {
        try #require(evaluate(source)?.toString())
    }

    private func evaluate(_ source: String) throws -> JSValue? {
        context.exception = nil
        let value = context.evaluateScript(source)
        if let exception = context.exception {
            throw ScriptError(description: exception.toString() ?? "unknown")
        }
        return value
    }

    private static let standInDOM = """
    var heights = [], presses = [], scrolls = [], frames = [];
    var observed = null, mutate = null;

    function element(tagName, options) {
        options = options || {};
        return {
            nodeType: 1,
            tagName: tagName,
            href: options.href,
            parentElement: options.parent || null,
            listeners: {},
            addEventListener: function(name, listener) {
                (this.listeners[name] = this.listeners[name] || []).push(listener);
            },
            appendChild: function() {},
            querySelectorAll: function() { return options.images || []; }
        };
    }
    function fire(target, name, eventTarget) {
        var event = {
            target: eventTarget || target,
            prevented: false,
            preventDefault: function() { this.prevented = true; }
        };
        (target.listeners[name] || []).forEach(function(listener) { listener(event); });
        return event;
    }
    function flushFrames() {
        var pending = frames;
        frames = [];
        pending.forEach(function(frame) { frame(); });
    }
    function requestAnimationFrame(frame) { frames.push(frame); }
    function MutationObserver(callback) {
        mutate = callback;
        this.observe = function(target, options) { observed = options; };
    }

    var initialImage = element('IMG');
    var contentRoot = {
        scrollHeight: 100,
        offsetHeight: 110,
        getBoundingClientRect: function() { return { width: 320.5, height: 124.5 }; },
        querySelectorAll: function() {
            return [{ id: 'intro', getBoundingClientRect: function() { return { top: 12 }; } }];
        }
    };
    var head = element('HEAD');
    var document = element('#document', { images: [initialImage] });
    document.body = { scrollTop: 40 };
    document.documentElement = {
        scrollTop: 40,
        getBoundingClientRect: function() { return { width: 320.5, height: 500 }; }
    };
    document.createElement = function(name) { return element(name.toUpperCase()); };
    document.getElementsByTagName = function() { return [head]; };
    document.getElementById = function(id) { return id === 'content-root' ? contentRoot : null; };

    var window = element('#window');
    window.innerWidth = 999;
    window.getComputedStyle = function() { return { paddingTop: '4px', paddingBottom: '2px' }; };
    window.scrollTo = function(x, y) { scrolls.push([x, y]); };
    window.webkit = { messageHandlers: {
        heightHandler: { postMessage: function(message) { heights.push(message); } },
        linkPressHandler: { postMessage: function(message) { presses.push(message); } }
    } };

    var link = element('A', { href: 'https://example.com/a' });
    var linkedText = element('SPAN', { parent: link });
    var plainText = element('SPAN');
    """
}
