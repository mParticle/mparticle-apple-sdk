#import "MPKitFirebase.h"
#import <XCTest/XCTest.h>
#import <FirebaseCore/FirebaseCore.h>
#import <FirebaseAnalytics/FirebaseAnalytics.h>

@interface FIRApp()
+ (void)resetApps;
@end

@interface MPKitFirebase()
- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration withConsentState:(MPConsentState *)consentState;
- (NSString *)standardizeNameOrKey:(NSString *)nameOrKey forEvent:(BOOL)forEvent;
- (NSString *)getEventNameForCommerceEvent:(MPCommerceEvent *)commerceEvent parameters:(NSDictionary<NSString *, id> *)parameters;
- (NSDictionary<NSString *, id> *)getParameterForCommerceEvent:(MPCommerceEvent *)commerceEvent;
- (NSMutableDictionary<NSString *, id> *)getParametersForScreen:(MPEvent *)screenEvent;
- (NSString *)userIdForFirebase:(FilteredMParticleUser *)currentUser;
+ (NSMutableSet<NSString *> *)sharedForwardedUserPropertyKeys;
+ (void)resetInMemoryForwardedUserPropertyKeys;
+ (void)clearForwardedUserPropertyKeys;
- (void)applyFirebaseConsent:(NSDictionary<FIRConsentType, FIRConsentStatus> *)consent;
- (void)applyFirebaseUserID:(nullable NSString *)userID;
- (void)applyFirebaseUserProperty:(nullable NSString *)value forName:(NSString *)name;
- (nullable NSString *)firebaseAppInstanceID;
- (void)persistIntegrationAttributes:(NSDictionary<NSString *, NSString *> *)integrationAttributes;
- (void)clearInstanceIDIntegration;
@end

@interface MPKitFirebaseUserFixture : FilteredMParticleUser
@property (nonatomic, strong) NSNumber *stubUserId;
@property (nonatomic, strong) NSDictionary<NSNumber *, NSString *> *stubUserIdentities;
@property (nonatomic, strong) NSDictionary<NSString *, id> *stubUserAttributes;
@end

@implementation MPKitFirebaseUserFixture
- (NSNumber *)userId {
    return self.stubUserId ?: @0;
}

- (NSDictionary<NSNumber *, NSString *> *)userIdentities {
    return self.stubUserIdentities ?: @{};
}

- (NSDictionary<NSString *, id> *)userAttributes {
    return self.stubUserAttributes ?: @{};
}
@end

// Exercise the ordinary startup entry point without sending anything to Firebase.
@interface MPKitFirebaseConsentUserFixture : NSObject
@property (nonatomic, strong) MPConsentState *consentState;
@end

@implementation MPKitFirebaseConsentUserFixture
@end

@interface MPKitFirebaseConsentAPIFixture : MPKitAPI
@property (nonatomic, strong) id userFixture;
@property (nonatomic, weak) id requestedKit;
@end

@implementation MPKitFirebaseConsentAPIFixture
- (FilteredMParticleUser *)getCurrentUserWithKit:(id<MPKitProtocol>)kit {
    self.requestedKit = kit;
    return (FilteredMParticleUser *)self.userFixture;
}
@end

@interface MPKitFirebaseConsentStartupSpy : MPKitFirebase
@property (nonatomic, strong) MPKitFirebaseConsentAPIFixture *apiFixture;
@property (nonatomic, strong) MPConsentState *startupConsent;
@property (nonatomic, assign) BOOL startupCalled;
@end

@implementation MPKitFirebaseConsentStartupSpy
- (MPKitAPI *)kitApi {
    return self.apiFixture;
}

- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration
                                      withConsentState:(MPConsentState *)consentState {
    self.startupCalled = YES;
    self.startupConsent = consentState;
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode]
                                      returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPKitFirebaseRecordingSpy : MPKitFirebase
@property (nonatomic, strong) MPKitFirebaseConsentAPIFixture *apiFixture;
@property (nonatomic, strong) NSMutableArray<NSString *> *recordedEvents;
@property (nonatomic, strong) NSMutableArray<NSDictionary<FIRConsentType, FIRConsentStatus> *> *recordedConsents;
@property (nonatomic, strong) NSMutableArray<id> *recordedUserIDs;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *recordedUserProperties;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSString *, NSString *> *simulatedFirebaseUserProperties;
@property (nonatomic, copy, nullable) NSString *stubAppInstanceID;
@property (nonatomic, assign) BOOL forwardIntegrationAttributeCalls;
@end

