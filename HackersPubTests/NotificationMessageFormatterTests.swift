import Foundation
@testable import HackersPub
import Testing

struct NotificationMessageFormatterTests {
    @Test("SOC-11: English notification variants use complete one, two, and many-actor sentences")
    func englishFormatsAllActorCounts() {
        #expect(
            NotificationMessageFormatter.format(
                actorNames: ["Ada"],
                kind: .followed,
                localized: english
            ).accessibilityText == "Ada followed you"
        )
        #expect(
            NotificationMessageFormatter.format(
                actorNames: ["Ada", "Grace"],
                kind: .reacted,
                localized: english
            ).accessibilityText == "Ada and Grace reacted to your note"
        )
        #expect(
            NotificationMessageFormatter.format(
                actorNames: ["Ada", "Grace", "Linus"],
                kind: .shared,
                localized: english
            ).accessibilityText == "Ada and 2 others shared your note"
        )
    }

    @Test("SOC-11: Korean aggregate sentences do not append an extra honorific after the count")
    func koreanFormatsAllActorCountsWithoutBrokenParticles() {
        let one = NotificationMessageFormatter.format(
            actorNames: ["홍길동"],
            kind: .followed,
            localized: korean
        )
        let two = NotificationMessageFormatter.format(
            actorNames: ["홍길동", "김코덱스"],
            kind: .replied,
            localized: korean
        )
        let many = NotificationMessageFormatter.format(
            actorNames: ["홍길동", "김코덱스", "이테스트"],
            kind: .reacted,
            localized: korean
        )

        #expect(one.accessibilityText == "홍길동님이 팔로우했습니다")
        #expect(two.accessibilityText == "홍길동님과 김코덱스님이 답글을 남겼습니다")
        #expect(many.accessibilityText == "홍길동님 외 2명이 반응했습니다")
        #expect(!many.accessibilityText.contains("명님"))
    }

    @Test("SOC-11: every post and relationship variant chooses a complete localized template")
    func allNotificationKindsUseStructuredTemplates() {
        for kind in NotificationMessageKind.allCases {
            let expected: String
            switch kind {
            case .followed:
                expected = "Ada followed you"
            case .mentioned:
                expected = "Ada mentioned you"
            case .replied:
                expected = "Ada replied to your note"
            case .quoted:
                expected = "Ada quoted your note"
            case .reacted:
                expected = "Ada reacted to your note"
            case .shared:
                expected = "Ada shared your note"
            case .pollEnded:
                expected = "Ada's poll ended"
            case .sharedPostUpdated:
                expected = "Ada updated a post you shared"
            case .quotedPostUpdated:
                expected = "Ada updated a post you quoted"
            case .organizationInvitation:
                expected = "Ada invited you to join an organization"
            case .organizationConversionRequest:
                expected = "Ada asked you to accept an organization conversion"
            }
            #expect(
                NotificationMessageFormatter.format(
                    actorNames: ["Ada"],
                    kind: kind,
                    localized: english
                ).accessibilityText == expected
            )
        }
    }

    @Test("Every notification kind formats one, two, and many actors in English and Korean")
    func everyNotificationKindFormatsEveryActorCountInBothLocales() {
        let localizers: [(String) -> String] = [english, korean]
        let actorGroups = [
            ["Ada"],
            ["Ada", "Grace"],
            ["Ada", "Grace", "Linus"],
        ]

        for localize in localizers {
            for kind in NotificationMessageKind.allCases {
                for actors in actorGroups {
                    let message = NotificationMessageFormatter.format(
                        actorNames: actors,
                        kind: kind,
                        localized: localize
                    )

                    #expect(!message.accessibilityText.hasPrefix("notifications.message."))
                    #expect(!message.accessibilityText.contains("%"))
                    #expect(message.accessibilityText.contains("Ada"))
                }
            }
        }
    }

    @Test("L5: five actors with hasMoreActors renders 4+ others in English and 외 4명 이상 in Korean")
    func fiveActorsWithHasMoreActorsRendersPlusCopyInHtmlAndAccessibilityText() {
        let fiveEnglishActors = ["Ada", "Grace", "Linus", "Margaret", "Ken"]
        let fiveKoreanActors = ["홍길동", "김코덱스", "이테스트", "박개발", "최스위프트"]

        let enMore = NotificationMessageFormatter.format(
            actorNames: fiveEnglishActors,
            kind: .followed,
            hasMoreActors: true,
            localized: english
        )
        #expect(enMore.html == "Ada and 4+ others followed you")
        #expect(enMore.accessibilityText == "Ada and 4+ others followed you")

        let enExact = NotificationMessageFormatter.format(
            actorNames: fiveEnglishActors,
            kind: .followed,
            hasMoreActors: false,
            localized: english
        )
        #expect(enExact.html == "Ada and 4 others followed you")
        #expect(enExact.accessibilityText == "Ada and 4 others followed you")

        let koMore = NotificationMessageFormatter.format(
            actorNames: fiveKoreanActors,
            kind: .followed,
            hasMoreActors: true,
            localized: korean
        )
        #expect(koMore.html == "홍길동님 외 4명 이상이 팔로우했습니다")
        #expect(koMore.accessibilityText == "홍길동님 외 4명 이상이 팔로우했습니다")

        let koExact = NotificationMessageFormatter.format(
            actorNames: fiveKoreanActors,
            kind: .followed,
            hasMoreActors: false,
            localized: korean
        )
        #expect(koExact.html == "홍길동님 외 4명이 팔로우했습니다")
        #expect(koExact.accessibilityText == "홍길동님 외 4명이 팔로우했습니다")
    }

    @Test("L5: hasMoreActors preserves HTML sanitization and emoji accessibility with 5 actors")
    func fiveActorsWithHasMoreActorsHandlesHTMLAndEdgeCounts() {
        let richActors = [
            NotificationActorDisplayName(
                nameHTML: #"Ada <img src="https://cdn.example.com/wave.png" alt=":wave:">"#,
                handle: "@ada@example.com"
            ),
            NotificationActorDisplayName(nameHTML: nil, handle: "@grace@example.com"),
            NotificationActorDisplayName(nameHTML: nil, handle: "@linus@example.com"),
            NotificationActorDisplayName(nameHTML: nil, handle: "@margaret@example.com"),
            NotificationActorDisplayName(nameHTML: nil, handle: "@ken@example.com"),
        ]

        let richMore = NotificationMessageFormatter.format(
            actors: richActors,
            kind: .reacted,
            hasMoreActors: true,
            localized: english
        )
        #expect(
            richMore.html
                == #"Ada <img src="https://cdn.example.com/wave.png" alt=":wave:"> and 4+ others reacted to your note"#
        )
        #expect(richMore.accessibilityText == "Ada :wave: and 4+ others reacted to your note")

        let richExact = NotificationMessageFormatter.format(
            actors: richActors,
            kind: .reacted,
            hasMoreActors: false,
            localized: english
        )
        #expect(
            richExact.html
                == #"Ada <img src="https://cdn.example.com/wave.png" alt=":wave:"> and 4 others reacted to your note"#
        )
        #expect(richExact.accessibilityText == "Ada :wave: and 4 others reacted to your note")

        // 1 or 2 actors never produce "0+ others" or "1+ others" even if hasMoreActors is true.
        let oneMore = NotificationMessageFormatter.format(
            actorNames: ["Ada"],
            kind: .followed,
            hasMoreActors: true,
            localized: english
        )
        #expect(oneMore.accessibilityText == "Ada followed you")

        let twoMore = NotificationMessageFormatter.format(
            actorNames: ["Ada", "Grace"],
            kind: .followed,
            hasMoreActors: true,
            localized: english
        )
        #expect(twoMore.accessibilityText == "Ada and Grace followed you")

        // 3 actors with hasMoreActors uses manyPlus.
        let threeMore = NotificationMessageFormatter.format(
            actorNames: ["Ada", "Grace", "Linus"],
            kind: .shared,
            hasMoreActors: true,
            localized: english
        )
        #expect(threeMore.accessibilityText == "Ada and 2+ others shared your note")
    }

    @Test("L5: every notification kind formats manyPlus cleanly in English and Korean")
    func everyNotificationKindFormatsManyPlusInBothLocales() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let enTable = try #require(
            NSDictionary(contentsOf: root.appending(path: "HackersPub/en.lproj/Localizable.strings"))
                as? [String: String]
        )
        let koTable = try #require(
            NSDictionary(contentsOf: root.appending(path: "HackersPub/ko.lproj/Localizable.strings"))
                as? [String: String]
        )

        let actors = ["Ada", "Grace", "Linus", "Margaret", "Ken"]
        for kind in NotificationMessageKind.allCases {
            let enMessage = NotificationMessageFormatter.format(
                actorNames: actors,
                kind: kind,
                hasMoreActors: true,
                localized: { enTable[$0] ?? $0 }
            )
            #expect(enMessage.html.contains("4+ others"))
            #expect(enMessage.accessibilityText.contains("4+ others"))
            #expect(!enMessage.accessibilityText.contains("%"))
            #expect(!enMessage.accessibilityText.hasPrefix("notifications.message."))

            let koMessage = NotificationMessageFormatter.format(
                actorNames: actors,
                kind: kind,
                hasMoreActors: true,
                localized: { koTable[$0] ?? $0 }
            )
            #expect(koMessage.html.contains("외 4명 이상"))
            #expect(koMessage.accessibilityText.contains("외 4명 이상"))
            #expect(!koMessage.accessibilityText.contains("%"))
            #expect(!koMessage.accessibilityText.contains("명님"))
            #expect(!koMessage.accessibilityText.hasPrefix("notifications.message."))
        }
    }

    @Test("L5: NotificationRowView passes actors.pageInfo.hasNextPage to NotificationMessageFormatter")
    func notificationRowPassesPageInfoHasNextPage() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appending(path: "HackersPub/Views/NotificationRowView.swift"),
            encoding: .utf8
        )
        #expect(source.contains("hasMoreActors: notification.actors.pageInfo.hasNextPage"))
    }

    @Test("Every server-defined notification type has its intended native presentation")
    func notificationRowCoversNewTypesWithIntendedPresentations() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appending(path: "HackersPub/Views/NotificationRowView.swift"),
            encoding: .utf8
        )
        let expectedPresentations = [
            ("asPollEndedNotification", "chart.bar", ".indigo", ".pollEnded"),
            ("asSharedPostUpdatedNotification", "arrow.2.squarepath", ".blue", ".sharedPostUpdated"),
            ("asQuotedPostUpdatedNotification", "quote.bubble", ".orange", ".quotedPostUpdated"),
            ("asOrganizationInvitationNotification", "building.2", ".blue", ".organizationInvitation"),
            (
                "asOrganizationConversionRequestNotification",
                "arrow.triangle.2.circlepath",
                ".purple",
                ".organizationConversionRequest"
            ),
        ]

        for (accessor, icon, color, kind) in expectedPresentations {
            let accessorRange = try #require(source.range(of: accessor))
            let nextBranchRange = source.range(
                of: "} else",
                range: accessorRange.upperBound..<source.endIndex
            )
            let branchEnd = nextBranchRange?.lowerBound ?? source.endIndex
            let branch = source[accessorRange.lowerBound..<branchEnd]

            #expect(branch.contains("icon: \"\(icon)\""))
            #expect(branch.contains("color: \(color)"))
            #expect(branch.contains("kind: \(kind)"))
        }
    }

    @Test("SOC-11/FUN-18: malicious remote HTML names strip unsafe markup without double-escaping or corrupting VoiceOver")
    func maliciousNamesAreSafeForHTMLAndCompleteForAccessibility() {
        let maliciousName = #"<b>Ada & &amp; "Grace" 'Linus'</b>"#
        let expectedVoiceOverName = #"Ada & & "Grace" 'Linus'"#
        let localizers: [(String) -> String] = [english, korean]

        for localize in localizers {
            for kind in NotificationMessageKind.allCases {
                let message = NotificationMessageFormatter.format(
                    actors: [NotificationActorDisplayName(nameHTML: maliciousName, handle: "@ada@example.com")],
                    kind: kind,
                    localized: localize
                )
                let key = "notifications.message.\(kind.localizationComponent).one"
                let expectedPlainText = String(format: localize(key), arguments: [expectedVoiceOverName])

                #expect(!message.html.contains("<b>"))
                #expect(!message.html.contains("</b>"))
                #expect(!message.html.contains("&amp;amp;"))
                #expect(message.html.contains(#"Ada &amp; &amp; "Grace" 'Linus'"#))
                #expect(message.accessibilityText == expectedPlainText)
            }
        }
    }

    @Test("FUN-18: HTML entities in actor display names are not double-escaped and decode with &amp; last")
    func htmlEntitiesInActorNamesAreNotDoubleEscapedAndDecodeForVoiceOver() {
        let ampersandMessage = NotificationMessageFormatter.format(
            actors: [NotificationActorDisplayName(nameHTML: "Ada &amp; Grace", handle: "@ada@example.com")],
            kind: .followed,
            localized: english
        )
        #expect(ampersandMessage.html == "Ada &amp; Grace followed you")
        #expect(ampersandMessage.accessibilityText == "Ada & Grace followed you")

        let nestedEntityMessage = NotificationMessageFormatter.format(
            actors: [NotificationActorDisplayName(nameHTML: "Ada &amp;lt;3", handle: "@ada@example.com")],
            kind: .followed,
            localized: english
        )
        #expect(nestedEntityMessage.html == "Ada &amp;lt;3 followed you")
        #expect(nestedEntityMessage.accessibilityText == "Ada &lt;3 followed you")

        let quoteEntitiesMessage = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(
                    nameHTML: "O&#39;Reilly &amp; Co&#x27;s &quot;Lab&quot;",
                    handle: "@oreilly@example.com"
                ),
            ],
            kind: .mentioned,
            localized: english
        )
        #expect(quoteEntitiesMessage.html == "O&#39;Reilly &amp; Co&#x27;s &quot;Lab&quot; mentioned you")
        #expect(quoteEntitiesMessage.accessibilityText == #"O'Reilly & Co's "Lab" mentioned you"#)
    }

    @Test("FUN-18: custom emoji img tags render safely in HTML and preserve alt text in VoiceOver")
    func customEmojiImagesRenderInHTMLAndPreserveAltTextForVoiceOver() {
        let message = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(
                    nameHTML: #"Ada <img class="emoji" src="https://cdn.example.com/wave.png" alt=":wave:" width="20" height="20" onerror="alert(1)">"#,
                    handle: "@ada@example.com"
                ),
            ],
            kind: .reacted,
            localized: english
        )

        #expect(
            message.html
                == #"Ada <img src="https://cdn.example.com/wave.png" alt=":wave:" width="20" height="20"> reacted to your note"#
        )
        #expect(!message.html.contains("onerror"))
        #expect(!message.html.contains("class="))
        #expect(message.accessibilityText == "Ada :wave: reacted to your note")
    }

    @Test("FUN-18: emoji-only actor names preserve valid images and fall back to handle when VoiceOver text is empty")
    func emojiOnlyActorNamesKeepImageAndUseAltOrHandleFallbackForVoiceOver() {
        let withAlt = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(
                    nameHTML: #"<img class="emoji" src="https://cdn.example.com/wave.png" alt=":wave:">"#,
                    handle: "@wave@example.com"
                ),
            ],
            kind: .followed,
            localized: english
        )
        #expect(withAlt.html == #"<img src="https://cdn.example.com/wave.png" alt=":wave:"> followed you"#)
        #expect(withAlt.accessibilityText == ":wave: followed you")

        let withoutAlt = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(
                    nameHTML: #"<img class="emoji" src="https://cdn.example.com/wave.png">"#,
                    handle: "@wave@example.com"
                ),
            ],
            kind: .followed,
            localized: english
        )
        #expect(withoutAlt.html == #"<img src="https://cdn.example.com/wave.png"> followed you"#)
        #expect(withoutAlt.accessibilityText == "@wave@example.com followed you")

        let disallowedImageScheme = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(
                    nameHTML: #"<img src="javascript:alert(1)" alt=":evil:">"#,
                    handle: "@wave@example.com"
                ),
            ],
            kind: .followed,
            localized: english
        )
        #expect(disallowedImageScheme.html == "@wave@example.com followed you")
        #expect(disallowedImageScheme.accessibilityText == "@wave@example.com followed you")
    }

    @Test("FUN-18: hostile script, style, iframe, and link tags are stripped safely")
    func hostileScriptStyleIframeAndLinksAreStrippedSafely() {
        let mixed = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(
                    nameHTML: #"<script>alert(1)</script><style>body{display:none}</style><iframe src="https://evil.test">x</iframe><a href="shortcuts://run-shortcut?name=Bad">Ada</a>"#,
                    handle: "@ada@example.com"
                ),
            ],
            kind: .followed,
            localized: english
        )
        #expect(mixed.html == "Ada followed you")
        #expect(!mixed.html.contains("shortcuts://"))
        #expect(!mixed.html.contains("<script"))
        #expect(!mixed.html.contains("<a"))
        #expect(mixed.accessibilityText == "Ada followed you")

        let scriptOnly = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(
                    nameHTML: #"<script>alert(1)</script>"#,
                    handle: "@ada@example.com"
                ),
            ],
            kind: .followed,
            localized: english
        )
        #expect(scriptOnly.html == "@ada@example.com followed you")
        #expect(scriptOnly.accessibilityText == "@ada@example.com followed you")
    }

    @Test("FUN-18: plain-text handle fallbacks escape HTML without altering VoiceOver text")
    func plainTextHandleFallbackEscapesHTMLWithoutAlteringVoiceOver() {
        let specialHandle = #"<b>@ada & "grace" 'linus'</b>"#
        let nilNameMessage = NotificationMessageFormatter.format(
            actors: [NotificationActorDisplayName(nameHTML: nil, handle: specialHandle)],
            kind: .followed,
            localized: english
        )
        #expect(
            nilNameMessage.html
                == "&lt;b&gt;@ada &amp; &quot;grace&quot; &#39;linus&#39;&lt;/b&gt; followed you"
        )
        #expect(nilNameMessage.accessibilityText == "\(specialHandle) followed you")

        let blankHTMLMessage = NotificationMessageFormatter.format(
            actors: [
                NotificationActorDisplayName(nameHTML: "   &nbsp;   ", handle: "@ada@example.com"),
                NotificationActorDisplayName(
                    nameHTML: #"<img src="https://cdn.example.com/wave.png" alt=":wave:"> Grace"#,
                    handle: "@grace@example.com"
                ),
            ],
            kind: .reacted,
            localized: english
        )
        #expect(
            blankHTMLMessage.html
                == #"@ada@example.com and <img src="https://cdn.example.com/wave.png" alt=":wave:"> Grace reacted to your note"#
        )
        #expect(blankHTMLMessage.accessibilityText == "@ada@example.com and :wave: Grace reacted to your note")
    }

    @Test("SOC-11: both locale files contain all structured notification message keys")
    func localeFilesContainEveryStructuredNotificationMessageKey() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let expectedKeys = Set(NotificationMessageKind.allCases.flatMap { kind in
            NotificationMessageActorCount.allCases.map { count in
                "notifications.message.\(kind.localizationComponent).\(count.localizationComponent)"
            }
        } + ["notifications.actor.unknown"])

        for locale in ["en", "ko"] {
            let strings = try String(
                contentsOf: root.appending(path: "HackersPub/\(locale).lproj/Localizable.strings"),
                encoding: .utf8
            )
            let keys = Set(strings.matches(of: /"([^"]+)"\s*=/).map { String($0.1) })
            #expect(expectedKeys.isSubset(of: keys))
        }

        let enStrings = try String(
            contentsOf: root.appending(path: "HackersPub/en.lproj/Localizable.strings"),
            encoding: .utf8
        )
        let koStrings = try String(
            contentsOf: root.appending(path: "HackersPub/ko.lproj/Localizable.strings"),
            encoding: .utf8
        )
        let enNotificationKeys = Set(
            enStrings.matches(of: /"(notifications\.message\.[^"]+)"\s*=/).map { String($0.1) }
        )
        let koNotificationKeys = Set(
            koStrings.matches(of: /"(notifications\.message\.[^"]+)"\s*=/).map { String($0.1) }
        )
        #expect(enNotificationKeys == koNotificationKeys)
    }

    private func english(_ key: String) -> String {
        localized(key, in: englishTemplates)
    }

    private func korean(_ key: String) -> String {
        localized(key, in: koreanTemplates)
    }

    private func localized(_ key: String, in templates: String) -> String {
        templates
            .split(separator: "\n")
            .compactMap { line -> (String, String)? in
                let fields = line.split(separator: "=", maxSplits: 1).map(String.init)
                guard fields.count == 2 else { return nil }
                return (fields[0], fields[1])
            }
            .first(where: { $0.0 == key })?
            .1 ?? key
    }

    private var englishTemplates: String {
        """
        notifications.actor.unknown=Someone
        notifications.message.followed.one=%1$@ followed you
        notifications.message.followed.two=%1$@ and %2$@ followed you
        notifications.message.followed.many=%1$@ and %2$d others followed you
        notifications.message.followed.manyPlus=%1$@ and %2$d+ others followed you
        notifications.message.mentioned.one=%1$@ mentioned you
        notifications.message.mentioned.two=%1$@ and %2$@ mentioned you
        notifications.message.mentioned.many=%1$@ and %2$d others mentioned you
        notifications.message.mentioned.manyPlus=%1$@ and %2$d+ others mentioned you
        notifications.message.replied.one=%1$@ replied to your note
        notifications.message.replied.two=%1$@ and %2$@ replied to your note
        notifications.message.replied.many=%1$@ and %2$d others replied to your note
        notifications.message.replied.manyPlus=%1$@ and %2$d+ others replied to your note
        notifications.message.quoted.one=%1$@ quoted your note
        notifications.message.quoted.two=%1$@ and %2$@ quoted your note
        notifications.message.quoted.many=%1$@ and %2$d others quoted your note
        notifications.message.quoted.manyPlus=%1$@ and %2$d+ others quoted your note
        notifications.message.reacted.one=%1$@ reacted to your note
        notifications.message.reacted.two=%1$@ and %2$@ reacted to your note
        notifications.message.reacted.many=%1$@ and %2$d others reacted to your note
        notifications.message.reacted.manyPlus=%1$@ and %2$d+ others reacted to your note
        notifications.message.shared.one=%1$@ shared your note
        notifications.message.shared.two=%1$@ and %2$@ shared your note
        notifications.message.shared.many=%1$@ and %2$d others shared your note
        notifications.message.shared.manyPlus=%1$@ and %2$d+ others shared your note
        notifications.message.pollEnded.one=%1$@'s poll ended
        notifications.message.pollEnded.two=%1$@ and %2$@'s polls ended
        notifications.message.pollEnded.many=%1$@ and %2$d others' polls ended
        notifications.message.pollEnded.manyPlus=%1$@ and %2$d+ others' polls ended
        notifications.message.sharedPostUpdated.one=%1$@ updated a post you shared
        notifications.message.sharedPostUpdated.two=%1$@ and %2$@ updated a post you shared
        notifications.message.sharedPostUpdated.many=%1$@ and %2$d others updated a post you shared
        notifications.message.sharedPostUpdated.manyPlus=%1$@ and %2$d+ others updated a post you shared
        notifications.message.quotedPostUpdated.one=%1$@ updated a post you quoted
        notifications.message.quotedPostUpdated.two=%1$@ and %2$@ updated a post you quoted
        notifications.message.quotedPostUpdated.many=%1$@ and %2$d others updated a post you quoted
        notifications.message.quotedPostUpdated.manyPlus=%1$@ and %2$d+ others updated a post you quoted
        notifications.message.organizationInvitation.one=%1$@ invited you to join an organization
        notifications.message.organizationInvitation.two=%1$@ and %2$@ invited you to join organizations
        notifications.message.organizationInvitation.many=%1$@ and %2$d others invited you to join organizations
        notifications.message.organizationInvitation.manyPlus=%1$@ and %2$d+ others invited you to join organizations
        notifications.message.organizationConversionRequest.one=%1$@ asked you to accept an organization conversion
        notifications.message.organizationConversionRequest.two=%1$@ and %2$@ asked you to accept organization conversions
        notifications.message.organizationConversionRequest.many=%1$@ and %2$d others asked you to accept organization conversions
        notifications.message.organizationConversionRequest.manyPlus=%1$@ and %2$d+ others asked you to accept organization conversions
        """
    }

    private var koreanTemplates: String {
        """
        notifications.actor.unknown=누군가
        notifications.message.followed.one=%1$@님이 팔로우했습니다
        notifications.message.followed.two=%1$@님과 %2$@님이 팔로우했습니다
        notifications.message.followed.many=%1$@님 외 %2$d명이 팔로우했습니다
        notifications.message.followed.manyPlus=%1$@님 외 %2$d명 이상이 팔로우했습니다
        notifications.message.mentioned.one=%1$@님이 언급했습니다
        notifications.message.mentioned.two=%1$@님과 %2$@님이 언급했습니다
        notifications.message.mentioned.many=%1$@님 외 %2$d명이 언급했습니다
        notifications.message.mentioned.manyPlus=%1$@님 외 %2$d명 이상이 언급했습니다
        notifications.message.replied.one=%1$@님이 답글을 남겼습니다
        notifications.message.replied.two=%1$@님과 %2$@님이 답글을 남겼습니다
        notifications.message.replied.many=%1$@님 외 %2$d명이 답글을 남겼습니다
        notifications.message.replied.manyPlus=%1$@님 외 %2$d명 이상이 답글을 남겼습니다
        notifications.message.quoted.one=%1$@님이 인용했습니다
        notifications.message.quoted.two=%1$@님과 %2$@님이 인용했습니다
        notifications.message.quoted.many=%1$@님 외 %2$d명이 인용했습니다
        notifications.message.quoted.manyPlus=%1$@님 외 %2$d명 이상이 인용했습니다
        notifications.message.reacted.one=%1$@님이 반응했습니다
        notifications.message.reacted.two=%1$@님과 %2$@님이 반응했습니다
        notifications.message.reacted.many=%1$@님 외 %2$d명이 반응했습니다
        notifications.message.reacted.manyPlus=%1$@님 외 %2$d명 이상이 반응했습니다
        notifications.message.shared.one=%1$@님이 공유했습니다
        notifications.message.shared.two=%1$@님과 %2$@님이 공유했습니다
        notifications.message.shared.many=%1$@님 외 %2$d명이 공유했습니다
        notifications.message.shared.manyPlus=%1$@님 외 %2$d명 이상이 공유했습니다
        notifications.message.pollEnded.one=%1$@님의 설문이 종료되었습니다
        notifications.message.pollEnded.two=%1$@님과 %2$@님의 설문이 종료되었습니다
        notifications.message.pollEnded.many=%1$@님 외 %2$d명의 설문이 종료되었습니다
        notifications.message.pollEnded.manyPlus=%1$@님 외 %2$d명 이상의 설문이 종료되었습니다
        notifications.message.sharedPostUpdated.one=%1$@님이 내가 공유한 게시물을 수정했습니다
        notifications.message.sharedPostUpdated.two=%1$@님과 %2$@님이 내가 공유한 게시물을 수정했습니다
        notifications.message.sharedPostUpdated.many=%1$@님 외 %2$d명이 내가 공유한 게시물을 수정했습니다
        notifications.message.sharedPostUpdated.manyPlus=%1$@님 외 %2$d명 이상이 내가 공유한 게시물을 수정했습니다
        notifications.message.quotedPostUpdated.one=%1$@님이 내가 인용한 게시물을 수정했습니다
        notifications.message.quotedPostUpdated.two=%1$@님과 %2$@님이 내가 인용한 게시물을 수정했습니다
        notifications.message.quotedPostUpdated.many=%1$@님 외 %2$d명이 내가 인용한 게시물을 수정했습니다
        notifications.message.quotedPostUpdated.manyPlus=%1$@님 외 %2$d명 이상이 내가 인용한 게시물을 수정했습니다
        notifications.message.organizationInvitation.one=%1$@님이 조직에 초대했습니다
        notifications.message.organizationInvitation.two=%1$@님과 %2$@님이 조직에 초대했습니다
        notifications.message.organizationInvitation.many=%1$@님 외 %2$d명이 조직에 초대했습니다
        notifications.message.organizationInvitation.manyPlus=%1$@님 외 %2$d명 이상이 조직에 초대했습니다
        notifications.message.organizationConversionRequest.one=%1$@님이 조직 전환 승인을 요청했습니다
        notifications.message.organizationConversionRequest.two=%1$@님과 %2$@님이 조직 전환 승인을 요청했습니다
        notifications.message.organizationConversionRequest.many=%1$@님 외 %2$d명이 조직 전환 승인을 요청했습니다
        notifications.message.organizationConversionRequest.manyPlus=%1$@님 외 %2$d명 이상이 조직 전환 승인을 요청했습니다
        """
    }
}
