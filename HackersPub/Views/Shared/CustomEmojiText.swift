import CoreText
import SwiftUI

/// Plain text whose custom emoji shortcodes are drawn as pictures. VoiceOver reads the shortcodes.
struct CustomEmojiText: View {
    let text: String
    /// The address of each picture by its shortcode.
    let emoji: [String: URL]

    var body: some View {
        if emoji.isEmpty {
            Text(verbatim: text)
        } else {
            LoadedCustomEmojiText(text: text, emoji: emoji)
        }
    }
}

/// An account's display name, or its handle if there is none.
struct ActorNameText: View {
    /// HTML, as the server sends it.
    let name: String?
    let rawName: String?
    let handle: String

    init(name: String?, rawName: String? = nil, handle: String) {
        self.name = name
        self.rawName = rawName
        self.handle = handle
    }

    init(_ actor: any ActorProtocol) {
        self.init(name: actor.name, rawName: actor.rawName, handle: actor.handle)
    }

    var body: some View {
        CustomEmojiText(
            text: ActorNameFormatter.plain(name: name, rawName: rawName, handle: handle),
            emoji: HTMLCustomEmoji.sources(in: name)
        )
    }
}

private struct LoadedCustomEmojiText: View {
    let text: String
    let emoji: [String: URL]

    @Environment(\.font) private var font
    @Environment(\.fontResolutionContext) private var fontResolutionContext
    @State private var loaded: [String: UIImage] = [:]

    var body: some View {
        let images = loaded.merging(CustomEmojiImages.inMemory(emoji)) { $1 }
        content(with: images)
            .accessibilityLabel(text)
            .task(id: emoji) {
                guard images.count < emoji.count else { return }
                loaded = await CustomEmojiImages.load(emoji)
            }
    }

    private func content(with images: [String: UIImage]) -> Text {
        // As tall as the letters reach, so that a loaded picture does not make the line taller.
        let height = CTFontGetAscent((font ?? .body).resolve(in: fontResolutionContext).ctFont)

        return HTMLCustomEmoji.pieces(of: text, known: Set(images.keys)).reduce(Text(verbatim: "")) { result, piece in
            switch piece {
            case let .text(string):
                return Text("\(result)\(Text(verbatim: string))")
            case let .emoji(shortcode):
                guard let image = images[shortcode] else { return result }
                let picture = Image(uiImage: CustomEmojiImages.image(image, height: height)).renderingMode(.original)
                return Text("\(result)\(Text(picture))")
            }
        }
    }
}
