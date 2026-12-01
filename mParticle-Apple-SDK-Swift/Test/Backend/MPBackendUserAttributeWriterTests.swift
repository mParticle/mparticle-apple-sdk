import XCTest
@testable import mParticle_Apple_SDK_Swift

final class MPBackendUserAttributeWriterTests: MPBackendWorkflowTestCase {
    private var fixture = MPBackendSessionFixture()

    override func setUp() {
        super.setUp()
        fixture = MPBackendSessionFixture()
        _ = fixture.session()
    }

    private var writer: MPBackendUserAttributeWriter { fixture.userAttributes }

    private func stored() -> [String: Any] {
        writer.userAttributes(forUserId: fixture.userID) as? [String: Any] ?? [:]
    }

    private func loggedChanges() -> [[String: Any]] {
        fixture.persistence.savedMessages.compactMap {
            $0.dictionaryRepresentation() as? [String: Any]
        }
    }

    func testSettingAnAttributeStoresItAndLogsTheChange() throws {
        try onMessageQueue { [self] in
            let outcome = writer.setUserAttribute("Height", value: "183", timestamp: Date(timeIntervalSince1970: 100))
            XCTAssertEqual(outcome.status, .success)
            XCTAssertEqual(outcome.key as? String, "Height")
        }

        XCTAssertEqual(stored()["Height"] as? String, "183")
        let message = try XCTUnwrap(loggedChanges().last)
        XCTAssertEqual(message["dt"] as? String, "uac")
        XCTAssertEqual(fixture.validated.map(\.key), ["Height"])
    }

    func testTheStoredKeyWinsOverADifferentlyCasedRequest() throws {
        try onMessageQueue { [self] in
            _ = writer.setUserAttribute("Height", value: "183", timestamp: nil)
            _ = writer.setUserAttribute("height", value: "190", timestamp: nil)
        }

        // One entry, under the key that was stored first.
        XCTAssertEqual(stored().count, 1)
        XCTAssertEqual(stored()["Height"] as? String, "190")
    }

    func testATagRoundTripsThroughTheNullSentinel() throws {
        try onMessageQueue { [self] in
            XCTAssertEqual(writer.setUserTag("Premium", timestamp: nil).status, .success)
        }

        XCTAssertTrue(stored()["Premium"] is NSNull)
    }

    func testRemovingAPresentAttributeDeletesItAndRecordsTheDeletion() throws {
        try onMessageQueue { [self] in
            _ = writer.setUserAttribute("Height", value: "183", timestamp: nil)
            fixture.validationResult = .nilValue
            XCTAssertEqual(writer.removeUserAttribute("Height", timestamp: nil).status, .success)
        }

        XCTAssertNil(stored()["Height"])
        let deleted = try XCTUnwrap(writer.deletedUserAttributes(forUserId: fixture.userID))
        XCTAssertEqual(deleted.count, 1)
        XCTAssertTrue(deleted.contains("Height"))
        // The deletion is recorded for the user it was made for, and no other.
        XCTAssertNil(writer.deletedUserAttributes(forUserId: 2))

        writer.clearDeletedUserAttributes(forUserId: fixture.userID)
        XCTAssertNil(writer.deletedUserAttributes(forUserId: fixture.userID))
    }

    func testRemovingAnAbsentAttributeIsRejected() throws {
        fixture.validationResult = .nilValue

        try onMessageQueue { [self] in
            XCTAssertEqual(writer.removeUserAttribute("Nothing", timestamp: nil).status, .invalidDataType)
        }

        XCTAssertNil(writer.deletedUserAttributes(forUserId: fixture.userID))
        XCTAssertNil(writer.deletedUserAttributes(forUserId: 2))
        XCTAssertTrue(stored().isEmpty)
    }

    private func storeAttribute(_ key: String, value: String, forUserId userId: NSNumber) {
        fixture.defaults.setMPObject([key: value], forKey: MessageKeys.kMPUserAttributeKey, userId: userId)
    }

    func testDeletionsMadeBeforeTheFirstIdentityMoveToTheAssignedUser() throws {
        storeAttribute("Height", value: "183", forUserId: 0)
        fixture.userID = 0
        fixture.validationResult = .nilValue

        try onMessageQueue { [self] in
            XCTAssertEqual(writer.removeUserAttribute("Height", timestamp: nil).status, .success)
            writer.moveDeletedUserAttributesFromMpidZero(to: 5)
        }

        // No upload batch is ever built for user 0, so the key has to move with user 0's content.
        XCTAssertNil(writer.deletedUserAttributes(forUserId: 0))
        let moved = try XCTUnwrap(writer.deletedUserAttributes(forUserId: 5))
        XCTAssertEqual(moved.count, 1)
        XCTAssertTrue(moved.contains("Height"))
    }

