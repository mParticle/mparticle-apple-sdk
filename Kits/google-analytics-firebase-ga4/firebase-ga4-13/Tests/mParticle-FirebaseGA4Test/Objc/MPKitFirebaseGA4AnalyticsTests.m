#import <XCTest/XCTest.h>
#import "MPKitFirebaseGA4Analytics.h"
#import <FirebaseCore/FirebaseCore.h>
#import <FirebaseAnalytics/FirebaseAnalytics.h>

@interface FIRApp()
+ (void)resetApps;
@end

@interface MParticle (MPFIRGA4TestMessageQueue)
+ (void)executeOnMessage:(void (^)(void))block;
+ (void)executeOnMessageSync:(void (^)(void))block;
@end

@interface MPKitFirebaseGA4Analytics()
+ (void)setFirebaseAnalyticsClass:(Class _Nullable)analyticsClass;
+ (BOOL)shouldUseMessageQueueForIntegrationAttributes;
+ (void)setForceFallbackIntegrationQueue:(BOOL)forceFallback;
+ (void)drainFallbackIntegrationQueueForTesting;
- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration
                                        withConsentState:(nullable MPConsentState *)consentState;
- (NSString *)standardizeNameOrKey:(NSString *)nameOrKey forEvent:(BOOL)forEvent;
- (NSString *)standardizeValue:(id)value forEvent:(BOOL)forEvent;
- (NSMutableDictionary<NSString *, id> *)standardizeValues:(NSDictionary<NSString *, id> *)values forEvent:(BOOL)forEvent;
- (NSString *)getEventNameForCommerceEvent:(MPCommerceEvent *)commerceEvent parameters:(NSDictionary *)parameters;
- (NSDictionary *)getParameterForCommerceEvent:(MPCommerceEvent *)commerceEvent;
- (NSMutableDictionary *)getParametersForScreen:(MPEvent *)screenEvent;
- (NSMutableArray *)getParametersForProducts:(id)products;
- (void)limitDictionary:(NSMutableDictionary *)dictionary maxCount:(int)maxCount;
- (NSString *)userIdForFirebase:(FilteredMParticleUser *)currentUser;
- (NSString * _Nullable)standardizedUserPropertyValue:(id _Nullable)value;
- (NSNumber * _Nullable)resolvedConsentForMappingKey:(NSString *)mappingKey
                                          defaultKey:(NSString *)defaultKey
                                        gdprConsents:(NSDictionary<NSString *, MPGDPRConsent *> *)gdprConsents
                                             mapping:(NSDictionary<NSString *, NSString *> *)mapping
                                 allowGrantedDefault:(BOOL)allowGrantedDefault;
- (NSDictionary<FIRConsentType, FIRConsentStatus> *)consentParametersForState:(nullable MPConsentState *)consentState
                                                           analyticsDeniedOut:(BOOL * _Nullable)analyticsDeniedOut;
- (BOOL)hasUserChangedForUser:(FilteredMParticleUser *)user;
- (NSMutableSet<NSString *> *)trackedUserPropertyKeys;
@property (nonatomic, strong, nullable) NSNumber *lastIdentifiedUserId;
@end

@interface MPKitFirebaseGA4AnalyticsTestUser : FilteredMParticleUser
@property (nonatomic, strong) NSNumber *stubUserId;
@property (nonatomic, copy) NSDictionary<NSString *, id> *stubUserAttributes;
@property (nonatomic, copy) NSDictionary<NSNumber *, NSString *> *stubUserIdentities;
@end

@implementation MPKitFirebaseGA4AnalyticsTestUser
- (NSNumber *)userId {
    return self.stubUserId;
}

- (NSDictionary<NSString *, id> *)userAttributes {
    return self.stubUserAttributes ?: @{};
}

- (NSDictionary<NSNumber *, NSString *> *)userIdentities {
    return self.stubUserIdentities ?: @{};
}
@end

static BOOL sFirebaseConfigured = NO;

// Exercise the ordinary startup entry point without sending anything to Firebase.
@interface MPKitFirebaseGA4AnalyticsConsentUserFixture : NSObject
@property (nonatomic, strong) MPConsentState *consentState;
@end

@implementation MPKitFirebaseGA4AnalyticsConsentUserFixture
@end

@interface MPKitFirebaseGA4AnalyticsConsentAPIFixture : MPKitAPI
@property (nonatomic, strong) id userFixture;
@property (nonatomic, weak) id requestedKit;
@end

@implementation MPKitFirebaseGA4AnalyticsConsentAPIFixture
- (FilteredMParticleUser *)getCurrentUserWithKit:(id<MPKitProtocol>)kit {
    self.requestedKit = kit;
    return (FilteredMParticleUser *)self.userFixture;
}
@end

@interface MPKitFirebaseGA4AnalyticsConsentStartupSpy : MPKitFirebaseGA4Analytics
@property (nonatomic, strong) MPKitFirebaseGA4AnalyticsConsentAPIFixture *apiFixture;
@property (nonatomic, strong) MPConsentState *startupConsent;
@property (nonatomic, assign) BOOL startupCalled;
@end

@implementation MPKitFirebaseGA4AnalyticsConsentStartupSpy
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

@interface MPKitFirebaseGA4RecordingAnalytics : NSObject
+ (void)reset;
+ (NSMutableArray<id> *)recordedUserIDs;
+ (NSMutableArray<NSDictionary<NSString *, id> *> *)recordedUserProperties;
+ (void)setStubAppInstanceID:(nullable NSString *)instanceID;
+ (nullable NSString *)appInstanceID;
+ (void)setUserID:(nullable NSString *)userID;
+ (void)setUserPropertyString:(nullable NSString *)value forName:(NSString *)name;
@end

static NSMutableArray<id> *sRecordedUserIDs = nil;
static NSMutableArray<NSDictionary<NSString *, id> *> *sRecordedUserProperties = nil;
static NSString *sStubAppInstanceID = nil;

@implementation MPKitFirebaseGA4RecordingAnalytics
+ (void)reset {
    @synchronized (self) {
        sRecordedUserIDs = [NSMutableArray array];
        sRecordedUserProperties = [NSMutableArray array];
        sStubAppInstanceID = nil;
    }
}
+ (NSMutableArray<id> *)recordedUserIDs {
    @synchronized (self) {
        if (!sRecordedUserIDs) { sRecordedUserIDs = [NSMutableArray array]; }
        return sRecordedUserIDs;
    }
}
+ (NSMutableArray<NSDictionary<NSString *, id> *> *)recordedUserProperties {
    @synchronized (self) {
        if (!sRecordedUserProperties) { sRecordedUserProperties = [NSMutableArray array]; }
        return sRecordedUserProperties;
    }
}
+ (void)setStubAppInstanceID:(nullable NSString *)instanceID {
    @synchronized (self) {
        sStubAppInstanceID = [instanceID copy];
    }
}
+ (nullable NSString *)appInstanceID {
    @synchronized (self) {
        return sStubAppInstanceID;
    }
}
+ (void)setUserID:(nullable NSString *)userID {
    @synchronized (self) {
        if (!sRecordedUserIDs) { sRecordedUserIDs = [NSMutableArray array]; }
        [sRecordedUserIDs addObject:(userID ?: [NSNull null])];
    }
}
+ (void)setUserPropertyString:(nullable NSString *)value forName:(NSString *)name {
    @synchronized (self) {
        if (!sRecordedUserProperties) { sRecordedUserProperties = [NSMutableArray array]; }
        [sRecordedUserProperties addObject:@{
            @"name": name ?: @"",
            @"value": value ?: [NSNull null]
        }];
    }
}
@end

@interface MPKitFirebaseGA4AnalyticsTests : XCTestCase
@end

@implementation MPKitFirebaseGA4AnalyticsTests

