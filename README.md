Hackers' Pub for iOS and iPadOS
===============================

The official iPhone and iPad app for [Hackers' Pub],
a social network for hackers that connects to the fediverse via ActivityPub.

[Hackers' Pub]: https://hackers.pub/


Install the beta
----------------

The app is available through TestFlight ahead of its App Store release.
On an iPhone or iPad running iOS or iPadOS 26 or later, install TestFlight,
then [join the Hackers' Pub beta].

[join the Hackers' Pub beta]: https://testflight.apple.com/join/wEBBtbzA


Run from source
---------------

Open *HackersPub.xcodeproj* in Xcode. Select the
`HackersPub` scheme and an iPhone or iPad simulator, then choose *Product* →
*Run*. The app uses the live Hackers' Pub GraphQL API by default. The
[server and web app source] is in a separate repository.

[server and web app source]: https://github.com/hackers-pub/hackerspub

### Regenerate GraphQL code

Use the version of the [Apollo iOS Codegen CLI] that matches the project's
Apollo iOS dependency. From the repository root, regenerate the Swift code
after editing *operation.graphql*:

~~~~ sh
apollo-ios-cli generate
~~~~

To refresh *schema.graphqls*, fetch it from the [production GraphQL endpoint]
via introspection and regenerate the Swift code in one step:

~~~~ sh
apollo-ios-cli generate --fetch-schema
~~~~

[Apollo iOS Codegen CLI]: https://www.apollographql.com/docs/ios/code-generation/codegen-cli
[production GraphQL endpoint]: https://hackers.pub/graphql

### Format Markdown

Run `mise install` to install Hongdown and `mise run fmt` to format
Markdown. Run `mise run hooks:install` once per clone to check staged
Markdown files before each commit.

### Configure Sentry

Xcode reads `SENTRY_DSN` at build time. Builds without a DSN run with
Sentry disabled.

For builds from the Xcode app, create an ignored *Sentry.local.xcconfig*
file in the repository root with your project's DSN. Use `/$()/` in place of
`//` so Xcode reads the full URL.

~~~~ xcconfig
SENTRY_DSN = https:/$()/PROJECT_KEY@oORG_ID.ingest.sentry.io/PROJECT_ID
~~~~

For Xcode Cloud archives, add `SENTRY_DSN` and `SENTRY_AUTH_TOKEN` in App
Store Connect under **Xcode Cloud → Manage Workflows → Edit → Environment**
for the release workflow. Use the DSN URL as shown in Sentry, including
`https://`, and mark the auth token as **Secret**. Give the release
workflow a trusted branch or tag start condition.

Before archiving, Xcode Cloud writes the DSN and `CI_COMMIT` into the local
Xcode configuration. When a commit hash is available, the app adds it to
Sentry events as `git_commit`. Local builds can send events without this tag.

Once the app verifies a signed-in account, it sets the account UUID as the
Sentry user ID and attaches a verified email address when available. It
prefers the primary address. It clears both values on sign-out, session
invalidation, and when a different session token is installed.

After a successful archive, Xcode Cloud uploads the dSYMs to
`hackerspub/apple`. Missing dSYMs or upload failures appear as warnings in
the build log, and the archive remains available for a manual upload.

For archives outside Xcode Cloud, pass `SENTRY_DSN` to Xcode as a build
setting:

~~~~ sh
xcodebuild -project HackersPub.xcodeproj -scheme HackersPub -configuration Release \
  "SENTRY_DSN=${SENTRY_DSN:?Set SENTRY_DSN}" archive
~~~~

The DSN is a public client key and can be read from the built app.
Keep any `SENTRY_AUTH_TOKEN` used to upload dSYMs in the build environment.

On macOS, run `mise install` from the repository root to install the pinned
Sentry CLI, then run commands with `mise exec -- sentry`. The CLI stores its
credentials and local state in the checkout's ignored *.sentry-local/*
directory.

For a TestFlight or App Store release, upload the dSYMs from the Xcode
archive so Sentry can symbolicate stack traces:

~~~~ sh
SENTRY_ORG=hackerspub SENTRY_PROJECT=apple mise exec -- sentry debug-files upload --wait "/path/to/HackersPub.xcarchive/dSYMs"
~~~~


License
-------

The app is licensed under the [MIT License](./LICENSE).
The [server and web app source] is licensed under the
GNU Affero General Public License, version 3 (AGPLv3). We chose a permissive
license for the app because the limits on license transfers in
[Apple's minimum App Store end-user terms] could conflict with
[section 10 of the AGPLv3], which prohibits further restrictions on the
exercise of the rights it grants.

[Apple's minimum App Store end-user terms]: https://developer.apple.com/support/terms/apple-developer-program-license-agreement/
[section 10 of the AGPLv3]: https://www.gnu.org/licenses/agpl-3.0.html#section10
