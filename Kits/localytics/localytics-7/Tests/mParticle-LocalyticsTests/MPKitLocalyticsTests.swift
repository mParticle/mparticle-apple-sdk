import XCTest
@testable import mParticle_Localytics

final class MPKitLocalyticsTests: XCTestCase {

    func testKitCode() {
        let expectedKitCode: NSNumber = 84
        let actualKitCode = MPKitLocalytics.kitCode()

        XCTAssertEqual(actualKitCode, expectedKitCode, "Kit code should be 84")
    }

    // MARK: - Logout

    // Every identifier name the kit writes with setValue:forIdentifier:. The kit sends the customer id
    // and the email to their own setters, so "CustomerId" and "Email" are not in this set.
    private let kitIdentifierNames: Set<String> = [
        "Other", "Facebook", "Twitter", "Google", "Microsoft", "Yahoo", "Alias", "FacebookCustomAudienceId",
        "Other2", "Other3", "Other4", "Other5", "Other6", "Other7", "Other8", "Other9", "Other10",
        "MobileNumber", "PhoneNumber2", "PhoneNumber3"
    ]

    private let logoutSelector = #selector(MPKitProtocol.onLogoutComplete(_:request:))
    private let loginSelector = #selector(MPKitProtocol.onLoginComplete(_:request:))
    private let identifySelector = #selector(MPKitProtocol.onIdentifyComplete(_:request:))

    func testLogoutClearsTheCustomerIdTheEmailTheKitIdentifiersAndProfileFields() {
        let kit = LocalyticsRecordingKit()
        guard kit.responds(to: logoutSelector) else {
            return XCTFail("The kit should handle logout")
        }
        kit.setValue(NSMutableDictionary(dictionary: ["tier": NSNumber(value: 0), "plan": NSNumber(value: 3)]),
                     forKey: "customDimensions")

        let status = kit.onLogoutComplete(FilteredUserStub(userId: 1), request: FilteredMPIdentityApiRequest())

        XCTAssertEqual(status.returnCode, .success)
        XCTAssertEqual(Array(kit.calls.prefix(2)), [.customerId(nil), .email(nil)])
        let identifierClears = kit.calls.dropFirst(2).prefix(kitIdentifierNames.count)
        XCTAssertEqual(identifierClears.count, kitIdentifierNames.count)
        XCTAssertEqual(Set(identifierClears), Set(kitIdentifierNames.map { LocalyticsRecordingKit.Call.identifier(nil, $0) }),
                       "Logout should clear every identifier the kit sets, and only those")
        let profileClears = Array(kit.calls.dropFirst(2 + kitIdentifierNames.count))
        XCTAssertEqual(profileClears, [
            .firstName(nil),
            .lastName(nil),
            .customDimension(nil, 0),
            .customDimension(nil, 3)
        ])
    }

    func testLogoutAppliesTheNextUsersIdentitiesAndAttributesAfterTheClear() {
        let kit = LocalyticsRecordingKit()
        guard kit.responds(to: logoutSelector) else {
            return XCTFail("The kit should handle logout")
        }
        kit.setValue(NSMutableDictionary(dictionary: ["tier": NSNumber(value: 2)]), forKey: "customDimensions")
        let nextUser = FilteredUserStub(
            userId: 2,
            userIdentities: [
                NSNumber(value: MPUserIdentity.customerId.rawValue): "example-user-id",
                NSNumber(value: MPUserIdentity.email.rawValue): "user@example.com",
                NSNumber(value: MPUserIdentity.other.rawValue): "example-other-id",
                // The first device identity key. The core never forwards device identities to
                // setUserIdentity:identityType:, so logout skips it too.
                NSNumber(value: MPUserIdentity.phoneNumber3.rawValue + 1): "test-device-id"
            ],
            userAttributes: [
                mParticleUserAttributeFirstName: "Ada",
                mParticleUserAttributeLastName: "Lovelace",
                "tier": "gold"
            ]
        )

        _ = kit.onLogoutComplete(nextUser, request: FilteredMPIdentityApiRequest())

        let clearCount = 2 + kitIdentifierNames.count + 2 + 1
        XCTAssertTrue(kit.calls.prefix(clearCount).allSatisfy { $0.value == nil }, "The clear should come first")
        let applied = kit.calls.dropFirst(clearCount)
        XCTAssertEqual(applied.count, 6)
        XCTAssertTrue(applied.contains(.customerId("example-user-id")))
        XCTAssertTrue(applied.contains(.email("user@example.com")))
        XCTAssertTrue(applied.contains(.identifier("example-other-id", "Other")))
        XCTAssertTrue(applied.contains(.firstName("Ada")))
        XCTAssertTrue(applied.contains(.lastName("Lovelace")))
        XCTAssertTrue(applied.contains(.customDimension("gold", 2)))
    }