+ (void)setUp {
    [super setUp];
    if (sFirebaseConfigured) return;

    NSBundle *testBundle = [NSBundle bundleForClass:self];
    NSString *filePath = nil;

    NSURL *resourceBundleURL = [testBundle URLForResource:@"mParticle-FirebaseGA4_mParticle-FirebaseGA4-Objc-Tests"
                                            withExtension:@"bundle"];
    if (resourceBundleURL) {
        NSBundle *resourceBundle = [NSBundle bundleWithURL:resourceBundleURL];
        filePath = [resourceBundle pathForResource:@"GoogleService-Info" ofType:@"plist"];
    }
    if (!filePath) {
        filePath = [testBundle pathForResource:@"GoogleService-Info" ofType:@"plist"];
    }
    if (filePath) {
        FIROptions *options = [[FIROptions alloc] initWithContentsOfFile:filePath];
        if (options) {
            @try {
                [FIRApp configureWithOptions:options];
                sFirebaseConfigured = YES;
            } @catch (NSException *exception) {
                NSLog(@"Firebase configuration failed: %@", exception);
            }
        }
    }
}

- (void)tearDown {
    [MPKitFirebaseGA4Analytics setCustomNameStandardization:nil];
    [[MParticle sharedInstance] clearIntegrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
    [MParticle executeOnMessageSync:^{}];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"mParticle.FirebaseGA4.activeUserPropertyKeys"];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"mParticle.FirebaseGA4.lastIdentifiedUserId"];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"mParticle.FirebaseGA4.hasManagedUserId"];
    [super tearDown];
}

- (MPKitFirebaseGA4Analytics *)configuredKit {
    MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
    if (sFirebaseConfigured) {
        [kit didFinishLaunchingWithConfiguration:@{}];
    }
    return kit;
}

#pragma mark - Sanitization Tests (no Firebase required)

- (void)testSanitization {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];

    NSArray *badPrefixes = @[@"firebase_event_name",
                             @"google_event_name",
                             @"ga_event_name"];
    for (NSString *badPrefix in badPrefixes) {
        XCTAssertEqualObjects([exampleKit standardizeNameOrKey:badPrefix forEvent:YES], @"event_name");
    }

    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event name" forEvent:YES], @"event_name");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event_name " forEvent:YES], @"event_name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event  name " forEvent:YES], @"event__name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event - name " forEvent:YES], @"event___name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event! - ?name " forEvent:YES], @"event_____name_");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event name" forEvent:NO], @"event name");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event_name " forEvent:NO], @"event_name ");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event  name " forEvent:NO], @"event  name ");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event - name " forEvent:NO], @"event - name ");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event! - ?name " forEvent:NO], @"event! - ?name ");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"event! - ?name  " forEvent:NO], @"event! - ?name  ");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@"!@#$%^&*()_+=[]{}|'\"?>" forEvent:NO], @"!@#$%^&*()_+=[]{}|'\"?>");
    XCTAssertEqualObjects([exampleKit standardizeNameOrKey:@" event_name" forEvent:NO], @" event_name");

    NSArray *badStarts = @[@"!@#$%^&*()_+=[]{}|'\"?><:;event_name",
                           @"_event_name",
                           @" event_name",
                           @"_event_name"];

    for (NSString *badStart in badStarts) {
        XCTAssertEqualObjects([exampleKit standardizeNameOrKey:badStart forEvent:YES], @"event_name");
    }

    NSString *tooLong = @"abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890abcdefghijklmnopqrstuvwxyz1234567890";
    XCTAssertEqual(40, [exampleKit standardizeNameOrKey:tooLong forEvent:YES].length);
    XCTAssertEqual(24, [exampleKit standardizeNameOrKey:tooLong forEvent:NO].length);
    XCTAssertEqual(500, [exampleKit standardizeValue:tooLong forEvent:YES].length);
    XCTAssertEqual(36, [exampleKit standardizeValue:tooLong forEvent:NO].length);

    NSArray *emptyStrings = @[@"!@#$%^&*()_+=[]{}|'\"?><:;",
                              @"_1234567890",
                              @" ",
                              @""];
    for (NSString *emptyString in emptyStrings) {
        XCTAssertEqualObjects([exampleKit standardizeNameOrKey:emptyString forEvent:YES], @"invalid_ga4_key");
    }
}

- (void)testSanitizationCustom {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];

    NSArray *customTest = @[@"firebase_event_name",
                            @"google_event_name",
                            @"ga_event_name"];

    [MPKitFirebaseGA4Analytics setCustomNameStandardization:^(NSString* name) {
        return @"test";
    }];
    for (NSString *tests in customTest) {
        XCTAssertEqualObjects([exampleKit standardizeNameOrKey:tests forEvent:YES], @"test");
    }

    for (NSString *tests in customTest) {
        XCTAssertEqualObjects([exampleKit standardizeNameOrKey:tests forEvent:NO], @"test");
    }
}

- (void)testLimitDictionary {
    MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    for (int i = 0; i < 10; i++) {
        dict[[NSString stringWithFormat:@"key%d", i]] = @"value";
    }
    [kit limitDictionary:dict maxCount:5];
    XCTAssertEqual(dict.count, 5);
}

- (void)testKitCode {
    XCTAssertEqualObjects([MPKitFirebaseGA4Analytics kitCode], @(MPKitInstanceGoogleAnalyticsFirebaseGA4));
}

#pragma mark - Firebase-dependent Tests

- (void)testStarted {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];
    XCTAssertTrue(exampleKit.started);
}

- (void)testLogCommerceEvent {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPCommerceEvent *unflaggedEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    XCTAssertEqualObjects([exampleKit getEventNameForCommerceEvent:unflaggedEvent parameters:@{}], kFIREventSelectItem);
    MPKitExecStatus *unflaggedStatus = [exampleKit logBaseEvent:unflaggedEvent];
    XCTAssertTrue(unflaggedStatus.success);

    MPCommerceEvent *shippingEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [shippingEvent addCustomFlag:kFIREventAddShippingInfo withKey:kMPFIRGA4CommerceEventType];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:shippingEvent];
    XCTAssertTrue(execStatus.success);
}

- (void)testLogCommerceEventPurchase {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPProduct *product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"9who" quantity:@1 price:@42.0];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertTrue(execStatus.success);
}

- (void)testLogCommerceEventImpression {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPProduct *product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"9who" quantity:@1 price:@42.0];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithImpressionName:@"suggested products list" product:product];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertTrue(execStatus.success);
}

- (void)testLogCommerceEventPromotion {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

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
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPEvent *event = [[MPEvent alloc] initWithName:@"example" type:MPEventTypeOther];
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertTrue(execStatus.success);
}

- (void)testLogEventWithNilEvent {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPEvent *event = nil;
    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];

    XCTAssertFalse(execStatus.success);
}

- (void)testSanitizationMax {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    NSDictionary *testAttributes = @{ @"test1": @"parameter", @"test2": @"parameter",
                                      @"test3": @"parameter", @"test4": @"parameter",
                                      @"test5": @"parameter", @"test6": @"parameter",
                                      @"test7": @"parameter", @"test8": @"parameter",
                                      @"test9": @"parameter", @"test10": @"parameter",
                                      @"test11": @"parameter", @"test12": @"parameter",
                                      @"test13": @"parameter", @"test14": @"parameter",
                                      @"test15": @"parameter", @"test16": @"parameter",
                                      @"test17": @"parameter", @"test18": @"parameter",
                                      @"test19": @"parameter", @"test20": @"parameter",
                                      @"test21": @"parameter", @"test22": @"parameter",
                                      @"test23": @"parameter", @"test24": @"parameter" };

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [event addCustomFlag:kFIREventAddShippingInfo withKey:kMPFIRGA4CommerceEventType];
    event.customAttributes = testAttributes;

    NSDictionary *parameters = [exampleKit getParameterForCommerceEvent:event];
    XCTAssertEqual([parameters count], 25);

    NSMutableDictionary *testExcessiveAttributes = [[NSMutableDictionary alloc] initWithCapacity:125];
    for (int i = 0; i < 125; i++) {
        NSString *key = [NSString stringWithFormat:@"test%03d", i];
        testExcessiveAttributes[key] = @"parameter";
    }
    event.customAttributes = testExcessiveAttributes;

    parameters = [exampleKit getParameterForCommerceEvent:event];
    XCTAssertEqual([parameters count], 100);

    MPKitExecStatus *execStatus = [exampleKit logBaseEvent:event];
    XCTAssertTrue(execStatus.success);
}

