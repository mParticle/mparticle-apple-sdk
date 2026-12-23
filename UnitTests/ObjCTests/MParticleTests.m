#import <XCTest/XCTest.h>
#import <OCMock/OCMock.h>
#import "mParticle.h"
#import "MPBaseTestCase.h"
#import "MPBackendController.h"
#import "MPPersistenceUtilities.h"
#import "MPKitContainer+MParticlePrivate.h"
#import "MPKitTestClassSideloaded.h"
#import "MPKitTestClassNoStartImmediately.h"
#import <AppTrackingTransparency/AppTrackingTransparency.h>
#import "MPIConstants.h"
#import "MPCCPAConsent.h"
#import "MPUserDefaultsConnector.h"
#import "MPAutoScreenTracker.h"
@import mParticle_Apple_SDK_Swift;

// The device-information key of the ATT status, which the SDK now defines only in Swift.
static NSString *const kMPATT = @"atts";

@interface MParticle ()
+ (dispatch_queue_t)messageQueue;
@property (nonatomic, strong) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong) MPBackendController_PRIVATE *backendController;
@property (nonatomic, strong) MParticleOptions *options;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
@property (nonatomic, strong) MPPersistenceStorePRIVATE *persistenceStore;
@property (nonatomic, strong) MPPersistenceAdapter *persistenceAdapter;
@property (nonatomic) BOOL initialized;
- (void)initializePersistence;
- (BOOL)isValidBridgeName:(NSString *)bridgeName;
- (void)handleWebviewCommand:(NSString *)command dictionary:(NSDictionary *)dictionary;
- (BOOL)webviewBridgeAllowsHost:(NSString *)host isMainFrame:(BOOL)isMainFrame allowedHosts:(nullable NSArray<NSString *> *)allowedHosts;
#if TARGET_OS_IOS == 1
- (void)userContentController:(nonnull WKUserContentController *)userContentController didReceiveScriptMessage:(nonnull WKScriptMessage *)message;
#endif
- (nullable NSString *)webviewAttributeKeyFromDictionary:(NSDictionary *)dictionary;
- (void)resetForSwitchingWorkspaces:(void (^)(void))completion;
- (void)mp_reportWrapperRoute:(nullable NSString *)screenName
                     routeKey:(nullable NSString *)routeKey
                   attributes:(nullable NSDictionary<NSString *, id> *)attributes
               hostController:(UIViewController *)hostController;
+ (void)_setWrapperSdk_internal:(MPWrapperSdk)wrapperSdk version:(nonnull NSString *)wrapperSdkVersion;
+ (MPWrapperSdk)_wrapperSdk_internal;
+ (nullable NSString *)_wrapperSdkVersion_internal;
@property (nonatomic, strong) MParticleWebViewPRIVATE *webView;
@property (nonatomic, strong) NSMapTable<id, NSArray<NSString *> *> *webviewBridgeHostsByWebView;
@end

@interface MParticleUser ()
- (void)setIdentitySync:(NSString *)identityString identityType:(MPIdentity)identityType;
- (void)setUserId:(NSNumber *)userId;
@end

@interface MPKitContainer_PRIVATE ()
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, MPKitConfiguration *> *kitConfigurations;
@end

@interface MParticleTests : MPBaseTestCase {
    NSNotification *lastNotification;
    __weak dispatch_block_t testNotificationHandler;
}

@end

@implementation MParticleTests

- (void)setUp {
    [super setUp];
    // Put setup code here. This method is called before the invocation of each test method in the class.
    lastNotification = nil;
    
    // Ensure registeredKits is empty
    [MPKitContainer_PRIVATE resetRegistry];
}

- (void)tearDown {
    // Put teardown code here. This method is called after the invocation of each test method in the class.
    [super tearDown];
    lastNotification = nil;
}

- (void)testDeprecatedResetInstance {
    MParticle *instance = [MParticle sharedInstance];
    MParticle *instance2 = [MParticle sharedInstance];
    XCTAssertNotNil(instance);
    XCTAssertEqual(instance, instance2);
    [instance reset];
    MParticle *instance3 = [MParticle sharedInstance];
    MParticle *instance4 = [MParticle sharedInstance];
    XCTAssertNotEqual(instance, instance3);
    XCTAssertEqual(instance3, instance4);
}

- (void)testResetInstance {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    id mockInstance = OCMPartialMock(instance);
    MParticle *instance2 = [MParticle sharedInstance];
    XCTAssertNotNil(instance);
    XCTAssertEqual(instance, instance2);
    [instance reset:^{
        MParticle *instance3 = [MParticle sharedInstance];
        MParticle *instance4 = [MParticle sharedInstance];
        XCTAssertNotEqual(instance, instance3);
        XCTAssertEqual(instance3, instance4);
        [expectation fulfill];
    }];
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
    OCMVerify([mockInstance initializePersistence]);
    [mockInstance stopMocking];
}

- (void)testPersistenceAccessorsInitializeStore {
    MParticle *instance = [[MParticle alloc] init];

    XCTAssertNotNil(instance.persistenceStore);
    XCTAssertNotNil(instance.persistenceAdapter);
}

- (void)testIdentityGetterIsInitializedAndThreadSafe {
    MParticle *instance = [MParticle sharedInstance];
    XCTAssertNotNil([instance valueForKey:@"_identity"]);
    XCTAssertEqual([instance valueForKey:@"_identity"], instance.identity);

    dispatch_queue_t concurrentQueue =
        dispatch_queue_create("com.mparticle.test.identity.getter", DISPATCH_QUEUE_CONCURRENT);
    NSLock *resultsLock = [[NSLock alloc] init];
    NSUInteger workerCount = 8;

    for (NSUInteger iteration = 0; iteration < 200; iteration++) {
        [instance setValue:nil forKey:@"identity"];
        NSMutableArray<MPIdentityApi *> *identities = [NSMutableArray arrayWithCapacity:workerCount];
        NSMutableArray<MParticleUser *> *users = [NSMutableArray arrayWithCapacity:workerCount];
        dispatch_group_t group = dispatch_group_create();

        for (NSUInteger worker = 0; worker < workerCount; worker++) {
            dispatch_group_async(group, concurrentQueue, ^{
                MPIdentityApi *identity = instance.identity;
                MParticleUser *user = identity.currentUser;
                [resultsLock lock];
                if (identity) {
                    [identities addObject:identity];
                }
                if (user) {
                    [users addObject:user];
                }
                [resultsLock unlock];
            });
        }

        long timedOut = dispatch_group_wait(group, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)));
        XCTAssertEqual(timedOut, 0);
        XCTAssertEqual(identities.count, workerCount);
        XCTAssertEqual(users.count, workerCount);

        MPIdentityApi *firstIdentity = identities.firstObject;
        MParticleUser *firstUser = users.firstObject;
        XCTAssertNotNil(firstIdentity);
        XCTAssertNotNil(firstUser);
        for (MPIdentityApi *identity in identities) {
            XCTAssertEqual(identity, firstIdentity);
        }
        for (MParticleUser *user in users) {
            XCTAssertEqual(user, firstUser);
        }
    }
}

- (void)testPersistenceAdapterPreservesCookieOnlyConsumerFetch {
    NSNumber *mpid = @91919;
    [MPPersistenceUtilities setMpid:mpid];
    MParticle *instance = [MParticle sharedInstance];
    [instance.persistenceStore deleteConsumerInfo];
    (void)[instance.persistenceStore saveRawCookie:@{
        @"id": @0,
        @"consumerInfoId": @0,
        @"content": @"value",
        @"domain": [NSNull null],
        @"expiration": [NSNull null],
        @"name": @"cookie-only",
        @"mpid": mpid
    }];

    MPConsumerInfo *consumerInfo = [instance.persistenceAdapter fetchConsumerInfoForUserId:mpid];

    XCTAssertNotNil(consumerInfo);
    XCTAssertEqual(consumerInfo.consumerInfoId, 0);
    XCTAssertNil(consumerInfo.uniqueIdentifier);
    [instance.persistenceStore deleteConsumerInfo];
}

- (void)testPersistenceAdapterIgnoresConsumerRowWithoutCookies {
    NSNumber *mpid = @91918;
    [MPPersistenceUtilities setMpid:mpid];
    MParticle *instance = [MParticle sharedInstance];
    [instance.persistenceStore deleteConsumerInfo];
    (void)[instance.persistenceStore saveRawConsumerInfoForMpid:mpid
                                               uniqueIdentifier:@"already%20escaped"
                                                        cookies:@[]];

    XCTAssertNil([instance.persistenceAdapter fetchConsumerInfoForUserId:mpid]);
    [instance.persistenceStore deleteConsumerInfo];
}

- (void)testPersistenceAdapterAssignsDistinctIdsToSameNameCookies {
    NSNumber *mpid = @91917;
    [MPPersistenceUtilities setMpid:mpid];
    MParticle *instance = [MParticle sharedInstance];
    [instance.persistenceStore deleteConsumerInfo];
    MPCookie *first = [[MPCookie alloc] initWithName:@"shared-name"
                                      configuration:@{
                                          kMPCKContent: @"first",
                                          kMPCKDomain: @"first.example",
                                          kMPCKExpiration: @"2099-01-01T00:00:00Z"
                                      }];
    MPCookie *second = [[MPCookie alloc] initWithName:@"shared-name"
                                       configuration:@{
                                           kMPCKContent: @"second",
                                           kMPCKDomain: @"second.example",
                                           kMPCKExpiration: @"2099-01-01T00:00:00Z"
                                       }];
    MPConsumerInfo *consumerInfo = [[MPConsumerInfo alloc] init];
    consumerInfo.cookies = @[first, second];

    [instance.persistenceAdapter saveConsumerInfo:consumerInfo];

    XCTAssertNotEqual(first.cookieId, 0);
    XCTAssertNotEqual(second.cookieId, 0);
    XCTAssertNotEqual(first.cookieId, second.cookieId);
    first.content = @"updated";
    [instance.persistenceAdapter updateConsumerInfo:consumerInfo];
    NSArray<MPCookie *> *savedCookies =
        [instance.persistenceAdapter fetchCookiesForUserId:mpid];
    NSPredicate *firstDomain =
        [NSPredicate predicateWithFormat:@"domain = %@", @"first.example"];
    NSPredicate *secondDomain =
        [NSPredicate predicateWithFormat:@"domain = %@", @"second.example"];
    XCTAssertEqualObjects(
        [savedCookies filteredArrayUsingPredicate:firstDomain].firstObject.content,
        @"updated"
    );
    XCTAssertEqualObjects(
        [savedCookies filteredArrayUsingPredicate:secondDomain].firstObject.content,
        @"second"
    );
    [instance.persistenceStore deleteConsumerInfo];
}

- (void)testOptOut {
    MParticle *instance = [MParticle sharedInstance];
    instance.stateMachine = [self freshStateMachine];
    
    XCTAssertFalse(instance.optOut, "By Default Opt Out should be set to false");
    
    instance.optOut = YES;
    XCTAssert(instance.optOut, "Opt Out failed to set True");
    
    instance.optOut = NO;
    XCTAssertFalse(instance.optOut, "Opt Out failed to set False");
}