    func testMovedDeletionsJoinTheAssignedUsersOwn() throws {
        storeAttribute("Height", value: "183", forUserId: 0)
        storeAttribute("Weight", value: "80", forUserId: 5)
        fixture.validationResult = .nilValue

        try onMessageQueue { [self] in
            fixture.userID = 0
            XCTAssertEqual(writer.removeUserAttribute("Height", timestamp: nil).status, .success)
            fixture.userID = 5
            XCTAssertEqual(writer.removeUserAttribute("Weight", timestamp: nil).status, .success)
            writer.moveDeletedUserAttributesFromMpidZero(to: 5)
        }

        XCTAssertNil(writer.deletedUserAttributes(forUserId: 0))
        let deleted = try XCTUnwrap(writer.deletedUserAttributes(forUserId: 5))
        XCTAssertEqual(deleted.count, 2)
        XCTAssertTrue(deleted.contains("Height"))
        XCTAssertTrue(deleted.contains("Weight"))
    }

    func testMovingOnlyConflictingDeletionsLeavesNoPendingKeys() {
        // Sigma and final sigma match under caseInsensitiveCompare but not lowercased().
        storeAttribute("Σ", value: "red", forUserId: 0)
        storeAttribute("ς", value: "blue", forUserId: 5)
        fixture.userID = 0
        fixture.validationResult = .nilValue

        onMessageQueue { [self] in
            XCTAssertEqual(writer.removeUserAttribute("Σ", timestamp: nil).status, .success)
            writer.moveDeletedUserAttributesFromMpidZero(to: 5)

            XCTAssertNil(writer.deletedUserAttributes(forUserId: 0))
            XCTAssertNil(writer.deletedUserAttributes(forUserId: 5))
            XCTAssertEqual(writer.userAttributes(forUserId: 5)["ς"] as? String, "blue")
        }
    }

    func testSettingARemovedAttributeClearsItsPendingDeletion() throws {
        storeAttribute("Height", value: "183", forUserId: fixture.userID)

        try onMessageQueue { [self] in
            fixture.validationResult = .nilValue
            XCTAssertEqual(writer.removeUserAttribute("Height", timestamp: nil).status, .success)
            XCTAssertNotNil(writer.deletedUserAttributes(forUserId: fixture.userID))

            fixture.validationResult = .valid
            XCTAssertEqual(writer.setUserAttribute("height", value: "190", timestamp: nil).status, .success)
        }

        XCTAssertEqual(stored()["height"] as? String, "190")
        XCTAssertNil(writer.deletedUserAttributes(forUserId: fixture.userID))
    }

    func testAFailedValidationRejectsWithoutWritingOrLogging() throws {
        fixture.validationResult = .keyTooLong

        try onMessageQueue { [self] in
            let outcome = writer.setUserAttribute("Height", value: "183", timestamp: nil)
            XCTAssertEqual(outcome.status, .invalidDataType)
        }

        XCTAssertTrue(stored().isEmpty)
        XCTAssertTrue(loggedChanges().isEmpty)
    }

    func testOptOutShortCircuitsBeforeReadingOrValidating() throws {
        fixture.optOutValue = true

        try onMessageQueue { [self] in
            let outcome = writer.setUserAttribute("Height", value: "183", timestamp: nil)
            XCTAssertEqual(outcome.status, .optOut)
            XCTAssertEqual(outcome.value as? String, "183")
        }

        XCTAssertTrue(stored().isEmpty)
        XCTAssertTrue(fixture.validated.isEmpty)
    }

    func testAnUnusableKeyReportsAMissingParameter() throws {
        try onMessageQueue { [self] in
            XCTAssertEqual(writer.setUserAttribute(nil, value: "183", timestamp: nil).status, .missingParam)
            // Objective-C callers can hand an NSNull through an NSString parameter.
            XCTAssertEqual(writer.setUserAttribute(NSNull(), value: "183", timestamp: nil).status, .missingParam)
            XCTAssertEqual(writer.setUserAttribute(NSNumber(value: 7), value: "183", timestamp: nil).status, .missingParam)
            XCTAssertEqual(writer.setUserTag(nil, timestamp: nil).status, .missingParam)
            XCTAssertEqual(writer.removeUserAttribute(nil, timestamp: nil).status, .missingParam)
            XCTAssertEqual(writer.setUserAttribute(nil, values: ["a"], timestamp: nil).status, .missingParam)
        }

        XCTAssertTrue(stored().isEmpty)
        XCTAssertTrue(fixture.validated.isEmpty)
    }

    func testAnUnacceptableScalarOrListIsRejectedBeforeTheChangeIsBuilt() throws {
        try onMessageQueue { [self] in
            XCTAssertEqual(writer.setUserAttribute("Height", value: "", timestamp: nil).status, .invalidDataType)
            XCTAssertEqual(writer.setUserAttribute("Height", value: Date(), timestamp: nil).status, .invalidDataType)
            XCTAssertEqual(writer.setUserAttribute("Sizes", values: [], timestamp: nil).status, .invalidDataType)
            XCTAssertEqual(writer.setUserAttribute("Sizes", values: nil, timestamp: nil).status, .invalidDataType)
        }

        XCTAssertTrue(fixture.validated.isEmpty)
    }

    func testAValueListIsStoredAsAnArray() throws {
        try onMessageQueue { [self] in
            XCTAssertEqual(writer.setUserAttribute("Sizes", values: ["S", "M"], timestamp: nil).status, .success)
        }

        XCTAssertEqual(stored()["Sizes"] as? [String], ["S", "M"])
    }

