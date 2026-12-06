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