- (void)testProductParameters {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPProduct *product = [[MPProduct alloc] initWithName:@"expensivePotato" sku:@"SKU123" quantity:@1 price:@40.0];
    NSMutableDictionary *testProductCustomAttributes = [[@{@"productCustomAttribute": @"potato", @"store": @"Target"} mutableCopy] mutableCopy];
    product.brand = @"LV";
    product.category = @"vegetable";
    product.position = 4;
    product.userDefinedAttributes = testProductCustomAttributes;

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithImpressionName:@"suggested products list" product:product];
    NSSet *impressionProducts = event.impressions[@"suggested products list"];

    NSArray *itemsArray = [exampleKit getParametersForProducts:impressionProducts];
    id item = itemsArray[0];

    XCTAssertEqual([item count], 9);
}

- (void)testProductPositionEqualZero {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPProduct *product = [[MPProduct alloc] initWithName:@"expensivePotato" sku:@"SKU123" quantity:@1 price:@40.0];
    NSMutableDictionary *testProductCustomAttributes = [[@{@"productCustomAttribute": @"potato", @"store": @"Target"} mutableCopy] mutableCopy];
    product.brand = @"LV";
    product.category = @"vegetable";
    product.position = 0;
    product.userDefinedAttributes = testProductCustomAttributes;

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithImpressionName:@"suggested products list" product:product];
    NSSet *impressionProducts = event.impressions[@"suggested products list"];

    NSArray *itemsArray = [exampleKit getParametersForProducts:impressionProducts];
    id item = itemsArray[0];

    XCTAssertEqual([item count], 9);
}

- (void)testCommerceEventCheckoutOptions {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [event addCustomFlag:kFIREventAddShippingInfo withKey:kMPFIRGA4CommerceEventType];
    NSDictionary *parameters = [exampleKit getParameterForCommerceEvent:event];
    NSString *eventName = [exampleKit getEventNameForCommerceEvent:event parameters:parameters];
    XCTAssertEqualObjects(kFIREventAddShippingInfo, eventName);

    event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [event addCustomFlag:kFIREventAddPaymentInfo withKey:kMPFIRGA4CommerceEventType];
    eventName = [exampleKit getEventNameForCommerceEvent:event parameters:parameters];
    XCTAssertEqualObjects(kFIREventAddPaymentInfo, eventName);

    event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckoutOptions];
    [event addCustomFlags:@[kFIREventAddShippingInfo, kFIREventAddPaymentInfo] withKey:kMPFIRGA4CommerceEventType];
    eventName = [exampleKit getEventNameForCommerceEvent:event parameters:parameters];
    XCTAssertEqualObjects(kFIREventAddShippingInfo, eventName);
}

- (void)testScreenNameAttributes {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [self configuredKit];

    MPEvent *event = [[MPEvent alloc] initWithName:@"testScreenName" type:MPEventTypeOther];
    event.customAttributes = @{@"testScreenAttribute":@"value"};
    MPKitExecStatus *execStatus = [exampleKit logScreen:event];

    XCTAssertTrue(execStatus.success);

    NSMutableDictionary *screenParameters = [exampleKit getParametersForScreen:event];
    XCTAssertEqual(screenParameters.count, 2);

    NSString *standardizedScreenName = [exampleKit standardizeNameOrKey:event.name forEvent:YES];
    NSString *screenNameParameter = screenParameters[kFIRParameterScreenName];

    XCTAssertNotNil(screenNameParameter);
    XCTAssertEqualObjects(screenNameParameter, standardizedScreenName);
}

#pragma mark - Malformed server configuration

// Server configuration reaches the kit as parsed JSON, so any value can arrive as a number,
// boolean or container regardless of the type the mParticle UI collects.

- (void)testStartWithNonStringConfigurationValuesDoesNotThrow {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];

    NSDictionary *configuration = @{
        kMPFIRGA4ForwardRequestsServerSide: @YES,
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
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }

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
        MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];

        XCTAssertNoThrow([exampleKit didFinishLaunchingWithConfiguration:@{@"consentMappingSDK": mapping}],
                         @"consentMappingSDK %@ should not throw", mapping);
        XCTAssertTrue(exampleKit.started);
    }
}

- (void)testConsentMappingOfWrongShapeYieldsNoMapping {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    exampleKit.configuration = @{@"consentMappingSDK": @"{\"ad_storage\":\"advertising\"}"};

    XCTAssertNil([exampleKit mappingForKey:@"consentMappingSDK"]);
}

- (void)testConsentMappingSkipsEntriesWithNonStringMembers {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];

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
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    exampleKit.configuration = @{@"defaultAdStorageConsentSDK": @YES};

    XCTAssertNil([exampleKit resolvedConsentForMappingKey:@"ad_storage"
                                               defaultKey:@"defaultAdStorageConsentSDK"
                                             gdprConsents:@{}
                                                  mapping:@{}]);
}

- (void)testIdentityCompletionWithNonStringIdentityTypeDoesNotThrow {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @5}];

    FilteredMParticleUser *user = [[FilteredMParticleUser alloc] init];

    XCTAssertNoThrow([exampleKit onIdentifyComplete:user request:nil]);
    XCTAssertNoThrow([exampleKit onLoginComplete:user request:nil]);
    XCTAssertNoThrow([exampleKit onModifyComplete:user request:nil]);
    XCTAssertNoThrow([exampleKit onLogoutComplete:user request:nil]);
}

- (void)testBooleanHashUserIdHashesUserId {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    exampleKit.configuration = @{
        kMPFIRGA4ExternalUserIdentityType: @"mpid",
        kMPFIRGA4ShouldHashUserId: @YES
    };

    MParticleUser *testUser = [[MParticleUser alloc] init];
    [testUser setValue:@(12345) forKey:@"userId"];
    FilteredMParticleUser *user = [[FilteredMParticleUser alloc] init];
    [user setValue:testUser forKey:@"user"];

    NSString *hashedUserId = [exampleKit userIdForFirebase:user];
    XCTAssertEqualObjects(hashedUserId, [MPKitAPI hashString:@"12345"]);

    exampleKit.configuration = @{
        kMPFIRGA4ExternalUserIdentityType: @"mpid",
        kMPFIRGA4ShouldHashUserId: @NO
    };
    XCTAssertEqualObjects([exampleKit userIdForFirebase:user], @"12345");

    exampleKit.configuration = @{
        kMPFIRGA4ExternalUserIdentityType: @"mpid",
        kMPFIRGA4ShouldHashUserId: @[]
    };
    XCTAssertEqualObjects([exampleKit userIdForFirebase:user], @"12345");
}

- (void)testZeroMPIDReturnsNilUserId {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    exampleKit.configuration = @{
        kMPFIRGA4ExternalUserIdentityType: @"mpid"
    };

    MParticleUser *testUser = [[MParticleUser alloc] init];
    [testUser setValue:@(0) forKey:@"userId"];
    FilteredMParticleUser *user = [[FilteredMParticleUser alloc] init];
    [user setValue:testUser forKey:@"user"];

    XCTAssertNil([exampleKit userIdForFirebase:user]);
}