    func testLoginAndIdentifyResetStateOnlyWhenUserChanges() {
        let kit = LocalyticsRecordingKit()
        guard kit.responds(to: loginSelector), kit.responds(to: identifySelector) else {
            return XCTFail("The kit should handle login and identify")
        }
        kit.setValue(NSMutableDictionary(dictionary: ["plan": NSNumber(value: 1)]), forKey: "customDimensions")

        let firstUser = FilteredUserStub(
            userId: 10,
            userIdentities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "user-10"],
            userAttributes: [mParticleUserAttributeFirstName: "First", "plan": "basic"]
        )
        XCTAssertEqual(kit.onIdentifyComplete(firstUser, request: FilteredMPIdentityApiRequest()).returnCode, .success)
        XCTAssertTrue(kit.calls.contains(.customerId(nil)))
        XCTAssertTrue(kit.calls.contains(.customerId("user-10")))
        XCTAssertTrue(kit.calls.contains(.firstName("First")))
        XCTAssertTrue(kit.calls.contains(.customDimension("basic", 1)))

        // Repeating login or identify for the same user should not wipe state again.
        kit.resetCalls()
        XCTAssertEqual(kit.onLoginComplete(firstUser, request: FilteredMPIdentityApiRequest()).returnCode, .success)
        XCTAssertEqual(kit.onIdentifyComplete(firstUser, request: FilteredMPIdentityApiRequest()).returnCode, .success)
        XCTAssertTrue(kit.calls.isEmpty)

        // Switching to a different user without a logout clears the previous user and applies the new one.
        let secondUser = FilteredUserStub(
            userId: 20,
            userIdentities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "user-20"],
            userAttributes: [mParticleUserAttributeLastName: "Second"]
        )
        XCTAssertEqual(kit.onLoginComplete(secondUser, request: FilteredMPIdentityApiRequest()).returnCode, .success)
        let clearCount = 2 + kitIdentifierNames.count + 2 + 1
        XCTAssertTrue(kit.calls.prefix(clearCount).allSatisfy { $0.value == nil })
        let applied = kit.calls.dropFirst(clearCount)
        XCTAssertEqual(Set(applied), [.customerId("user-20"), .lastName("Second")])

        // Switching to a third user via identify also clears the previous user and applies the new one.
        kit.resetCalls()
        let thirdUser = FilteredUserStub(
            userId: 30,
            userIdentities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "user-30"],
            userAttributes: [mParticleUserAttributeFirstName: "Third"]
        )
        XCTAssertEqual(kit.onIdentifyComplete(thirdUser, request: FilteredMPIdentityApiRequest()).returnCode, .success)
        XCTAssertTrue(kit.calls.prefix(clearCount).allSatisfy { $0.value == nil })
        let thirdApplied = kit.calls.dropFirst(clearCount)
        XCTAssertEqual(Set(thirdApplied), [.customerId("user-30"), .firstName("Third")])
    }

    func testLoginAndIdentifyIgnoreCallbacksForANonCurrentUser() {
        let kit = LocalyticsRecordingKit()
        kit.currentUserId = NSNumber(value: 99)
        let staleUser = FilteredUserStub(
            userId: 10,
            userIdentities: [NSNumber(value: MPUserIdentity.customerId.rawValue): "user-10"]
        )

        XCTAssertEqual(kit.onLoginComplete(staleUser, request: FilteredMPIdentityApiRequest()).returnCode, .success)
        XCTAssertEqual(kit.onIdentifyComplete(staleUser, request: FilteredMPIdentityApiRequest()).returnCode, .success)
        XCTAssertTrue(kit.calls.isEmpty)
    }

    func testSetUserIdentityWritesThroughTheKitsOwnMethods() {
        let kit = LocalyticsRecordingKit()
        // Without the private write methods these calls would reach the Localytics SDK, which is not started.
        guard MPKitLocalytics.instancesRespond(to: NSSelectorFromString("setLocalyticsCustomerId:")) else {
            return XCTFail("The kit should route its Localytics identity writes through its own methods")
        }

        XCTAssertEqual(kit.setUserIdentity("example-user-id", identityType: .customerId).returnCode, .success)
        XCTAssertEqual(kit.setUserIdentity("user@example.com", identityType: .email).returnCode, .success)
        XCTAssertEqual(kit.setUserIdentity("example-facebook-id", identityType: .facebook).returnCode, .success)

        XCTAssertEqual(kit.calls, [
            .customerId("example-user-id"),
            .email("user@example.com"),
            .identifier("example-facebook-id", "Facebook")
        ])
    }
}