    func testIncrementAddsToTheStoredNumberAndReturnsTheTotal() throws {
        try onMessageQueue { [self] in
            _ = writer.setUserAttribute("Push ups", value: NSNumber(value: 10), timestamp: nil)
            let total = writer.incrementUserAttribute("Push ups", byValue: NSNumber(value: 5))
            XCTAssertEqual(total, NSNumber(value: 15))
        }

        XCTAssertEqual(stored()["Push ups"] as? NSNumber, NSNumber(value: 15))
    }

    func testIncrementStartsFromZeroForAnAbsentAttribute() throws {
        try onMessageQueue { [self] in
            XCTAssertEqual(writer.incrementUserAttribute("Push ups", byValue: NSNumber(value: 5)), NSNumber(value: 5))
        }

        XCTAssertEqual(stored()["Push ups"] as? NSNumber, NSNumber(value: 5))
    }

    func testIncrementRefusesANonNumericAttribute() throws {
        try onMessageQueue { [self] in
            _ = writer.setUserAttribute("Height", value: "183cm", timestamp: nil)
            XCTAssertNil(writer.incrementUserAttribute("Height", byValue: NSNumber(value: 5)))
        }

        XCTAssertEqual(stored()["Height"] as? String, "183cm")
    }

    func testIncrementRefusesATagBecauseNullIsNotANumber() throws {
        try onMessageQueue { [self] in
            _ = writer.setUserTag("Premium", timestamp: nil)
            XCTAssertNil(writer.incrementUserAttribute("Premium", byValue: NSNumber(value: 5)))
        }

        XCTAssertTrue(stored()["Premium"] is NSNull)
    }

    func testClearRemovesEveryStoredAttribute() throws {
        try onMessageQueue { [self] in
            _ = writer.setUserAttribute("Height", value: "183", timestamp: nil)
            writer.clearUserAttributes()
        }

        XCTAssertTrue(stored().isEmpty)
    }

    func testAValueListWithANonStringEntryReachesTheValidatorInsteadOfTrapping() throws {
        // The Objective-C signature's NSArray<NSString *> is not enforced; the validator is what
        // rejects a bad entry, so it has to be reached rather than tripped over at the bridge.
        fixture.validationResult = .invalidArrayEntry
        let mixed: [Any] = ["S", NSNumber(value: 7)]

        try onMessageQueue { [self] in
            let outcome = writer.setUserAttribute("Sizes", values: mixed, timestamp: nil)
            XCTAssertEqual(outcome.status, .invalidDataType)
            XCTAssertEqual((outcome.value as? [Any])?.count, 2)
        }

        XCTAssertEqual(fixture.validated.map(\.key), ["Sizes"])
        XCTAssertTrue(stored().isEmpty)
    }

    func testIncrementMatchesTheStoredKeyIgnoringCase() throws {
        try onMessageQueue { [self] in
            _ = writer.setUserAttribute("Push ups", value: NSNumber(value: 10), timestamp: nil)
            XCTAssertEqual(writer.incrementUserAttribute("PUSH UPS", byValue: NSNumber(value: 5)), NSNumber(value: 15))
        }

        XCTAssertEqual(stored().count, 1)
        XCTAssertEqual(stored()["Push ups"] as? NSNumber, NSNumber(value: 15))
    }

    func testIncrementStampsTheChangeMessageWithItsOwnClock() throws {
        fixture.attributeDependencies.now = { Date(timeIntervalSince1970: 500) }

        try onMessageQueue { [self] in
            _ = writer.incrementUserAttribute("Push ups", byValue: NSNumber(value: 5))
        }

        let change = try XCTUnwrap(fixture.persistence.savedMessages.last)
        XCTAssertEqual(change.messageType, "uac")
        XCTAssertEqual(change.timestamp, 500)
    }

    func testIncrementRefusesAnUnusableKeyOrValueWithoutWriting() throws {
        try onMessageQueue { [self] in
            XCTAssertNil(writer.incrementUserAttribute(NSNull(), byValue: NSNumber(value: 5)))
            XCTAssertNil(writer.incrementUserAttribute(nil, byValue: NSNumber(value: 5)))
            XCTAssertNil(writer.incrementUserAttribute("Push ups", byValue: "5"))
            XCTAssertNil(writer.incrementUserAttribute("Push ups", byValue: NSNull()))
        }

        XCTAssertTrue(stored().isEmpty)
        XCTAssertTrue(fixture.persistence.savedMessages.isEmpty)
    }

    func testTheNullSentinelComesFromTheInjectedValueNotAMirroredConstant() throws {
        // Set before the dependency bag is first built, so the writer is constructed with it.
        fixture.nullSentinel = "<absent>"

        try onMessageQueue { [self] in
            XCTAssertEqual(writer.setUserTag("Premium", timestamp: nil).status, .success)
        }

        let raw = fixture.defaults.mpObject(forKey: "ua", userId: fixture.userID) as? [String: Any]
        XCTAssertEqual(raw?["Premium"] as? String, "<absent>")
        XCTAssertTrue(stored()["Premium"] is NSNull)
    }
}