- (void)testOptOutEndsSession {
    MParticle *instance = [MParticle sharedInstance];
    instance.stateMachine = [self freshStateMachine];
    instance.optOut = YES;
    
    MParticleSession *session = instance.currentSession;
    XCTAssertNil(session, "Setting Opt Out failed end the current session");
}

- (void)testNonOptOutHasSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    [instance startWithOptions:[MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"]];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNotNil(session, "Not Opted Out but nil current session");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testInitStartsSessionSync {
    MParticle *instance = [MParticle sharedInstance];
    [instance startWithOptions:[MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"]];
    MParticleSession *session = instance.currentSession;
    XCTAssertNotNil(session, "Nil current session immediately after SDK init");
}

- (void)testInitStartsSessionSyncDisable {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.shouldBeginSession = NO;
    [instance startWithOptions:options];
    MParticleSession *session = instance.currentSession;
    XCTAssertNil(session, "No begin session flag, but non-nil current session immediately after SDK init");
}

- (void)testInitStartsSessionSyncDisableAll {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.shouldBeginSession = NO;
    options.automaticSessionTracking = NO;
    [instance startWithOptions:options];
    MParticleSession *session = instance.currentSession;
    XCTAssertNil(session, "No begin session (or auto tracking) flags, but non-nil current session immediately after SDK init");
}

- (void)testNoAutoTrackingHasNoSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = NO;
    options.shouldBeginSession = NO;
    [instance startWithOptions:options];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNil(session, "No auto tracking but non-nil current session");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testNoAutoTrackingManualSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = NO;
    options.shouldBeginSession = NO;
    [instance startWithOptions:options];
    [instance beginSession];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNotNil(session, "No auto tracking called begin but nil current session");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testNoAutoTrackingManualEndSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = NO;
    options.shouldBeginSession = NO;
    [instance startWithOptions:options];
    [instance beginSession];
    XCTAssertNotNil(instance.currentSession, "No auto tracking called begin but nil current session");
    [instance endSession];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNil(session, "No auto tracking called begin/end but non-nil current session");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

#if TARGET_OS_IOS == 1
- (void)testAutoTrackingContentAvail {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    NSData *testDeviceToken = [@"<000000000000000000000000000000>" dataUsingEncoding:NSUTF8StringEncoding];
    userDefaults[kMPDeviceTokenKey] = testDeviceToken;
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = YES;
    [instance startWithOptions:options];
    [instance endSession];
    
    [instance didReceiveRemoteNotification:@{@"aps":@{@"content-available":@1}, @"foo-notif-content": @"foo-notif-content-value"}];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNil(session, "Auto tracking but non-nil current session after content-available push");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testPushNotificationTokenChangeModifiesThePushTokenDeviceIDAndPersistsTheToken {
    MParticle *instance = [MParticle sharedInstance];
    id mockNetwork = OCMClassMock([MPNetworkCommunication_PRIVATE class]);
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    OCMStub([mockBackend networkCommunication]).andReturn(mockNetwork);
    // Not a partial mock of the instance: earlier tests' backends observe the token change and
    // reach the shared instance from the message queue after this test has finished.
    MPBackendController_PRIVATE *backendController = instance.backendController;
    instance.backendController = mockBackend;

    const uint8_t oldBytes[] = {0x01, 0x02};
    const uint8_t newBytes[] = {0x0a, 0xff};
    NSData *newToken = [NSData dataWithBytes:newBytes length:sizeof(newBytes)];
    instance.pushNotificationToken = [NSData dataWithBytes:oldBytes length:sizeof(oldBytes)];
    instance.pushNotificationToken = newToken;
    dispatch_sync([MParticle messageQueue], ^{});

    OCMVerify([mockNetwork modifyDeviceID:@"push_token" value:@"0aff" oldValue:@"0102"]);
    XCTAssertEqualObjects(MPUserDefaultsConnector.userDefaults[kMPDeviceTokenKey], newToken);
    instance.backendController = backendController;
}

- (void)testEventStartSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = YES;
    [instance startWithOptions:options];
    [instance endSession];
    
    MPBaseEvent *sessionEvent = [[MPEvent alloc] initWithName:@"foo-event" type:MPEventTypeOther];
    XCTAssertTrue(sessionEvent.shouldBeginSession);
    [instance logEvent:sessionEvent];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNotNil(session, "Auto tracking but nil current session after an event logged with startSession = YES");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testEventNoStartSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = YES;
    [instance startWithOptions:options];
    [instance endSession];
    
    MPBaseEvent *sessionEvent = [[MPEvent alloc] initWithName:@"foo-event" type:MPEventTypeOther];
    sessionEvent.shouldBeginSession = NO;
    XCTAssertFalse(sessionEvent.shouldBeginSession);
    [instance logEvent:sessionEvent];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNil(session, "Auto tracking but non-nil current session after an event logged with startSession = YES");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testEventStartSessionManual {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = NO;
    [instance startWithOptions:options];
    [instance endSession];
    
    MPBaseEvent *sessionEvent = [[MPEvent alloc] initWithName:@"foo-event" type:MPEventTypeOther];
    XCTAssertTrue(sessionEvent.shouldBeginSession);
    [instance logEvent:sessionEvent];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNotNil(session, "No auto tracking but nil current session after an event logged with startSession = YES");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testEventNoStartSessionManual {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.automaticSessionTracking = NO;
    [instance startWithOptions:options];
    [instance endSession];
    
    MPBaseEvent *sessionEvent = [[MPEvent alloc] initWithName:@"foo-event" type:MPEventTypeOther];
    sessionEvent.shouldBeginSession = NO;
    XCTAssertFalse(sessionEvent.shouldBeginSession);
    [instance logEvent:sessionEvent];
    dispatch_async([MParticle messageQueue], ^{
        MParticleSession *session = instance.currentSession;
        XCTAssertNil(session, "No auto tracking but non-nil current session after an event logged with startSession = YES");
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

#endif

- (void)testNormalSessionContents {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    [instance startWithOptions:[MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"]];
    dispatch_async([MParticle messageQueue], ^{
        MParticle.sharedInstance.stateMachine.currentSession.uuid = @"76F1ABB9-7A9A-4D4E-AB4D-56C8FF79CAD1";
        MParticleSession *session = instance.currentSession;
        NSNumber *sessionID = session.sessionID;
        NSString *uuid = session.UUID;
        XCTAssertEqualObjects(@"76F1ABB9-7A9A-4D4E-AB4D-56C8FF79CAD1", uuid);
        XCTAssertEqual(-6881666186511944082, sessionID.integerValue);
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testOptionsConsentStateInitialNil {
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key"
    secret:@"unit-test-secret"];
    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    ccpaConsent.consented = YES;
    ccpaConsent.document = @"ccpa_consent_agreement_v3";
    ccpaConsent.timestamp = [[NSDate alloc] init];
    ccpaConsent.location = @"17 Cherry Tree Lane";
    ccpaConsent.hardwareId = @"IDFA:a5d934n0-232f-4afc-2e9a-3832d95zc702";
    
    MPConsentState *newConsentState = [[MPConsentState alloc] init];
    [newConsentState setCCPAConsentState:ccpaConsent];
    [newConsentState setGDPRConsentState:[MParticle sharedInstance].identity.currentUser.consentState.gdprConsentState];

    options.consentState = newConsentState;
    [instance startWithOptions:options];
    dispatch_async([MParticle messageQueue], ^{
        MPConsentState *storedConsentState = [MPPersistenceUtilities consentStateForMpid:[MPPersistenceUtilities mpId]];
        XCTAssert(storedConsentState.ccpaConsentState.consented);
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testOptionsConsentStateInitialSet {
    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    ccpaConsent.consented = NO;
    ccpaConsent.document = @"ccpa_consent_agreement_v3";
    ccpaConsent.timestamp = [[NSDate alloc] init];
    ccpaConsent.location = @"17 Cherry Tree Lane";
    ccpaConsent.hardwareId = @"IDFA:a5d934n0-232f-4afc-2e9a-3832d95zc702";
    
    MPConsentState *storedConsentState = [[MPConsentState alloc] init];
    [storedConsentState setCCPAConsentState:ccpaConsent];
    [storedConsentState setGDPRConsentState:[MParticle sharedInstance].identity.currentUser.consentState.gdprConsentState];
    [MPPersistenceUtilities setConsentState:storedConsentState forMpid:[MPPersistenceUtilities mpId]];
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key"
    secret:@"unit-test-secret"];
    MPCCPAConsent *newCCPAState = [[MPCCPAConsent alloc] init];
    newCCPAState.consented = YES;
    newCCPAState.document = @"ccpa_consent_agreement_v3";
    newCCPAState.timestamp = [[NSDate alloc] init];
    newCCPAState.location = @"17 Cherry Tree Lane";
    newCCPAState.hardwareId = @"IDFA:a5d934n0-232f-4afc-2e9a-3832d95zc702";
    
    MPConsentState *newConsentState = [[MPConsentState alloc] init];
    [newConsentState setCCPAConsentState:newCCPAState];
    [newConsentState setGDPRConsentState:[MParticle sharedInstance].identity.currentUser.consentState.gdprConsentState];

    options.consentState = newConsentState;
    [instance startWithOptions:options];
    dispatch_async([MParticle messageQueue], ^{
        MPConsentState *storedConsentState = [MPPersistenceUtilities consentStateForMpid:[MPPersistenceUtilities mpId]];
        XCTAssertFalse(storedConsentState.ccpaConsentState.consented);
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testOptionsDeviceConsentStateApplied {
    [MPPersistenceUtilities setDeviceConsentState:nil];

    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];

    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    ccpaConsent.consented = YES;
    ccpaConsent.document = @"device_ccpa_v1";
    MPConsentState *deviceConsentState = [[MPConsentState alloc] init];
    [deviceConsentState setCCPAConsentState:ccpaConsent];
    options.deviceConsentState = deviceConsentState;

    [instance startWithOptions:options];
    dispatch_async([MParticle messageQueue], ^{
        MPConsentState *stored = [MPPersistenceUtilities deviceConsentState];
        XCTAssertNotNil(stored);
        XCTAssertTrue(stored.ccpaConsentState.consented);
        [MPPersistenceUtilities setDeviceConsentState:nil];
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testOptionsDeviceConsentStateUntouchedPreservesPersisted {
    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    ccpaConsent.consented = YES;
    ccpaConsent.document = @"device_ccpa_persisted";
    MPConsentState *persisted = [[MPConsentState alloc] init];
    [persisted setCCPAConsentState:ccpaConsent];
    [MPPersistenceUtilities setDeviceConsentState:persisted];

    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    // options.deviceConsentState intentionally left untouched -> persisted value survives.

    [instance startWithOptions:options];
    dispatch_async([MParticle messageQueue], ^{
        MPConsentState *stored = [MPPersistenceUtilities deviceConsentState];
        XCTAssertNotNil(stored);
        XCTAssertTrue(stored.ccpaConsentState.consented);
        [MPPersistenceUtilities setDeviceConsentState:nil];
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testOptionsDeviceConsentStateExplicitNilClears {
    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    ccpaConsent.consented = YES;
    MPConsentState *persisted = [[MPConsentState alloc] init];
    [persisted setCCPAConsentState:ccpaConsent];
    [MPPersistenceUtilities setDeviceConsentState:persisted];

    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.deviceConsentState = nil; // explicit clear

    [instance startWithOptions:options];
    dispatch_async([MParticle messageQueue], ^{
        XCTAssertNil([MPPersistenceUtilities deviceConsentState]);
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testDeviceConsentStateSingletonSetterAndClear {
    MParticle *instance = [MParticle sharedInstance];
    [MPPersistenceUtilities setDeviceConsentState:nil];

    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    ccpaConsent.consented = YES;
    MPConsentState *deviceState = [[MPConsentState alloc] init];
    [deviceState setCCPAConsentState:ccpaConsent];

    instance.deviceConsentState = deviceState;
    XCTAssertNotNil(instance.deviceConsentState);
    XCTAssertTrue(instance.deviceConsentState.ccpaConsentState.consented);

    instance.deviceConsentState = nil;
    XCTAssertNil(instance.deviceConsentState);
}

- (void)handleTestSessionStart:(NSNotification *)notification {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:mParticleSessionDidBeginNotification object:nil];
    lastNotification = notification;
    testNotificationHandler();
}

- (void)handleTestSessionEnd:(NSNotification *)notification {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:mParticleSessionDidEndNotification object:nil];
    lastNotification = notification;
    testNotificationHandler();
}

- (void)testIsValidBridgeName {
    BOOL valid = [[MParticle sharedInstance] isValidBridgeName:@"abc_123"];
    XCTAssertFalse(valid);
    valid = [[MParticle sharedInstance] isValidBridgeName:@"abc123"];
    XCTAssertTrue(valid);
    valid = [[MParticle sharedInstance] isValidBridgeName:@"àbc123"];
    XCTAssertFalse(valid);
    valid = [[MParticle sharedInstance] isValidBridgeName:@""];
    XCTAssertFalse(valid);
}

#if TARGET_OS_IOS == 1
- (void)testWebviewLogEvent {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    MPEvent *testEvent = [[MPEvent alloc] initWithName:@"foo webview event 1" type:MPEventTypeNavigation];
    testEvent.customAttributes = @{@"foo webview event attribute 1":@"foo webview event attribute value 1"};
    [testEvent addCustomFlags:@[@"test1", @"test2"] withKey:@"testKeys"];
    
    [[[mockBackend expect] ignoringNonObjectArgs] logEvent:[OCMArg checkWithBlock:^BOOL(id value) {
        XCTAssert([value isKindOfClass:[MPEvent class]]);
        MPEvent *returnedEvent = ((MPEvent *)value);
        XCTAssertEqualObjects(returnedEvent.name, testEvent.name);
        XCTAssertEqual(returnedEvent.type, testEvent.type);
        XCTAssertEqualObjects(returnedEvent.customAttributes, testEvent.customAttributes);
        XCTAssertEqualObjects(returnedEvent.customFlags, testEvent.customFlags);
        
        return YES;
    }] completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    NSString *command = @"logEvent";
    NSDictionary *dictionary = @{@"EventDataType":@(MPJavascriptMessageTypePageEvent), @"EventName":@"foo webview event 1", @"EventCategory":@(MPEventTypeNavigation), @"CustomFlags":@{@"testKeys":@[@"test1", @"test2"]}, @"EventAttributes":@{@"foo webview event attribute 1":@"foo webview event attribute value 1"}};
    [instance handleWebviewCommand:command dictionary:dictionary];
    
    [mockBackend verifyWithDelay:5];
}

- (void)testWebviewLogScreenEvent {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    MPEvent *testEvent = [[MPEvent alloc] initWithName:@"foo Page View" type:MPEventTypeNavigation];
    testEvent.customAttributes = @{@"foo webview event attribute 1":@"foo webview event attribute value 1"};
    [testEvent addCustomFlag:@"test1" withKey:@"testKeys"];
    
    [[[mockBackend expect] ignoringNonObjectArgs] logScreen:[OCMArg checkWithBlock:^BOOL(id value) {
        XCTAssert([value isKindOfClass:[MPEvent class]]);
        MPEvent *returnedEvent = ((MPEvent *)value);
        XCTAssertEqualObjects(returnedEvent.name, testEvent.name);
        XCTAssertEqual(returnedEvent.type, testEvent.type);
        XCTAssertEqualObjects(returnedEvent.customAttributes, testEvent.customAttributes);
        XCTAssertEqualObjects(returnedEvent.customFlags, testEvent.customFlags);
        
        return YES;
    }] screenViewId:[OCMArg any] completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    NSString *command = @"logEvent";
    NSDictionary *dictionary = @{@"EventDataType":@(MPJavascriptMessageTypePageView), @"EventName":@"foo Page View", @"EventCategory":@(MPEventTypeNavigation), @"CustomFlags":@{@"testKeys":@[@"test1"]}, @"EventAttributes":@{@"foo webview event attribute 1":@"foo webview event attribute value 1"}};
    [instance handleWebviewCommand:command dictionary:dictionary];
    
    [mockBackend verifyWithDelay:5];
}

- (void)testLogScreenEventSnapshotsMutableAttributesBeforeMessageQueueRuns {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    id mockStateMachine = OCMClassMock([MPStateMachine_PRIVATE class]);
    OCMStub([mockStateMachine optOut]).andReturn(NO);
    OCMStub([mockStateMachine mintOrAdoptScreenViewIdWithCallerId:@"screen-id-A"]).andReturn(@"screen-id-A");

    XCTestExpectation *logged = [self expectationWithDescription:@"logScreen called on message queue"];
    OCMExpect([mockBackend logScreen:[OCMArg checkWithBlock:^BOOL(MPEvent *loggedEvent) {
        XCTAssertEqualObjects(loggedEvent.customAttributes[@"screen_view_id"], @"screen-id-A");
        XCTAssertEqualObjects(loggedEvent.customAttributes[@"step"], @"initial");
        return YES;
    }] screenViewId:@"screen-id-A" completionHandler:[OCMArg any]]).andDo(^(NSInvocation *invocation) {
        [logged fulfill];
    });

    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    [[[mockInstance stub] andReturn:mockStateMachine] stateMachine];

    NSMutableDictionary<NSString *, id> *mutableAttributes = [@{
        @"screen_view_id": @"screen-id-A",
        @"step": @"initial"
    } mutableCopy];
    MPEvent *event = [[MPEvent alloc] initWithName:@"Checkout" type:MPEventTypeNavigation];
    event.customAttributes = mutableAttributes;

    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
    });

    [instance logScreenEvent:event];
    mutableAttributes[@"screen_view_id"] = @"screen-id-B";
    mutableAttributes[@"step"] = @"mutated";
    event.customAttributes = @{@"screen_view_id": @"screen-id-C", @"step": @"replaced"};
    dispatch_semaphore_signal(release);

    [self waitForExpectationsWithTimeout:5 handler:nil];
    OCMVerifyAll(mockBackend);
    [mockInstance stopMocking];
}

- (void)testWebviewLogCommerceAttributes {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    MPProduct *testProduct = [[MPProduct alloc] initWithName:@"foo product 1" sku:@"12345" quantity:@1 price:@19.95];
    MPCommerceEvent *testEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:testProduct];
    testEvent.customAttributes = @{@"foo webview event attribute 1":@"foo webview event attribute value 1"};
    
    [[[mockBackend expect] ignoringNonObjectArgs] logCommerceEvent:[OCMArg checkWithBlock:^BOOL(id value) {
        XCTAssert([value isKindOfClass:[MPCommerceEvent class]]);
        MPCommerceEvent *returnedEvent = ((MPCommerceEvent *)value);
        XCTAssertEqualObjects(returnedEvent.products[0].name, testProduct.name);
        XCTAssertEqualObjects(returnedEvent.products[0].sku, testProduct.sku);
        XCTAssertEqualObjects(returnedEvent.products[0].quantity, testProduct.quantity);
        XCTAssertEqualObjects(returnedEvent.products[0].price, testProduct.price);
        XCTAssertEqualObjects(returnedEvent.customAttributes, testEvent.customAttributes);
        
        return YES;
    }] completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    NSString *command = @"logEvent";
    NSDictionary *dictionary = @{
        @"EventDataType":@(MPJavascriptMessageTypeCommerce),
        @"ProductAction":@{
                @"ProductActionType":@0,
                @"ProductList":@[
                        @{
                            @"Name":@"foo product 1",
                            @"Sku":@"12345",
                            @"Quantity":@1,
                            @"Price": @19.95
                        }
                ]
        },
        @"EventAttributes":@{
                @"foo webview event attribute 1":@"foo webview event attribute value 1"
        }
    };
    [instance handleWebviewCommand:command dictionary:dictionary];
    
    [mockBackend verifyWithDelay:5];
}

- (void)testWebviewLogCommerceInvalidArray {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    [[mockBackend reject] logCommerceEvent:[OCMArg any] completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    NSString *command = @"logEvent";
    NSDictionary *dictionary = (NSDictionary *)@[
        @{
            @"EventDataType":@(MPJavascriptMessageTypeCommerce),
            @"ProductAction":@{
                    @"ProductActionType":@0,
                    @"ProductList":@[
                            @{
                                @"Name":@"foo product 1",
                                @"Sku":@"12345",
                                @"Quantity":@1,
                                @"Price": @19.95
                            }
                    ]
            },
            @"EventAttributes":@{
                    @"foo webview event attribute 1":@"foo webview event attribute value 1"
            }
        }];
    [instance handleWebviewCommand:command dictionary:dictionary];
    
    [mockBackend verifyWithDelay:5];
}

- (void)testWebviewLogCommerceInvalidArrayValues {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    [[mockBackend reject] logCommerceEvent:[OCMArg any] completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    NSString *command = @"logEvent";
    NSDictionary *dictionary = @{
            @"EventDataType":@(MPJavascriptMessageTypeCommerce),
            @"ProductAction":@{
                    @"ProductActionType":@[],
                    @"ProductList":@[
                            @{
                                @"Name":@[],
                                @"Sku":@[],
                                @"Quantity":@[],
                                @"Price": @[]
                            }
                    ]
            },
            @"EventAttributes":@{
                    @"foo webview event attribute 1":@[]
            }
        };
    [instance handleWebviewCommand:command dictionary:dictionary];
    
    [mockBackend verifyWithDelay:5];
}

- (void)testWebviewLogCommerceNull {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    [[[mockBackend expect] ignoringNonObjectArgs] logCommerceEvent:[OCMArg checkWithBlock:^BOOL(id value) {
        XCTAssert([value isKindOfClass:[MPCommerceEvent class]]);
        MPCommerceEvent *returnedEvent = ((MPCommerceEvent *)value);
        XCTAssertNotEqual((NSNull *)returnedEvent.currency, [NSNull null]);
        
        return YES;
    }] completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    NSString *command = @"logEvent";
    NSDictionary *dictionary = @{
        @"EventDataType":@(MPJavascriptMessageTypeCommerce),
        @"ProductAction":@{
                @"ProductActionType":@0,
                @"ProductList":@[
                        @{
                            @"Name":@"foo product 1",
                            @"Sku":@"12345",
                            @"Quantity":@1,
                            @"Price": @19.95
                        }
                ]
        },
        @"CurrencyCode":[NSNull null],
        @"EventAttributes":@{
                @"foo webview event attribute 1":@"foo webview event attribute value 1"
        }
    };
    
    [instance handleWebviewCommand:command dictionary:dictionary];

    [mockBackend verifyWithDelay:5];
}

- (void)testWebviewAttributeKeyReadsOnlyAString {
    MParticle *instance = [[MParticle alloc] init];
    XCTAssertEqualObjects([instance webviewAttributeKeyFromDictionary:@{@"key":@"attribute"}], @"attribute");
    XCTAssertNil([instance webviewAttributeKeyFromDictionary:@{}]);
    for (id key in @[@42, @YES, [NSNull null], @[], @{}]) {
        XCTAssertNil([instance webviewAttributeKeyFromDictionary:@{@"key":key}], @"a key of %@ should read as absent", [key class]);
    }
}

- (void)testWebviewSessionAttributeWithNonStringKeyIsDropped {
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    OCMReject([mockInstance setSessionAttribute:[OCMArg any] value:[OCMArg any]]);
    for (id key in @[@42, @YES, [NSNull null], @[], @{}]) {
        NSDictionary *dictionary = @{@"key":key, @"value":@"foo"};
        [instance handleWebviewCommand:kMParticleWebViewPathSetSessionAttribute dictionary:dictionary];
    }
    OCMVerifyAll(mockInstance);
    [mockInstance stopMocking];
}

- (void)testWebviewSessionAttributeWithAStringKeyIsSet {
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    OCMExpect([mockInstance setSessionAttribute:@"foo-key" value:@"foo"]);
    NSDictionary *dictionary = @{@"key":@"foo-key", @"value":@"foo"};
    [instance handleWebviewCommand:kMParticleWebViewPathSetSessionAttribute dictionary:dictionary];
    OCMVerifyAll(mockInstance);
    [mockInstance stopMocking];
}

- (void)testWebviewBridgeInitializerKeepsEachWebViewsHostsLowercased {
    MParticle *instance = [[MParticle alloc] init];
    // One web view per configuration, so each has a content controller of its own.
    WKWebView *listedWebView = [[WKWebView alloc] initWithFrame:CGRectZero];
    WKWebView *unlistedWebView = [[WKWebView alloc] initWithFrame:CGRectZero];
    [instance initializeWKWebView:listedWebView bridgeName:@"abc123" allowedHosts:@[@"Example.COM", @"", (id)@42]];
    [instance initializeWKWebView:unlistedWebView bridgeName:@"abc123"];
    // A later call without a list leaves the earlier web view's list as it was.
    XCTAssertEqualObjects([instance.webviewBridgeHostsByWebView objectForKey:listedWebView], @[@"example.com"]);
    XCTAssertEqualObjects([instance.webviewBridgeHostsByWebView objectForKey:unlistedWebView], @[]);
}

- (void)testWebviewBridgeInitializerTakesASecondWebViewThatSharesAContentController {
    MParticle *instance = [[MParticle alloc] init];
    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    WKWebView *firstWebView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    WKWebView *secondWebView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    XCTAssertTrue(firstWebView.configuration.userContentController == secondWebView.configuration.userContentController);
    [instance initializeWKWebView:firstWebView bridgeName:@"abc123"];
    XCTAssertNoThrow([instance initializeWKWebView:secondWebView bridgeName:@"abc123"]);
    XCTAssertNotNil([instance.webviewBridgeHostsByWebView objectForKey:firstWebView]);
    XCTAssertNotNil([instance.webviewBridgeHostsByWebView objectForKey:secondWebView]);
}

- (void)testWebviewBridgeDropsAMessageFromAHostOutsideTheList {
    MParticle *instance = [[MParticle alloc] init];
    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero];
    [instance initializeWKWebView:webView bridgeName:@"abc123" allowedHosts:@[@"example.com"]];
    id mockInstance = OCMPartialMock(instance);
    OCMReject([mockInstance handleWebviewCommand:[OCMArg any] dictionary:[OCMArg any]]);
    // A list binds the main frame too.
    [instance userContentController:webView.configuration.userContentController didReceiveScriptMessage:[self webviewMessageFromHost:@"evil.example.net" mainFrame:YES webView:webView]];
    OCMVerifyAll(mockInstance);
    [mockInstance stopMocking];
}

- (void)testWebviewBridgeHandlesAMessageFromAListedHost {
    MParticle *instance = [[MParticle alloc] init];
    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero];
    [instance initializeWKWebView:webView bridgeName:@"abc123" allowedHosts:@[@"example.com"]];
    // Another web view bridged later without a list leaves this web view's list in place.
    [instance initializeWKWebView:[[WKWebView alloc] initWithFrame:CGRectZero] bridgeName:@"abc123"];
    id mockInstance = OCMPartialMock(instance);
    NSDictionary *expectedDictionary = @{@"key":@"foo-key", @"value":@"foo"};
    OCMExpect([mockInstance handleWebviewCommand:kMParticleWebViewPathSetSessionAttribute dictionary:expectedDictionary]);
    // A list admits a frame inside the page from a listed host.
    [instance userContentController:webView.configuration.userContentController didReceiveScriptMessage:[self webviewMessageFromHost:@"app.example.com" mainFrame:NO webView:webView]];
    OCMVerifyAll(mockInstance);
    [mockInstance stopMocking];
}

- (void)testWebviewBridgeDropsAMessageFromAFrameInsideThePageWithoutAList {
    MParticle *instance = [[MParticle alloc] init];
    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero];
    [instance initializeWKWebView:webView bridgeName:@"abc123"];
    id mockInstance = OCMPartialMock(instance);
    OCMReject([mockInstance handleWebviewCommand:[OCMArg any] dictionary:[OCMArg any]]);
    [instance userContentController:webView.configuration.userContentController didReceiveScriptMessage:[self webviewMessageFromHost:@"ads.example.net" mainFrame:NO webView:webView]];
    OCMVerifyAll(mockInstance);
    [mockInstance stopMocking];
}

- (void)testWebviewBridgeHandlesAMessageFromTheMainFrameWithoutAList {
    MParticle *instance = [[MParticle alloc] init];
    WKWebView *webView = [[WKWebView alloc] initWithFrame:CGRectZero];
    [instance initializeWKWebView:webView bridgeName:@"abc123"];
    id mockInstance = OCMPartialMock(instance);
    NSDictionary *expectedDictionary = @{@"key":@"foo-key", @"value":@"foo"};
    OCMExpect([mockInstance handleWebviewCommand:kMParticleWebViewPathSetSessionAttribute dictionary:expectedDictionary]);
    [instance userContentController:webView.configuration.userContentController didReceiveScriptMessage:[self webviewMessageFromHost:@"shop.example.org" mainFrame:YES webView:webView]];
    OCMVerifyAll(mockInstance);
    [mockInstance stopMocking];
}

- (void)testWebviewBridgeDropsAMessageFromAWebViewItWasNotPassed {
    MParticle *instance = [[MParticle alloc] init];
    WKWebViewConfiguration *configuration = [[WKWebViewConfiguration alloc] init];
    WKWebView *bridgedWebView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    [instance initializeWKWebView:bridgedWebView bridgeName:@"abc123"];
    // A popup that WebKit builds from the bridged web view's configuration shares its content controller.
    WKWebView *popupWebView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    id mockInstance = OCMPartialMock(instance);
    OCMReject([mockInstance handleWebviewCommand:[OCMArg any] dictionary:[OCMArg any]]);
    [instance userContentController:configuration.userContentController didReceiveScriptMessage:[self webviewMessageFromHost:@"ads.example.net" mainFrame:YES webView:popupWebView]];
    [instance userContentController:configuration.userContentController didReceiveScriptMessage:[self webviewMessageFromHost:@"ads.example.net" mainFrame:YES webView:nil]];
    OCMVerifyAll(mockInstance);
    [mockInstance stopMocking];
}

// A script message from the given web view whose frame reports the given host and whether it is the main
// frame; the body is one setSessionAttribute command.
- (WKScriptMessage *)webviewMessageFromHost:(NSString *)host mainFrame:(BOOL)mainFrame webView:(nullable WKWebView *)webView {
    id securityOrigin = OCMClassMock([WKSecurityOrigin class]);
    OCMStub([securityOrigin host]).andReturn(host);
    id frameInfo = OCMClassMock([WKFrameInfo class]);
    OCMStub([frameInfo securityOrigin]).andReturn(securityOrigin);
    OCMStub([frameInfo isMainFrame]).andReturn(mainFrame);
    id message = OCMClassMock([WKScriptMessage class]);
    OCMStub([message frameInfo]).andReturn(frameInfo);
    OCMStub([message webView]).andReturn(webView);
    NSString *body = [NSString stringWithFormat:@"{\"path\":\"%@\",\"value\":{\"key\":\"foo-key\",\"value\":\"foo\"}}", kMParticleWebViewPathSetSessionAttribute];
    OCMStub([message body]).andReturn(body);
    return message;
}

- (void)testTrackNotificationsDefault {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    [mockInstance startWithOptions:options];
    
    XCTAssertTrue(instance.trackNotifications, "By Default Track Notifications should be set to true");
}

- (void)testTrackNotificationsOff {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.trackNotifications = NO;
    [mockInstance startWithOptions:options];
    
    XCTAssertFalse(instance.trackNotifications, "Track Notifications failed to set False");
}

- (void)testTrackNotificationsOn {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.trackNotifications = YES;
    [mockInstance startWithOptions:options];
    
    XCTAssertTrue(instance.trackNotifications, "Track Notifications failed to set True");
}

- (void)testSessionStartNotification {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleTestSessionStart:) name:mParticleSessionDidBeginNotification object:nil];
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    __strong dispatch_block_t block = ^{
        XCTAssertNotNil(self->lastNotification);
        NSDictionary *userInfo = self->lastNotification.userInfo;
        XCTAssertEqual(2, userInfo.count);
        NSNumber *sessionID = userInfo[mParticleSessionId];
        XCTAssertTrue([sessionID isKindOfClass:[NSNumber class]]);
        NSString *sessionUUID = userInfo[mParticleSessionUUID];
        XCTAssertTrue([sessionUUID isKindOfClass:[NSString class]]);
        [expectation fulfill];
    };
    testNotificationHandler = block;
    MParticle *instance = [MParticle sharedInstance];
    [instance startWithOptions:[MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"]];
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
    testNotificationHandler = nil;
}

- (void)testSessionEndNotification {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleTestSessionEnd:) name:mParticleSessionDidEndNotification object:nil];
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    __strong dispatch_block_t block = ^{
        XCTAssertNotNil(self->lastNotification);
        NSDictionary *userInfo = self->lastNotification.userInfo;
        XCTAssertEqual(2, userInfo.count);
        NSNumber *sessionID = userInfo[mParticleSessionId];
        XCTAssertTrue([sessionID isKindOfClass:[NSNumber class]]);
        NSString *sessionUUID = userInfo[mParticleSessionUUID];
        XCTAssertTrue([sessionUUID isKindOfClass:[NSString class]]);
        [expectation fulfill];
    };
    testNotificationHandler = block;
    MParticle *instance = [MParticle sharedInstance];
    [instance startWithOptions:[MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"]];
    dispatch_async([MParticle messageQueue], ^{
        [[MParticle sharedInstance].backendController endSession];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
    testNotificationHandler = nil;
}

- (void)testLogNotificationWithUserInfo {
    MParticle *instance = [MParticle sharedInstance];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturnValue:OCMOCK_VALUE(NO)] trackNotifications];
    [[[mockInstance stub] andReturn:mockInstance] sharedInstance];

    id mockBackendController = OCMClassMock([MPBackendController_PRIVATE class]);
    instance.backendController = mockBackendController;
    
    NSNotification *testNotification = [[NSNotification alloc] initWithName:@"tester" object:self userInfo:@{@"foo-notif-key-1":@"foo-notif-value-1"}];
    
    [[mockBackendController expect] logUserNotification:OCMOCK_ANY];
    
    [mockInstance logNotificationOpenedWithUserInfo:[testNotification userInfo] andActionIdentifier:nil];
    
    [mockBackendController verifyWithDelay:5.0];
}
#endif

- (void)testWebviewBridgeAllowsOnlyTheMainFrameWithoutAList {
    MParticle *instance = [[MParticle alloc] init];
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"example.com" isMainFrame:YES allowedHosts:nil]);
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"evil.example.net" isMainFrame:YES allowedHosts:nil]);
    XCTAssertTrue([instance webviewBridgeAllowsHost:nil isMainFrame:YES allowedHosts:nil]);
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"" isMainFrame:YES allowedHosts:nil]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"example.com" isMainFrame:NO allowedHosts:nil]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"evil.example.net" isMainFrame:NO allowedHosts:nil]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:nil isMainFrame:NO allowedHosts:nil]);
    // An empty list is no list.
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"example.com" isMainFrame:YES allowedHosts:@[]]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"example.com" isMainFrame:NO allowedHosts:@[]]);
}

- (void)testWebviewBridgeAllowsOnlyListedHostsAndTheirSubdomains {
    MParticle *instance = [[MParticle alloc] init];
    NSArray<NSString *> *allowedHosts = @[@"example.com", @"shop.example.org"];
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"example.com" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"app.example.com" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"App.Example.COM" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"shop.example.org" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"example.org" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"notexample.com" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"example.com.evil.net" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"" isMainFrame:YES allowedHosts:allowedHosts]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:nil isMainFrame:YES allowedHosts:allowedHosts]);
    // A list applies to frames inside the page as it does to the main frame.
    XCTAssertTrue([instance webviewBridgeAllowsHost:@"app.example.com" isMainFrame:NO allowedHosts:allowedHosts]);
    XCTAssertFalse([instance webviewBridgeAllowsHost:@"evil.example.net" isMainFrame:NO allowedHosts:allowedHosts]);
}

- (void)testATTAuthorizationStatusNotDetermined {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.attStatus = @(MPATTAuthorizationStatusNotDetermined);
    [instance startWithOptions:options];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    XCTAssertEqual(stateMachine.attAuthorizationStatus.integerValue, MPATTAuthorizationStatusNotDetermined);
    XCTAssert(stateMachine.attAuthorizationTimestamp);
}

- (void)testATTAuthorizationStatusRestricted {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.attStatus = @(MPATTAuthorizationStatusRestricted);
    [instance startWithOptions:options];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    XCTAssertEqual(stateMachine.attAuthorizationStatus.integerValue, MPATTAuthorizationStatusRestricted);
    XCTAssert(stateMachine.attAuthorizationTimestamp);
}

- (void)testATTAuthorizationStatusDenied {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.attStatus = @(MPATTAuthorizationStatusDenied);
    [instance startWithOptions:options];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    XCTAssertEqual(stateMachine.attAuthorizationStatus.integerValue, MPATTAuthorizationStatusDenied);
    XCTAssert(stateMachine.attAuthorizationTimestamp);
}

- (void)testATTAuthorizationStatusAuthorized {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.attStatus = @(MPATTAuthorizationStatusAuthorized);
    [instance startWithOptions:options];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    XCTAssertEqual(stateMachine.attAuthorizationStatus.integerValue, MPATTAuthorizationStatusAuthorized);
    XCTAssert(stateMachine.attAuthorizationTimestamp);
}

- (void)testattAuthorizationStatusWithTimestamp {
    MParticle *instance = [MParticle sharedInstance];
    NSNumber *testTimestamp = @([[NSDate date] timeIntervalSince1970] - 400);
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    options.attStatus = @(MPATTAuthorizationStatusRestricted);
    options.attStatusTimestampMillis = testTimestamp;
    [instance startWithOptions:options];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    XCTAssertEqual(stateMachine.attAuthorizationStatus.integerValue, MPATTAuthorizationStatusRestricted);
    XCTAssertEqual(instance.stateMachine.attAuthorizationTimestamp.doubleValue, testTimestamp.doubleValue);
}

- (void)testLogNilEvent {
    MParticle *instance = [MParticle sharedInstance];
    NSException *e = nil;
    @try {
        [instance logEvent:(id _Nonnull)nil];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
}

- (void)testLogNilScreenEvent {
    MParticle *instance = [MParticle sharedInstance];
    NSException *e = nil;
    @try {
        [instance logScreenEvent:(id _Nonnull)nil];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
}

- (void)testSetATTStatusNotDetermined {
    MParticle *instance = [MParticle sharedInstance];
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"12345" identityType:MPIdentityIOSAdvertiserId];
    
    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
    
    NSException *e = nil;
    @try {
        [instance setATTStatus:(MPATTAuthorizationStatus)MPATTAuthorizationStatusNotDetermined withATTStatusTimestampMillis:nil];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
    
    XCTAssertEqual(instance.stateMachine.attAuthorizationStatus.intValue, MPATTAuthorizationStatusNotDetermined);
    XCTAssert(instance.stateMachine.attAuthorizationTimestamp);
    MPLog* logger = [[MPLog alloc] initWithLogLevel:MPILogLevelSwiftDebug];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)instance.stateMachine
                                                 userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)userDefaults
                                                     identity:(id<MPIdentityApiMPDeviceProtocol>)instance.identity
                                                       logger:logger];
    NSDictionary *deviceDict = [device dictionaryRepresentation];
    
    XCTAssertEqualObjects(deviceDict[kMPATT], @"not_determined");
    XCTAssert(deviceDict[kMPATTTimestamp]);
    
    currentUser = [[[MParticle sharedInstance] identity] currentUser];
    XCTAssertNil(currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
}

- (void)testSetATTStatusRestricted {
    MParticle *instance = [MParticle sharedInstance];
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"12345" identityType:MPIdentityIOSAdvertiserId];
    
    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
    
    NSException *e = nil;
    @try {
        [instance setATTStatus:(MPATTAuthorizationStatus)MPATTAuthorizationStatusRestricted withATTStatusTimestampMillis:nil];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
    
    XCTAssertEqual(instance.stateMachine.attAuthorizationStatus.intValue, MPATTAuthorizationStatusRestricted);
    XCTAssert(instance.stateMachine.attAuthorizationTimestamp);
    
    MPLog* logger = [[MPLog alloc] initWithLogLevel:MPILogLevelSwiftDebug];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)instance.stateMachine
                                                 userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)userDefaults
                                                     identity:(id<MPIdentityApiMPDeviceProtocol>)instance.identity
                                                       logger:logger];
    NSDictionary *deviceDict = [device dictionaryRepresentation];
    
    XCTAssertEqualObjects(deviceDict[kMPATT], @"restricted");
    XCTAssert(deviceDict[kMPATTTimestamp]);
    
    currentUser = [[[MParticle sharedInstance] identity] currentUser];
    XCTAssertNil(currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
}

- (void)testSetATTStatusDenied {
    MParticle *instance = [MParticle sharedInstance];
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"12345" identityType:MPIdentityIOSAdvertiserId];
    
    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
    
    NSException *e = nil;
    @try {
        [instance setATTStatus:(MPATTAuthorizationStatus)MPATTAuthorizationStatusDenied withATTStatusTimestampMillis:nil];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
    
    XCTAssertEqual(instance.stateMachine.attAuthorizationStatus.intValue, MPATTAuthorizationStatusDenied);
    XCTAssert(instance.stateMachine.attAuthorizationTimestamp);
    
    MPLog* logger = [[MPLog alloc] initWithLogLevel:MPILogLevelSwiftDebug];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)instance.stateMachine
                                                 userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)userDefaults
                                                     identity:(id<MPIdentityApiMPDeviceProtocol>)instance.identity
                                                       logger:logger];
    NSDictionary *deviceDict = [device dictionaryRepresentation];
    
    XCTAssertEqualObjects(deviceDict[kMPATT], @"denied");
    XCTAssert(deviceDict[kMPATTTimestamp]);
    
    currentUser = [[[MParticle sharedInstance] identity] currentUser];
    XCTAssertNil(currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
}

- (void)testSetATTStatusAuthorized {
    MParticle *instance = [MParticle sharedInstance];
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"12345" identityType:MPIdentityIOSAdvertiserId];
    
    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
    
    NSException *e = nil;
    @try {
        [instance setATTStatus:(MPATTAuthorizationStatus)MPATTAuthorizationStatusAuthorized withATTStatusTimestampMillis:nil];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
    
    XCTAssertEqual(instance.stateMachine.attAuthorizationStatus.intValue, MPATTAuthorizationStatusAuthorized);
    XCTAssert(instance.stateMachine.attAuthorizationTimestamp);
    
    MPLog* logger = [[MPLog alloc] initWithLogLevel:MPILogLevelSwiftDebug];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)instance.stateMachine
                                                 userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)userDefaults
                                                     identity:(id<MPIdentityApiMPDeviceProtocol>)instance.identity
                                                       logger:logger];
    NSDictionary *deviceDict = [device dictionaryRepresentation];
    
    XCTAssertEqualObjects(deviceDict[kMPATT], @"authorized");
    XCTAssert(deviceDict[kMPATTTimestamp]);
    
    currentUser = [[[MParticle sharedInstance] identity] currentUser];
    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
}

- (void)testSetATTStatusWithTimestamp {
    MParticle *instance = [MParticle sharedInstance];
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"12345" identityType:MPIdentityIOSAdvertiserId];
    
    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);

    NSNumber *testTimestamp = @([[NSDate date] timeIntervalSince1970] - 400);
    NSException *e = nil;
    @try {
        [instance setATTStatus:(MPATTAuthorizationStatus)MPATTAuthorizationStatusAuthorized withATTStatusTimestampMillis:testTimestamp];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
    
    XCTAssertEqual(instance.stateMachine.attAuthorizationStatus.intValue, MPATTAuthorizationStatusAuthorized);
    XCTAssertEqual(instance.stateMachine.attAuthorizationTimestamp.doubleValue, testTimestamp.doubleValue);
    
    MPLog* logger = [[MPLog alloc] initWithLogLevel:MPILogLevelSwiftDebug];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)instance.stateMachine
                                                 userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)userDefaults
                                                     identity:(id<MPIdentityApiMPDeviceProtocol>)instance.identity
                                                       logger:logger];
    NSDictionary *deviceDict = [device dictionaryRepresentation];
    
    XCTAssertEqualObjects(deviceDict[kMPATT], @"authorized");
    XCTAssertEqual(((NSNumber *)deviceDict[kMPATTTimestamp]).doubleValue, testTimestamp.doubleValue);
    
    currentUser = [[[MParticle sharedInstance] identity] currentUser];
    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
}

