@testable import HackersPub
import Testing

@MainActor
struct ArticleContentsParserTests {
    @Test
    func listsTheHeadingsOfTheShownText() {
        let html = """
        <p>Introduction.</p>
        <h2 id="01a2--section-1">Section 1: &lt;b&gt; &amp; more</h2>
        <h3 class="x" id="01a2--foo"><code>Foo</code>를
         쓰는 <em>법</em> <img src="https://e.example/a.png" alt=":parrot:"></h3>
        """

        #expect(ArticleContentsParser.items(in: html) == [
            ArticleTOCItem(id: "01a2--section-1", title: "Section 1: <b> & more", level: 2),
            ArticleTOCItem(id: "01a2--foo", title: "Foo를 쓰는 법 :parrot:", level: 3)
        ])
    }

    @Test
    func leavesOutHeadingsThatCannotBeReached() {
        let html = "<h1>No ID</h1><h2 id=\"\">Empty ID</h2><h2 id=\"a\"> </h2><header id=\"b\">Header</header>"

        #expect(ArticleContentsParser.items(in: html).isEmpty)
    }

    @Test
    func rememberedListFollowsTheLanguageShown() {
        let list = ArticleContentsList()

        #expect(list.items(in: "<h2 id=\"a\">Title</h2>").map(\.title) == ["Title"])
        #expect(list.items(in: "<h2 id=\"a\">제목</h2>").map(\.title) == ["제목"])
    }
}
