import ApolloAPI
@testable import HackersPub
import Testing

private struct CollidingJSONDictionaryKey: Hashable, Sendable, CustomStringConvertible {
    let identifier: String

    var description: String {
        "same-key"
    }
}

struct JSONCanonicalizationPolicyTests {
    @Test func preservesCollidingStringifiedDictionaryKeysWithoutTrapping() {
        let values: [AnyHashable: Any] = [
            AnyHashable(1): "integer",
            AnyHashable("1"): "string"
        ]
        var reverseInsertionOrder: [AnyHashable: Any] = [:]
        reverseInsertionOrder[AnyHashable("1")] = "string"
        reverseInsertionOrder[AnyHashable(1)] = "integer"
        let oneEntry: [AnyHashable: Any] = [AnyHashable(1): "integer"]

        let canonicalValue = JSONCanonicalizationPolicy.canonicalString(fromAny: values)

        #expect(
            JSONCanonicalizationPolicy.dictionaryKeyValidation(for: values) == .stringifiedKeyCollision
        )
        #expect(canonicalValue == JSONCanonicalizationPolicy.canonicalString(fromAny: reverseInsertionOrder))
        #expect(canonicalValue != JSONCanonicalizationPolicy.canonicalString(fromAny: oneEntry))
        #expect(canonicalValue.contains("integer"))
        #expect(canonicalValue.contains("string"))
    }

    @Test func appliesCollisionSafeCanonicalizationThroughJSONScalar() {
        let values: [CollidingJSONDictionaryKey: String] = [
            CollidingJSONDictionaryKey(identifier: "first"): "integer",
            CollidingJSONDictionaryKey(identifier: "second"): "string"
        ]
        let oneEntry: [CollidingJSONDictionaryKey: String] = [
            CollidingJSONDictionaryKey(identifier: "first"): "integer"
        ]
        var reverseInsertionOrder: [CollidingJSONDictionaryKey: String] = [:]
        reverseInsertionOrder[CollidingJSONDictionaryKey(identifier: "second")] = "string"
        reverseInsertionOrder[CollidingJSONDictionaryKey(identifier: "first")] = "integer"

        let completeJSON = HackersPub.JSON(value: values)
        let partialJSON = HackersPub.JSON(value: oneEntry)

        #expect(completeJSON == HackersPub.JSON(value: reverseInsertionOrder))
        #expect(completeJSON != partialJSON)
    }

    @Test func preservesOrderIndependentCanonicalizationForValidJSONObjects() {
        let first: JSONEncodableDictionary = ["b": 2, "a": "one"]
        let second: JSONEncodableDictionary = ["a": "one", "b": 2]

        #expect(
            HackersPub.JSON(encodableDictionary: first) == HackersPub.JSON(encodableDictionary: second)
        )
    }
}