- (void)testSetATTStatusRemoveIDFA {
    MParticle *instance = [MParticle sharedInstance];
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"12345" identityType:MPIdentityIOSAdvertiserId];

    XCTAssertEqualObjects(@"12345", currentUser.identities[@(MPIdentityIOSAdvertiserId)]);

    NSException *e = nil;
    @try {
        [instance setATTStatus:(MPATTAuthorizationStatus)MPATTAuthorizationStatusDenied withATTStatusTimestampMillis:nil];
    } @catch (NSException *ex) {
        e = ex;
    }
    XCTAssertNil(e);
    
    XCTAssertEqual(instance.stateMachine.attAuthorizationStatus.intValue, MPATTAuthorizationStatusDenied);
    XCTAssert(instance.stateMachine.attAuthorizationTimestamp);
    
    MPLog* logger = [[MPLog alloc] initWithLogLevel:MPILogLevelSwiftDebug];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)instance.stateMachine
                                                 userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)userDefaults
                                                     identity:(id<MPIdentityApiMPDeviceProtocol>)instance.identity
                                                       logger:logger];
    NSDictionary *deviceDict = [device dictionaryRepresentation];
    
    XCTAssertEqualObjects(deviceDict[kMPATT], @"denied");
    XCTAssert(deviceDict[kMPATTTimestamp]);
    
    currentUser = [[[MParticle sharedInstance] identity] currentUser];
    XCTAssertNil(currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
}

