import CoreGraphics
@testable import HackersPub
import Testing

struct ComposeMentionPanelPlacementTests {
    private func panel(lineAt top: CGFloat, height: CGFloat, rows: Int, rowHeight: CGFloat = 60) -> CGRect {
        ComposeMentionPanelPlacement.frame(
            caretRect: CGRect(x: 100, y: top, width: 2, height: 20),
            editorSize: CGSize(width: 360, height: height),
            rowCount: rows,
            rowHeight: rowHeight
        )
    }

    @Test func theListOpensBelowTheLineWhileItFits() {
        let panel = panel(lineAt: 10, height: 400, rows: 3)
        #expect(panel.minY == 38)
        #expect(panel.height == 180)
    }

    @Test func theListFlipsAboveTheLineNearTheBottom() {
        let panel = panel(lineAt: 300, height: 340, rows: 3)
        #expect(panel.maxY == 292)
        #expect(panel.height == 180)
    }

    @Test(arguments: [60, 700] as [CGFloat])
    func aVeryShortEditorShowsTheListBesideTheCursor(caretX: CGFloat) {
        let editor = CGRect(x: 0, y: 0, width: 820, height: 70)
        let panel = ComposeMentionPanelPlacement.frame(
            caretRect: CGRect(x: caretX, y: 30, width: 2, height: 20),
            editorSize: editor.size,
            rowCount: 6,
            rowHeight: 62
        )
        #expect(editor.contains(panel))
        #expect(panel.height == 70)
        #expect(panel.minX > caretX + 2 || panel.maxX < caretX)
    }

    @Test(arguments: [0, 40, 90, 140, 200, 500, -80] as [CGFloat], [60, 150] as [CGFloat])
    func theListNeverCoversTheLine(lineTop: CGFloat, rowHeight: CGFloat) {
        let panel = panel(lineAt: lineTop, height: 200, rows: 10, rowHeight: rowHeight)
        let line = max(0, min(lineTop, 200)) ..< max(0, min(lineTop + 20, 200))
        #expect(
            panel.minY >= line.upperBound || panel.maxY <= line.lowerBound
                || panel.minX > 102 || panel.maxX < 100
        )
        #expect(panel.height >= rowHeight)
        #expect(panel.minX >= 0)
        #expect(panel.maxX <= 360)
    }
}
