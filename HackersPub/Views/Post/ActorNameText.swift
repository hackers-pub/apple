import SwiftUI

struct ActorNameText: View {
    let name: String
    let font: Font
    var prefersPlainText = false

    var body: some View {
        if prefersPlainText {
            Text(HTMLVisibleTextFallback.text(from: name))
        } else {
            HTMLTextView(html: name, font: font)
        }
    }
}
