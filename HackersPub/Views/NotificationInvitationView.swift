import SwiftUI

typealias OrganizationInvitation = NotificationItem.AsOrganizationInvitationNotification.Membership

/// The organization that a notification invites to, with a button to join it.
struct NotificationInvitationView: View {
    let notificationID: String
    let invitation: OrganizationInvitation
    let invitations: NotificationInvitations?
    let openProfile: (_ handle: String) -> Void

    private var organization: HackersPub.ActorFields {
        invitation.organization.actor.fragments.actorFields
    }

    private var status: NotificationInvitations.Status? {
        invitation.accepted == nil ? invitations?.status(ofNotification: notificationID) : .accepted
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: openOrganization) {
                ActorRow(
                    name: organization.name,
                    handle: organization.handle,
                    avatarUrl: organization.avatarUrl,
                    avatarSize: 36
                )
                .minimumHitTarget()
            }
            .buttonStyle(.plain)

            switch status {
            case .accepted:
                Label(
                    NSLocalizedString("notifications.invitation.accepted", comment: "The viewer joined the organization"),
                    systemImage: "checkmark.circle"
                )
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
            case .accepting:
                ProgressView()
                    .frame(minHeight: 44)
            case let .failed(error) where error.category == .notFound:
                NotificationUnavailableText(
                    text: NSLocalizedString("notifications.invitation.unavailable", comment: "Invitation was withdrawn")
                )
            case let .failed(error):
                Text(error.localizedDescription)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                acceptButton
            case nil:
                acceptButton
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var acceptButton: some View {
        Button(action: accept) {
            Text(NSLocalizedString("notifications.invitation.accept", comment: "Joins the organization"))
                .frame(minWidth: 44, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .disabled(invitations == nil)
        .accessibilityIdentifier("notifications.invitation.accept")
    }

    private func openOrganization() {
        openProfile(organization.handle)
    }

    private func accept() {
        Task.immediate {
            await invitations?.accept(
                organizationID: invitation.organization.id,
                notificationID: notificationID
            )
        }
    }
}