@implementation MPKitFirebaseRecordingSpy
- (instancetype)init {
    self = [super init];
    if (self) {
        _recordedEvents = [NSMutableArray array];
        _recordedConsents = [NSMutableArray array];
        _recordedUserIDs = [NSMutableArray array];
        _recordedUserProperties = [NSMutableArray array];
    }
    return self;
}

- (MPKitAPI *)kitApi {
    return self.apiFixture ?: [super kitApi];
}

- (void)applyFirebaseConsent:(NSDictionary<FIRConsentType, FIRConsentStatus> *)consent {
    [self.recordedEvents addObject:@"consent"];
    [self.recordedConsents addObject:[consent copy]];
}

- (void)applyFirebaseUserID:(nullable NSString *)userID {
    [self.recordedUserIDs addObject:userID ?: [NSNull null]];
}

- (void)applyFirebaseUserProperty:(nullable NSString *)value forName:(NSString *)name {
    [self.recordedUserProperties addObject:@{
        @"name": name,
        @"value": value ?: [NSNull null]
    }];
    if (self.simulatedFirebaseUserProperties != nil) {
        if (value != nil) {
            self.simulatedFirebaseUserProperties[name] = value;
        } else {
            [self.simulatedFirebaseUserProperties removeObjectForKey:name];
        }
    }
}

- (nullable NSString *)firebaseAppInstanceID {
    [self.recordedEvents addObject:@"readInstanceID"];
    return self.stubAppInstanceID;
}

- (void)persistIntegrationAttributes:(NSDictionary<NSString *, NSString *> *)integrationAttributes {
    [self.recordedEvents addObject:@"persistInstanceID"];
    if (self.forwardIntegrationAttributeCalls) {
        [super persistIntegrationAttributes:integrationAttributes];
    }
}

- (void)clearInstanceIDIntegration {
    [self.recordedEvents addObject:@"clearInstanceID"];
    if (self.forwardIntegrationAttributeCalls) {
        [super clearInstanceIDIntegration];
    }
}
@end

@interface MPKitFirebaseTests : XCTestCase
@end

@implementation MPKitFirebaseTests

- (void)setUp {
    [super setUp];
    [MPKitFirebase clearForwardedUserPropertyKeys];

    // Values from GoogleService-Info.plist (FIROptions does not support IS_*, PLIST_VERSION)
    NSString *googleAppID = @"1:123456789012:ios:abcdef1234567890";
    NSString *gcmSenderID = @"123456789012";
    // FirebaseInstallations requires a 39-character APIKey starting with "A"; avoid the "AIza" Google API key prefix so secret scanners do not flag this synthetic test value.
    NSString *apiKey = @"ATestKeyForUnitTestingPlaceholder123456";
    NSString *projectID = @"mparticle-test-project";
    NSString *storageBucket = @"mparticle-test-project.appspot.com";
    NSString *bundleID = @"com.mparticle.mParticle-FirebaseGA4-Tests";

    FIROptions *options = [[FIROptions alloc] initWithGoogleAppID:googleAppID GCMSenderID:gcmSenderID];
    options.APIKey = apiKey;
    options.projectID = projectID;
    options.storageBucket = storageBucket;
    options.bundleID = bundleID;
    [FIRApp configureWithOptions:options];
}

- (void)tearDown {
    [MPKitFirebase clearForwardedUserPropertyKeys];
    [FIRApp resetApps];
}

- (void)testKitCode {
    XCTAssertEqualObjects([MPKitFirebase kitCode], @243);
}

- (void)testStarted {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    XCTAssertTrue(exampleKit.started);
}

- (void)testLogCommerceEvent {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];
    XCTAssertTrue(execStatus.success);
}

- (void)testLogCommerceEventPurchase {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    MPProduct *product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"9who" quantity:@1 price:@42.0];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertTrue(execStatus.success);
}

- (void)testLogCommerceEventImpression {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    MPProduct *product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"9who" quantity:@1 price:@42.0];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithImpressionName:@"suggested products list" product:product];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertTrue(execStatus.success);
}

- (void)testLogCommerceEventPromotion {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    MPPromotion *promotion = [[MPPromotion alloc] init];
    promotion.promotionId = @"my_promo_1";
    promotion.creative = @"sale_banner_1";
    promotion.name = @"App-wide 50% off sale";
    promotion.position = @"dashboard_bottom";

    MPPromotionContainer *container = [[MPPromotionContainer alloc] initWithAction:MPPromotionActionView promotion:promotion];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithPromotionContainer:container];

    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertTrue(execStatus.success);
}