- (void)testStandardizeValuesPreservesCollidingKeys {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    NSDictionary *input = @{@"item_size": @"L", @"item-size": @"M"};
    NSDictionary *result = [exampleKit standardizeValues:input forEvent:YES];

    XCTAssertEqual(result.count, 2);
    XCTAssertEqualObjects(result[@"item_size"], @"L");
    XCTAssertEqualObjects(result[@"item_size_1"], @"M");
}

- (void)testStandardizeValuesForUserPropertiesDoesNotSuffix {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    NSDictionary *input = @{@"tier": @"gold", @"ga_tier": @"silver"};
    NSDictionary *result = [exampleKit standardizeValues:input forEvent:NO];

    XCTAssertEqual(result.count, 1);
    XCTAssertEqualObjects(result[@"tier"], @"gold");
    XCTAssertNil(result[@"tier_1"]);
}

- (void)testProductCustomAttributeCannotOverwriteCanonicalPrice {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    MPProduct *product = [[MPProduct alloc] initWithName:@"Widget" sku:@"W1" quantity:@1 price:@40.0];
    product.userDefinedAttributes = @{@"price": @"999", @"color": @"blue"};

    NSArray *items = [exampleKit getParametersForProducts:@[product]];
    NSDictionary *item = items.firstObject;
    XCTAssertEqualObjects(item[kFIRParameterPrice], @40.0);
    XCTAssertEqualObjects(item[@"color"], @"blue");
}

- (void)testCommerceEventPreservesStandardParametersUnderLimit {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    MPProduct *product = [[MPProduct alloc] initWithName:@"Widget" sku:@"W1" quantity:@1 price:@10.0];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    event.currency = @"EUR";
    MPTransactionAttributes *tx = [[MPTransactionAttributes alloc] init];
    tx.transactionId = @"tx-123";
    tx.revenue = @10.0;
    event.transactionAttributes = tx;

    NSMutableDictionary *customAttrs = [NSMutableDictionary dictionaryWithCapacity:100];
    for (int i = 0; i < 100; i++) {
        customAttrs[[NSString stringWithFormat:@"a_%03d", i]] = @"v";
    }
    event.customAttributes = customAttrs;

    NSDictionary *params = [exampleKit getParameterForCommerceEvent:event];
    XCTAssertEqual(params.count, 100);
    XCTAssertEqualObjects(params[kFIRParameterTransactionID], @"tx-123");
    XCTAssertEqualObjects(params[kFIRParameterValue], @10.0);
    XCTAssertEqualObjects(params[kFIRParameterCurrency], @"EUR");
    XCTAssertNotNil(params[kFIRParameterItems]);
}

- (void)testPurchaseCurrencyDefaultsToUSDAndPreservesExplicitCurrency {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    MPProduct *product = [[MPProduct alloc] initWithName:@"Widget" sku:@"W1" quantity:@1 price:@10.0];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    MPTransactionAttributes *tx = [[MPTransactionAttributes alloc] init];
    tx.revenue = @10.0;
    event.transactionAttributes = tx;

    NSDictionary *params = [exampleKit getParameterForCommerceEvent:event];
    XCTAssertEqualObjects(params[kFIRParameterCurrency], @"USD");
    XCTAssertEqualObjects(params[kFIRParameterValue], @10.0);

    event.currency = @"EUR";
    params = [exampleKit getParameterForCommerceEvent:event];
    XCTAssertEqualObjects(params[kFIRParameterCurrency], @"EUR");
}

- (void)testBooleanForwardRequestsServerSideDisablesClientForwarding {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ForwardRequestsServerSide: @YES}];

    MPEvent *event = [[MPEvent alloc] initWithName:@"example" type:MPEventTypeOther];
    MPKitExecStatus *status = [exampleKit logBaseEvent:event];
    XCTAssertEqual(status.returnCode, MPKitReturnCodeUnavailable);

    MPKitFirebaseGA4Analytics *numericKit = [[MPKitFirebaseGA4Analytics alloc] init];
    [numericKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ForwardRequestsServerSide: @5}];
    MPKitExecStatus *numericStatus = [numericKit logBaseEvent:event];
    XCTAssertEqual(numericStatus.returnCode, MPKitReturnCodeSuccess);
}

- (void)testMalformedConsentMappingFailsClosedThroughUpdateConsent {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    [MPKitFirebaseGA4RecordingAnalytics reset];
    [MPKitFirebaseGA4RecordingAnalytics setStubAppInstanceID:@"non-nil-instance-id"];
    [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:[MPKitFirebaseGA4RecordingAnalytics class]];
    @try {
        [[MParticle sharedInstance] setIntegrationAttributes:@{@"app_instance_id": @"seeded-instance-id"}
                                                      forKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];
        XCTAssertEqualObjects([[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]][@"app_instance_id"], @"seeded-instance-id");

        MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
        NSDictionary *config = @{
            @"consentMappingSDK": @"{not valid json",
            @"defaultAdStorageConsentSDK": @"Granted",
            @"defaultAnalyticsStorageConsentSDK": @"Granted"
        };
        MPKitExecStatus *status = [exampleKit didFinishLaunchingWithConfiguration:config];
        XCTAssertTrue(status.success);
        [MParticle executeOnMessageSync:^{}];

        NSDictionary<NSString *, NSString *> *integrationAttributes = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertNil(integrationAttributes[@"app_instance_id"]);
        XCTAssertEqual(integrationAttributes.count, 0);
    } @finally {
        [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:nil];
    }
}

- (void)testStandardizedUserPropertyValueConvertsNonStringsAndArrays {
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    NSArray *stringValues = @[@"gold", @"silver"];
    NSArray *mixedValues = @[@"gold", @(7), @"silver"];
    NSArray *nonStringValues = @[@(7), [NSNull null]];
    XCTAssertEqualObjects([exampleKit standardizedUserPropertyValue:@(42)], @"42");
    XCTAssertEqualObjects([exampleKit standardizedUserPropertyValue:stringValues], @"gold,silver");
    XCTAssertEqualObjects([exampleKit standardizedUserPropertyValue:mixedValues], @"gold,silver");
    XCTAssertNil([exampleKit standardizedUserPropertyValue:nonStringValues]);
    XCTAssertNil([exampleKit standardizedUserPropertyValue:@[]]);
    XCTAssertNil([exampleKit standardizedUserPropertyValue:[NSNull null]]);
    XCTAssertNil([exampleKit standardizedUserPropertyValue:nil]);
}

- (void)testOnLogoutCompleteSucceedsWithAnonymousUser {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }
    MPKitFirebaseGA4Analytics *exampleKit = [[MPKitFirebaseGA4Analytics alloc] init];
    [exampleKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"CustomerId"}];

    FilteredMParticleUser *anonymousUser = [[FilteredMParticleUser alloc] init];
    XCTAssertNil([exampleKit userIdForFirebase:anonymousUser]);
    MPKitExecStatus *status = [exampleKit onLogoutComplete:anonymousUser request:nil];
    XCTAssertTrue(status.success);
}

- (void)testOrdinaryStartupUsesTheKitFilteredConsentSource {
    MPKitFirebaseGA4AnalyticsConsentStartupSpy *kit = [[MPKitFirebaseGA4AnalyticsConsentStartupSpy alloc] init];
    MPKitFirebaseGA4AnalyticsConsentUserFixture *user = [[MPKitFirebaseGA4AnalyticsConsentUserFixture alloc] init];
    user.consentState = [[MPConsentState alloc] init];
    kit.apiFixture = [[MPKitFirebaseGA4AnalyticsConsentAPIFixture alloc] init];
    kit.apiFixture.userFixture = user;

    [kit didFinishLaunchingWithConfiguration:@{}];

    XCTAssertTrue(kit.startupCalled);
    XCTAssertEqual(kit.apiFixture.requestedKit, kit);
    XCTAssertEqual(kit.startupConsent, user.consentState);
}