- (void)testUserAgentDefault {
    id mockWebView = OCMClassMock([MParticleWebViewPRIVATE class]);
#if TARGET_OS_IOS == 1
    [[[mockWebView stub] andReturn:@"Example resolved agent"] userAgent];
#else
    [[[mockWebView stub] andReturn:[NSString stringWithFormat:@"mParticle Apple SDK/%@", MParticle.sharedInstance.version]] userAgent];
#endif
    id mockMParticle = OCMPartialMock([MParticle sharedInstance]);
    [[[mockMParticle stub] andReturn:mockWebView] webView];
    NSURL *url = [NSURL URLWithString:@"https://nativesdks.mparticle.com/events"];
    MPURL *mpURL = [[MPURL alloc] initWithURL:url defaultURL:url];
    NSData *body = [@"{}" dataUsingEncoding:NSUTF8StringEncoding];
    MPNetworkCommunication_PRIVATE *networkCommunication = [self sdkNetworkCommunication];
    MPConnector *connector = [[MPConnector alloc] initWithConfiguration:networkCommunication.connectorConfiguration];
    NSMutableURLRequest *urlRequest = [connector urlRequestForURL:mpURL
                                                          message:@"{}"
                                                       httpMethod:kMPHTTPMethodPost
                                                         postData:body
                                                           secret:nil];
    NSDictionary *fields = urlRequest.allHTTPHeaderFields;
    NSString *actualAgent = fields[@"User-Agent"];
    NSString *defaultAgent = [NSString stringWithFormat:@"mParticle Apple SDK/%@", MParticle.sharedInstance.version];
    #if TARGET_OS_IOS == 1
    XCTAssertNotEqualObjects(actualAgent, defaultAgent);
    #else
    XCTAssertEqualObjects(actualAgent, defaultAgent);
    #endif
}

