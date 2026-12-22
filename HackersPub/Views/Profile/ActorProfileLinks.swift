import SwiftUI

/// The links of an account on this server, or the fields that another server sent.
struct ActorProfileLinks: View {
    let actor: ProfileActor

    var body: some View {
        // The server repeats an account's links as fields.
        if let links = actor.account?.links, !links.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(links, id: \.id) { link in
                    ActorProfileLinkRow(link: link)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !actor.fields.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                // Two fields can have the same name.
                ForEach(actor.fields.enumerated(), id: \.offset) { _, field in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(HTMLVisibleTextFallback.text(from: field.name))
                            .font(.caption.bold())
                            .foregroundStyle(.secondaryText)
                        ProfileBioContentView(html: field.value)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ActorProfileLinkRow: View {
    let link: ProfileActor.Account.Link
    @Environment(\.inAppLinkOpener) private var inAppLinkOpener

    private var destination: String {
        if let handle = link.handle?.nilIfBlank {
            return handle
        }
        guard let url = URL(string: link.url), let host = url.host(percentEncoded: false) else { return link.url }
        return url.path().count > 1 ? host + url.path(percentEncoded: false) : host
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                Text(link.name)
                    .font(.caption.bold())
                    .foregroundStyle(.secondaryText)
                HStack(spacing: 4) {
                    Text(destination)
                        .multilineTextAlignment(.leading)
                    if link.verified != nil {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                            .accessibilityLabel(
                                NSLocalizedString("profile.link.verified", comment: "The link belongs to the profile's owner")
                            )
                    }
                }
                .font(.subheadline)
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
    }

    private func open() {
        guard let url = URL(string: link.url) else { return }
        Task {
            _ = await inAppLinkOpener?.open(url)
        }
    }
}