- (void)testOrdinaryStartupSupportsACoreWithoutTheConsentAccessor {
    MPKitFirebaseGA4AnalyticsConsentStartupSpy *kit = [[MPKitFirebaseGA4AnalyticsConsentStartupSpy alloc] init];
    kit.apiFixture = [[MPKitFirebaseGA4AnalyticsConsentAPIFixture alloc] init];
    kit.apiFixture.userFixture = [[NSObject alloc] init];

    XCTAssertNoThrow([kit didFinishLaunchingWithConfiguration:@{}]);

    XCTAssertTrue(kit.startupCalled);
    XCTAssertNil(kit.startupConsent);
}

- (void)testTheKitOptsIntoConsentStateReplay {
    MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];

    XCTAssertTrue([kit supportsConsentStateReplay]);
}

- (void)testEmptyNullAndEmptyArrayConsentMappingsPreserveGrantedDefaults {
    NSArray *emptyInputs = @[
        [NSNull null],
        @"",
        @"   \n\t  ",
        @"[]",
        @[]
    ];

    // Also test absent key (nil).
    NSDictionary *baseDefaults = @{
        @"defaultAdStorageConsentSDK": @"Granted",
        @"defaultAdUserDataConsentSDK": @"Granted",
        @"defaultAnalyticsStorageConsentSDK": @"Granted",
        @"defaultAdPersonalizationConsentSDK": @"Granted"
    };

    MPKitFirebaseGA4Analytics *nilMappingKit = [[MPKitFirebaseGA4Analytics alloc] init];
    nilMappingKit.configuration = baseDefaults;
    BOOL analyticsDenied = YES;
    NSDictionary<FIRConsentType, FIRConsentStatus> *nilResult = [nilMappingKit consentParametersForState:nil
                                                                                      analyticsDeniedOut:&analyticsDenied];
    XCTAssertFalse(analyticsDenied);
    XCTAssertEqualObjects(nilResult[FIRConsentTypeAdStorage], FIRConsentStatusGranted);
    XCTAssertEqualObjects(nilResult[FIRConsentTypeAdUserData], FIRConsentStatusGranted);
    XCTAssertEqualObjects(nilResult[FIRConsentTypeAnalyticsStorage], FIRConsentStatusGranted);
    XCTAssertEqualObjects(nilResult[FIRConsentTypeAdPersonalization], FIRConsentStatusGranted);

    for (id emptyInput in emptyInputs) {
        NSMutableDictionary *config = [baseDefaults mutableCopy];
        config[@"consentMappingSDK"] = emptyInput;

        MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
        kit.configuration = config;

        BOOL denied = YES;
        NSDictionary<FIRConsentType, FIRConsentStatus> *result = [kit consentParametersForState:nil
                                                                             analyticsDeniedOut:&denied];
        XCTAssertFalse(denied, @"Expected Granted defaults to be preserved for consentMappingSDK=%@", emptyInput);
        XCTAssertEqualObjects(result[FIRConsentTypeAdStorage], FIRConsentStatusGranted);
        XCTAssertEqualObjects(result[FIRConsentTypeAdUserData], FIRConsentStatusGranted);
        XCTAssertEqualObjects(result[FIRConsentTypeAnalyticsStorage], FIRConsentStatusGranted);
        XCTAssertEqualObjects(result[FIRConsentTypeAdPersonalization], FIRConsentStatusGranted);
    }
}

- (void)testUnparseableOrMalformedNonEmptyConsentMappingFailsClosed {
    NSArray *malformedInputs = @[
        @"{not valid json",
        @"{}",
        @5,
        @"[{\"value\":\"ad_storage\",\"map\":5}]",
        @"[{\"value\":\"analytics_storage\",\"map\":\"\"}]",
        @"[{\"value\":\"analytics_storage\",\"map\":\"Analytics\"},{\"value\":\"ad_storage\",\"map\":5}]"
    ];

    MPGDPRConsent *grantedAnalytics = [[MPGDPRConsent alloc] init];
    grantedAnalytics.consented = YES;
    MPConsentState *grantedState = [[MPConsentState alloc] init];
    [grantedState addGDPRConsentState:grantedAnalytics purpose:@"Analytics"];

    for (id malformedInput in malformedInputs) {
        MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
        kit.configuration = @{
            @"consentMappingSDK": malformedInput,
            @"defaultAdStorageConsentSDK": @"Granted",
            @"defaultAdUserDataConsentSDK": @"Granted",
            @"defaultAnalyticsStorageConsentSDK": @"Granted",
            @"defaultAdPersonalizationConsentSDK": @"Granted"
        };

        BOOL denied = NO;
        NSDictionary<FIRConsentType, FIRConsentStatus> *result = [kit consentParametersForState:grantedState
                                                                             analyticsDeniedOut:&denied];
        XCTAssertTrue(denied, @"Expected fail-closed Denied for consentMappingSDK=%@", malformedInput);
        XCTAssertEqualObjects(result[FIRConsentTypeAdStorage], FIRConsentStatusDenied);
        XCTAssertEqualObjects(result[FIRConsentTypeAdUserData], FIRConsentStatusDenied);
        XCTAssertEqualObjects(result[FIRConsentTypeAnalyticsStorage], FIRConsentStatusDenied);
        XCTAssertEqualObjects(result[FIRConsentTypeAdPersonalization], FIRConsentStatusDenied);
    }
}

- (void)testConsentGrantToDenyClearsOnlyInstanceIDAndPreservesOtherIntegrationAttributes {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }

    [MPKitFirebaseGA4RecordingAnalytics reset];
    [MPKitFirebaseGA4RecordingAnalytics setStubAppInstanceID:@"synthetic-instance-id"];
    [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:[MPKitFirebaseGA4RecordingAnalytics class]];
    @try {
        NSDictionary *config = @{
            @"consentMappingSDK": @"[{\"value\":\"analytics_storage\",\"map\":\"Analytics\"}]",
            @"defaultAnalyticsStorageConsentSDK": @"Granted"
        };

        MPGDPRConsent *grantedConsent = [[MPGDPRConsent alloc] init];
        grantedConsent.consented = YES;
        MPConsentState *grantedState = [[MPConsentState alloc] init];
        [grantedState addGDPRConsentState:grantedConsent purpose:@"Analytics"];

        MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
        MPKitExecStatus *launchStatus = [kit didFinishLaunchingWithConfiguration:config withConsentState:grantedState];
        XCTAssertTrue(launchStatus.success);

        [[MParticle sharedInstance] setIntegrationAttributes:@{
            @"app_instance_id": @"synthetic-instance-id",
            @"custom_attr": @"keep-me"
        } forKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];

        MPGDPRConsent *deniedConsent = [[MPGDPRConsent alloc] init];
        deniedConsent.consented = NO;
        MPConsentState *deniedState = [[MPConsentState alloc] init];
        [deniedState addGDPRConsentState:deniedConsent purpose:@"Analytics"];

        MPKitExecStatus *updateStatus = [kit setConsentState:deniedState];
        XCTAssertTrue(updateStatus.success);
        [MParticle executeOnMessageSync:^{}];

        NSDictionary<NSString *, NSString *> *afterDeny = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertNil(afterDeny[@"app_instance_id"]);
        XCTAssertEqualObjects(afterDeny[@"custom_attr"], @"keep-me");
    } @finally {
        [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:nil];
        [[MParticle sharedInstance] clearIntegrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];
    }
}