- (void)testUserAgentCustom {
    NSString *customAgent = @"Foo 1.2.3 Like Bar";
    id mockWebView = OCMClassMock([MParticleWebViewPRIVATE class]);
    [[[mockWebView stub] andReturn:customAgent] userAgent];
    id mockMParticle = OCMPartialMock([MParticle sharedInstance]);
    [[[mockMParticle stub] andReturn:mockWebView] webView];
    
    NSURL *url = [NSURL URLWithString:@"https://nativesdks.mparticle.com/events"];
    MPURL *mpURL = [[MPURL alloc] initWithURL:url defaultURL:url];
    NSData *body = [@"{}" dataUsingEncoding:NSUTF8StringEncoding];
    MPNetworkCommunication_PRIVATE *networkCommunication = [self sdkNetworkCommunication];
    MPConnector *connector = [[MPConnector alloc] initWithConfiguration:networkCommunication.connectorConfiguration];
    NSMutableURLRequest *urlRequest = [connector urlRequestForURL:mpURL
                                                          message:@"{}"
                                                       httpMethod:kMPHTTPMethodPost
                                                         postData:body
                                                           secret:nil];
    NSDictionary *fields = urlRequest.allHTTPHeaderFields;
    NSString *actualAgent = fields[@"User-Agent"];
    XCTAssertEqualObjects(actualAgent, customAgent);
}

