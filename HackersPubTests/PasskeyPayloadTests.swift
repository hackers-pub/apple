import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

struct PasskeyRegistrationPayloadTests {
    @Test func rejectsRegistrationOptionsWithoutAUserName() {
        let user: ApolloAPI.JSONEncodableDictionary = ["id": "dXNlci1pZA"]

        #expect(throws: PasskeyServiceError.invalidOptions) {
            try PasskeyRegistrationOptions(json: registrationOptionsJSON(user: user))
        }
    }

    @Test func rejectsRegistrationOptionsWithAnEmptyUserID() {
        let user: ApolloAPI.JSONEncodableDictionary = [
            "id": "",
            "name": "MacBook"
        ]

        #expect(throws: PasskeyServiceError.invalidUserID) {
            try PasskeyRegistrationOptions(json: registrationOptionsJSON(user: user))
        }
    }

    @Test func serializesEmptyUserHandlesAsJSONNull() {
        let missingUserHandle = PasskeyWebAuthnPayload.userHandleJSONValue(from: nil)
        let emptyUserHandle = PasskeyWebAuthnPayload.userHandleJSONValue(from: Data())
        let populatedUserHandle = PasskeyWebAuthnPayload.userHandleJSONValue(from: Data([0x01]))

        #expect(missingUserHandle is NSNull)
        #expect(emptyUserHandle is NSNull)
        #expect(populatedUserHandle as? String == "AQ")
    }

    private func registrationOptionsJSON(
        user: ApolloAPI.JSONEncodableDictionary
    ) -> HackersPub.JSON {
        let relyingParty: ApolloAPI.JSONEncodableDictionary = ["id": "hackers.pub"]
        let options: ApolloAPI.JSONEncodableDictionary = [
            "challenge": "Y2hhbGxlbmdl",
            "rp": relyingParty,
            "user": user
        ]
        return HackersPub.JSON(encodableDictionary: options)
    }
}

struct PasskeyAuthenticationPayloadTests {
    @Test func rejectsEmptyAuthenticationChallenge() {
        #expect(throws: PasskeyServiceError.invalidChallenge) {
            try PasskeyAuthenticationOptions(
                json: authenticationOptionsJSON(challenge: "")
            )
        }
    }

    @Test func rejectsBlankAuthenticationRelyingPartyID() {
        #expect(throws: PasskeyServiceError.invalidOptions) {
            try PasskeyAuthenticationOptions(
                json: authenticationOptionsJSON(relyingPartyID: " \n\t ")
            )
        }
    }

    @Test func rejectsMalformedAllowedCredentialIDs() {
        let credential: ApolloAPI.JSONEncodableDictionary = [
            "id": "",
            "type": "public-key"
        ]

        #expect(throws: PasskeyServiceError.invalidOptions) {
            try PasskeyAuthenticationOptions(
                json: authenticationOptionsJSON(allowedCredentials: [credential])
            )
        }
    }

    private func authenticationOptionsJSON(
        challenge: String = "Y2hhbGxlbmdl",
        relyingPartyID: String = "hackers.pub",
        allowedCredentials: [ApolloAPI.JSONEncodableDictionary]? = nil
    ) -> HackersPub.JSON {
        var options: ApolloAPI.JSONEncodableDictionary = [
            "challenge": challenge,
            "rpId": relyingPartyID
        ]
        if let allowedCredentials {
            options["allowCredentials"] = allowedCredentials
        }
        return HackersPub.JSON(encodableDictionary: options)
    }
}