- (void)testConsentDenialClearsPendingQueuedGrantWriteAndRefreshPreservesQueuedUnrelatedKey {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }

    [MPKitFirebaseGA4RecordingAnalytics reset];
    [MPKitFirebaseGA4RecordingAnalytics setStubAppInstanceID:@"queued-instance-id"];
    [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:[MPKitFirebaseGA4RecordingAnalytics class]];
    @try {
        NSDictionary *config = @{
            @"consentMappingSDK": @"[{\"value\":\"analytics_storage\",\"map\":\"Analytics\"}]",
            @"defaultAnalyticsStorageConsentSDK": @"Granted"
        };

        MPGDPRConsent *grantedConsent = [[MPGDPRConsent alloc] init];
        grantedConsent.consented = YES;
        MPConsentState *grantedState = [[MPConsentState alloc] init];
        [grantedState addGDPRConsentState:grantedConsent purpose:@"Analytics"];

        MPGDPRConsent *deniedConsent = [[MPGDPRConsent alloc] init];
        deniedConsent.consented = NO;
        MPConsentState *deniedState = [[MPConsentState alloc] init];
        [deniedState addGDPRConsentState:deniedConsent purpose:@"Analytics"];

        MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
        [kit didFinishLaunchingWithConfiguration:config withConsentState:deniedState];
        [MParticle executeOnMessageSync:^{}];

        // Pause the persistence queue so the unrelated write and grant write are still pending when denial arrives.
        dispatch_semaphore_t queueGate = dispatch_semaphore_create(0);
        __block long queueGateWaitResult = -1;
        [MParticle executeOnMessage:^{
            queueGateWaitResult = dispatch_semaphore_wait(queueGate, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
        }];

        [[MParticle sharedInstance] setIntegrationAttributes:@{@"custom_attr": @"queued-keep"} forKit:[MPKitFirebaseGA4Analytics kitCode]];
        [kit setConsentState:grantedState];
        [kit setConsentState:deniedState];

        dispatch_semaphore_signal(queueGate);
        [MParticle executeOnMessageSync:^{}];
        XCTAssertEqual(queueGateWaitResult, 0L, @"Persistence queue gate must be released by test signal, not timeout");

        NSDictionary<NSString *, NSString *> *afterPendingDeny = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertNil(afterPendingDeny[@"app_instance_id"], @"Denial must clear an instance ID whose grant write was still queued");
        XCTAssertEqualObjects(afterPendingDeny[@"custom_attr"], @"queued-keep");

        // Now verify a grant refresh merges app_instance_id on top of a queued unrelated update without overwriting it.
        dispatch_semaphore_t mergeGate = dispatch_semaphore_create(0);
        __block long mergeGateWaitResult = -1;
        [MParticle executeOnMessage:^{
            mergeGateWaitResult = dispatch_semaphore_wait(mergeGate, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
        }];

        [[MParticle sharedInstance] setIntegrationAttributes:@{@"custom_attr": @"newer-queued-value"} forKit:[MPKitFirebaseGA4Analytics kitCode]];
        [kit setConsentState:grantedState];

        dispatch_semaphore_signal(mergeGate);
        [MParticle executeOnMessageSync:^{}];
        XCTAssertEqual(mergeGateWaitResult, 0L, @"Merge queue gate must be released by test signal, not timeout");

        NSDictionary<NSString *, NSString *> *afterPendingGrant = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertEqualObjects(afterPendingGrant[@"app_instance_id"], @"queued-instance-id");
        XCTAssertEqualObjects(afterPendingGrant[@"custom_attr"], @"newer-queued-value");
    } @finally {
        [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:nil];
        [[MParticle sharedInstance] clearIntegrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];
    }
}

- (void)testFallbackIntegrationQueueClearsPendingGrantOnImmediateDenial {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }

    [MPKitFirebaseGA4RecordingAnalytics reset];
    [MPKitFirebaseGA4RecordingAnalytics setStubAppInstanceID:@"fallback-instance-id"];
    [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:[MPKitFirebaseGA4RecordingAnalytics class]];
    XCTAssertTrue([MPKitFirebaseGA4Analytics shouldUseMessageQueueForIntegrationAttributes]);
    [MPKitFirebaseGA4Analytics setForceFallbackIntegrationQueue:YES];
    XCTAssertFalse([MPKitFirebaseGA4Analytics shouldUseMessageQueueForIntegrationAttributes]);
    @try {
        NSDictionary *config = @{
            @"consentMappingSDK": @"[{\"value\":\"analytics_storage\",\"map\":\"Analytics\"}]",
            @"defaultAnalyticsStorageConsentSDK": @"Granted"
        };

        MPGDPRConsent *grantedConsent = [[MPGDPRConsent alloc] init];
        grantedConsent.consented = YES;
        MPConsentState *grantedState = [[MPConsentState alloc] init];
        [grantedState addGDPRConsentState:grantedConsent purpose:@"Analytics"];

        MPGDPRConsent *deniedConsent = [[MPGDPRConsent alloc] init];
        deniedConsent.consented = NO;
        MPConsentState *deniedState = [[MPConsentState alloc] init];
        [deniedState addGDPRConsentState:deniedConsent purpose:@"Analytics"];

        MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
        [kit didFinishLaunchingWithConfiguration:config withConsentState:deniedState];
        [MPKitFirebaseGA4Analytics drainFallbackIntegrationQueueForTesting];
        [MParticle executeOnMessageSync:^{}];

        // First verify the forced fallback path writes app_instance_id on grant.
        [kit setConsentState:grantedState];
        [MPKitFirebaseGA4Analytics drainFallbackIntegrationQueueForTesting];
        [MParticle executeOnMessageSync:^{}];
        NSDictionary<NSString *, NSString *> *afterGrant = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertEqualObjects(afterGrant[@"app_instance_id"], @"fallback-instance-id");

        // Reset to denied and pause the persistence queue so the fallback grant write has not reached SQLite when denial runs.
        [kit setConsentState:deniedState];
        [MPKitFirebaseGA4Analytics drainFallbackIntegrationQueueForTesting];
        [MParticle executeOnMessageSync:^{}];

        dispatch_semaphore_t queueGate = dispatch_semaphore_create(0);
        __block long queueGateWaitResult = -1;
        [MParticle executeOnMessage:^{
            queueGateWaitResult = dispatch_semaphore_wait(queueGate, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
        }];

        [kit setConsentState:grantedState];
        [kit setConsentState:deniedState];
        [MPKitFirebaseGA4Analytics drainFallbackIntegrationQueueForTesting];

        dispatch_semaphore_signal(queueGate);
        [MParticle executeOnMessageSync:^{}];
        XCTAssertEqual(queueGateWaitResult, 0L, @"Persistence queue gate must be released by test signal, not timeout");

        NSDictionary<NSString *, NSString *> *afterDeny = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertNil(afterDeny[@"app_instance_id"], @"Fallback queue denial must clear an app_instance_id whose grant write was still queued");

        // Verify the fallback denial path also preserves unrelated integration attributes.
        [[MParticle sharedInstance] setIntegrationAttributes:@{@"custom_attr": @"fallback-keep"} forKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];

        dispatch_semaphore_t preserveGate = dispatch_semaphore_create(0);
        __block long preserveGateWaitResult = -1;
        [MParticle executeOnMessage:^{
            preserveGateWaitResult = dispatch_semaphore_wait(preserveGate, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)));
        }];

        [kit setConsentState:grantedState];
        [kit setConsentState:deniedState];
        [MPKitFirebaseGA4Analytics drainFallbackIntegrationQueueForTesting];

        dispatch_semaphore_signal(preserveGate);
        [MParticle executeOnMessageSync:^{}];
        XCTAssertEqual(preserveGateWaitResult, 0L, @"Preservation queue gate must be released by test signal, not timeout");

        NSDictionary<NSString *, NSString *> *afterPreserveDeny = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertNil(afterPreserveDeny[@"app_instance_id"]);
        XCTAssertEqualObjects(afterPreserveDeny[@"custom_attr"], @"fallback-keep");
    } @finally {
        [MPKitFirebaseGA4Analytics setForceFallbackIntegrationQueue:NO];
        [MPKitFirebaseGA4Analytics drainFallbackIntegrationQueueForTesting];
        [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:nil];
        [[MParticle sharedInstance] clearIntegrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];
    }
}