- (void)testLogEvent {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    MPEvent *event = [[MPEvent alloc] initWithName:@"example" type:MPEventTypeOther];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertTrue(execStatus.success);
}

- (void)testLogEventWithNilEvent {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    MPEvent *event = nil;
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertFalse(execStatus.success);
}

- (void)testSanitization {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];

    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event name" forEvent:YES], @"event_name");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event_name " forEvent:YES], @"event_name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event  name " forEvent:YES], @"event_name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event - name " forEvent:YES], @"event_name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event name" forEvent:NO], @"event_name");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event_name " forEvent:NO], @"event_name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event  name " forEvent:NO], @"event_name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event - name " forEvent:NO], @"event_name_");
}

- (void)testSanitizationOfAKeyWithNoAllowedCharacters {
    // A key that standardizes to nothing takes the invalid-key constant the GA4 kit uses, rather
    // than raising on the empty string.
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];

    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"###" forEvent:NO], @"invalid_ga4_key");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"" forEvent:NO], @"invalid_ga4_key");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"\u65e5\u672c\u8a9e" forEvent:YES], @"invalid_ga4_key");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"_" forEvent:NO], @"_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"1 key" forEvent:NO], @"key");
}

- (void)testCommerceEventCheckoutOptions {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    // Test fallback when not using
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    NSDictionary<NSString *, id> *parameters = [exampleKit getParameterForCommerceEvent:event];
    NSString *eventName = [exampleKit getEventNameForCommerceEvent:event parameters:parameters];
    XCTAssertEqualObjects(kFIREventSelectItem, eventName);

    // Test kFIREventAddShippingInfo
    event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [event addCustomFlag:kFIREventAddShippingInfo withKey:kMPFIRCommerceEventType];
    eventName = [exampleKit getEventNameForCommerceEvent:event parameters:parameters];
    XCTAssertEqualObjects(kFIREventAddShippingInfo, eventName);

    // Test kFIREventAddPaymentInfo
    event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [event addCustomFlag:kFIREventAddPaymentInfo withKey:kMPFIRCommerceEventType];
    eventName = [exampleKit getEventNameForCommerceEvent:event parameters:parameters];
    XCTAssertEqualObjects(kFIREventAddPaymentInfo, eventName);

    // Test both (defaults to kFIREventAddShippingInfo)
    event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [event addCustomFlags:@[kFIREventAddShippingInfo, kFIREventAddPaymentInfo] withKey:kMPFIRCommerceEventType];
    eventName = [exampleKit getEventNameForCommerceEvent:event parameters:parameters];
    XCTAssertEqualObjects(kFIREventAddShippingInfo, eventName);
}

- (void)testScreenNameAttributes {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{}];

    MPEvent *event = [[MPEvent alloc] initWithName:@"testScreenName" type:MPEventTypeOther];
    event.customAttributes = @{@"testScreenAttribute":@"value"};
    MPKitExecStatus *execStatus = [exampleKit logScreen:event];

    XCTAssertTrue(execStatus.success);

    NSMutableDictionary<NSString *, id> *screenParameters = [exampleKit getParametersForScreen:event];

    // Even though we only pass one custom attribute, the parameters should include the standardized screen name, so the total expected count is two
    XCTAssertEqual(screenParameters.count, 2);

    NSString *standardizedScreenName = [exampleKit standardizeNameOrKey:event.name forEvent:YES];
    NSString *screenNameParameter = screenParameters[kFIRParameterScreenName];

    // Test screen name parameter is not Nil and exists in the screen parameters dictionary
    XCTAssertNotNil(screenNameParameter);
    // Test screen name parameter value is correct
    XCTAssertEqualObjects(screenNameParameter, standardizedScreenName);
}

#pragma mark - Malformed server configuration

// Server configuration reaches the kit as parsed JSON, so any value can arrive as a number,
// boolean or container regardless of the type the mParticle UI collects.

- (void)testStartWithNonStringConfigurationValuesDoesNotThrow {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];

    NSDictionary *configuration = @{
        kMPFIRForwardRequestsServerSide: @YES,
        @"consentMappingSDK": @{@"ad_storage": @"advertising"},
        @"defaultAdStorageConsentSDK": @5,
        @"defaultAdUserDataConsentSDK": @[],
        @"defaultAnalyticsStorageConsentSDK": @{},
        @"defaultAdPersonalizationConsentSDK": @YES
    };

    XCTAssertNoThrow([exampleKit didFinishLaunchingWithConfiguration:configuration]);
    XCTAssertTrue(exampleKit.started);
}