// Replaces the kit's private Localytics identity writes through Objective-C dispatch, so tests can
// read what the kit asks of Localytics without starting the Localytics SDK.
private final class LocalyticsRecordingKit: MPKitLocalytics {
    enum Call: Hashable {
        case customerId(String?)
        case email(String?)
        case identifier(String?, String)
        case firstName(String?)
        case lastName(String?)
        case customDimension(String?, UInt)

        var value: String? {
            switch self {
            case let .customerId(value),
                 let .email(value),
                 let .identifier(value, _),
                 let .firstName(value),
                 let .lastName(value),
                 let .customDimension(value, _):
                return value
            }
        }
    }

    private(set) var calls: [Call] = []
    var currentUserId: NSNumber?

    func resetCalls() {
        calls.removeAll()
    }

    @objc(currentMParticleUserId)
    func currentMParticleUserId() -> NSNumber? {
        currentUserId
    }

    @objc(setLocalyticsCustomerId:)
    func setLocalyticsCustomerId(_ customerId: String?) {
        calls.append(.customerId(customerId))
    }

    @objc(setLocalyticsCustomerEmail:)
    func setLocalyticsCustomerEmail(_ email: String?) {
        calls.append(.email(email))
    }

    @objc(setLocalyticsValue:forIdentifier:)
    func setLocalyticsValue(_ value: String?, forIdentifier identifier: String) {
        calls.append(.identifier(value, identifier))
    }

    @objc(setLocalyticsCustomerFirstName:)
    func setLocalyticsCustomerFirstName(_ firstName: String?) {
        calls.append(.firstName(firstName))
    }

    @objc(setLocalyticsCustomerLastName:)
    func setLocalyticsCustomerLastName(_ lastName: String?) {
        calls.append(.lastName(lastName))
    }

    @objc(setLocalyticsValue:forCustomDimension:)
    func setLocalyticsValue(_ value: String?, forCustomDimension dimension: UInt) {
        calls.append(.customDimension(value, dimension))
    }
}

private final class FilteredUserStub: FilteredMParticleUser {
    private let stubUserId: NSNumber
    private let stubIdentities: [NSNumber: String]
    private let stubAttributes: [String: Any]

    init(
        userId: NSNumber = 0,
        userIdentities: [NSNumber: String] = [:],
        userAttributes: [String: Any] = [:]
    ) {
        stubUserId = userId
        stubIdentities = userIdentities
        stubAttributes = userAttributes
        super.init()
    }

    override var userId: NSNumber { stubUserId }
    override var userIdentities: [NSNumber: String] { stubIdentities }
    override var userAttributes: [String: Any] { stubAttributes }
}