- (void)testCollisionSuffixDoesNotEvictPrimaryParameterAtCap {
    MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
    NSMutableDictionary *input = [NSMutableDictionary dictionaryWithCapacity:101];
    for (int i = 0; i < 99; i++) {
        input[[NSString stringWithFormat:@"a_%03d", i]] = @"v";
    }
    input[@"a-000"] = @"colliding";
    input[@"z_099"] = @"keep";

    NSDictionary *result = [kit standardizeValues:input forEvent:YES];
    XCTAssertEqual(result.count, 100);
    XCTAssertEqualObjects(result[@"a_000"], @"v");
    XCTAssertEqualObjects(result[@"z_099"], @"keep");
    XCTAssertNil(result[@"a_000_1"]);
}

- (void)testUserChangeDetectionStalePropertyClearingColdRelaunchAndLogoutClear {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }

    [MPKitFirebaseGA4RecordingAnalytics reset];
    [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:[MPKitFirebaseGA4RecordingAnalytics class]];
    @try {
        MPKitFirebaseGA4Analytics *kit = [[MPKitFirebaseGA4Analytics alloc] init];
        [kit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"mpid"}];

        MPKitFirebaseGA4AnalyticsTestUser *userA = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        userA.stubUserId = @(100);
        userA.stubUserAttributes = @{@"tier": @[@"gold", @"silver"], @"region": @"us"};

        XCTAssertTrue([kit hasUserChangedForUser:userA]);
        [kit onIdentifyComplete:userA request:nil];
        XCTAssertEqualObjects(kit.lastIdentifiedUserId, @(100));
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, @"100");
        NSDictionary *expectedTierA = @{@"name": @"tier", @"value": @"gold,silver"};
        NSDictionary *expectedRegionA = @{@"name": @"region", @"value": @"us"};
        XCTAssertTrue([[MPKitFirebaseGA4RecordingAnalytics recordedUserProperties] containsObject:expectedTierA]);
        XCTAssertTrue([[MPKitFirebaseGA4RecordingAnalytics recordedUserProperties] containsObject:expectedRegionA]);

        // Same user ID should not clear prior properties.
        [MPKitFirebaseGA4RecordingAnalytics reset];
        XCTAssertFalse([kit hasUserChangedForUser:userA]);
        MPKitFirebaseGA4AnalyticsTestUser *sameUserEmptyAttrs = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        sameUserEmptyAttrs.stubUserId = @(100);
        sameUserEmptyAttrs.stubUserAttributes = @{};
        [kit onIdentifyComplete:sameUserEmptyAttrs request:nil];
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, @"100");
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserProperties].count, 0U);
        XCTAssertTrue([[kit trackedUserPropertyKeys] containsObject:@"tier"]);
        XCTAssertTrue([[kit trackedUserPropertyKeys] containsObject:@"region"]);

        // Nil userId must be guarded before isEqualToNumber: and treated as a user change.
        MPKitFirebaseGA4AnalyticsTestUser *nilIdUser = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        nilIdUser.stubUserId = nil;
        XCTAssertNoThrow(XCTAssertTrue([kit hasUserChangedForUser:nilIdUser]));

        // Simulate a cold app relaunch with a fresh kit instance: persisted keys and userId are restored
        // so switching to userB clears userA's stale "region" property in Firebase.
        [MPKitFirebaseGA4RecordingAnalytics reset];
        MPKitFirebaseGA4Analytics *relaunchedKit = [[MPKitFirebaseGA4Analytics alloc] init];
        [relaunchedKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"mpid"}];

        MPKitFirebaseGA4AnalyticsTestUser *userB = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        userB.stubUserId = @(200);
        userB.stubUserAttributes = @{@"tier": @"silver"};
        XCTAssertTrue([relaunchedKit hasUserChangedForUser:userB]);
        [relaunchedKit onLoginComplete:userB request:nil];
        XCTAssertEqualObjects(relaunchedKit.lastIdentifiedUserId, @(200));
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, @"200");
        NSDictionary *expectedClearedRegion = @{@"name": @"region", @"value": [NSNull null]};
        NSDictionary *expectedTierB = @{@"name": @"tier", @"value": @"silver"};
        XCTAssertTrue([[MPKitFirebaseGA4RecordingAnalytics recordedUserProperties] containsObject:expectedClearedRegion]);
        XCTAssertTrue([[MPKitFirebaseGA4RecordingAnalytics recordedUserProperties] containsObject:expectedTierB]);
        XCTAssertFalse([[relaunchedKit trackedUserPropertyKeys] containsObject:@"region"]);

        // Logout clears Firebase user ID (nil) and all tracked user properties (nil).
        [MPKitFirebaseGA4RecordingAnalytics reset];
        MPKitFirebaseGA4AnalyticsTestUser *anonymousUser = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        anonymousUser.stubUserId = nil;
        anonymousUser.stubUserAttributes = @{};
        [relaunchedKit onLogoutComplete:anonymousUser request:nil];
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, [NSNull null]);
        NSDictionary *expectedClearedTier = @{@"name": @"tier", @"value": [NSNull null]};
        XCTAssertTrue([[MPKitFirebaseGA4RecordingAnalytics recordedUserProperties] containsObject:expectedClearedTier]);
        XCTAssertEqual([relaunchedKit trackedUserPropertyKeys].count, 0U);
    } @finally {
        [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:nil];
    }
}

- (void)testUserIdClearingOnlyClearsKitManagedIdAndPreservesAppOwnedId {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }

    [MPKitFirebaseGA4RecordingAnalytics reset];
    [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:[MPKitFirebaseGA4RecordingAnalytics class]];
    @try {
        // Without externalUserIdentityType configured, identity callbacks and setUserIdentity: must
        // not call setUserID:nil so an app-owned Firebase user ID is preserved.
        MPKitFirebaseGA4Analytics *unconfiguredKit = [[MPKitFirebaseGA4Analytics alloc] init];
        [unconfiguredKit didFinishLaunchingWithConfiguration:@{}];

        MPKitFirebaseGA4AnalyticsTestUser *userWithId = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        userWithId.stubUserId = @(100);
        userWithId.stubUserAttributes = @{@"region": @"us"};

        MPKitFirebaseGA4AnalyticsConsentAPIFixture *apiFixture = [[MPKitFirebaseGA4AnalyticsConsentAPIFixture alloc] init];
        apiFixture.userFixture = userWithId;
        unconfiguredKit.kitApi = apiFixture;

        [unconfiguredKit onIdentifyComplete:userWithId request:nil];
        [unconfiguredKit onLoginComplete:userWithId request:nil];
        [unconfiguredKit onModifyComplete:userWithId request:nil];
        [unconfiguredKit onLogoutComplete:userWithId request:nil];
        [unconfiguredKit setUserIdentity:@"cust-1" identityType:MPUserIdentityCustomerId];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 0U);

        // When externalUserIdentityType is configured but the identity is absent and the kit has
        // never set a Firebase user ID, setUserID:nil is still not sent.
        MPKitFirebaseGA4Analytics *configuredKit = [[MPKitFirebaseGA4Analytics alloc] init];
        [configuredKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"CustomerId"}];
        MPKitFirebaseGA4AnalyticsTestUser *missingIdentityUser = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        missingIdentityUser.stubUserId = @(101);
        missingIdentityUser.stubUserIdentities = @{};
        apiFixture.userFixture = missingIdentityUser;
        configuredKit.kitApi = apiFixture;

        [configuredKit onIdentifyComplete:missingIdentityUser request:nil];
        [configuredKit setUserIdentity:nil identityType:MPUserIdentityCustomerId];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 0U);

        // Once the kit sets a user ID, a cold-relaunched kit clears it with setUserID:nil when the
        // identity is removed or on logout, and stops clearing on subsequent anonymous calls.
        MPKitFirebaseGA4AnalyticsTestUser *identifiedUser = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        identifiedUser.stubUserId = @(102);
        identifiedUser.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"cust-102"};
        [configuredKit onLoginComplete:identifiedUser request:nil];
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, @"cust-102");

        [MPKitFirebaseGA4RecordingAnalytics reset];
        MPKitFirebaseGA4Analytics *relaunchedKit = [[MPKitFirebaseGA4Analytics alloc] init];
        [relaunchedKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"CustomerId"}];
        apiFixture.userFixture = missingIdentityUser;
        relaunchedKit.kitApi = apiFixture;

        [relaunchedKit onLogoutComplete:missingIdentityUser request:nil];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 1U);
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, [NSNull null]);

        [MPKitFirebaseGA4RecordingAnalytics reset];
        [relaunchedKit onIdentifyComplete:missingIdentityUser request:nil];
        [relaunchedKit setUserIdentity:nil identityType:MPUserIdentityCustomerId];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 0U);
    } @finally {
        [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:nil];
    }
}