- (void)testStartWithWrongShapedConsentMappingDoesNotThrow {
    NSArray<NSString *> *malformedMappings = @[
        @"{\"ad_storage\":1}",
        @"[1]",
        @"[\"ad_storage\"]",
        @"[null]",
        @"[[]]",
        @"[{\"value\":\"ad_storage\",\"map\":5}]",
        @"[{\"value\":5,\"map\":\"advertising\"}]"
    ];

    for (NSString *mapping in malformedMappings) {
        MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];

        XCTAssertNoThrow([exampleKit didFinishLaunchingWithConfiguration:@{@"consentMappingSDK": mapping}],
                         @"consentMappingSDK %@ should not throw", mapping);
        XCTAssertTrue(exampleKit.started);
    }
}

- (void)testConsentMappingOfWrongShapeYieldsNoMapping {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    exampleKit.configuration = @{@"consentMappingSDK": @"{\"ad_storage\":\"advertising\"}"};

    XCTAssertNil([exampleKit mappingForKey:@"consentMappingSDK"]);
}

- (void)testConsentMappingSkipsEntriesWithNonStringMembers {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];

    NSArray *mappings = @[
        @5,
        @"ad_storage",
        [NSNull null],
        @[],
        @{@"value": @"ad_storage", @"map": @5},
        @{@"value": @5, @"map": @"advertising"},
        @{@"value": @"analytics_storage", @"map": @"Analytics"}
    ];

    NSDictionary *pairs = [exampleKit convertToKeyValuePairs:mappings];

    XCTAssertEqualObjects(pairs, @{@"analytics_storage": @"analytics"});
}

- (void)testDefaultConsentOfNonStringTypeResolvesToNil {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    exampleKit.configuration = @{@"defaultAdStorageConsentSDK": @YES};

    XCTAssertNil([exampleKit resolvedConsentForMappingKey:@"ad_storage"
                                               defaultKey:@"defaultAdStorageConsentSDK"
                                             gdprConsents:@{}
                                                  mapping:@{}]);
}

- (void)testIdentityCompletionWithNonStringIdentityTypeDoesNotThrow {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @5}];

    FilteredMParticleUser *user = [[FilteredMParticleUser alloc] init];

    XCTAssertNoThrow([exampleKit onIdentifyComplete:user request:nil]);
    XCTAssertNoThrow([exampleKit onLoginComplete:user request:nil]);
    XCTAssertNoThrow([exampleKit onModifyComplete:user request:nil]);
    XCTAssertNoThrow([exampleKit onLogoutComplete:user request:nil]);
}

- (void)testNonStringHashUserIdLeavesUserIdUnhashed {
    MPKitFirebase *exampleKit = [[MPKitFirebase alloc] init];
    exampleKit.configuration = @{
        kMPFIRExternalUserIdentityType: @"mpid",
        kMPFIRShouldHashUserId: @YES
    };

    MParticleUser *testUser = [[MParticleUser alloc] init];
    [testUser setValue:@(12345) forKey:@"userId"];
    FilteredMParticleUser *user = [[FilteredMParticleUser alloc] init];
    [user setValue:testUser forKey:@"user"];

    __block NSString *userId = nil;
    XCTAssertNoThrow(userId = [exampleKit userIdForFirebase:user]);
    XCTAssertEqualObjects(userId, @"12345");
}

- (void)testOrdinaryStartupUsesTheKitFilteredConsentSource {
    MPKitFirebaseConsentStartupSpy *kit = [[MPKitFirebaseConsentStartupSpy alloc] init];
    MPKitFirebaseConsentUserFixture *user = [[MPKitFirebaseConsentUserFixture alloc] init];
    user.consentState = [[MPConsentState alloc] init];
    kit.apiFixture = [[MPKitFirebaseConsentAPIFixture alloc] init];
    kit.apiFixture.userFixture = user;

    [kit didFinishLaunchingWithConfiguration:@{}];

    XCTAssertTrue(kit.startupCalled);
    XCTAssertEqual(kit.apiFixture.requestedKit, kit);
    XCTAssertEqual(kit.startupConsent, user.consentState);
}

- (void)testOrdinaryStartupSupportsACoreWithoutTheConsentAccessor {
    MPKitFirebaseConsentStartupSpy *kit = [[MPKitFirebaseConsentStartupSpy alloc] init];
    kit.apiFixture = [[MPKitFirebaseConsentAPIFixture alloc] init];
    kit.apiFixture.userFixture = [[NSObject alloc] init];

    XCTAssertNoThrow([kit didFinishLaunchingWithConfiguration:@{}]);

    XCTAssertTrue(kit.startupCalled);
    XCTAssertNil(kit.startupConsent);
}