- (void)testUploadInterval {
    MParticle *instance = [MParticle sharedInstance];
    instance.backendController = [[MPBackendController_PRIVATE alloc] init];

    XCTAssertEqual(instance.uploadInterval, DEFAULT_DEBUG_UPLOAD_INTERVAL);
}

- (void)testSetUploadInterval {
    MParticle *instance = [MParticle sharedInstance];
    instance.backendController = [[MPBackendController_PRIVATE alloc] init];
    NSTimeInterval testInterval = 800.0;
    instance.uploadInterval = testInterval;

#if TARGET_OS_TV == 1
    XCTAssertEqual(instance.uploadInterval, DEFAULT_UPLOAD_INTERVAL);
#else
    XCTAssertEqual(instance.uploadInterval, testInterval);
#endif
}

#pragma mark Error, Exception, and Crash Handling Tests

- (void)testLogCrash {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    NSString *message = @"crash report";
    NSString *stackTrace = @"stack track from crash report";
    NSString* plCrashReport = @"plcrash report test string";
    
    [[[mockBackend expect] ignoringNonObjectArgs] logCrash:message stackTrace:stackTrace plCrashReport:plCrashReport completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    [instance logCrash:message stackTrace:stackTrace plCrashReport:plCrashReport];
    
    [mockBackend verifyWithDelay:5];
}

- (void)testLogCrashNilMessage {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    NSString *message = nil;
    NSString *stackTrace = @"stack track from crash report";
    NSString* plCrashReport = @"plcrash report test string";
    
    [[[mockBackend expect] ignoringNonObjectArgs] logCrash:message stackTrace:stackTrace plCrashReport:plCrashReport completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    [instance logCrash:message stackTrace:stackTrace plCrashReport:plCrashReport];
    
    [mockBackend verifyWithDelay:5];
}

- (void)testLogCrashNilStackTrace {
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    
    NSString *message = @"crash report";
    NSString *stackTrace = nil;
    NSString* plCrashReport = @"plcrash report test string";
    
    [[[mockBackend expect] ignoringNonObjectArgs] logCrash:message stackTrace:stackTrace plCrashReport:plCrashReport completionHandler:[OCMArg any]];
    
    MParticle *instance = [[MParticle alloc] init];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockBackend] backendController];
    
    [instance logCrash:message stackTrace:stackTrace plCrashReport:plCrashReport];
    
    [mockBackend verifyWithDelay:5];
}

#pragma mark Workspace Switching Tests

#define WORKSPACE_SWITCHING_TIMEOUT 60

// Spins the main run loop until condition() is true, so main-queue work the SDK
// schedules during start-up and workspace switching still runs. Returns NO on timeout.
static BOOL MPWaitForCondition(NSTimeInterval timeout, BOOL (^condition)(void)) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (!condition()) {
        if ([[NSDate date] compare:deadline] == NSOrderedDescending) {
            return NO;
        }
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    return YES;
}

- (void)testSwitchWorkspaceOptions {
    MParticle *instance = [MParticle sharedInstance];
    XCTAssertNotNil(instance);
    XCTAssertNil(instance.options);

    MParticleOptions *options1 = [MParticleOptions optionsWithKey:@"unit-test-key1" secret:@"unit-test-secret1"];
    [instance startWithOptions:options1];

    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return instance.initialized && instance.options != nil;
    }), @"SDK did not finish initializing");

    XCTAssertEqualObjects(instance.options.apiKey, @"unit-test-key1");
    XCTAssertEqualObjects(instance.options.apiSecret, @"unit-test-secret1");

    MParticleOptions *options2 = [MParticleOptions optionsWithKey:@"unit-test-key2" secret:@"unit-test-secret2"];
    [instance switchWorkspaceWithOptions:options2];

    // switchWorkspaceWithOptions: installs a replacement shared instance.
    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        MParticle *current = [MParticle sharedInstance];
        return current != instance && current.initialized && current.options != nil;
    }), @"Workspace switch did not complete");

    MParticle *instance3 = [MParticle sharedInstance];
    MParticle *instance4 = [MParticle sharedInstance];

    // The replaced instance keeps the options it was started with.
    XCTAssertNotNil(instance.options);
    XCTAssertEqualObjects(instance.options.apiKey, @"unit-test-key1");
    XCTAssertEqualObjects(instance.options.apiSecret, @"unit-test-secret1");

    XCTAssertNotNil(instance3.options);
    XCTAssertEqualObjects(instance3.options.apiKey, @"unit-test-key2");
    XCTAssertEqualObjects(instance3.options.apiSecret, @"unit-test-secret2");
    XCTAssertNotEqual(instance, instance3);
    XCTAssertEqual(instance3, instance4);
}

