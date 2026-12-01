@testable import mParticle_Adobe
import Foundation
import XCTest

extension URLSession: @retroactive SessionProtocol {
}

final class MPKitAdobeTests: XCTestCase {
    var session: SessionProtocolMock!

    override func setUp() {
        super.setUp()
        session = SessionProtocolMock()
    }

    func testKitCode() {
        let expectedKitCode: NSNumber = 124
        let actualKitCode = MPKitAdobe.kitCode()

        XCTAssertEqual(actualKitCode, expectedKitCode, "Kit code should be 124")
    }

    // MARK: - Malformed server configuration

    // A raise is an Objective-C exception Swift cannot catch, so a regression here fails the run
    // by terminating it rather than by a failed assertion.
    private let nonStringValues: [Any] = [42, true, [Any](), [String: Any]()]

    func testLaunchWithNonStringOrganizationIdReportsRequirementsNotMet() {
        for value in nonStringValues {
            let status = MPKitAdobe().didFinishLaunching(withConfiguration: ["organizationID": value])

            XCTAssertEqual(status.returnCode, .requirementsNotMet,
                           "organizationID of \(type(of: value)) should not start the kit")
        }
    }

    func testLaunchWithNonStringAudienceManagerServerIgnoresTheValue() {
        for value in nonStringValues {
            let kit = MPKitAdobe()
            let status = kit.didFinishLaunching(withConfiguration: ["organizationID": "organizationId",
                                                                    "audienceManagerServer": value])
            // The launch also schedules a request on the main queue; route it to the mock.
            let session = SessionProtocolMock()
            kit.setValue(MPIAdobe(session: session)!, forKey: "adobe")

            XCTAssertEqual(status.returnCode, .success)
            XCTAssertNil(kit.value(forKey: "audienceManagerServer"),
                         "audienceManagerServer of \(type(of: value)) should be ignored")

            kit.perform(Selector(("sendNetworkRequest")))

            XCTAssertTrue(session.dataTaskCalled)
        }
    }

    func testSendRequestEncodeAllParametersIntoURL() {
        let sut = MPIAdobe(session: session)!
        sut.sendRequest(
            withMarketingCloudId: "marketingCloudId",
            advertiserId: "advertiserId",
            pushToken: "pushToken",
            organizationId: "organizationId",
            userIdentities: [
                NSNumber(value: MPUserIdentity.other.rawValue): "1",
                NSNumber(value: MPUserIdentity.customerId.rawValue): "2",
                NSNumber(value: MPUserIdentity.facebook.rawValue): "3",
                NSNumber(value: MPUserIdentity.twitter.rawValue): "4",
                NSNumber(value: MPUserIdentity.google.rawValue): "5",
                NSNumber(value: MPUserIdentity.microsoft.rawValue): "6",
                NSNumber(value: MPUserIdentity.yahoo.rawValue): "7",
                NSNumber(value: MPUserIdentity.email.rawValue): "8",
                NSNumber(value: MPUserIdentity.alias.rawValue): "9",
                NSNumber(value: MPUserIdentity.facebookCustomAudienceId.rawValue): "10",
                NSNumber(value: MPUserIdentity.other5.rawValue): "11"
            ],
            audienceManagerServer: "audienceManagerServer"
        ) { _, _, _, _ in }

        let expected =
            "https://audienceManagerServer/id?d_mid=marketingCloudId&d_cid=20915%2501advertiserId&d_cid=20920%2501pushToken&d_cid_ic=google%25015&d_cid_ic=facebook%25013&d_cid_ic=customerid%25012&d_cid_ic=twitter%25014&d_cid_ic=alias%25019&d_cid_ic=microsoft%25016&d_cid_ic=email%25018&d_cid_ic=yahoo%25017&d_cid_ic=other%25011&d_cid_ic=facebookcustomaudienceid%250110&d_orgid=organizationId&d_ptfm=ios&d_ver=2"

        guard
            let actualURL = session.dataTaskRequestParam?.url,
            let expectedURL = URL(string: expected),
            let actualComponents = URLComponents(url: actualURL, resolvingAgainstBaseURL: false),
            let expectedComponents = URLComponents(url: expectedURL, resolvingAgainstBaseURL: false)
        else {
            XCTFail("URLs could not be parsed")
            return
        }

        XCTAssertEqual(actualComponents.scheme, expectedComponents.scheme)
        XCTAssertEqual(actualComponents.host, expectedComponents.host)
        XCTAssertEqual(actualComponents.path, expectedComponents.path)

        let actualItems = Set(actualComponents.queryItems ?? [])
        let expectedItems = Set(expectedComponents.queryItems ?? [])

        XCTAssertEqual(actualItems, expectedItems)
    }

    // MARK: - Audience Manager host

    func testSendRequestUsesAConfiguredHostname() {
        XCTAssertEqual(requestedURL(forAudienceManagerServer: "partner.demdex.net")?.host, "partner.demdex.net")
    }