- (void)testTheKitOptsIntoConsentStateReplay {
    MPKitFirebase *kit = [[MPKitFirebase alloc] init];

    XCTAssertTrue([kit supportsConsentStateReplay]);
}

#pragma mark - Server-side consent gating and batch cleanup

- (void)testServerSideStartupWithDeniedAnalyticsConsentDoesNotReadOrPersistInstanceID {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    kit.stubAppInstanceID = @"synthetic-firebase-instance-id";

    NSDictionary *configuration = @{
        kMPFIRForwardRequestsServerSide: @"True",
        @"consentMappingSDK": @"[{\"value\":\"analytics_storage\",\"map\":\"Analytics\"}]"
    };

    MPGDPRConsent *denied = [[MPGDPRConsent alloc] init];
    denied.consented = NO;
    MPConsentState *consentState = [[MPConsentState alloc] init];
    [consentState addGDPRConsentState:denied purpose:@"analytics"];

    [kit didFinishLaunchingWithConfiguration:configuration withConsentState:consentState];

    XCTAssertEqualObjects(kit.recordedEvents, (@[@"consent", @"clearInstanceID"]));
    XCTAssertEqualObjects(kit.recordedConsents.firstObject[FIRConsentTypeAnalyticsStorage], FIRConsentStatusDenied);
}

- (void)testServerSideStartupAppliesConsentBeforeReadingInstanceID {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    kit.stubAppInstanceID = @"synthetic-firebase-instance-id";

    NSDictionary *configuration = @{
        kMPFIRForwardRequestsServerSide: @"True",
        @"consentMappingSDK": @"[{\"value\":\"analytics_storage\",\"map\":\"Analytics\"}]"
    };

    MPGDPRConsent *granted = [[MPGDPRConsent alloc] init];
    granted.consented = YES;
    MPConsentState *consentState = [[MPConsentState alloc] init];
    [consentState addGDPRConsentState:granted purpose:@"analytics"];

    [kit didFinishLaunchingWithConfiguration:configuration withConsentState:consentState];

    XCTAssertEqualObjects(kit.recordedEvents, (@[@"consent", @"readInstanceID", @"persistInstanceID"]));
    XCTAssertEqualObjects(kit.recordedConsents.firstObject[FIRConsentTypeAnalyticsStorage], FIRConsentStatusGranted);
}