- (void)testUpgradeFromGA412PreservesAppOwnedFirebaseUserIdAcrossCachedMappedToUnmappedStartup {
    if (!sFirebaseConfigured) {
        XCTFail(@"Firebase failed to configure from GoogleService-Info.plist");
        return;
    }

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [MPKitFirebaseGA4RecordingAnalytics reset];
    [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:[MPKitFirebaseGA4RecordingAnalytics class]];
    @try {
        MPKitFirebaseGA4AnalyticsTestUser *cachedMappedUser = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        cachedMappedUser.stubUserId = @(200);
        cachedMappedUser.stubUserIdentities = @{@(MPUserIdentityCustomerId): @"legacy-cust-200"};

        MPKitFirebaseGA4AnalyticsTestUser *anonymousUser = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        anonymousUser.stubUserId = @(201);
        anonymousUser.stubUserIdentities = @{};

        MPKitFirebaseGA4AnalyticsTestUser *unmappedIdentityUser = [[MPKitFirebaseGA4AnalyticsTestUser alloc] init];
        unmappedIdentityUser.stubUserId = @(202);
        unmappedIdentityUser.stubUserIdentities = @{@(MPUserIdentityEmail): @"user@example.com"};

        MPKitFirebaseGA4AnalyticsConsentAPIFixture *apiFixture = [[MPKitFirebaseGA4AnalyticsConsentAPIFixture alloc] init];

        // 1. Upgrade from GA4 12 with prior app_instance_id and a cached mapped launch user,
        // where startup identity resolves to an unmapped user: without evidence that the kit
        // set the Firebase user ID, an app-owned ID must not be cleared.
        [[MParticle sharedInstance] setIntegrationAttributes:@{@"app_instance_id": @"legacy-ga4-12-instance-id"}
                                                      forKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];
        [defaults removeObjectForKey:@"mParticle.FirebaseGA4.activeUserPropertyKeys"];
        [defaults removeObjectForKey:@"mParticle.FirebaseGA4.lastIdentifiedUserId"];
        [defaults removeObjectForKey:@"mParticle.FirebaseGA4.hasManagedUserId"];

        apiFixture.userFixture = cachedMappedUser;
        MPKitFirebaseGA4Analytics *upgradedKit = [[MPKitFirebaseGA4Analytics alloc] init];
        upgradedKit.kitApi = apiFixture;
        [upgradedKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"CustomerId"}];
        [MParticle executeOnMessageSync:^{}];

        XCTAssertFalse([defaults boolForKey:@"mParticle.FirebaseGA4.hasManagedUserId"]);

        apiFixture.userFixture = unmappedIdentityUser;
        [upgradedKit onIdentifyComplete:unmappedIdentityUser request:nil];
        [upgradedKit onLogoutComplete:anonymousUser request:nil];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 0U);
        XCTAssertFalse([defaults boolForKey:@"mParticle.FirebaseGA4.hasManagedUserId"]);

        // 2. Once this kit sets a Firebase user ID on a mapped callback, a later logout clears it once.
        apiFixture.userFixture = cachedMappedUser;
        [upgradedKit onIdentifyComplete:cachedMappedUser request:nil];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 1U);
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, @"legacy-cust-200");
        XCTAssertTrue([defaults boolForKey:@"mParticle.FirebaseGA4.hasManagedUserId"]);

        [MPKitFirebaseGA4RecordingAnalytics reset];
        apiFixture.userFixture = anonymousUser;
        [upgradedKit onLogoutComplete:anonymousUser request:nil];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 1U);
        XCTAssertEqualObjects([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].lastObject, [NSNull null]);
        XCTAssertFalse([defaults boolForKey:@"mParticle.FirebaseGA4.hasManagedUserId"]);

        [MPKitFirebaseGA4RecordingAnalytics reset];
        [upgradedKit onIdentifyComplete:unmappedIdentityUser request:nil];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 0U);

        // 3. Fresh install + cold relaunch: GA4 13's own app_instance_id must not trigger clearing an app-owned ID.
        [MPKitFirebaseGA4RecordingAnalytics reset];
        [MPKitFirebaseGA4RecordingAnalytics setStubAppInstanceID:@"fresh-ga4-13-instance-id"];
        [[MParticle sharedInstance] clearIntegrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];
        [defaults removeObjectForKey:@"mParticle.FirebaseGA4.activeUserPropertyKeys"];
        [defaults removeObjectForKey:@"mParticle.FirebaseGA4.lastIdentifiedUserId"];
        [defaults removeObjectForKey:@"mParticle.FirebaseGA4.hasManagedUserId"];

        apiFixture.userFixture = cachedMappedUser;
        MPKitFirebaseGA4Analytics *freshKit = [[MPKitFirebaseGA4Analytics alloc] init];
        freshKit.kitApi = apiFixture;
        [freshKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"CustomerId"}];
        [MParticle executeOnMessageSync:^{}];

        NSDictionary<NSString *, NSString *> *freshAttrs = [[MParticle sharedInstance] integrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        XCTAssertEqualObjects(freshAttrs[@"app_instance_id"], @"fresh-ga4-13-instance-id");
        XCTAssertFalse([defaults boolForKey:@"mParticle.FirebaseGA4.hasManagedUserId"]);

        [freshKit onIdentifyComplete:anonymousUser request:nil];
        [freshKit onLogoutComplete:anonymousUser request:nil];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 0U);

        MPKitFirebaseGA4Analytics *relaunchedFreshKit = [[MPKitFirebaseGA4Analytics alloc] init];
        relaunchedFreshKit.kitApi = apiFixture;
        [relaunchedFreshKit didFinishLaunchingWithConfiguration:@{kMPFIRGA4ExternalUserIdentityType: @"CustomerId"}];
        [MParticle executeOnMessageSync:^{}];

        [relaunchedFreshKit onIdentifyComplete:anonymousUser request:nil];
        [relaunchedFreshKit onLogoutComplete:anonymousUser request:nil];
        XCTAssertEqual([MPKitFirebaseGA4RecordingAnalytics recordedUserIDs].count, 0U);
    } @finally {
        [MPKitFirebaseGA4Analytics setFirebaseAnalyticsClass:nil];
        [[MParticle sharedInstance] clearIntegrationAttributesForKit:[MPKitFirebaseGA4Analytics kitCode]];
        [MParticle executeOnMessageSync:^{}];
    }
}

@end