- (void)testSwitchWorkspaceSideloadedKits {
    // Start with a sideloaded kit
    MParticleOptions *options1 = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    MPKitTestClassSideloaded *kitTestSideloaded1 = [[MPKitTestClassSideloaded alloc] init];
    options1.sideloadedKits = @[[[MPSideloadedKit alloc] initWithKitInstance:kitTestSideloaded1]];

    [[MParticle sharedInstance] startWithOptions:options1];

    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance].initialized
            && MPKitContainer_PRIVATE.registeredKits.count == 1;
    }), @"Sideloaded kit was not registered");
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 1);
    XCTAssertEqualObjects(((id<MPExtensionKitProtocol>)MPKitContainer_PRIVATE.registeredKits.anyObject).wrapperInstance, kitTestSideloaded1);

    // Switch workspace with a new sideloaded kit
    MParticleOptions *options2 = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    MPKitTestClassSideloaded *kitTestSideloaded2 = [[MPKitTestClassSideloaded alloc] init];
    options2.sideloadedKits = @[[[MPSideloadedKit alloc] initWithKitInstance:kitTestSideloaded2]];

    MParticle *instanceBeforeFirstSwitch = [MParticle sharedInstance];
    [instanceBeforeFirstSwitch switchWorkspaceWithOptions:options2];

    // Wait for the replacement kit itself, not just for the switch to start.
    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance] != instanceBeforeFirstSwitch
            && [MParticle sharedInstance].initialized
            && ((id<MPExtensionKitProtocol>)MPKitContainer_PRIVATE.registeredKits.anyObject).wrapperInstance == kitTestSideloaded2;
    }), @"Replacement sideloaded kit did not take over");
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 1);
    XCTAssertEqualObjects(((id<MPExtensionKitProtocol>)MPKitContainer_PRIVATE.registeredKits.anyObject).wrapperInstance, kitTestSideloaded2);

    // Switch workspace with no sideloaded kits
    MParticleOptions *options3 = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    MParticle *instanceBeforeSecondSwitch = [MParticle sharedInstance];
    [instanceBeforeSecondSwitch switchWorkspaceWithOptions:options3];

    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance] != instanceBeforeSecondSwitch
            && [MParticle sharedInstance].initialized
            && MPKitContainer_PRIVATE.registeredKits.count == 0;
    }), @"Sideloaded kits were not cleared by the workspace switch");
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 0);
}

// Kits without configurations should NOT be removed from the registry even if they implement `stop` becuase it means they weren't used by the previous workspace
- (void)testSwitchWorkspaceKitsNoConfigurations {
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 0);
    [MParticle registerExtension:[[MPKitRegister alloc] initWithName:@"TestKitNoStop" className:@"MPKitTestClassNoStartImmediately"]];
    [MParticle registerExtension:[[MPKitRegister alloc] initWithName:@"TestKitWithStop" className:@"MPKitTestClassNoStartImmediatelyWithStop"]];
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 2);

    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    MParticle *instanceBeforeSwitch = [MParticle sharedInstance];
    [instanceBeforeSwitch startWithOptions:options];

    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance].initialized;
    }), @"SDK did not finish initializing");
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 2);

    [[MParticle sharedInstance] switchWorkspaceWithOptions:options];

    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance] != instanceBeforeSwitch
            && [MParticle sharedInstance].initialized;
    }), @"Workspace switch did not complete");
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 2);
}

// Kits with configurations that don't implement `stop` should be removed from the registry because they can't be cleanly restarted
- (void)testSwitchWorkspaceKitsWithoutStop {
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 0);
    MPKitRegister *registerNoStop = [[MPKitRegister alloc] initWithName:@"TestKitNoStop" className:@"MPKitTestClassNoStartImmediately"];
    [MParticle registerExtension:registerNoStop];

    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    [[MParticle sharedInstance] startWithOptions:options];

    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance].initialized;
    }), @"SDK did not finish initializing");

    registerNoStop.wrapperInstance = [[MPKitTestClassNoStartImmediately alloc] init];
    [MParticle sharedInstance].kitContainer_PRIVATE.kitConfigurations[@42] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @42}];

    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 1);

    MParticle *instanceBeforeSwitch = [MParticle sharedInstance];
    [instanceBeforeSwitch switchWorkspaceWithOptions:options];

    // The registry is emptied by the flush the switch triggers, which lands on the main
    // queue, so wait for the observable outcome rather than for the switch alone.
    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance] != instanceBeforeSwitch
            && [MParticle sharedInstance].initialized
            && MPKitContainer_PRIVATE.registeredKits.count == 0;
    }), @"Kits were not released by the workspace switch");
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 0);
}

// Kits with configurations that implement `stop` shouldn't be removed from the registry because they can be cleanly restarted
- (void)testSwitchWorkspaceKitsWithStop {
    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 0);
    MPKitRegister *registerWithStop = [[MPKitRegister alloc] initWithName:@"TestKitWithStop" className:@"MPKitTestClassNoStartImmediatelyWithStop"];
    [MParticle registerExtension:registerWithStop];

    MParticleOptions *options = [MParticleOptions optionsWithKey:@"unit-test-key" secret:@"unit-test-secret"];
    MParticle *instanceBeforeSwitch = [MParticle sharedInstance];
    [instanceBeforeSwitch startWithOptions:options];

    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance].initialized;
    }), @"SDK did not finish initializing kits");

    registerWithStop.wrapperInstance = [[MPKitTestClassNoStartImmediatelyWithStop alloc] init];
    [MParticle sharedInstance].kitContainer_PRIVATE.kitConfigurations[@43] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @43}];

    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 1);

    [[MParticle sharedInstance] switchWorkspaceWithOptions:options];

    // switchWorkspaceWithOptions: installs a replacement shared instance; once it
    // has, the switch is far enough along to assert the registry survived it.
    XCTAssertTrue(MPWaitForCondition(WORKSPACE_SWITCHING_TIMEOUT, ^BOOL{
        return [MParticle sharedInstance] != instanceBeforeSwitch
            && [MParticle sharedInstance].initialized;
    }), @"Workspace switch did not complete");

    XCTAssertEqual(MPKitContainer_PRIVATE.registeredKits.count, 1);
}


- (void)testSetWrapperSdk {
    MParticle *instance = [MParticle sharedInstance];
    id mockInstance = OCMPartialMock(instance);
    id mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[mockInstance stub] andReturn:mockContainer] kitContainer_PRIVATE];
    [[[mockInstance stub] andReturn:mockInstance] sharedInstance];

    MPWrapperSdk wrapperSdk = MPWrapperSdkXamarin;
    NSString *wrapperSdkVersion = @"1.0.0";

    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(setWrapperSdk:version:);
    OCMExpect([mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], @(wrapperSdk));
        XCTAssertEqualObjects(params[1], wrapperSdkVersion);
        return YES;
    }]
                                     messageType:MPMessageTypeUnknown
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [MParticle _setWrapperSdk_internal:wrapperSdk version:wrapperSdkVersion];

    [self waitForExpectationsWithTimeout:0.2 handler:nil];

    XCTAssertEqual([MParticle _wrapperSdk_internal], wrapperSdk);
    XCTAssertEqualObjects([MParticle _wrapperSdkVersion_internal], wrapperSdkVersion);

    OCMVerifyAll(mockContainer);
    
    [mockInstance stopMocking];
    [mockContainer stopMocking];
    mockInstance = nil;
    mockContainer = nil;
}

- (void)testConcurrentRoktAccessorReturnsSameInstance {
    const NSInteger totalCalls = 32;
    MParticle *instance = [MParticle sharedInstance];
    MPRokt *originalRokt = [instance valueForKey:@"_rokt"];
    [instance setValue:nil forKey:@"_rokt"];

    dispatch_queue_t queue = dispatch_queue_create("com.mparticle.test.roktLazyInit", DISPATCH_QUEUE_CONCURRENT);
    dispatch_group_t group = dispatch_group_create();
    NSMutableSet<MPRokt *> *instances = [NSMutableSet set];
    __block NSInteger nonNilCount = 0;

    for (NSInteger i = 0; i < totalCalls; i++) {
        dispatch_group_async(group, queue, ^{
            MPRokt *rokt = instance.rokt;
            XCTAssertNotNil(rokt);
            @synchronized (instances) {
                if (rokt) {
                    nonNilCount++;
                    [instances addObject:rokt];
                }
            }
        });
    }

    long waitResult = dispatch_group_wait(group, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
    if (waitResult != 0) {
        XCTFail(@"Timed out waiting for concurrent rokt initialization");
        return;
    }
    XCTAssertEqual(nonNilCount, totalCalls);
    XCTAssertEqual(instances.count, 1);

    [instance setValue:originalRokt forKey:@"_rokt"];
}

- (void)testAttachStateMachineInvalidatesQueuedRouteAfterPreviousStateMachineDeallocates {
    MPAutoScreenTracker *tracker = [[MPAutoScreenTracker alloc] init];
    UIViewController *host = [[UIViewController alloc] init];
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    window.rootViewController = host;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];

    NSMutableArray<NSString *> *emitted = [NSMutableArray array];
    [tracker configureWrapperEmitCallback:^(NSString *name,
                                            NSDictionary<NSString *, id> *attributes,
                                            UIViewController * _Nullable controller,
                                            UIWindowScene * _Nullable scene,
                                            void (^completion)(BOOL)) {
        [emitted addObject:name];
        completion(YES);
    }];
    [tracker setEnabled:YES installSwizzles:NO];

    __weak MPStateMachine_PRIVATE *weakSmA = nil;
    dispatch_semaphore_t queued = dispatch_semaphore_create(0);
    @autoreleasepool {
        MPStateMachine_PRIVATE *smA = [[MPStateMachine_PRIVATE alloc] initWithUserDefaults:MPUserDefaultsConnector.userDefaults
                                                                                 connector:(id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init]
                                                                              messageQueue:dispatch_get_main_queue()
                                                                                sdkVersion:@"0.0.0"
                                                                          deploymentTarget:0
                                                                                  buildSDK:0];
        weakSmA = smA;
        // Let smA's init main-queue block finish so it does not retain smA past the autoreleasepool.
        XCTestExpectation *initDrain = [self expectationWithDescription:@"drain smA init"];
        dispatch_async(dispatch_get_main_queue(), ^{ [initDrain fulfill]; });
        [self waitForExpectations:@[initDrain] timeout:2.0];

        [tracker attachStateMachine:smA];
        [tracker resetAllState];

        // Queue a synthetic route after resetAllState (new generation) before smA releases and smB attaches.
        UIWindowScene *windowScene = window.windowScene;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            [tracker reportWrapperRouteWithName:@"/stale-between-reset-and-attach"
                                       routeKey:@"/stale/between"
                                     attributes:nil
                                     controller:host
                                          scene:windowScene];
            dispatch_semaphore_signal(queued);
        });
        XCTAssertEqual(dispatch_semaphore_wait(queued, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC))), 0);
    }

    XCTAssertNil(weakSmA, @"Previous state machine should be deallocated before workspace B attaches");
    MPStateMachine_PRIVATE *smB = [MParticle sharedInstance].stateMachine;
    [tracker attachStateMachine:smB];

    XCTestExpectation *drain = [self expectationWithDescription:@"drain queued stale route"];
    dispatch_async(dispatch_get_main_queue(), ^{ [drain fulfill]; });
    [self waitForExpectations:@[drain] timeout:2.0];

    XCTAssertEqual(emitted.count, 0u);
    window.hidden = YES;
    window.rootViewController = nil;
}