- (void)testRevokingAnalyticsConsentRemovesStoredInstanceIDFromSubsequentBatches {
    __block NSDictionary *grantedBatch = nil;
    __block NSDictionary *deniedBatch = nil;
    __block BOOL readyForGrantedBatch = NO;
    __block BOOL waitingForDeniedBatch = NO;

    XCTestExpectation *initExpectation = [self expectationForNotification:mParticleDidFinishInitializing
                                                                   object:nil
                                                                  handler:nil];
    XCTestExpectation *grantedBatchExpectation = [self expectationWithDescription:@"granted batch constructed"];
    XCTestExpectation *deniedBatchExpectation = [self expectationWithDescription:@"denied batch constructed"];

    MParticleOptions *options = [MParticleOptions optionsWithKey:@"test-key" secret:@"test-secret"];
    options.environment = MPEnvironmentDevelopment;
    options.automaticSessionTracking = NO;
    options.shouldBeginSession = NO;
    options.collectUserAgent = NO;
    options.trackNotifications = NO;
    options.uploadInterval = 600;
    // Capture a batch only when it carries the event this phase logged. Another batch can be built
    // while the phase flags flip (leftover launch or session messages, or a second batch from the
    // granted upload). That batch still holds the instance ID written before consent was revoked, so
    // taking whichever batch comes next made the denied assertion race the revoke.
    BOOL (^batchContainsEvent)(NSDictionary *, NSString *) = ^BOOL(NSDictionary *batch, NSString *eventName) {
        for (NSDictionary *message in batch[@"msgs"]) {
            if ([message isKindOfClass:[NSDictionary class]] && [message[@"n"] isEqual:eventName]) {
                return YES;
            }
        }
        return NO;
    };
    options.onCreateBatch = ^NSDictionary * _Nullable(NSDictionary *batch) {
        if (readyForGrantedBatch && grantedBatch == nil && batchContainsEvent(batch, @"granted_event")) {
            grantedBatch = [batch copy];
            [grantedBatchExpectation fulfill];
        } else if (waitingForDeniedBatch && deniedBatch == nil && batchContainsEvent(batch, @"denied_event")) {
            deniedBatch = [batch copy];
            [deniedBatchExpectation fulfill];
        }
        return nil;
    };

    [[MParticle sharedInstance] startWithOptions:options];
    [self waitForExpectations:@[initExpectation] timeout:10.0];

    // Seed a fresh config timestamp and non-zero MPID after startWithOptions: (which clears cached
    // configuration on a new API key) so offline CI upload builds batches locally instead of
    // skipping upload on failed network config/identify calls.
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:@(1) forKey:@"mParticle::mpid"];
    [defaults setObject:@([[NSDate date] timeIntervalSince1970])
                 forKey:@"mParticle::ConfigProvisionedTimestamp"];
    [defaults removeObjectForKey:@"mParticle::ConfigMaxAgeHeader"];

    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    kit.stubAppInstanceID = @"synthetic-firebase-instance-id";
    kit.forwardIntegrationAttributeCalls = YES;

    NSDictionary *configuration = @{
        kMPFIRForwardRequestsServerSide: @"True",
        @"consentMappingSDK": @"[{\"value\":\"analytics_storage\",\"map\":\"Analytics\"}]"
    };

    MPGDPRConsent *granted = [[MPGDPRConsent alloc] init];
    granted.consented = YES;
    MPConsentState *grantedConsent = [[MPConsentState alloc] init];
    [grantedConsent addGDPRConsentState:granted purpose:@"analytics"];

    [kit didFinishLaunchingWithConfiguration:configuration withConsentState:grantedConsent];
    readyForGrantedBatch = YES;
    [[MParticle sharedInstance] logEvent:[[MPEvent alloc] initWithName:@"granted_event" type:MPEventTypeOther]];
    [[MParticle sharedInstance] upload];
    [self waitForExpectations:@[grantedBatchExpectation] timeout:15.0];

    NSDictionary *grantedIA = grantedBatch[@"ia"];
    XCTAssertEqualObjects(grantedIA[@"243"][@"app_instance_id"], @"synthetic-firebase-instance-id");

    waitingForDeniedBatch = YES;
    MPGDPRConsent *denied = [[MPGDPRConsent alloc] init];
    denied.consented = NO;
    MPConsentState *deniedConsent = [[MPConsentState alloc] init];
    [deniedConsent addGDPRConsentState:denied purpose:@"analytics"];

    [kit setConsentState:deniedConsent];
    [[MParticle sharedInstance] logEvent:[[MPEvent alloc] initWithName:@"denied_event" type:MPEventTypeOther]];
    [[MParticle sharedInstance] upload];
    [self waitForExpectations:@[deniedBatchExpectation] timeout:10.0];

    NSDictionary *deniedIA = deniedBatch[@"ia"];
    XCTAssertNil(deniedIA[@"243"]);

    XCTestExpectation *resetExpectation = [self expectationWithDescription:@"mParticle reset"];
    [[MParticle sharedInstance] reset:^{
        [resetExpectation fulfill];
    }];
    [self waitForExpectations:@[resetExpectation] timeout:10.0];
    [defaults removeObjectForKey:@"mParticle::ConfigProvisionedTimestamp"];
    [defaults removeObjectForKey:@"mParticle::mpid"];
}

#pragma mark - Identity and user property synchronization

- (void)testOnLoginCompleteClearsFirebaseUserIDWhenReplacementUserLacksIdentity {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    [kit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    MPKitFirebaseUserFixture *userA = [[MPKitFirebaseUserFixture alloc] init];
    userA.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};

    MPKitFirebaseUserFixture *userB = [[MPKitFirebaseUserFixture alloc] init];
    userB.stubUserIdentities = @{};

    XCTAssertTrue([kit onLoginComplete:userA request:nil].success);
    XCTAssertTrue([kit onLoginComplete:userB request:nil].success);
    XCTAssertEqualObjects(kit.recordedUserIDs, (@[@"customer-a", [NSNull null]]));
}

- (void)testOnIdentifyCompleteClearsFirebaseUserIDWhenIdentityIsAbsent {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    [kit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    MPKitFirebaseUserFixture *userA = [[MPKitFirebaseUserFixture alloc] init];
    userA.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};

    MPKitFirebaseUserFixture *userB = [[MPKitFirebaseUserFixture alloc] init];
    userB.stubUserIdentities = @{};

    XCTAssertTrue([kit onIdentifyComplete:userA request:nil].success);
    XCTAssertTrue([kit onIdentifyComplete:userB request:nil].success);
    XCTAssertEqualObjects(kit.recordedUserIDs, (@[@"customer-a", [NSNull null]]));
}

