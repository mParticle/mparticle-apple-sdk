import CommonCrypto
import Security
import XCTest
@testable import mParticle_Apple_SDK_Swift

final class MPConnectorSwiftTests: XCTestCase {
    override func tearDown() {
        MPConnectorURLProtocolStub.requestHandler = nil
        super.tearDown()
    }

    // Guards against an accidental change to the pinned certificate set: fails if the
    // GoDaddy TLS Root CA - R1 certificate is ever dropped or replaced by a different one,
    // by checking the fingerprint against GoDaddy's published SHA-256 value rather than just
    // asserting a certificate is present.
    func testDefaultPinnedCertificatesContainGoDaddyTLSRootR1() {
        let expectedFingerprint = "25CF3DA8E9B97ADDBF92543C2B82527C8A4E2CFF2062A6483040D4B64ACE719F"

        let containsCertificate = MPPinnedCertificates.values.contains { encodedCertificate in
            guard let certificateData = Data(base64Encoded: encodedCertificate) else {
                XCTFail("Pinned certificate is not valid base64")
                return false
            }
            return Self.sha256Fingerprint(for: certificateData) == expectedFingerprint
        }

        XCTAssertTrue(containsCertificate)
    }

    private static func sha256Fingerprint(for data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { bytes in
            _ = CC_SHA256(bytes.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    func testPreservesObjectiveCRuntimeContracts() {
        let connector: MPConnectorProtocol = MPConnector()
        let response: MPConnectorResponseProtocol = MPConnectorResponse()

        XCTAssertTrue(connector is MPConnector)
        XCTAssertTrue(response is MPConnectorResponse)
        XCTAssertEqual(NSStringFromClass(MPConnector.self), "MPConnector")
        XCTAssertEqual(NSStringFromClass(MPConnectorResponse.self), "MPConnectorResponse")
    }

    func testResponseStartsEmpty() {
        let response = MPConnectorResponse()

        XCTAssertNil(response.data)
        XCTAssertNil(response.error)
        XCTAssertEqual(response.downloadTime, 0)
        XCTAssertNil(response.httpResponse)
    }

    func testBuildsRequestWithProvidedContext() throws {
        var requestedKinds: [MPURLRequestKind] = []
        let configuration = makeConfiguration { kind in
            requestedKinds.append(kind)
            return Self.requestContext()
        }
        let connector = MPConnector(configuration: configuration)
        let outgoingURL = try XCTUnwrap(URL(string: "https://example.com/config"))
        let canonicalURL = try XCTUnwrap(URL(string: "https://config2.mparticle.com/v4/key/config"))
        let url = try XCTUnwrap(MPURL(url: outgoingURL, defaultURL: canonicalURL))

        let request = connector.urlRequest(
            for: url,
            message: nil,
            httpMethod: "GET",
            postData: nil,
            secret: nil
        )

        XCTAssertEqual(request?.url, outgoingURL)
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(requestedKinds, [.config])
    }

    func testCreatesEphemeralSessionWithLegacyTimeouts() throws {
        let connector = MPConnector(configuration: makeConfiguration())

        let session = try XCTUnwrap(connector.urlSession)

        XCTAssertEqual(session.configuration.timeoutIntervalForRequest, 30)
        XCTAssertEqual(session.configuration.timeoutIntervalForResource, 30)
        XCTAssertNotNil(session.sessionDescription)
        session.invalidateAndCancel()
    }

    func testChallengeDispositionAcceptsOnlyAPassingTrustEvaluation() {
        XCTAssertEqual(
            MPConnector.challengeDisposition(trustChallenge: true, shouldDisablePinning: false),
            .useCredential
        )
        XCTAssertEqual(
            MPConnector.challengeDisposition(trustChallenge: true, shouldDisablePinning: true),
            .useCredential
        )
    }

    func testChallengeDispositionDefersToSystemTrustWhenPinningIsDisabled() {
        XCTAssertEqual(
            MPConnector.challengeDisposition(trustChallenge: false, shouldDisablePinning: true),
            .performDefaultHandling
        )
    }

    func testChallengeDispositionRejectsAFailedTrustEvaluationWhenPinningIsEnabled() {
        XCTAssertEqual(
            MPConnector.challengeDisposition(trustChallenge: false, shouldDisablePinning: false),
            .cancelAuthenticationChallenge
        )
    }

    func testPinsAChallengeFromAHostTheOptionsNeverNamed() throws {
        XCTAssertEqual(
            try serverTrustChallengeDisposition(host: "unlisted.example.com", pinningDisabled: false),
            .cancelAuthenticationChallenge
        )
    }

    func testDefersAChallengeFromAHostTheOptionsNeverNamedToSystemTrustWhenPinningIsDisabled() throws {
        XCTAssertEqual(
            try serverTrustChallengeDisposition(host: "unlisted.example.com", pinningDisabled: true),
            .performDefaultHandling
        )
    }

    func testBundledCertificatesAreValidBase64() {
        let certificates = MPConnector.defaultPinnedCertificates()

        XCTAssertEqual(certificates.count, 5)
        XCTAssertTrue(certificates.allSatisfy { Data(base64Encoded: $0) != nil })
    }

    func testBundledCertificatesAreSelfSignedRoots() throws {
        for encodedCertificate in MPConnector.defaultPinnedCertificates() {
            let certificateData = try XCTUnwrap(Data(base64Encoded: encodedCertificate))
            let certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, certificateData as CFData))
            let summary = SecCertificateCopySubjectSummary(certificate) as String? ?? ""
            let subject = try XCTUnwrap(SecCertificateCopyNormalizedSubjectSequence(certificate) as Data?)
            let issuer = try XCTUnwrap(SecCertificateCopyNormalizedIssuerSequence(certificate) as Data?)
            XCTAssertEqual(subject, issuer, summary)
            XCTAssertTrue(
                try Self.verifySelfSignature(of: certificate, derData: certificateData),
                "Certificate is not self-signed by its own public key: \(summary)"
            )
        }
    }

    func testSelfSignatureVerificationRejectsMismatchedSignature() throws {
        let certificateData = try XCTUnwrap(Data(base64Encoded: MPConnector.defaultPinnedCertificates()[0]))
        var tamperedData = certificateData
        // Flip the last byte of the signature BIT STRING while keeping subject, issuer, and key intact,
        // matching a rollover certificate signed by a different key under the same subject/issuer DN.
        tamperedData[tamperedData.count - 1] ^= 0xFF
        let tamperedCertificate = try XCTUnwrap(SecCertificateCreateWithData(nil, tamperedData as CFData))
        let subject = try XCTUnwrap(SecCertificateCopyNormalizedSubjectSequence(tamperedCertificate) as Data?)
        let issuer = try XCTUnwrap(SecCertificateCopyNormalizedIssuerSequence(tamperedCertificate) as Data?)
        XCTAssertEqual(subject, issuer)
        XCTAssertFalse(try Self.verifySelfSignature(of: tamperedCertificate, derData: tamperedData))
    }

    private static func verifySelfSignature(of certificate: SecCertificate, derData: Data) throws -> Bool {
        let bytes = [UInt8](derData)
        let outer = try readDERTLV(in: bytes, at: 0)
        guard outer.tag == 0x30, outer.valueEnd == bytes.count else {
            return false
        }

        let tbs = try readDERTLV(in: bytes, at: outer.valueStart)
        let algorithmSeq = try readDERTLV(in: bytes, at: tbs.valueEnd)
        let signatureBitString = try readDERTLV(in: bytes, at: algorithmSeq.valueEnd)
        guard algorithmSeq.tag == 0x30,
              signatureBitString.tag == 0x03,
              signatureBitString.valueStart < signatureBitString.valueEnd,
              bytes[signatureBitString.valueStart] == 0x00,
              signatureBitString.valueEnd == outer.valueEnd
        else {
            return false
        }

        let oid = try readDERTLV(in: bytes, at: algorithmSeq.valueStart)
        guard oid.tag == 0x06,
              let algorithm = signatureAlgorithm(forOID: Array(bytes[oid.valueStart..<oid.valueEnd])),
              let publicKey = SecCertificateCopyKey(certificate)
        else {
            return false
        }

        let tbsData = Data(bytes[outer.valueStart..<tbs.valueEnd])
        let signatureData = Data(bytes[(signatureBitString.valueStart + 1)..<signatureBitString.valueEnd])
        return SecKeyVerifySignature(
            publicKey,
            algorithm,
            tbsData as CFData,
            signatureData as CFData,
            nil
        )
    }

    private struct DERTLV {
        let tag: UInt8
        let valueStart: Int
        let valueEnd: Int
    }

    private static func readDERTLV(
        in bytes: [UInt8],
        at offset: Int
    ) throws -> DERTLV {
        guard offset + 2 <= bytes.count else {
            throw NSError(domain: "MPConnectorSwiftTests", code: 1)
        }
        let tag = bytes[offset]
        let lengthByte = bytes[offset + 1]
        var cursor = offset + 2
        let length: Int
        if lengthByte < 0x80 {
            length = Int(lengthByte)
        } else {
            let numBytes = Int(lengthByte & 0x7F)
            guard numBytes > 0, numBytes <= 4, cursor + numBytes <= bytes.count else {
                throw NSError(domain: "MPConnectorSwiftTests", code: 2)
            }
            var decoded = 0
            for index in 0..<numBytes {
                decoded = (decoded << 8) | Int(bytes[cursor + index])
            }
            cursor += numBytes
            length = decoded
        }
        guard length >= 0, length <= bytes.count - cursor else {
            throw NSError(domain: "MPConnectorSwiftTests", code: 3)
        }
        return DERTLV(tag: tag, valueStart: cursor, valueEnd: cursor + length)
    }

    private static func signatureAlgorithm(forOID oid: [UInt8]) -> SecKeyAlgorithm? {
        switch oid {
        case [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x05]:
            return .rsaSignatureMessagePKCS1v15SHA1
        case [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0B]:
            return .rsaSignatureMessagePKCS1v15SHA256
        case [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0C]:
            return .rsaSignatureMessagePKCS1v15SHA384
        case [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0D]:
            return .rsaSignatureMessagePKCS1v15SHA512
        case [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x02]:
            return .ecdsaSignatureMessageX962SHA256
        case [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x03]:
            return .ecdsaSignatureMessageX962SHA384
        case [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x04]:
            return .ecdsaSignatureMessageX962SHA512
        default:
            return nil
        }
    }

    func testInitialBufferCapacityIsCappedAndIgnoresUnknownOrNonPositiveLengths() {
        // The declared length is the server's claim; it used to size the buffer as declared.
        XCTAssertNil(MPConnector.initialBufferCapacity(forDeclaredLength: NSURLSessionTransferSizeUnknown))
        XCTAssertNil(MPConnector.initialBufferCapacity(forDeclaredLength: 0))
        XCTAssertNil(MPConnector.initialBufferCapacity(forDeclaredLength: -5))
        XCTAssertEqual(MPConnector.initialBufferCapacity(forDeclaredLength: 10), 10)
        XCTAssertEqual(
            MPConnector.initialBufferCapacity(forDeclaredLength: MPConnector.maximumInitialBufferCapacity),
            Int(MPConnector.maximumInitialBufferCapacity)
        )
        XCTAssertEqual(
            MPConnector.initialBufferCapacity(forDeclaredLength: 1 << 40),
            Int(MPConnector.maximumInitialBufferCapacity)
        )
        XCTAssertEqual(
            MPConnector.initialBufferCapacity(forDeclaredLength: Int64.max),
            Int(MPConnector.maximumInitialBufferCapacity)
        )
    }

    func testPerformsRequestAndReturnsResponseData() throws {
        let expectedData = Data("response".utf8)
        MPConnectorURLProtocolStub.requestHandler = { request in
            let response = try XCTUnwrap(
                HTTPURLResponse(
                    url: request.url ?? URL(fileURLWithPath: "/"),
                    statusCode: HTTPStatusCode.success.rawValue,
                    httpVersion: nil,
                    headerFields: ["Content-Length": "\(expectedData.count)"]
                )
            )
            return (response, expectedData)
        }
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [MPConnectorURLProtocolStub.self]
        let connector = MPConnector(
            configuration: makeConfiguration(),
            sessionConfiguration: sessionConfiguration
        )
        let endpoint = try XCTUnwrap(URL(string: "https://example.com/config"))
        let url = try XCTUnwrap(MPURL(url: endpoint, defaultURL: endpoint))

        let response = connector.responseFromGetRequest(to: url)

        XCTAssertEqual(response.data, expectedData)
        XCTAssertNil(response.error)
        XCTAssertEqual(response.httpResponse?.statusCode, HTTPStatusCode.success.rawValue)
        XCTAssertGreaterThanOrEqual(response.downloadTime, 0)
    }

    private func makeConfiguration(
        pinningDisabled: Bool = false,
        requestContextProvider: @escaping (MPURLRequestKind) -> MPURLRequestContext = { _ in
            MPConnectorSwiftTests.requestContext()
        }
    ) -> MPConnectorConfiguration {
        MPConnectorConfiguration(
            customCertificates: [],
            pinningDisabledInDevelopment: false,
            pinningDisabled: pinningDisabled,
            isDevelopmentEnvironment: false,
            secureScheme: "https",
            requestTimeout: 10,
            logger: MPLog(logLevel: .none),
            requestContextProvider: requestContextProvider
        )
    }

    /// Drives the connector's challenge handler with a server trust that fails evaluation: a bundled
    /// root presented as the server's own certificate does not match the host name.
    private func serverTrustChallengeDisposition(
        host: String,
        pinningDisabled: Bool
    ) throws -> URLSession.AuthChallengeDisposition {
        let certificateData = try XCTUnwrap(Data(base64Encoded: MPPinnedCertificates.values[0]))
        let certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, certificateData as CFData))
        var trust: SecTrust?
        XCTAssertEqual(
            SecTrustCreateWithCertificates(certificate, SecPolicyCreateSSL(true, host as CFString), &trust),
            errSecSuccess
        )
        let challenge = URLAuthenticationChallenge(
            protectionSpace: MPConnectorServerTrustProtectionSpace(host: host, trust: try XCTUnwrap(trust)),
            proposedCredential: nil,
            previousFailureCount: 0,
            failureResponse: nil,
            error: nil,
            sender: MPConnectorChallengeSenderStub()
        )
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: try XCTUnwrap(URL(string: "https://\(host)/")))
        let connector = MPConnector(configuration: makeConfiguration(pinningDisabled: pinningDisabled))
        let handled = expectation(description: "challenge handled")
        var disposition: URLSession.AuthChallengeDisposition?

        connector.urlSession(session, task: task, didReceive: challenge) { result, _ in
            disposition = result
            handled.fulfill()
        }

        wait(for: [handled], timeout: 5)
        return try XCTUnwrap(disposition)
    }

    private static func requestContext() -> MPURLRequestContext {
        MPURLRequestContext(
            apiKey: "key",
            fallbackSecret: "secret",
            userAgent: "Unit Test Agent",
            supportedKits: [],
            configuredKits: [],
            eTag: nil,
            hasStoredConfiguration: false,
            environment: 0,
            requestTimeout: 10,
            networkPerformanceMessageType: "npe",
            logger: MPLog(logLevel: .none)
        )
    }
}

private class MPConnectorURLProtocolStub: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let requestHandler = Self.requestHandler else {
            XCTFail("Missing request handler")
            return
        }

        do {
            let (response, data) = try requestHandler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class MPConnectorServerTrustProtectionSpace: URLProtectionSpace {
    private let trust: SecTrust

    init(host: String, trust: SecTrust) {
        self.trust = trust
        super.init(
            host: host,
            port: 443,
            protocol: NSURLProtectionSpaceHTTPS,
            realm: nil,
            authenticationMethod: NSURLAuthenticationMethodServerTrust
        )
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var serverTrust: SecTrust? {
        trust
    }
}

private final class MPConnectorChallengeSenderStub: NSObject, URLAuthenticationChallengeSender {
    func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) {}

    func continueWithoutCredential(for challenge: URLAuthenticationChallenge) {}

    func cancel(_ challenge: URLAuthenticationChallenge) {}
}