- (void)testRetiringWorkspaceRejectsWrapperRouteReportsAndInvalidatesAtHandoff {
    MPAutoScreenTracker *tracker = [MPAutoScreenTracker shared];
    BOOL wasEnabled = tracker.isEnabled;
    UIViewController *host = [[UIViewController alloc] init];
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    window.rootViewController = host;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];

    NSMutableArray<NSString *> *emitted = [NSMutableArray array];
    [tracker configureWrapperEmitCallback:^(NSString *name,
                                            NSDictionary<NSString *, id> *attributes,
                                            UIViewController * _Nullable controller,
                                            UIWindowScene * _Nullable scene,
                                            void (^completion)(BOOL)) {
        [emitted addObject:name];
        completion(YES);
    }];
    [tracker setEnabled:YES installSwizzles:NO];

    MParticle *workspaceA = [MParticle sharedInstance];
    XCTestExpectation *handoffComplete = [self expectationWithDescription:@"workspace teardown handoff"];
    [workspaceA resetForSwitchingWorkspaces:^{
        [handoffComplete fulfill];
    }];

    // Workspace A is now retiring; reports sent to A during teardown must be rejected.
    [workspaceA mp_reportWrapperRoute:@"/from-retiring-workspace-a"
                             routeKey:@"/retiring/1"
                           attributes:@{@"workspace": @"A"}
                       hostController:host];

    [self waitForExpectations:@[handoffComplete] timeout:5.0];

    XCTestExpectation *drain = [self expectationWithDescription:@"drain main queue after handoff"];
    dispatch_async(dispatch_get_main_queue(), ^{ [drain fulfill]; });
    [self waitForExpectations:@[drain] timeout:2.0];

    XCTAssertEqual(emitted.count, 0u);

    [tracker configureWrapperEmitCallback:nil];
    [tracker setEnabled:wasEnabled installSwizzles:NO];
    [tracker resetAllState];
    window.hidden = YES;
    window.rootViewController = nil;
}

- (void)testPausedWorkerFromWorkspaceADoesNotLogSyntheticAttributeAfterSwitchToWorkspaceB {
    BOOL (^previousSceneOverride)(UIWindowScene *) = MPAutoScreenTracker.isWindowSceneEligibleOverride;
    MPAutoScreenTracker.isWindowSceneEligibleOverride = ^BOOL(UIWindowScene *scene) { return YES; };
    MPAutoScreenTracker *tracker = [[MPAutoScreenTracker alloc] init];
    UIViewController *host = [[UIViewController alloc] init];
    UIApplication *app = UIApplication.sharedApplication;
    UIWindowScene *activeScene = app ? [MPAutoScreenTracker eligibleWindowSceneInApplication:app] : nil;
    UIWindow *window = activeScene
        ? [[UIWindow alloc] initWithWindowScene:activeScene]
        : [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    window.frame = activeScene ? activeScene.coordinateSpace.bounds : CGRectMake(0, 0, 320, 480);
    window.rootViewController = host;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];

    @try {
    NSMutableArray<NSString *> *emittedNames = [NSMutableArray array];
    NSMutableArray<NSDictionary<NSString *, id> *> *emittedAttrs = [NSMutableArray array];
    [tracker configureWrapperEmitCallback:^(NSString *name,
                                            NSDictionary<NSString *, id> *attributes,
                                            UIViewController * _Nullable controller,
                                            UIWindowScene * _Nullable scene,
                                            void (^completion)(BOOL)) {
        [emittedNames addObject:name];
        [emittedAttrs addObject:attributes ?: @{}];
        completion(YES);
    }];

    MPStateMachine_PRIVATE *smA = [[MPStateMachine_PRIVATE alloc] initWithUserDefaults:MPUserDefaultsConnector.userDefaults
                                                                             connector:(id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init]
                                                                          messageQueue:dispatch_get_main_queue()
                                                                            sdkVersion:@"0.0.0"
                                                                      deploymentTarget:0
                                                                              buildSDK:0];
    MPStateMachine_PRIVATE *smB = [[MPStateMachine_PRIVATE alloc] initWithUserDefaults:MPUserDefaultsConnector.userDefaults
                                                                             connector:(id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init]
                                                                          messageQueue:dispatch_get_main_queue()
                                                                            sdkVersion:@"0.0.0"
                                                                      deploymentTarget:0
                                                                              buildSDK:0];
    [tracker attachStateMachine:smA];
    [tracker setEnabled:YES installSwizzles:NO];

    // Pause a worker after workspace A passes its retirement/consent checks, before calling into the tracker.
    UIWindowScene *windowScene = window.windowScene;
    dispatch_semaphore_t workerReady = dispatch_semaphore_create(0);
    dispatch_semaphore_t allowWorkerResume = dispatch_semaphore_create(0);
    dispatch_semaphore_t workerDone = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        dispatch_semaphore_signal(workerReady);
        dispatch_semaphore_wait(allowWorkerResume, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)));
        [tracker reportWrapperRouteWithName:@"/workspace-a-paused"
                                   routeKey:@"/a/paused"
                                 attributes:@{@"synthetic_attr": @"workspace-a-value"}
                                 controller:host
                                      scene:windowScene
                               stateMachine:smA];
        dispatch_semaphore_signal(workerDone);
    });
    XCTAssertEqual(dispatch_semaphore_wait(workerReady, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC))), 0);

    // Switch to enabled workspace B while workspace A's worker is paused.
    [tracker resetWorkspaceState];
    [tracker attachStateMachine:smB];
    [tracker setEnabled:YES installSwizzles:NO];

    // Resume workspace A's worker; the tracker must reject A's report under the lock.
    dispatch_semaphore_signal(allowWorkerResume);
    XCTAssertEqual(dispatch_semaphore_wait(workerDone, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC))), 0);

    XCTestExpectation *drain = [self expectationWithDescription:@"drain main queue after workspace A worker resumes"];
    dispatch_async(dispatch_get_main_queue(), ^{ [drain fulfill]; });
    [self waitForExpectations:@[drain] timeout:2.0];

    XCTAssertEqual(emittedNames.count, 0u);
    XCTAssertEqual(emittedAttrs.count, 0u);

    // Workspace B's own report succeeds.
    [tracker reportWrapperRouteWithName:@"/workspace-b-active"
                               routeKey:@"/b/active"
                             attributes:@{@"synthetic_attr": @"workspace-b-ok"}
                             controller:host
                                  scene:windowScene
                           stateMachine:smB];
    XCTAssertEqualObjects(emittedNames, (@[@"/workspace-b-active"]));
    XCTAssertEqualObjects(emittedAttrs.firstObject[@"synthetic_attr"], @"workspace-b-ok");
    } @finally {
        MPAutoScreenTracker.isWindowSceneEligibleOverride = previousSceneOverride;
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

- (void)testWrapperRouteReportedAfterWorkspaceResetBeforeConfigArrivesReplaysOnEnable {
    BOOL (^previousSceneOverride)(UIWindowScene *) = MPAutoScreenTracker.isWindowSceneEligibleOverride;
    MPAutoScreenTracker.isWindowSceneEligibleOverride = ^BOOL(UIWindowScene *scene) { return YES; };
    MPAutoScreenTracker *tracker = [[MPAutoScreenTracker alloc] init];
    UIViewController *host = [[UIViewController alloc] init];
    UIApplication *app = UIApplication.sharedApplication;
    UIWindowScene *activeScene = app ? [MPAutoScreenTracker eligibleWindowSceneInApplication:app] : nil;
    UIWindow *window = activeScene
        ? [[UIWindow alloc] initWithWindowScene:activeScene]
        : [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    window.frame = activeScene ? activeScene.coordinateSpace.bounds : CGRectMake(0, 0, 320, 480);
    window.rootViewController = host;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];

    @try {
    NSMutableArray<NSString *> *emittedNames = [NSMutableArray array];
    NSMutableArray<NSDictionary<NSString *, id> *> *emittedAttrs = [NSMutableArray array];
    [tracker configureWrapperEmitCallback:^(NSString *name,
                                            NSDictionary<NSString *, id> *attributes,
                                            UIViewController * _Nullable controller,
                                            UIWindowScene * _Nullable scene,
                                            void (^completion)(BOOL)) {
        [emittedNames addObject:name];
        [emittedAttrs addObject:attributes ?: @{}];
        completion(YES);
    }];

    MPStateMachine_PRIVATE *smA = [[MPStateMachine_PRIVATE alloc] initWithUserDefaults:MPUserDefaultsConnector.userDefaults
                                                                             connector:(id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init]
                                                                          messageQueue:dispatch_get_main_queue()
                                                                            sdkVersion:@"0.0.0"
                                                                      deploymentTarget:0
                                                                              buildSDK:0];
    MPStateMachine_PRIVATE *smB = [[MPStateMachine_PRIVATE alloc] initWithUserDefaults:MPUserDefaultsConnector.userDefaults
                                                                             connector:(id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init]
                                                                          messageQueue:dispatch_get_main_queue()
                                                                            sdkVersion:@"0.0.0"
                                                                      deploymentTarget:0
                                                                              buildSDK:0];
    [tracker attachStateMachine:smA];
    [tracker setEnabled:YES installSwizzles:NO];

    [tracker reportWrapperRouteWithName:@"/workspace-a-home"
                               routeKey:@"/a/home"
                             attributes:@{@"workspace_tag": @"a"}
                             controller:host
                                  scene:window.windowScene
                           stateMachine:smA];
    XCTAssertEqualObjects(emittedNames, (@[@"/workspace-a-home"]));

    // Workspace switch/reset clears state, disables tracking until new config arrives, and detaches smA.
    [tracker resetWorkspaceState];
    XCTAssertFalse(tracker.isEnabled);
    XCTAssertFalse(tracker.isAutoScreenTrackingActive);

    // A stale report from retired workspace A while detached must be rejected and not block workspace B.
    [tracker reportWrapperRouteWithName:@"/workspace-a-stale"
                               routeKey:@"/a/stale"
                             attributes:@{@"workspace_tag": @"a-stale"}
                             controller:host
                                  scene:window.windowScene
                           stateMachine:smA];
    XCTAssertEqual(emittedNames.count, 1u);

    // Workspace B reports a route before its config arrives: adopted and stored, not emitted yet.
    [tracker reportWrapperRouteWithName:@"/workspace-b-preconfig"
                               routeKey:@"/b/preconfig"
                             attributes:@{@"workspace_tag": @"b-preconfig"}
                             controller:host
                                  scene:window.windowScene
                           stateMachine:smB];
    XCTAssertEqual(emittedNames.count, 1u);

    // Workspace B config arrives and enables auto screen tracking; stored pre-config route replays.
    [tracker attachStateMachine:smB];
    [tracker setEnabled:YES installSwizzles:NO];

    XCTestExpectation *drain1 = [self expectationWithDescription:@"drain initial evaluation after workspace B enable"];
    dispatch_async(dispatch_get_main_queue(), ^{ [drain1 fulfill]; });
    [self waitForExpectations:@[drain1] timeout:2.0];

    XCTestExpectation *drain2 = [self expectationWithDescription:@"drain settle after workspace B enable"];
    dispatch_async(dispatch_get_main_queue(), ^{ [drain2 fulfill]; });
    [self waitForExpectations:@[drain2] timeout:2.0];

    XCTAssertEqualObjects(emittedNames, (@[@"/workspace-a-home", @"/workspace-b-preconfig"]));
    XCTAssertEqualObjects(emittedAttrs.lastObject[@"workspace_tag"], @"b-preconfig");
    } @finally {
        MPAutoScreenTracker.isWindowSceneEligibleOverride = previousSceneOverride;
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

@end