- (void)testOnModifyCompleteClearsFirebaseUserIDWhenIdentityIsRemoved {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    [kit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    MPKitFirebaseUserFixture *userWithIdentity = [[MPKitFirebaseUserFixture alloc] init];
    userWithIdentity.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};

    MPKitFirebaseUserFixture *userWithoutIdentity = [[MPKitFirebaseUserFixture alloc] init];
    userWithoutIdentity.stubUserIdentities = @{};

    XCTAssertTrue([kit onModifyComplete:userWithIdentity request:nil].success);
    XCTAssertTrue([kit onModifyComplete:userWithoutIdentity request:nil].success);
    XCTAssertEqualObjects(kit.recordedUserIDs, (@[@"customer-a", [NSNull null]]));
}

- (void)testOnLogoutCompleteClearsFirebaseUserIDWhenLoggedOutUserLacksIdentity {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    [kit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    MPKitFirebaseUserFixture *loggedInUser = [[MPKitFirebaseUserFixture alloc] init];
    loggedInUser.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};

    MPKitFirebaseUserFixture *loggedOutUser = [[MPKitFirebaseUserFixture alloc] init];
    loggedOutUser.stubUserIdentities = @{};

    XCTAssertTrue([kit onLoginComplete:loggedInUser request:nil].success);
    XCTAssertTrue([kit onLogoutComplete:loggedOutUser request:nil].success);
    XCTAssertEqualObjects(kit.recordedUserIDs, (@[@"customer-a", [NSNull null]]));
}

- (void)testSetUserIdentityClearsFirebaseUserIDWhenConfiguredIdentityIsRemoved {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    MPKitFirebaseUserFixture *currentUser = [[MPKitFirebaseUserFixture alloc] init];
    currentUser.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};
    kit.apiFixture = [[MPKitFirebaseConsentAPIFixture alloc] init];
    kit.apiFixture.userFixture = currentUser;
    [kit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    XCTAssertTrue([kit setUserIdentity:@"customer-a" identityType:MPUserIdentityCustomerId].success);

    currentUser.stubUserIdentities = @{};
    XCTAssertTrue([kit setUserIdentity:nil identityType:MPUserIdentityCustomerId].success);
    XCTAssertEqualObjects(kit.recordedUserIDs, (@[@"customer-a", [NSNull null]]));
}

- (void)testUserPropertyCleanupOnDisjointAccountSwitchAndLogout {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    [kit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    MPKitFirebaseUserFixture *userA = [[MPKitFirebaseUserFixture alloc] init];
    userA.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};
    userA.stubUserAttributes = @{@"tier": @"gold", @"shared": @"a"};

    XCTAssertTrue([kit onLoginComplete:userA request:nil].success);
    XCTAssertTrue([kit setUserAttribute:@"directAttr" value:@"1"].success);
    [kit.recordedUserProperties removeAllObjects];

    MPKitFirebaseUserFixture *userB = [[MPKitFirebaseUserFixture alloc] init];
    userB.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-b"};
    userB.stubUserAttributes = @{@"region": @"us", @"shared": @"b"};

    XCTAssertTrue([kit onLoginComplete:userB request:nil].success);

    NSMutableDictionary<NSString *, id> *switchUpdates = [NSMutableDictionary dictionary];
    for (NSDictionary<NSString *, id> *entry in kit.recordedUserProperties) {
        switchUpdates[entry[@"name"]] = entry[@"value"];
    }
    XCTAssertEqualObjects(switchUpdates[@"tier"], [NSNull null]);
    XCTAssertEqualObjects(switchUpdates[@"directAttr"], [NSNull null]);
    XCTAssertEqualObjects(switchUpdates[@"region"], @"us");
    XCTAssertEqualObjects(switchUpdates[@"shared"], @"b");

    [kit.recordedUserProperties removeAllObjects];

    MPKitFirebaseUserFixture *loggedOutUser = [[MPKitFirebaseUserFixture alloc] init];
    loggedOutUser.stubUserIdentities = @{};
    loggedOutUser.stubUserAttributes = @{};

    XCTAssertTrue([kit onLogoutComplete:loggedOutUser request:nil].success);

    NSMutableDictionary<NSString *, id> *logoutUpdates = [NSMutableDictionary dictionary];
    for (NSDictionary<NSString *, id> *entry in kit.recordedUserProperties) {
        logoutUpdates[entry[@"name"]] = entry[@"value"];
    }
    XCTAssertEqualObjects(logoutUpdates[@"region"], [NSNull null]);
    XCTAssertEqualObjects(logoutUpdates[@"shared"], [NSNull null]);
    XCTAssertEqual(logoutUpdates.count, 2U);
}