    func testSendRequestIgnoresAnAudienceManagerServerThatIsNotAHostname() {
        let values = ["other.example/x?", "dpm.demdex.net@other.example", "other.example:8443", "other.example#",
                      "https://other.example", "partner.demdex.net/", " partner.demdex.net", "oth%65r.example",
                      "ex\u{E4}mple.com"]
        for value in values {
            let url = requestedURL(forAudienceManagerServer: value)

            XCTAssertEqual(url?.host, "dpm.demdex.net", "\(value) should fall back to the default host")
            XCTAssertEqual(url?.path, "/id", "\(value) should not change the path")
        }
    }

    // A configured server must not outlive the request it was passed to.
    func testSendRequestDoesNotReuseAnEarlierAudienceManagerServer() {
        _ = requestedURL(forAudienceManagerServer: "partner.demdex.net")

        XCTAssertEqual(requestedURL(forAudienceManagerServer: "")?.host, "dpm.demdex.net")
    }

    func testCompletionCallback_success() throws {
        let sut = MPIAdobe(session: session)!
        sut.sendRequest(
            withMarketingCloudId: "",
            advertiserId: "",
            pushToken: "",
            organizationId: "",
            userIdentities: [:],
            audienceManagerServer: ""
        ) { marketingCloudId, locationHint, blob, error in
            XCTAssertNil(error)
            XCTAssertEqual(marketingCloudId, "mock_mid")
            XCTAssertEqual(locationHint, "mock_region")
            XCTAssertEqual(blob, "mock_blob")
        }

        let json: [String: Any] = [
            "d_mid": "mock_mid",
            "d_blob": "mock_blob",
            "dcs_region": "mock_region"
        ]

        let data = try JSONSerialization.data(withJSONObject: json, options: [])

        session.dataTaskCompletionHandlerParam?(data, URLResponse(), nil)
    }

    func testCompletionCallback_success_empty_json() throws {
        let sut = MPIAdobe(session: session)!
        sut.sendRequest(
            withMarketingCloudId: "",
            advertiserId: "",
            pushToken: "",
            organizationId: "",
            userIdentities: [:],
            audienceManagerServer: ""
        ) { marketingCloudId, locationHint, blob, error in
            XCTAssertNil(error)
            XCTAssertNil(marketingCloudId)
            XCTAssertNil(locationHint)
            XCTAssertNil(blob)
        }

        let json: [String: Any] = [:]

        let data = try JSONSerialization.data(withJSONObject: json, options: [])

        session.dataTaskCompletionHandlerParam?(data, URLResponse(), nil)
    }

    func testCompletionCallback_success_parametersNotStrings() throws {
        let sut = MPIAdobe(session: session)!
        sut.sendRequest(
            withMarketingCloudId: "",
            advertiserId: "",
            pushToken: "",
            organizationId: "",
            userIdentities: [:],
            audienceManagerServer: ""
        ) { marketingCloudId, locationHint, blob, error in
            XCTAssertNil(error)
            XCTAssertNil(marketingCloudId)
            XCTAssertNil(locationHint)
            XCTAssertNil(blob)
        }

        let json: [String: Any] = [
            "d_mid": 1,
            "d_blob": 2,
            "dcs_region": 3
        ]

        let data = try JSONSerialization.data(withJSONObject: json, options: [])
        session.dataTaskCompletionHandlerParam?(data, URLResponse(), nil)
    }

    func testCompletionCallback_success_errorFromBackend() throws {
        let sut = MPIAdobe(session: session)!
        sut.sendRequest(
            withMarketingCloudId: "",
            advertiserId: "",
            pushToken: "",
            organizationId: "",
            userIdentities: [:],
            audienceManagerServer: ""
        ) { marketingCloudId, locationHint, blob, error in
            XCTAssertNil(marketingCloudId)
            XCTAssertNil(locationHint)
            XCTAssertNil(blob)
            XCTAssertNotNil(error)
        }

        let json: [String: Any] = [
            "error_msg": [
                "some_key": "Invalid request parameters"
            ]
        ]

        let data = try JSONSerialization.data(withJSONObject: json, options: [])
        session.dataTaskCompletionHandlerParam?(data, URLResponse(), nil)
    }

    func testCompletionCallback_success_errorErrorMsgContains_shouldNotCrash() throws {
        let sut = MPIAdobe(session: session)!
        sut.sendRequest(
            withMarketingCloudId: "",
            advertiserId: "",
            pushToken: "",
            organizationId: "",
            userIdentities: [:],
            audienceManagerServer: ""
        ) { marketingCloudId, locationHint, blob, error in
            XCTAssertNil(marketingCloudId)
            XCTAssertNil(locationHint)
            XCTAssertNil(blob)
            XCTAssertNotNil(error)
        }

        let json: [String: Any] = [
            "error_msg": "Invalid request parameters"
        ]

        let data = try JSONSerialization.data(withJSONObject: json, options: [])
        session.dataTaskCompletionHandlerParam?(data, URLResponse(), nil)
    }

    /// A failed request's error carries the request URL, whose query holds the user's identities,
    /// so the kit's error description names the inner error by its domain and code alone.
    func testCompletionCallback_requestFailed_descriptionOmitsTheRequestURL() throws {
        let sut = MPIAdobe(session: session)!
        var completionError: NSError?
        sut.sendRequest(
            withMarketingCloudId: "marketingCloudId",
            advertiserId: "",
            pushToken: "",
            organizationId: "organizationId",
            userIdentities: [NSNumber(value: MPUserIdentity.email.rawValue): "user@example.com"],
            audienceManagerServer: ""
        ) { _, _, _, error in
            completionError = error as NSError?
        }

        let requestURL = try XCTUnwrap(session.dataTaskRequestParam?.url)
        XCTAssertTrue(requestURL.absoluteString.contains("example.com"), "The fixture must put the identity in the URL")
        let transportError = NSError(domain: NSURLErrorDomain,
                                     code: NSURLErrorNotConnectedToInternet,
                                     userInfo: [NSURLErrorFailingURLErrorKey: requestURL,
                                                NSURLErrorFailingURLStringErrorKey: requestURL.absoluteString])
        session.dataTaskCompletionHandlerParam?(nil, nil, transportError)

        let error = try XCTUnwrap(completionError)
        let adobeError = try XCTUnwrap(error.userInfo[MPIAdobeErrorKey] as? MPIAdobeError)
        XCTAssertEqual(adobeError.code, .clientFailedRequestError)
        XCTAssertEqual(adobeError.innerError as NSError?, transportError, "Callers still get the inner error")
        for description in [adobeError.description, error.description] {
            XCTAssertFalse(description.contains("example.com"))
            XCTAssertFalse(description.contains("d_cid_ic"))
            XCTAssertTrue(description.contains(NSURLErrorDomain))
        }
    }

    func testCompletionCallback_topLevelEmptyArray_reportsSerializationError() throws {
        assertSerializationError(forTopLevelJSONObject: [])
    }

    func testCompletionCallback_topLevelPopulatedArray_reportsSerializationError() throws {
        assertSerializationError(forTopLevelJSONObject: [1, 2])
    }

    func testCompletionCallback_invalidJSON_reportsSerializationError() {
        assertSerializationError(forResponseData: Data("not json".utf8))
    }

    /// The completion runs on a queue NSURLSession owns, where nothing catches an Objective-C
    /// exception, so a response whose top-level value is not an object has to be reported rather
    /// than messaged. The mock invokes the completion synchronously, so a regression terminates
    /// the test runner instead of failing this assertion.
    private func assertSerializationError(forTopLevelJSONObject object: Any,
                                          line: UInt = #line) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: []) else {
            XCTFail("Could not encode the response body", line: line)
            return
        }
        assertSerializationError(forResponseData: data, line: line)
    }

    private func assertSerializationError(forResponseData data: Data,
                                          line: UInt = #line) {
        let sut = MPIAdobe(session: session)!
        var completionCalled = false
        var completionError: NSError?

        sut.sendRequest(
            withMarketingCloudId: "",
            advertiserId: "",
            pushToken: "",
            organizationId: "",
            userIdentities: [:],
            audienceManagerServer: ""
        ) { marketingCloudId, locationHint, blob, error in
            completionCalled = true
            completionError = error as NSError?
            XCTAssertNil(marketingCloudId, line: line)
            XCTAssertNil(locationHint, line: line)
            XCTAssertNil(blob, line: line)
        }

        session.dataTaskCompletionHandlerParam?(data, URLResponse(), nil)

        XCTAssertTrue(completionCalled, "The completion must be invoked", line: line)
        let adobeError = completionError?.userInfo[MPIAdobeErrorKey] as? MPIAdobeError
        XCTAssertEqual(adobeError?.code, .clientSerializationError, line: line)
    }

    func testPersistedMarketingCloudIdReadsOnlyAString() {
        // The user-defaults key is shared with the Adobe SDK and reachable by the app, so a value of
        // another type used to reach the string messages the kit sends the result.
        let key = "ADBMOBILE_PERSISTED_MID"
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: key)
        defer {
            if let previous {
                defaults.set(previous, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        let sut = MPIAdobe(session: session)!

        defaults.set("mid-123", forKey: key)
        XCTAssertEqual(sut.marketingCloudIdFromUserDefaults(), "mid-123")

        for value: Any in [42, true, ["mid"], ["mid": "123"]] {
            defaults.set(value, forKey: key)
            XCTAssertNil(sut.marketingCloudIdFromUserDefaults(),
                         "a value of \(type(of: value)) should read as absent")
        }

        defaults.removeObject(forKey: key)
        XCTAssertNil(sut.marketingCloudIdFromUserDefaults())
    }

    private func requestedURL(forAudienceManagerServer server: String) -> URLComponents? {
        let sut = MPIAdobe(session: session)!
        sut.sendRequest(withMarketingCloudId: "", advertiserId: "", pushToken: "", organizationId: "",
                        userIdentities: [:], audienceManagerServer: server) { _, _, _, _ in }
        return session.dataTaskRequestParam?.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
    }
}