- (void)testUserPropertyCleanupPersistsAcrossRelaunchWithDisjointAccountAttributes {
    NSMutableDictionary<NSString *, NSString *> *simulatedFirebaseState = [NSMutableDictionary dictionary];

    MPKitFirebaseRecordingSpy *firstLaunchKit = [[MPKitFirebaseRecordingSpy alloc] init];
    firstLaunchKit.simulatedFirebaseUserProperties = simulatedFirebaseState;
    [firstLaunchKit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    MPKitFirebaseUserFixture *userA = [[MPKitFirebaseUserFixture alloc] init];
    userA.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};
    userA.stubUserAttributes = @{@"tier": @"gold", @"shared": @"a"};

    XCTAssertTrue([firstLaunchKit onLoginComplete:userA request:nil].success);
    XCTAssertTrue([firstLaunchKit setUserAttribute:@"directAttr" value:@"1"].success);
    XCTAssertEqualObjects(simulatedFirebaseState, (@{
        @"tier": @"gold",
        @"shared": @"a",
        @"directAttr": @"1"
    }));

    // Simulate process termination: drop the kit instance and in-memory key cache while keeping
    // both NSUserDefaults and Firebase's persisted user-property store intact.
    firstLaunchKit = nil;
    [MPKitFirebase resetInMemoryForwardedUserPropertyKeys];

    MPKitFirebaseRecordingSpy *relaunchedKit = [[MPKitFirebaseRecordingSpy alloc] init];
    relaunchedKit.simulatedFirebaseUserProperties = simulatedFirebaseState;
    [relaunchedKit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"customerId"}];

    MPKitFirebaseUserFixture *userB = [[MPKitFirebaseUserFixture alloc] init];
    userB.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-b"};
    userB.stubUserAttributes = @{@"region": @"us", @"shared": @"b"};

    XCTAssertTrue([relaunchedKit onIdentifyComplete:userB request:nil].success);
    XCTAssertEqualObjects(simulatedFirebaseState, (@{
        @"region": @"us",
        @"shared": @"b"
    }));

    MPKitFirebaseUserFixture *loggedOutUser = [[MPKitFirebaseUserFixture alloc] init];
    loggedOutUser.stubUserIdentities = @{};
    loggedOutUser.stubUserAttributes = @{};

    XCTAssertTrue([relaunchedKit onLogoutComplete:loggedOutUser request:nil].success);
    XCTAssertEqualObjects(simulatedFirebaseState, @{});
    XCTAssertNil([[NSUserDefaults standardUserDefaults] objectForKey:@"mParticle.MPKitFirebase.forwardedUserPropertyKeys"]);
}

- (void)testUnconfiguredUserIDFieldDoesNotClearAppManagedFirebaseUserID {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    MPKitFirebaseUserFixture *user = [[MPKitFirebaseUserFixture alloc] init];
    user.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};
    kit.apiFixture = [[MPKitFirebaseConsentAPIFixture alloc] init];
    kit.apiFixture.userFixture = user;
    [kit didFinishLaunchingWithConfiguration:@{}];

    XCTAssertFalse([kit onIdentifyComplete:user request:nil].success);
    XCTAssertFalse([kit onLoginComplete:user request:nil].success);
    XCTAssertFalse([kit onModifyComplete:user request:nil].success);
    XCTAssertFalse([kit onLogoutComplete:user request:nil].success);
    XCTAssertFalse([kit setUserIdentity:@"customer-a" identityType:MPUserIdentityCustomerId].success);
    XCTAssertEqual(kit.recordedUserIDs.count, 0U);
}

- (void)testUnmappedUserIDFieldDoesNotClearAppManagedFirebaseUserID {
    MPKitFirebaseRecordingSpy *kit = [[MPKitFirebaseRecordingSpy alloc] init];
    MPKitFirebaseUserFixture *user = [[MPKitFirebaseUserFixture alloc] init];
    user.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"customer-a"};
    kit.apiFixture = [[MPKitFirebaseConsentAPIFixture alloc] init];
    kit.apiFixture.userFixture = user;
    [kit didFinishLaunchingWithConfiguration:@{kMPFIRExternalUserIdentityType: @"unsupportedField"}];

    XCTAssertFalse([kit onIdentifyComplete:user request:nil].success);
    XCTAssertFalse([kit onLoginComplete:user request:nil].success);
    XCTAssertFalse([kit setUserIdentity:@"customer-a" identityType:MPUserIdentityCustomerId].success);
    XCTAssertEqual(kit.recordedUserIDs.count, 0U);
}

@end
