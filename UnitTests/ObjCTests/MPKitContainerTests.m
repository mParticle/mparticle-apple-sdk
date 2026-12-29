#import <XCTest/XCTest.h>
#import <OCMock/OCMock.h>
@import RoktContracts;
#import <objc/runtime.h>
#import <stdatomic.h>
#import "mParticle.h"
#import "MPKitContainer+MParticlePrivate.h"
#import "MPIConstants.h"
#import "MPBaseEvent.h"
#import "MPCommerceEvent.h"
#import "MPCommerceEvent+Dictionary.h"
#import "MPProduct.h"
#import "MPKitProtocol.h"
#import "MPKitExecStatus.h"
#import "MPKitFilter.h"
#import "MPEvent.h"
#import "MPIdentityApi.h"
#import "MPKitTestClass.h"
#import "FilteredMParticleUser.h"
#import "FilteredMPIdentityApiRequest.h"
#import "MPKitSecondTestClass.h"
#import "MPKitAppsFlyerTest.h"
#import "MPKitRegister.h"
#import "MPTransactionAttributes.h"
#import "MPPersistenceUtilities.h"
#import "MPBaseTestCase.h"
#import "MPBackendController.h"
#import "MPKitProtocol.h"
#import "MPKitTestClassSideloaded.h"
#import "MPCCPAConsent.h"

@interface MPRokt (MPKitContainerColdStartTests)
+ (NSTimeInterval)coldStartTimeoutOverride;
+ (void)setColdStartTimeoutOverride:(NSTimeInterval)override;
@end
#import "MPGDPRConsent.h"
#import "MPUserDefaultsConnector.h"
#import "MPAutoScreenTracker.h"
@import mParticle_Apple_SDK_Swift;

static NSString *MPNormalizedMethodTypes(const char *types) {
    NSString *methodTypes = [NSString stringWithUTF8String:types ?: ""];
    return [[methodTypes componentsSeparatedByCharactersInSet:NSCharacterSet.decimalDigitCharacterSet]
            componentsJoinedByString:@""];
}

static NSDictionary<NSString *, NSString *> *MPOptionalMethodTypes(Protocol *protocol) {
    unsigned int count = 0;
    struct objc_method_description *methods = protocol_copyMethodDescriptionList(protocol, NO, YES, &count);
    NSMutableDictionary<NSString *, NSString *> *methodTypes = [NSMutableDictionary dictionaryWithCapacity:count];

    for (unsigned int index = 0; index < count; index++) {
        methodTypes[NSStringFromSelector(methods[index].name)] = MPNormalizedMethodTypes(methods[index].types);
    }

    free(methods);
    return methodTypes;
}

@interface MParticle ()

+ (dispatch_queue_t)messageQueue;
@property (nonatomic, strong) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
@property (nonatomic, strong) MPBackendController_PRIVATE *backendController;
- (nullable NSString *)mp_currentScopedPlacementScreenViewId;

@end

@interface MParticleUser ()

@property(readwrite) BOOL isLoggedIn;
- (void)setUserId:(NSNumber *)userId;

@end

@interface MPIdentityApi ()

@property (strong, readwrite, nonnull) MParticleUser *currentUser;
- (MPNetworkCommunication_PRIVATE *)networkCommunication;
- (uint64_t)mp_nonZeroUserSwitchGeneration;

@end

#pragma mark - MPKitContainer category for unit tests
@interface MPKitContainer_PRIVATE(Tests)

@property (nonatomic, strong) NSMutableArray<MPForwardQueueItem *> *forwardQueue;
@property (nonatomic, unsafe_unretained) BOOL kitsInitialized;
@property (nonatomic, readonly) NSMutableDictionary<NSNumber *, MPKitConfiguration *> *kitConfigurations;

- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forConsentState:(MPConsentState *)state;
- (void)scheduleConsentReplayForKit:(id<MPExtensionKitProtocol>)kitRegister;
- (void)launchKitRegister:(id<MPExtensionKitProtocol>)kitRegister withConfiguration:(NSDictionary *)configuration;
- (BOOL)isDisabledByBracketConfiguration:(NSDictionary *)bracketConfiguration;
- (BOOL)isDisabledByConsentKitFilter:(MPConsentKitFilter *)kitFilter;
- (void)replayQueuedItems;
- (id)transformValue:(id)originalValue dataType:(MPDataType)dataType;
- (void)handleApplicationDidBecomeActive:(NSNotification *)notification;
- (void)handleApplicationDidFinishLaunching:(NSNotification *)notification;
- (nullable NSString *)nameForKitCode:(nonnull NSNumber *)integrationId;
- (id<MPKitProtocol>)startKit:(NSNumber *)integrationId configuration:(MPKitConfiguration *)kitConfiguration;
- (void)flushSerializedKits;
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forEvent:(MPEvent *const)event selector:(SEL)selector;
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forBaseEvent:(MPBaseEvent *const)event forSelector:(SEL)selector;
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forUserAttributeKey:(NSString *)key value:(id)value;
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forUserAttributes:(NSDictionary *)userAttributes;
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forUserIdentityKey:(NSString *)key identityType:(MPUserIdentity)identityType;
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forCommerceEvent:(MPCommerceEvent *const)commerceEvent;
- (void)attemptToLogEventToKit:(id<MPExtensionKitProtocol>)kitRegister kitFilter:(MPKitFilter *)kitFilter selector:(SEL)selector parameters:(nullable MPForwardQueueParameters *)parameters messageType:(MPMessageType)messageType userInfo:(NSDictionary *)userInfo;
- (id)bracketForKit:(NSNumber *)integrationId;
- (void)updateBracketsWithConfiguration:(NSDictionary *)configuration integrationId:(NSNumber *)integrationId;
- (nullable NSDictionary *)launchConfigurationForKitCode:(nonnull NSNumber *)kitCode;
- (void)project:(id<MPExtensionKitProtocol>)kitRegister
          event:(MPEvent *const)event
    messageType:(MPMessageType)messageType
completionHandler:(void (^)(NSArray<MPEvent *> *projectedEvents,
                            NSArray<MPKitProjectionSnapshot *> *appliedProjections))completionHandler;
- (void)project:(id<MPExtensionKitProtocol>)kitRegister
      commerceEvent:(MPCommerceEvent *const)commerceEvent
  completionHandler:(void (^)(NSArray<MPCommerceEvent *> *projectedCommerceEvents,
                              NSArray<MPEvent *> *projectedEvents,
                              NSArray<MPKitProjectionSnapshot *> *appliedProjections))completionHandler;


@end


@interface MPConsentReplayTestKit : MPKitTestClass
@property (nonatomic, strong) NSMutableArray<MPConsentState *> *receivedConsent;
@property (nonatomic) BOOL identityCompleted;
@property (nonatomic) BOOL receivedConsentAfterIdentity;
@end

@implementation MPConsentReplayTestKit
+ (NSNumber *)kitCode {
    return @123456;
}
- (BOOL)supportsConsentStateReplay {
    return YES;
}
- (MPKitExecStatus *)setConsentState:(MPConsentState *)state {
    if (!self.receivedConsent) {
        self.receivedConsent = [NSMutableArray array];
    }
    if (state) {
        [self.receivedConsent addObject:state];
    }
    self.receivedConsentAfterIdentity = self.identityCompleted;
    // Reentry must not deadlock on the container's semaphore.
    [[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistry];
    return [[MPKitExecStatus alloc] initWithSDKCode:@123456 returnCode:MPKitReturnCodeSuccess];
}
- (MPKitExecStatus *)onLoginComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    self.identityCompleted = YES;
    return [[MPKitExecStatus alloc] initWithSDKCode:@123456 returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPIdentityRecordingTestKit : MPKitTestClass
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSString *> *receivedIdentities;
@end
@implementation MPIdentityRecordingTestKit
+ (NSNumber *)kitCode {
    return @123459;
}
- (MPKitExecStatus *)setUserIdentity:(NSString *)identityString identityType:(MPUserIdentity)identityType {
    if (!self.receivedIdentities) {
        self.receivedIdentities = [NSMutableDictionary dictionary];
    }
    self.receivedIdentities[@(identityType)] = identityString;
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPLegacyConsentTestKit : MPKitTestClass
@property (nonatomic) NSUInteger consentCalls;
@end
@implementation MPLegacyConsentTestKit
+ (NSNumber *)kitCode {
    return @123457;
}
- (MPKitExecStatus *)setConsentState:(MPConsentState *)state {
    self.consentCalls++;
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPBatchingTestKit : MPKitTestClass
@end
@implementation MPBatchingTestKit
+ (NSNumber *)kitCode {
    return @123462;
}
- (NSArray<MPForwardRecord *> *)logBatch:(NSDictionary *)batch {
    return @[];
}
@end

static NSMutableArray<id> *gCapturedScopedScreenViewIds = nil;
static NSMutableArray<NSString *> *gCapturedPlacementIdentifiers = nil;
static dispatch_block_t gOnScopedPlacementInvoked = nil;

@interface MPScopedPlacementTestKit : MPKitTestClass
@end
@implementation MPScopedPlacementTestKit
+ (NSNumber *)kitCode {
    return @123463;
}
- (nonnull MPKitExecStatus *)selectPlacementsWithIdentifier:(NSString * _Nullable)identifier
                                                 attributes:(NSDictionary<NSString *, NSString *> * _Nonnull)attributes
                                              embeddedViews:(NSDictionary<NSString *, RoktEmbeddedView *> * _Nullable)embeddedViews
                                                     config:(RoktConfig * _Nullable)config
                                                    onEvent:(void (^ _Nullable)(RoktEvent * _Nonnull))onEvent
                                               filteredUser:(FilteredMParticleUser * _Nonnull)filteredUser
                                                    options:(RoktPlacementOptions * _Nullable)options {
    NSString *scopedId = [[MParticle sharedInstance] mp_currentScopedPlacementScreenViewId];
    [gCapturedScopedScreenViewIds addObject:scopedId ?: [NSNull null]];
    if (gCapturedPlacementIdentifiers) {
        [gCapturedPlacementIdentifiers addObject:identifier ?: @""];
    }
    if (gOnScopedPlacementInvoked) {
        gOnScopedPlacementInvoked();
    }
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}
- (nonnull MPKitExecStatus *)selectShoppableAdsWithIdentifier:(nonnull NSString *)identifier
                                                   attributes:(NSDictionary<NSString *, NSString *> * _Nonnull)attributes
                                                       config:(RoktConfig * _Nullable)config
                                                      onEvent:(void (^ _Nullable)(RoktEvent * _Nonnull))onEvent
                                                 filteredUser:(FilteredMParticleUser * _Nonnull)filteredUser {
    NSString *scopedId = [[MParticle sharedInstance] mp_currentScopedPlacementScreenViewId];
    [gCapturedScopedScreenViewIds addObject:scopedId ?: [NSNull null]];
    if (gOnScopedPlacementInvoked) {
        gOnScopedPlacementInvoked();
    }
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPOptOutReplayTestKit : MPKitTestClass
@property (nonatomic, strong) NSMutableArray<NSNumber *> *receivedOptOuts;
@end
@implementation MPOptOutReplayTestKit
+ (NSNumber *)kitCode {
    return @123465;
}
- (nonnull MPKitExecStatus *)setOptOut:(BOOL)optOut {
    if (!self.receivedOptOuts) {
        self.receivedOptOuts = [NSMutableArray array];
    }
    [self.receivedOptOuts addObject:@(optOut)];
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPRadarAnonymousLogoutStopTestKit : MPKitTestClass
@property (nonatomic, assign) NSInteger stopCallCount;
@property (nonatomic, assign) NSInteger logoutCallCount;
@end
@implementation MPRadarAnonymousLogoutStopTestKit
+ (NSNumber *)kitCode {
    return @(MPKitInstanceRadar);
}
- (void)stop {
    self.stopCallCount += 1;
    [self setValue:@NO forKey:@"started"];
}
- (MPKitExecStatus *)onLogoutComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    self.logoutCallCount += 1;
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPAnonymousLogoutStopTestKit : MPKitTestClass
@property (nonatomic, assign) NSInteger stopCallCount;
@property (nonatomic, assign) NSInteger logoutCallCount;
@end
@implementation MPAnonymousLogoutStopTestKit
+ (NSNumber *)kitCode {
    return @123464;
}
- (void)stop {
    self.stopCallCount += 1;
    [self setValue:@NO forKey:@"started"];
}
- (MPKitExecStatus *)onLogoutComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    self.logoutCallCount += 1;
    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}
@end

@interface MPDelayedConsentReplayTestKit : MPConsentReplayTestKit
@end
@implementation MPDelayedConsentReplayTestKit
- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration {
    MPKitExecStatus *status = [super didFinishLaunchingWithConfiguration:configuration];
    [self setValue:@NO forKey:@"started"];
    return status;
}
@end

// Reconfigures the kits synchronously while launching, as a kit does when it sets consent state from start.
static atomic_bool gLaunchReconfigureEntered;
static atomic_bool gLaunchReconfigureReturned;

@interface MPLaunchReconfigureTestKit : MPKitTestClass
@end
@implementation MPLaunchReconfigureTestKit
+ (NSNumber *)kitCode {
    return @123460;
}
- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration {
    atomic_store(&gLaunchReconfigureEntered, true);
    [[MParticle sharedInstance].kitContainer_PRIVATE reconfigureKits];
    atomic_store(&gLaunchReconfigureReturned, true);
    return [super didFinishLaunchingWithConfiguration:configuration];
}
@end

// Reads consent synchronously while launching, as MPKitFirebaseGA4Analytics does.
static atomic_bool gLaunchConsentEntered;
static atomic_bool gLaunchConsentReturned;

@interface MPLaunchConsentReaderTestKit : MPKitTestClass
@end
@implementation MPLaunchConsentReaderTestKit
+ (NSNumber *)kitCode {
    return @123458;
}
- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration {
    atomic_store(&gLaunchConsentEntered, true);
    (void)[MParticle sharedInstance].identity.currentUser.consentState;
    atomic_store(&gLaunchConsentReturned, true);
    return [super didFinishLaunchingWithConfiguration:configuration];
}
@end

@interface MPRaisingConfigurationTestKit : MPKitTestClass
@end
@implementation MPRaisingConfigurationTestKit
+ (NSNumber *)kitCode {
    return @123459;
}
- (void)setConfiguration:(NSDictionary *)configuration {
    [NSException raise:NSInternalInconsistencyException format:@"unexpected configuration"];
}
@end

@interface MPRaisingStartedTestKit : MPKitTestClass
@end
@implementation MPRaisingStartedTestKit
+ (NSNumber *)kitCode {
    return @123461;
}
- (BOOL)started {
    [NSException raise:NSInternalInconsistencyException format:@"unexpected started"];
    return NO;
}
@end

// Set by an onKitsInitialized: block that queries the kits while kit configuration finishes.
static atomic_bool gKitsInitializedBlockEntered;
static atomic_bool gKitsInitializedBlockReturned;

#pragma mark - MPKitContainerTests
@interface MPKitContainerTests : MPBaseTestCase {
    MPKitContainer_PRIVATE *kitContainer;
}
@property (nonatomic, strong) MPKitRegister *consentTestRegister;
@property (nonatomic, strong) MPKitRegister *identityTestRegister;

@end


@implementation MPKitContainerTests

- (void)setUp {
    [super setUp];
    
    [MParticle sharedInstance].stateMachine.apiKey = @"unit_test_app_key";
    [MParticle sharedInstance].stateMachine.secret = @"unit_test_secret";
    
    [MParticle sharedInstance].kitContainer_PRIVATE = [[MPKitContainer_PRIVATE alloc] init];
    kitContainer = [MParticle sharedInstance].kitContainer_PRIVATE;
    
    [MParticle sharedInstance].backendController = [[MPBackendController_PRIVATE alloc] initWithDelegate:(id<MPBackendControllerDelegate>)[MParticle sharedInstance]];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    if (!registeredKits) {
        MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"KitTest" className:@"MPKitTestClassNoStartImmediately"];
        [MPKitContainer_PRIVATE registerKit:kitRegister];
        
        kitRegister = [[MPKitRegister alloc] initWithName:@"KitSecondTest" className:@"MPKitSecondTestClass"];
        [MPKitContainer_PRIVATE registerKit:kitRegister];
        
        kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
        [MPKitContainer_PRIVATE registerKit:kitRegister];
        
        NSDictionary *configuration = @{
                                        @"id":@42,
                                        @"as":@{
                                                @"appId":@"MyAppId"
                                                }
                                        };
        
        MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configuration];
        [[kitContainer startKit:@42 configuration:kitConfiguration] start];
    }
    
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 92"];
    id kitAppsFlyer = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    if (!kitAppsFlyer) {
        MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
        [MPKitContainer_PRIVATE registerKit:kitRegister];
    }
}

- (void)tearDown {
    for (MPKitRegister *kitRegister in [MPKitContainer_PRIVATE registeredKits]) {
        kitRegister.wrapperInstance = nil;
    }
    if (self.consentTestRegister) {
        [MPKitContainer_PRIVATE removeRegisteredKit:self.consentTestRegister];
        self.consentTestRegister = nil;
    }
    if (self.identityTestRegister) {
        [MPKitContainer_PRIVATE removeRegisteredKit:self.identityTestRegister];
        self.identityTestRegister = nil;
    }
    [MPPersistenceUtilities setDeviceConsentState:nil];
    kitContainer = nil;

    [super tearDown];
}

- (void)setUserAttributesAndIdentities {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    userDefaults[@"ua"] = userAttributes;
    
    NSArray *userIdentities = @[@{
                                    @"n":@(MPUserIdentityEmail),
                                    @"i":@"trex@shortarmsdinosaurs.com",
                                    @"dfs":MPCurrentEpochInMilliseconds,
                                    @"f":@NO
                                    },
                                @{
                                    @"n":@(MPUserIdentityCustomerId),
                                    @"i":@"trex@shortarmsdinosaurs.com",
                                    @"dfs":MPCurrentEpochInMilliseconds,
                                    @"f":@NO
                                    }
                                ];
    
    userDefaults[@"ui"] = userIdentities;
    
    [userDefaults synchronize];
}

- (void)testUpdateKitConfiguration {
    [self setUserAttributesAndIdentities];
    
    NSDictionary *configuration1 = @{
                                     @"id":@42,
                                     @"as":@{
                                             @"appId":@"cool app key"
                                             }
                                     };
    
    NSDictionary *configuration2 = @{
                                     @"id":@312,
                                     @"as":@{
                                             @"appId":@"cool app key 2"
                                             }
                                     };
    
    NSArray *kitConfigs = @[configuration1, configuration2];
    
    NSString *eTag = @"1.618-2.718-3.141-42";
    NSDictionary __block *configuration = @{kMPRemoteConfigKitsKey:kitConfigs,
                                            kMPRemoteConfigCustomModuleSettingsKey:[NSNull null],
                                            kMPRemoteConfigRampKey:@100,
                                            kMPRemoteConfigTriggerKey:[NSNull null],
                                            kMPRemoteConfigExceptionHandlingModeKey:kMPRemoteConfigExceptionHandlingModeForce,
                                            kMPRemoteConfigSessionTimeoutKey:@112};
    
    id<MPUserDefaultsConnectorProtocol> connector = (id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init];
    MPResponseConfig *responseConfig = [[MPResponseConfig alloc] initWithConfiguration:configuration connector:connector];

    NSTimeInterval requestTimestamp = [[NSDate date] timeIntervalSince1970];
    [MPUserDefaultsConnector.userDefaults setConfiguration:configuration eTag:eTag requestTimestamp:requestTimestamp currentAge:0 maxAge:nil];
    
    XCTAssertEqualObjects(responseConfig.configuration, [MPUserDefaults restore].configuration);
    
    NSArray *directoryContents = [MPUserDefaultsConnector.userDefaults getKitConfigurations];
    for (NSDictionary *kitConfigurationDictionary in directoryContents) {
        MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:kitConfigurationDictionary];
        if ([[kitConfiguration integrationId] isEqual:@(42)]){
            XCTAssertEqualObjects(@"cool app key", kitConfiguration.configuration[@"appId"]);
        }
        
        if ([[kitConfiguration integrationId] isEqual:@(312)]){
            
            XCTAssertEqualObjects(@"cool app key 2", kitConfiguration.configuration[@"appId"]);
        }
    }    
}

- (void)testRemoveKitConfiguration {
    static NSString *const kTestAppId1 = @"cool app key";
    static NSString *const kTestAppId2 = @"cool app key 2";
    [MPUserDefaultsConnector.userDefaults resetDefaults];
    [self setUserAttributesAndIdentities];
    
    NSDictionary *configuration1 = @{
                                     @"id":@42,
                                     @"as":@{
                                             @"appId":kTestAppId1
                                             }
                                     };
    
    NSDictionary *configuration2 = @{
                                     @"id":@312,
                                     @"as":@{
                                             @"appId":kTestAppId2
                                             }
                                     };
    
    NSArray __block *kitConfigs = @[configuration1, configuration2];
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"Test instance"];
    [MParticle sharedInstance];
    dispatch_async([MParticle messageQueue], ^{
        NSString *eTag = @"1.618-2.718-3.141-42";
        NSDictionary *configuration = @{kMPRemoteConfigKitsKey:kitConfigs,
                                                kMPRemoteConfigCustomModuleSettingsKey:[NSNull null],
                                                kMPRemoteConfigRampKey:@100,
                                                kMPRemoteConfigTriggerKey:[NSNull null],
                                                kMPRemoteConfigExceptionHandlingModeKey:kMPRemoteConfigExceptionHandlingModeForce,
                                                kMPRemoteConfigSessionTimeoutKey:@112};
        
        id<MPUserDefaultsConnectorProtocol> connector = (id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init];
        MPResponseConfig *responseConfig = [[MPResponseConfig alloc] initWithConfiguration:configuration connector:connector];

        NSTimeInterval requestTimestamp = [[NSDate date] timeIntervalSince1970];
        [MPUserDefaultsConnector.userDefaults setConfiguration:configuration eTag:eTag requestTimestamp:requestTimestamp currentAge:0 maxAge:nil];
        
        XCTAssertEqualObjects(responseConfig.configuration, [MPUserDefaults restore].configuration);
        
        dispatch_sync(dispatch_get_main_queue(), ^{ });
        id appId = [self->kitContainer.kitConfigurations objectForKey:@(42)].configuration[@"appId"];
        if ([appId isKindOfClass:[NSData class]]) {
            appId = [[NSString alloc] initWithData:appId encoding:NSUTF8StringEncoding];
        }
        XCTAssertEqualObjects(kTestAppId1, appId);
        
        NSArray *directoryContents = [MPUserDefaultsConnector.userDefaults getKitConfigurations];
        for (NSDictionary *kitConfigurationDictionary in directoryContents) {
            MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:kitConfigurationDictionary];
            if ([[kitConfiguration integrationId] isEqual:@(42)]){
                id appId = kitConfiguration.configuration[@"appId"];
                if ([appId isKindOfClass:[NSData class]]) {
                    appId = [[NSString alloc] initWithData:appId encoding:NSUTF8StringEncoding];
                }
                XCTAssertEqualObjects(kTestAppId1, appId);
            }
            
            if ([[kitConfiguration integrationId] isEqual:@(312)]){
                id appId = kitConfiguration.configuration[@"appId"];
                if ([appId isKindOfClass:[NSData class]]) {
                    appId = [[NSString alloc] initWithData:appId encoding:NSUTF8StringEncoding];
                }
                XCTAssertEqualObjects(kTestAppId2, appId);
            }
        }
        
        kitConfigs = @[configuration1];

        configuration = @{kMPRemoteConfigKitsKey:kitConfigs,
                          kMPRemoteConfigCustomModuleSettingsKey:[NSNull null],
                          kMPRemoteConfigRampKey:@100,
                          kMPRemoteConfigTriggerKey:[NSNull null],
                          kMPRemoteConfigExceptionHandlingModeKey:kMPRemoteConfigExceptionHandlingModeForce,
                          kMPRemoteConfigSessionTimeoutKey:@112};
        
        responseConfig = [[MPResponseConfig alloc] initWithConfiguration:configuration connector:connector];

        requestTimestamp = [[NSDate date] timeIntervalSince1970];
        [MPUserDefaultsConnector.userDefaults setConfiguration:configuration eTag:eTag requestTimestamp:requestTimestamp currentAge:0 maxAge:nil];
        
        XCTAssertEqualObjects(responseConfig.configuration, [MPUserDefaults restore].configuration);
        
        id appId2 = [self->kitContainer.kitConfigurations objectForKey:@(42)].configuration[@"appId"];
        if ([appId2 isKindOfClass:[NSData class]]) {
            appId2 = [[NSString alloc] initWithData:appId2 encoding:NSUTF8StringEncoding];
        }
        XCTAssertEqualObjects(kTestAppId1, appId2);
        
        directoryContents = [MPUserDefaultsConnector.userDefaults getKitConfigurations];
        for (NSDictionary *kitConfigurationDictionary in directoryContents) {
            MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:kitConfigurationDictionary];
            if ([[kitConfiguration integrationId] isEqual:@(42)]){
                id appId = kitConfiguration.configuration[@"appId"];
                if ([appId isKindOfClass:[NSData class]]) {
                    appId = [[NSString alloc] initWithData:appId encoding:NSUTF8StringEncoding];
                }
                XCTAssertEqualObjects(kTestAppId1, appId);
            }
            
            XCTAssertFalse([[kitConfiguration integrationId] isEqual:@(312)]);
        }
        
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testIsDisabledByBracketConfiguration {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    userDefaults[@"mpid"] = @2;
    
    NSDictionary *bracketConfig = @{@"hi":@(0),@"lo":@(0)};
    XCTAssertTrue([kitContainer isDisabledByBracketConfiguration:bracketConfig]);
    
    bracketConfig = @{@"hi":@(100),@"lo":@(0)};
    XCTAssertFalse([kitContainer isDisabledByBracketConfiguration:bracketConfig]);    
}

- (void)testReplayQueuedItemsAppliesServerDataPlanFilter {
    id<MPUserDefaultsConnectorProtocol> connector =
        (id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init];
    [connector configureDataBlocking:nil];
    [self addTeardownBlock:^{
        [connector configureDataBlocking:nil];
    }];

    kitContainer.kitsInitialized = NO;
    MPEvent *blockedEvent = [[MPEvent alloc] initWithName:@"Unplanned" type:MPEventTypeOther];
    MPEvent *allowedEvent = [[MPEvent alloc] initWithName:@"Planned" type:MPEventTypeOther];
    [kitContainer forwardSDKCall:@selector(logEvent:) event:blockedEvent parameters:nil messageType:MPMessageTypeEvent userInfo:nil];
    [kitContainer forwardSDKCall:@selector(logEvent:) event:allowedEvent parameters:nil messageType:MPMessageTypeEvent userInfo:nil];
    XCTAssertEqual(kitContainer.forwardQueue.count, 2);

    NSDictionary *blockSettings = @{
        @"dtpn": @{
            @"blok": @{@"ev": @YES},
            @"vers": @{
                @"version_document": @{
                    @"data_points": @[
                        @{
                            @"match": @{
                                @"type": @"custom_event",
                                @"criteria": @{
                                    @"custom_event_type": @"other",
                                    @"event_name": @"Planned"
                                }
                            }
                        }
                    ]
                }
            }
        }
    };
    [connector configureDataBlocking:blockSettings];

    id adapter = [kitContainer valueForKey:@"executionAdapter"];
    id mockAdapter = OCMPartialMock(adapter);
    NSMutableArray<NSString *> *forwardedNames = [NSMutableArray array];
    OCMStub([mockAdapter forwardSDKCall:@selector(logEvent:)
                                  event:OCMOCK_ANY
                             parameters:OCMOCK_ANY
                            messageType:MPMessageTypeEvent
                               userInfo:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained MPEvent *event = nil;
        [invocation getArgument:&event atIndex:3];
        if (event.name) {
            [forwardedNames addObject:event.name];
        }
    });

    XCTestExpectation *replayed = [self expectationWithDescription:@"queued items replayed"];
    kitContainer.kitsInitialized = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            [replayed fulfill];
        });
    });
    [self waitForExpectations:@[replayed] timeout:2.0];
    [mockAdapter stopMocking];

    XCTAssertEqualObjects(forwardedNames, @[@"Planned"]);
}

- (void)testForwardQueueEcommerce {
    XCTAssertNotNil(kitContainer.forwardQueue, @"Should not have been nil.");
    XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
    
    kitContainer.kitsInitialized = NO;
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"Sonic Screwdriver" sku:@"SNCDRV" quantity:@1 price:@3.14];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];

    [kitContainer forwardCommerceEventCall:commerceEvent];
    MPForwardQueueItem *forwardQueueItem = [kitContainer.forwardQueue firstObject];
    XCTAssertEqual(kitContainer.forwardQueue.count, 1, @"Should have been equal.");
    XCTAssertEqual(forwardQueueItem.queueItemType, MPQueueItemTypeEcommerce, @"Should have been equal.");
    XCTAssertEqualObjects(forwardQueueItem.commerceEvent, commerceEvent, @"Should have been equal.");

    XCTestExpectation *expectation = [self expectationWithDescription:@"Queue cleared after kits initialized"];
    kitContainer.kitsInitialized = YES;

    dispatch_async(dispatch_get_main_queue(), ^{
        XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
        [expectation fulfill];
    });

    [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testForwardQueueEvent {
    XCTAssertNotNil(kitContainer.forwardQueue, @"Should not have been nil.");
    XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
    
    kitContainer.kitsInitialized = NO;

    SEL selector = @selector(logEvent:);
    MPEvent *event = [[MPEvent alloc] initWithName:@"Time travel" type:MPEventTypeNavigation];
    
    [kitContainer forwardSDKCall:selector event:event parameters:nil messageType:MPMessageTypeEvent userInfo:nil];
    MPForwardQueueItem *forwardQueueItem = [kitContainer.forwardQueue firstObject];
    XCTAssertEqual(kitContainer.forwardQueue.count, 1, @"Should have been equal.");
    XCTAssertEqual(forwardQueueItem.queueItemType, MPQueueItemTypeEvent, @"Should have been equal.");
    XCTAssertEqualObjects(forwardQueueItem.event, event, @"Should have been equal.");
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"Queue cleared after kits initialized"];
    kitContainer.kitsInitialized = YES;

    dispatch_async(dispatch_get_main_queue(), ^{
        XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
        [expectation fulfill];
    });

    [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testUnreplayedForwardsLastUntilReplayHandsThemOn {
    kitContainer.kitsInitialized = NO;
    XCTAssertFalse([kitContainer hasUnreplayedForwards]);

    MPEvent *event = [[MPEvent alloc] initWithName:@"Time travel" type:MPEventTypeNavigation];
    [kitContainer forwardSDKCall:@selector(logEvent:) event:event parameters:nil messageType:MPMessageTypeEvent userInfo:nil];
    XCTAssertTrue([kitContainer hasUnreplayedForwards]);

    kitContainer.kitsInitialized = YES;
    XCTAssertTrue([kitContainer hasUnreplayedForwards], @"the replay has only been scheduled, not run");

    // The replay runs on main and hands each item on in a further main-queue block.
    XCTestExpectation *expectation = [self expectationWithDescription:@"Replay handed the call on"];
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            XCTAssertFalse([kitContainer hasUnreplayedForwards]);
            [expectation fulfill];
        });
    });
    [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testForwardQueueInvalid {
    XCTAssertNotNil(kitContainer.forwardQueue, @"Should not have been nil.");
    XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
    
    kitContainer.kitsInitialized = NO;
    
    SEL selector = @selector(logEvent:);
    MPEvent *event = nil;
    
    [kitContainer forwardSDKCall:selector event:event parameters:nil messageType:MPMessageTypeEvent userInfo:nil];
    MPForwardQueueItem *forwardQueueItem = [kitContainer.forwardQueue firstObject];
    XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
    XCTAssertNil(forwardQueueItem, @"Should have been nil.");
}

- (void)testForwardQueueItem {
    XCTAssertNotNil(kitContainer.forwardQueue, @"Should not have been nil.");
    XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
    
    kitContainer.kitsInitialized = NO;
    
    MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
    NSURL *url = [NSURL URLWithString:@"mparticle://baseurl?query"];
    [queueParameters addParameter:url];
    NSDictionary *options = @{@"key":@"val"};
    [queueParameters addParameter:options];
    
    [kitContainer forwardSDKCall:@selector(openURL:options:)
                           event:nil
                      parameters:queueParameters
                     messageType:MPMessageTypeUnknown
                        userInfo:nil];
    
    MPForwardQueueItem *forwardQueueItem = [kitContainer.forwardQueue firstObject];
    XCTAssertEqual(kitContainer.forwardQueue.count, 1);
    XCTAssertEqual(forwardQueueItem.queueItemType, MPQueueItemTypeGeneralPurpose);
    XCTAssertEqualObjects(forwardQueueItem.queueParameters, queueParameters);
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"Queue cleared after kits initialized"];
    kitContainer.kitsInitialized = YES;

    dispatch_async(dispatch_get_main_queue(), ^{
        XCTAssertEqual(kitContainer.forwardQueue.count, 0, @"Should have been equal.");
        [expectation fulfill];
    });

    [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testFilterEventType {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"mt":@{@"e":@0},
                                            @"et":@{@"42":@0},
                                            @"ec":@{@"1594525888":@0},
                                            @"ea":@{@"1217787541":@0},
                                            @"svec":@{@"1594525888":@0},
                                            @"svea":@{@"1217787541":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Dinosaur Run" type:MPEventTypeOther];
    event.duration = @2;
    event.customAttributes = @{@"speed":@25,
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [[registeredKits objectsPassingTest:^BOOL(id<MPExtensionProtocol>  _Nonnull obj, BOOL * _Nonnull stop) {
        if ([obj conformsToProtocol:@protocol(MPExtensionKitProtocol)]) {
            id<MPExtensionKitProtocol> kitExtension = (id<MPExtensionKitProtocol>)obj;
            if (kitExtension.code.intValue == 42) {
                return YES;
            }
        }
        return NO;
    }] anyObject];

    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter event: %@", event);
    XCTAssertNil(kitFilter.filteredAttributes, @"Filtered attributes should have been nil.");
}

- (void)testForwardLoggedOutUser {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            }                                    }
                                ];
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    
    XCTAssertEqual(activeKits.count, 1);
    XCTAssertEqualObjects(activeKits[0].code, @42);

    
    configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@true
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    activeKits = [kitContainer activeKitsRegistry];
    
    XCTAssertEqual(activeKits.count, 0);
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 1);
    XCTAssertTrue([configuredKits containsObject:@42]);
}

- (void)testKitExcludingAnonymousUsersIsNotCreatedForLoggedOutUser {
    [MParticle sharedInstance].identity.currentUser.isLoggedIn = false;
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@true
                                    }
                                ];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 42"];
    id<MPExtensionKitProtocol> kitRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] anyObject];
    XCTAssertNotNil(kitRegister);
    XCTAssertNil(kitRegister.wrapperInstance, @"A kit that excludes anonymous users must not be created while the user is logged out.");
    XCTAssertTrue([[kitContainer configuredKitsRegistry] containsObject:@42]);
    XCTAssertEqual([kitContainer activeKitsRegistry].count, 0);
}

- (NSArray<NSDictionary *> *)anonymousExcludingKitConfigurations {
    return @[
             @{
                 @"id":@(42),
                 @"as":@{
                         @"secretKey":@"MySecretKey",
                         @"sendTransactionData":@"true"
                         },
                 @"eau":@true
                 }
             ];
}

- (MPKitRegister *)kitRegisterForCode:(NSNumber *)code {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@", code];
    return (MPKitRegister *)[[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] anyObject];
}

- (void)waitForMainQueue {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Main queue drained"];
    dispatch_async(dispatch_get_main_queue(), ^{
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testKitExcludingAnonymousUsersStartsWhenTheSameUserLogsIn {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    currentUser.isLoggedIn = false;
    NSArray<NSDictionary *> *configurations = [self anonymousExcludingKitConfigurations];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    MPKitRegister *kitRegister = [self kitRegisterForCode:@42];
    XCTAssertNotNil(kitRegister);
    XCTAssertNil(kitRegister.wrapperInstance, @"The kit is held back while the user is logged out.");

    // A login that keeps the same user id: the identity API asks for the held-back kits to start.
    currentUser.isLoggedIn = true;
    [kitContainer startKitsHeldBackForAnonymousUser];
    [self waitForMainQueue];

    XCTAssertNotNil(kitRegister.wrapperInstance, @"A held-back kit is created once the user logs in.");
    XCTAssertTrue([kitRegister.wrapperInstance started], @"A held-back kit is started once the user logs in.");
    XCTAssertTrue([[kitContainer activeKitsRegistry] containsObject:kitRegister]);

    currentUser.isLoggedIn = false;
}

- (void)testStartKitsHeldBackForAnonymousUserSkipsUnstartableKits {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    currentUser.isLoggedIn = false;

    // 1. Disabled kit with eau=true must not trigger reconfigure on login.
    NSArray<NSDictionary *> *configurations = [self anonymousExcludingKitConfigurations];
    [kitContainer configureKits:nil];
    kitContainer.disabledKits = @[@42];
    [kitContainer configureKits:configurations];

    id mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    OCMReject([mockAdapter configureKits:[OCMArg any]]);
    currentUser.isLoggedIn = true;
    [kitContainer startKitsHeldBackForAnonymousUser];
    [self waitForMainQueue];
    OCMVerifyAll(mockAdapter);
    [mockAdapter stopMocking];
    kitContainer.disabledKits = nil;

    // 2. Empty-config kit with eau=true must not trigger reconfigure on login.
    currentUser.isLoggedIn = false;
    NSArray<NSDictionary *> *emptyConfig = @[@{@"id": @42, @"as": @{}, @"eau": @true}];
    [kitContainer configureKits:nil];
    [kitContainer configureKits:emptyConfig];

    mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    OCMReject([mockAdapter configureKits:[OCMArg any]]);
    currentUser.isLoggedIn = true;
    [kitContainer startKitsHeldBackForAnonymousUser];
    [self waitForMainQueue];
    OCMVerifyAll(mockAdapter);
    [mockAdapter stopMocking];

    // 3. Bracket-disabled kit (lo=0, hi=0 excludes all mpids) with eau=true must not trigger reconfigure.
    currentUser.isLoggedIn = false;
    NSArray<NSDictionary *> *bracketDisabledConfig = @[
        @{
            @"id": @42,
            @"as": @{@"appId": @"MyAppId"},
            @"bk": @{@"lo": @0, @"hi": @0},
            @"eau": @true
        }
    ];
    [kitContainer configureKits:nil];
    [kitContainer configureKits:bracketDisabledConfig];

    mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    OCMReject([mockAdapter configureKits:[OCMArg any]]);
    currentUser.isLoggedIn = true;
    [kitContainer startKitsHeldBackForAnonymousUser];
    [self waitForMainQueue];
    OCMVerifyAll(mockAdapter);
    [mockAdapter stopMocking];

    currentUser.isLoggedIn = false;
}

- (void)testConcurrentPreInitForwardsAndReplayDoNotRace {
    const NSInteger totalCalls = 40;
    kitContainer.kitsInitialized = NO;

    id kitRegisterMock = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)kitRegisterMock code]).andReturn(@42);
    OCMStub([(id<MPExtensionKitProtocol>)kitRegisterMock name]).andReturn(@"TestKit");
    OCMStub([(id<MPExtensionKitProtocol>)kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    OCMStub([(id<MPKitProtocol>)kitWrapperMock started]).andReturn(YES);

    XCTestExpectation *allDelivered = [self expectationWithDescription:@"all concurrent forwards delivered"];
    NSMutableSet<NSNumber *> *deliveredIndices = [NSMutableSet set];
    __block NSInteger deliveredCount = 0;
    MPKitExecStatus *successStatus = [[MPKitExecStatus alloc] initWithSDKCode:@42 returnCode:MPKitReturnCodeSuccess];
    OCMStub([(id<MPKitProtocol>)kitWrapperMock logError:OCMOCK_ANY eventInfo:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained NSDictionary *eventInfo = nil;
        [invocation getArgument:&eventInfo atIndex:3];
        @synchronized (deliveredIndices) {
            deliveredCount++;
            if (eventInfo[@"index"] != nil) {
                [deliveredIndices addObject:eventInfo[@"index"]];
            }
            if (deliveredCount == totalCalls) {
                [allDelivered fulfill];
            }
        }
    }).andReturn(successStatus);

    id mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    OCMStub([mockAdapter activeKitsRegistry]).andReturn(@[kitRegisterMock]);

    dispatch_queue_t workerQueue = dispatch_queue_create("com.mparticle.test.forwardQueueRace", DISPATCH_QUEUE_CONCURRENT);
    for (NSInteger i = 0; i < totalCalls; i++) {
        dispatch_async(workerQueue, ^{
            MPForwardQueueParameters *params = [[MPForwardQueueParameters alloc] init];
            [params addParameter:[NSString stringWithFormat:@"item-%ld", (long)i]];
            [params addParameter:@{@"index": @(i)}];
            [self->kitContainer forwardSDKCall:@selector(logError:eventInfo:)
                                         event:nil
                                    parameters:params
                                   messageType:MPMessageTypeUnknown
                                      userInfo:nil];
        });
        if (i == totalCalls / 2) {
            dispatch_async(workerQueue, ^{
                self->kitContainer.kitsInitialized = YES;
            });
        }
    }

    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
    XCTAssertEqual(deliveredCount, totalCalls);
    XCTAssertEqual(deliveredIndices.count, (NSUInteger)totalCalls);
    XCTAssertEqual(kitContainer.forwardQueue.count, 0);
    XCTAssertFalse([kitContainer hasUnreplayedForwards]);
    [mockAdapter stopMocking];
}

- (void)testConfigureKitsDoesNotStartAnExistingInstanceOfAKitExcludingAnonymousUsersForLoggedOutUser {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    currentUser.isLoggedIn = false;
    NSArray<NSDictionary *> *configurations = [self anonymousExcludingKitConfigurations];

    [kitContainer configureKits:nil];
    MPKitRegister *kitRegister = [self kitRegisterForCode:@42];
    XCTAssertNotNil(kitRegister);
    kitRegister.wrapperInstance = [[NSClassFromString(kitRegister.className) alloc] init];
    XCTAssertFalse([kitRegister.wrapperInstance started]);

    [kitContainer configureKits:configurations];
    XCTAssertFalse([kitRegister.wrapperInstance started], @"An existing instance is not started while the user is logged out.");

    currentUser.isLoggedIn = true;
    [kitContainer configureKits:configurations];
    XCTAssertTrue([kitRegister.wrapperInstance started], @"The same instance is started once the user is logged in.");

    currentUser.isLoggedIn = false;
}

- (void)testApplicationLaunchDoesNotStartAnExistingInstanceOfAKitExcludingAnonymousUsersForLoggedOutUser {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    currentUser.isLoggedIn = false;
    NSArray<NSDictionary *> *configurations = [self anonymousExcludingKitConfigurations];

    [kitContainer configureKits:nil];
    MPKitRegister *kitRegister = [self kitRegisterForCode:@42];
    XCTAssertNotNil(kitRegister);
    kitRegister.wrapperInstance = [[NSClassFromString(kitRegister.className) alloc] init];
    kitContainer.kitConfigurations[@42] = [[MPKitConfiguration alloc] initWithDictionary:configurations[0]];
    XCTAssertFalse([kitRegister.wrapperInstance started]);

    NSNotification *launchNotification = [NSNotification notificationWithName:@"MPKitContainerTestsLaunch" object:nil userInfo:nil];
    [kitContainer handleApplicationDidFinishLaunching:launchNotification];
    [self waitForMainQueue];
    XCTAssertFalse([kitRegister.wrapperInstance started], @"The launch handler does not start the kit while the user is logged out.");

    currentUser.isLoggedIn = true;
    [kitContainer handleApplicationDidFinishLaunching:launchNotification];
    [self waitForMainQueue];
    XCTAssertTrue([kitRegister.wrapperInstance started], @"The launch handler starts the kit once the user is logged in.");

    currentUser.isLoggedIn = false;
}

- (void)testForwardLoggedOutUserWithMultipleKits {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            }
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];
    
    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    [[kitContainer startKit:@314 configuration:kitConfiguration] start];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    
    XCTAssertEqual(activeKits.count, 2);
    
    configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@true
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    activeKits = [kitContainer activeKitsRegistry];
    XCTAssertEqual(activeKits.count, 1);
    XCTAssertEqualObjects(activeKits[0].code, @314);
    
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
}

- (void)testConfiguredKits {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            }
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];
    
    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    [[kitContainer startKit:@314 configuration:kitConfiguration] start];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    
    XCTAssertEqual(activeKits.count, 2);
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
    
    configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@true
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    },
                                @{
                                    @"id":@92,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    activeKits = [kitContainer activeKitsRegistry];
    XCTAssertEqual(activeKits.count, 1);
    XCTAssertEqualObjects(activeKits[0].code, @314);
    
    configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 3);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@92]);
    XCTAssertTrue([configuredKits containsObject:@314]);

}

- (void)testActiveKitsWhenNotDisabled {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];

    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    NSNumber *kitId = configurations[1][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];
    kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[0]];
    kitId = configurations[0][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    XCTAssertEqual(activeKits.count, 2);
    XCTAssertEqualObjects(activeKits[0].code, @42);
    XCTAssertEqualObjects(activeKits[1].code, @314);
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
}

- (void)testActiveKitsWhenDisabled {
    NSArray<NSNumber *> *disabledKitsId = @[@(42)];
    kitContainer.disabledKits = disabledKitsId;
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];

    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    NSNumber *kitId = configurations[1][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];
    kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[0]];
    kitId = configurations[0][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    XCTAssertEqual(activeKits.count, 1);
    XCTAssertEqualObjects(activeKits[0].code, @314);
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
}

- (void)testDisableNonExistentKit {
    NSArray<NSNumber *> *disabledKitsId = @[@(14)];
    kitContainer.disabledKits = disabledKitsId;
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];

    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    NSNumber *kitId = configurations[1][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];
    kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[0]];
    kitId = configurations[0][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    XCTAssertEqual(activeKits.count, 2);
    XCTAssertEqualObjects(activeKits[0].code, @42);
    XCTAssertEqualObjects(activeKits[1].code, @314);
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
}

- (void)testEmptyDisabledKitsArray {
    NSArray<NSNumber *> *disabledKitsId = @[];
    kitContainer.disabledKits = disabledKitsId;
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];

    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    NSNumber *kitId = configurations[1][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];
    kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[0]];
    kitId = configurations[0][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    XCTAssertEqual(activeKits.count, 2);
    XCTAssertEqualObjects(activeKits[0].code, @42);
    XCTAssertEqualObjects(activeKits[1].code, @314);
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
}

- (void)testDisableMultipleKits {
    NSArray<NSNumber *> *disabledKitsId = @[@(42), @(400)];
    kitContainer.disabledKits = disabledKitsId;
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    },
                                @{
                                    @"id":@400,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];

    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    NSNumber *kitId = configurations[1][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];
    kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[0]];
    kitId = configurations[0][@"id"];
    [[kitContainer startKit:kitId configuration:kitConfiguration] start];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    XCTAssertEqual(activeKits.count, 1);
    XCTAssertEqualObjects(activeKits[0].code, @314);
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
}

- (void)testForwardLoggedInUserWithMultipleKits {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    currentUser.isLoggedIn = true;
    
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            }
                                    },
                                @{
                                    @"id":@314,
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"eau":@false
                                    }
                                ];
    
    MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:configurations[1]];
    [[kitContainer startKit:@314 configuration:kitConfiguration] start];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSArray<id<MPExtensionKitProtocol>> *activeKits = [kitContainer activeKitsRegistry];
    
    XCTAssertEqual(activeKits.count, 2);
    XCTAssertTrue([activeKits[0].code integerValue] == 42 || [activeKits[0].code integerValue] == 314);
    XCTAssertTrue([activeKits[1].code integerValue] == 42 || [activeKits[1].code integerValue] == 314);
    
    NSArray<NSNumber *> *configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
    
    configurations = @[
                       @{
                           @"id":@(42),
                           @"as":@{
                                   @"secretKey":@"MySecretKey",
                                   @"sendTransactionData":@"true"
                                   },
                           @"eau":@true
                           },
                       @{
                           @"id":@314,
                           @"as":@{
                                   @"secretKey":@"MySecretKey",
                                   @"sendTransactionData":@"true"
                                   },
                           @"eau":@false
                           }
                       ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    activeKits = [kitContainer activeKitsRegistry];
    
    XCTAssertEqual(activeKits.count, 2);
    XCTAssertTrue([activeKits[0].code integerValue] == 42 || [activeKits[0].code integerValue] == 314);
    XCTAssertTrue([activeKits[1].code integerValue] == 42 || [activeKits[1].code integerValue] == 314);
    configuredKits = [kitContainer configuredKitsRegistry];
    XCTAssertEqual(configuredKits.count, 2);
    XCTAssertTrue([configuredKits containsObject:@42]);
    XCTAssertTrue([configuredKits containsObject:@314]);
}

- (void)testFilterMessageType {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"mt":@{@"e":@0},
                                            @"et":@{@"52":@0},
                                            @"ec":@{@"1594525888":@0},
                                            @"ea":@{@"1217787541":@0},
                                            @"svec":@{@"1594525888":@0},
                                            @"svea":@{@"1217787541":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Dinosaur Run" type:MPEventTypeOther];
    event.duration = @2;
    event.customAttributes = @{@"speed":@25,
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [[registeredKits objectsPassingTest:^BOOL(id<MPExtensionProtocol>  _Nonnull obj, BOOL * _Nonnull stop) {
        if ([obj conformsToProtocol:@protocol(MPExtensionKitProtocol)]) {
            id<MPExtensionKitProtocol> kitExtension = (id<MPExtensionKitProtocol>)obj;
            if (kitExtension.code.intValue == 42) {
                return YES;
            }
        }
        return NO;
    }] anyObject];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter event: %@", event);
    XCTAssertNil(kitFilter.filteredAttributes, @"Filtered attributes should have been nil.");
}

- (void)testFilterEventTypeNavigation {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey"
                                            },
                                    @"hs":@{
                                            @"et":@{@"49":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Dinosaur Run" type:MPEventTypeNavigation];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [[registeredKits objectsPassingTest:^BOOL(id<MPExtensionProtocol>  _Nonnull obj, BOOL * _Nonnull stop) {
        if ([obj conformsToProtocol:@protocol(MPExtensionKitProtocol)]) {
            id<MPExtensionKitProtocol> kitExtension = (id<MPExtensionKitProtocol>)obj;
            if (kitExtension.code.intValue == 42) {
                return YES;
            }
        }
        return NO;
    }] anyObject];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logScreen:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertFalse(kitFilter.shouldFilter, @"Event type filtering should not be taking place for screen events.");
    
    kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Non-screen event should have been filtered by event type");
}

- (void)testFilterEventNameAndAttributes {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"ec":@{@"-2049994443":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Purchase" type:MPEventTypeTransaction];
    event.duration = @2;
    event.customAttributes = @{@"Product":@"Running shoes",
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [[registeredKits objectsPassingTest:^BOOL(id<MPExtensionProtocol>  _Nonnull obj, BOOL * _Nonnull stop) {
        if ([obj conformsToProtocol:@protocol(MPExtensionKitProtocol)]) {
            id<MPExtensionKitProtocol> kitExtension = (id<MPExtensionKitProtocol>)obj;
            if (kitExtension.code.intValue == 42) {
                return YES;
            }
        }
        return NO;
    }] anyObject];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter event: %@", event);
    
    configurations = @[
                       @{
                           @"id":@(42),
                           @"as":@{
                                   @"secretKey":@"MySecretKey",
                                   @"sendTransactionData":@"true"
                                   },
                           @"hs":@{
                                   @"ea":@{@"484927002":@0}
                                   }
                           }
                       ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    event = [[MPEvent alloc] initWithName:@"Purchase" type:MPEventTypeTransaction];
    event.duration = @2;
    event.customAttributes = @{@"Product":@"Running shoes",
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";
    
    kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertEqual(kitFilter.filteredAttributes.count, 1, @"There should be only one attribute in the list.");
    XCTAssertEqualObjects(kitFilter.filteredAttributes[@"modality"], @"sprinting", @"Not filtering the correct attribute.");
}

- (void)testFilterForSelector {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"mt":@{@"v":@0},
                                            @"et":@{@"52":@0},
                                            @"ec":@{@"1594525888":@0},
                                            @"ea":@{@"1217787541":@0},
                                            @"svec":@{@"1594525888":@0},
                                            @"svea":@{@"1217787541":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 42"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forBaseEvent:(MPBaseEvent *)nil forSelector:@selector(logScreen:)];
    XCTAssertNotNil(kitFilter, @"Should not have been nil.");
}

- (void)testFilterForUserAttribute {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"ua":@{@"1818103830":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 42"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    NSString *key = @"Shoe Size";
    NSString *value = @"11";
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:value];
    XCTAssertNotNil(kitFilter);
    XCTAssertTrue(kitFilter.shouldFilter);
    
    key = @"teeth";
    value = @"sharp";
    kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:value];
    XCTAssertNil(kitFilter);
    
    key = nil;
    kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:value];
    XCTAssertNil(kitFilter);
    
    key = @"Shoe Size";
    NSMutableArray *values = [@[@"9", @"10", @"11"] mutableCopy];
    kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:values];
    XCTAssertNotNil(kitFilter);
    
    key = @"Dinosaur";
    values = [@[@"T-Rex", @"Short arms", @"Omnivore"] mutableCopy];
    
    [kitContainer forwardSDKCall:@selector(setUserAttribute:values:)
                userAttributeKey:key
                           value:values
                      kitHandler:^(id<MPKitProtocol> _Nonnull kit, MPKitConfiguration *kitConfig) {
        XCTAssertNotNil(kit);
        
        MPKitExecStatus *execStatus = [kit setUserAttribute:key values:values];
        XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
        
    }];
}

- (void)testNotForwardUserAttributeList {    
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"ua":@{@"1818103830":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSString *key = @"Shoe Size";
    NSMutableArray *values = [@[@"9", @"10", @"11"] mutableCopy];

    [kitContainer forwardSDKCall:@selector(setUserAttribute:values:)
                userAttributeKey:key
                           value:values
                      kitHandler:^(id<MPKitProtocol> _Nonnull kit, MPKitConfiguration *kitConfig) {
                          NSAssert(false, @"This line should never be executed.");
                      }];
}

- (void)testFilterForUserAttributes {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"sendAppVersion":@"True",
                                            @"rootUrl":@"http://survey.foreseeresults.com/survey/display",
                                            @"clientId":@"C0C39A5",
                                            @"surveyId":@"42"
                                            },
                                    @"hs":@{
                                            @"ua":@{
                                                    @"-44759723":@0, // member_since
                                                    @"1168987":@0 // $Age
                                                    }
                                            }
                                    }
                                ];
    
    NSDictionary *userAttributes = @{@"$Age":@24,
                                     @"member_since":[NSDate date],
                                     @"arms":@"short",
                                     @"growl":@"loud",
                                     @"teeth":@"sharp"};
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 42"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forUserAttributes:userAttributes];
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter user attribute.");
    XCTAssertEqual(kitFilter.filteredAttributes[@"arms"], @"short", @"User attribute should not have been filtered.");
    XCTAssertEqual(kitFilter.filteredAttributes[@"growl"], @"loud", @"User attribute should not have been filtered.");
    XCTAssertEqual(kitFilter.filteredAttributes[@"teeth"], @"sharp", @"User attribute should not have been filtered.");
    XCTAssertNil(kitFilter.filteredAttributes[@"$Age"], @"User attribute should have been filtered.");
    XCTAssertNil(kitFilter.filteredAttributes[@"member_since"], @"User attribute should have been filtered.");

    userAttributes = @{@"$Age":@24,
                       @"member_since":[NSDate date]
                       };
    
    kitFilter = [kitContainer filter:registeredKit forUserAttributes:userAttributes];
    XCTAssertNil(kitFilter, @"Filter should have been nil.");
    
    kitFilter = [kitContainer filter:registeredKit forUserAttributes:nil];
    XCTAssertNil(kitFilter, @"Filter should have been nil.");
}

- (void)testFilterForUserIdentity {
    NSString *identityTypeString = [[NSString alloc] initWithFormat:@"%lu", (unsigned long)MPUserIdentityEmail];
    
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"uid":@{identityTypeString:@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 42"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    NSString *identityString = @"earl.sinclair@shortarmsdinosaurs.com";
    MPUserIdentity identityType = MPUserIdentityEmail;
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forUserIdentityKey:identityString identityType:identityType];
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter user identity.");
    
    identityType = MPUserIdentityCustomerId;
    kitFilter = [kitContainer filter:registeredKit forUserIdentityKey:identityString identityType:identityType];
    XCTAssertNil(kitFilter, @"Filter should have been nil.");
}

- (void)testMissingKitConfigurationStillForwardsEvent {
    [kitContainer.kitConfigurations removeAllObjects];
    MPEvent *event = [[MPEvent alloc] initWithName:@"Missing configuration" type:MPEventTypeOther];
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    [(id<MPKitProtocol>)[kitWrapperMock expect] logBaseEvent:OCMOCK_ANY];

    [kitContainer filter:kitRegisterMock forEvent:event selector:@selector(logEvent:)];

    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testMissingKitConfigurationStillForwardsCommerceEvent {
    [kitContainer.kitConfigurations removeAllObjects];
    MPProduct *product = [[MPProduct alloc] initWithName:@"Product" sku:@"sku" quantity:@1 price:@1];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    [(id<MPKitProtocol>)[kitWrapperMock expect] logBaseEvent:OCMOCK_ANY];

    [kitContainer filter:kitRegisterMock forCommerceEvent:event];

    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testFilterCommerceEventDefaultsToUSDOnlyWhenCurrencyIsUnspecifiedAndAllowed {
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPIHasher *hasher = [[kitContainer valueForKey:@"executionAdapter"] valueForKey:@"hasher"];
    NSSet<Class> *archiveClasses = [NSSet setWithArray:@[[MPCommerceEvent class], [MPTransactionAttributes class],
                                                       [NSDictionary class], [NSDate class], [NSString class]]];

    for (NSNumber *action in @[@(MPCommerceEventActionPurchase), @(MPCommerceEventActionRefund)]) {
        MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:action.integerValue];
        event.checkoutOptions = @"Gift wrap";
        MPEventTypeSwift eventType = (MPEventTypeSwift)event.type;
        NSString *currencyHash = [hasher hashCommerceEventAttribute:eventType key:kMPExpCECurrency];
        NSString *checkoutHash = [hasher hashCommerceEventAttribute:eventType key:kMPExpCECheckoutOptions];

        for (NSString *blockedHash in @[currencyHash, checkoutHash]) {
            kitContainer.kitConfigurations[kitRegister.code] = [[MPKitConfiguration alloc] initWithDictionary:@{
                @"id": kitRegister.code, @"as": @{}, @"hs": @{@"cea": @{blockedHash: @0}}
            }];
            BOOL currencyIsBlocked = [blockedHash isEqualToString:currencyHash];
            for (NSNumber *hasCurrency in @[@NO, @YES]) {
                NSString *sourceCurrency = hasCurrency.boolValue ? @"EUR" : nil;
                event.currency = sourceCurrency;
                MPKitFilter *filter = [kitContainer filter:kitRegister forCommerceEvent:event];
                XCTAssertFalse(filter.shouldFilter);
                XCTAssertNotNil(filter.forwardCommerceEvent);
                XCTAssertEqualObjects(filter.forwardCommerceEvent.checkoutOptions, currencyIsBlocked ? @"Gift wrap" : nil);
                XCTAssertEqualObjects(filter.forwardCommerceEvent.currency, currencyIsBlocked ? nil : sourceCurrency);
                XCTAssertEqualObjects(event.currency, sourceCurrency);

                NSArray<MPCommerceEventInstruction *> *instructions = [filter.forwardCommerceEvent expandedInstructions];
                XCTAssertEqual(instructions.count, 1U);
                XCTAssertTrue([instructions.lastObject.event.name hasSuffix:@"Total"]);
                NSString *expected = currencyIsBlocked ? nil : (sourceCurrency ?: @"USD");
                XCTAssertEqualObjects(instructions.lastObject.event.customAttributes[kMPExpCECurrency], expected);

                NSError *error = nil;
                NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:filter.forwardCommerceEvent requiringSecureCoding:YES error:&error];
                XCTAssertNotNil(archive, @"%@", error);
                MPCommerceEvent *restored = archive ? [NSKeyedUnarchiver unarchivedObjectOfClasses:archiveClasses fromData:archive error:&error] : nil;
                XCTAssertNotNil(restored, @"%@", error);
                NSArray<MPCommerceEventInstruction *> *restoredInstructions = [restored expandedInstructions];
                XCTAssertEqual(restoredInstructions.count, 1U);
                XCTAssertTrue([restoredInstructions.lastObject.event.name hasSuffix:@"Total"]);
                XCTAssertEqualObjects(restored.currency, currencyIsBlocked ? nil : sourceCurrency);
                XCTAssertEqualObjects(restoredInstructions.lastObject.event.customAttributes[kMPExpCECurrency], expected);
            }
        }
    }
}

- (void)testForwardErrorAndExceptionApplyErrorMessageTypeFilter {
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    __block NSUInteger kitCalls = 0;
    OCMStub([(id<MPKitProtocol>)kitWrapperMock logError:OCMOCK_ANY eventInfo:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        kitCalls++;
    });
    OCMStub([(id<MPKitProtocol>)kitWrapperMock logException:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        kitCalls++;
    });

    id mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    OCMStub([mockAdapter kitsInitialized]).andReturn(YES);
    OCMStub([mockAdapter activeKitsRegistry]).andReturn(@[kitRegisterMock]);

    MPForwardQueueParameters *errorParameters = [[MPForwardQueueParameters alloc] initWithParameters:@[@"Error message", @{@"key": @"value"}]];
    NSException *exception = [NSException exceptionWithName:@"TestException" reason:@"Test exception" userInfo:nil];
    MPForwardQueueParameters *exceptionParameters = [[MPForwardQueueParameters alloc] initWithParameters:@[exception]];

    // An error filter of 0 blocks both calls; 1 or no message-type filter forwards both.
    NSArray<NSDictionary *> *hashes = @[@{@"mt": @{@"x": @0}}, @{@"mt": @{@"x": @1}}, @{}];
    NSArray<NSNumber *> *expectedKitCalls = @[@0, @2, @2];
    for (NSUInteger index = 0; index < hashes.count; index++) {
        kitCalls = 0;
        kitContainer.kitConfigurations[kitRegister.code] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": kitRegister.code, @"as": @{}, @"hs": hashes[index]}];

        [kitContainer forwardSDKCall:@selector(logError:eventInfo:) event:nil parameters:errorParameters messageType:MPMessageTypeUnknown userInfo:nil];
        [kitContainer forwardSDKCall:@selector(logException:) event:nil parameters:exceptionParameters messageType:MPMessageTypeUnknown userInfo:nil];
        [self drainConsentReplayQueue];

        XCTAssertEqual(kitCalls, expectedKitCalls[index].unsignedIntegerValue, @"hs: %@", hashes[index]);
    }

    [mockAdapter stopMocking];
}

- (void)testFilterCommerceEvent_EventType {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"et":@{@"1567":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [registeredKits anyObject];

    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    product[@"key1"] = @"val1";
    product[@"key_number"] = @"1";
    product[@"key_bool"] = @"YES";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent, @"Commerce event should not have been nil.");
    XCTAssertEqual(commerceEvent.products.count, 1, @"Incorrect product count.");
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    commerceEvent.customAttributes = @{@"key_string": @"val_string", @"key_number": @"3.14"};
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @1.23;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes, @"Transaction attributes should not have been nil.");

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
}

- (void)testFilterCommerceEvent_EntityType {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"ent":@{@"1":@0}
                                            }
                                    }
                                ];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [registeredKits anyObject];

    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    product[@"key1"] = @"val1";
    product[@"key_number"] = @"1";
    product[@"key_bool"] = @"YES";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent, @"Commerce event should not have been nil.");
    XCTAssertEqual(commerceEvent.products.count, 1, @"Incorrect product count.");
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    commerceEvent.customAttributes = @{@"key_string": @"val_string", @"key_number": @"3.14"};
    
    product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"trds" quantity:@1 price:@7.89];
    product.brand = @"Gallifrey Tardis";
    product.category = @"Time Machine";
    product.position = 2;
    product.variant = @"Police Box";
    
    [commerceEvent addProduct:product];
    XCTAssertEqual(commerceEvent.products.count, 2, @"Incorrect product count.");
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @1.23;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes, @"Transaction attributes should not have been nil.");

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
}

- (void)testFilterCommerceEvent_Other {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"cea":@{@"-1031775261":@0},
                                            @"afa":@{@"1":@{@"93997959":@0}}
                                            }
                                    }
                                ];
    
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [registeredKits anyObject];
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    product[@"key1"] = @"val1";
    product[@"key_number"] = @"1";
    product[@"key_bool"] = @"YES";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent, @"Commerce event should not have been nil.");
    XCTAssertEqual(commerceEvent.products.count, 1, @"Incorrect product count.");
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    commerceEvent.customAttributes = @{@"key_string": @"val_string", @"key_number": @"3.14"};
    
    product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"trds" quantity:@1 price:@7.89];
    product.brand = @"Gallifrey Tardis";
    product.category = @"Time Machine";
    product.position = 2;
    product.variant = @"Police Box";
    
    [commerceEvent addProduct:product];
    XCTAssertEqual(commerceEvent.products.count, 2, @"Incorrect product count.");
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @1.23;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes, @"Transaction attributes should not have been nil.");
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
}

- (void)testFilterCommerceEvent_TransactionAttributes {
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"cea":@{@"-94160813":@0, // Revenue
                                                     @"-1865890959":@0 // Affiliation
                                                     }
                                            }
                                    }
                                ];
    
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 42"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent);
    XCTAssertEqual(commerceEvent.products.count, 1);
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    
    product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"trds" quantity:@1 price:@7.89];
    product.brand = @"Gallifrey Tardis";
    product.category = @"Time Machine";
    product.position = 2;
    product.variant = @"Police Box";
    
    [commerceEvent addProduct:product];
    XCTAssertEqual(commerceEvent.products.count, 2);
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @3;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes);
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];
    
    XCTAssertNotNil(kitFilter);
    XCTAssertNotNil(kitFilter.forwardCommerceEvent);
    XCTAssertNotNil(kitFilter.forwardCommerceEvent.transactionAttributes);
    XCTAssertNil(kitFilter.forwardCommerceEvent.transactionAttributes.affiliation);
    XCTAssertNil(kitFilter.forwardCommerceEvent.transactionAttributes.revenue);
    XCTAssertEqualObjects(kitFilter.forwardCommerceEvent.transactionAttributes.shipping, @3);
    XCTAssertEqualObjects(kitFilter.forwardCommerceEvent.transactionAttributes.tax, @4.56);
    XCTAssertEqualObjects(kitFilter.forwardCommerceEvent.transactionAttributes.transactionId, @"42");
    
}

// The filter engine returns an empty result when every attribute is blocked. The adapter must hand
// that empty result to the forwarded event, never nil: a nil result makes the event rebuild its
// beautified attributes from its own fields, which would forward every blocked attribute.
- (void)testFilterCommerceEvent_EveryAttributeBlockedForwardsNoAttributes {
    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.currency = @"AUD";
    commerceEvent.customAttributes = @{@"key_string": @"val_string"};
    XCTAssertEqualObjects(commerceEvent.beautifiedAttributes[kMPExpCECheckoutOptions], @"option 1");
    XCTAssertEqualObjects(commerceEvent.beautifiedAttributes[kMPExpCECurrency], @"AUD");

    MPLog *logger = [[MPLog alloc] initWithLogLevel:MPILogLevelSwiftNone];
    MPIHasher *hasher = [[MPIHasher alloc] initWithLogger:logger];
    NSString *(^attributeHash)(NSString *) = ^NSString *(NSString *key) {
        return [hasher hashString:[NSString stringWithFormat:@"%@%@", @(commerceEvent.type), key]];
    };
    NSArray *configurations = @[
                                @{
                                    @"id":@(42),
                                    @"as":@{
                                            @"secretKey":@"MySecretKey",
                                            @"sendTransactionData":@"true"
                                            },
                                    @"hs":@{
                                            @"cea":@{attributeHash(kMPExpCECheckoutOptions):@0,
                                                     attributeHash(kMPExpCECurrency):@0,
                                                     attributeHash(@"key_string"):@0
                                                     }
                                            }
                                    }
                                ];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 42"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter);
    XCTAssertFalse(kitFilter.shouldFilter);
    MPCommerceEvent *forwardCommerceEvent = kitFilter.forwardCommerceEvent;
    XCTAssertNotNil(forwardCommerceEvent);
    XCTAssertNotNil(forwardCommerceEvent.beautifiedAttributes);
    XCTAssertEqual(forwardCommerceEvent.beautifiedAttributes.count, 0);
    XCTAssertNil(forwardCommerceEvent.beautifiedAttributes[kMPExpCECheckoutOptions]);
    XCTAssertNil(forwardCommerceEvent.beautifiedAttributes[kMPExpCECurrency]);
    XCTAssertEqual(forwardCommerceEvent.customAttributes.count, 0);
}

- (void)testForwardAppsFlyerEvent {
    [self setUserAttributesAndIdentities];
    
    NSString *configurationStr =  @"{ \
                                        \"id\":92, \
                                        \"as\":{ \
                                            \"devKey\":\"INVALID_DEV_KEY\", \
                                            \"appleAppId\":\"INVALID_APPLE_APP_ID\" \
                                        }, \
                                        \"hs\":{ \
                                        }, \
                                        \"pr\":[ \
                                              { \
                                                  \"id\":144, \
                                                  \"pmmid\":24, \
                                                  \"matches\":[ \
                                                      { \
                                                          \"message_type\":4, \
                                                          \"event_match_type\":\"String\", \
                                                          \"event\":\"Subscription_success\", \
                                                          \"attribute_key\":\"Plan\", \
                                                          \"attribute_values\":[\"extra-premium\", \"Premium\"] \
                                                      }, \
                                                      { \
                                                          \"message_type\":4, \
                                                          \"event_match_type\":\"String\", \
                                                          \"event\":\"subscription_success\", \
                                                          \"attribute_key\":\"plan_color\", \
                                                          \"attribute_values\":[\"gold\", \"platinum\"] \
                                                      }, \
                                                      { \
                                                          \"message_type\":4, \
                                                          \"event_match_type\":\"String\", \
                                                          \"event\":\"subscription_success\", \
                                                          \"attribute_key\":\"boolean\", \
                                                          \"attribute_values\":[\"true\"] \
                                                      } \
                                                  ], \
                                                  \"behavior\":{ \
                                                      \"append_unmapped_as_is\":true \
                                                  }, \
                                                  \"action\":{ \
                                                      \"projected_event_name\":\"new_premium_subscriber\", \
                                                      \"attribute_maps\":[ \
                                                      ], \
                                                      \"outbound_message_type\":4 \
                                                  } \
                                              }, \
                                              { \
                                                  \"id\":166, \
                                                  \"matches\":[{ \
                                                      \"message_type\":4, \
                                                      \"event_match_type\":\"\", \
                                                      \"event\":\"\" \
                                                  }], \
                                                  \"behavior\":{ \
                                                      \"append_unmapped_as_is\":true, \
                                                      \"is_default\":true \
                                                  }, \
                                                  \"action\":{ \
                                                      \"projected_event_name\":\"\", \
                                                      \"attribute_maps\":[ \
                                                      ], \
                                                      \"outbound_message_type\":4 \
                                                  } \
                                              }, \
                                              { \
                                                  \"id\":156, \
                                                  \"pmid\":350, \
                                                  \"matches\":[{ \
                                                      \"message_type\":4, \
                                                      \"event_match_type\":\"Hash\", \
                                                      \"event\":\"-882445395\" \
                                                  }], \
                                                  \"behavior\":{ \
                                                      \"append_unmapped_as_is\":true \
                                                  }, \
                                                  \"action\":{ \
                                                      \"projected_event_name\":\"af_achievement_unlocked\", \
                                                      \"attribute_maps\":[ \
                                                                        { \
                                                                            \"projected_attribute_name\":\"af_description\", \
                                                                            \"match_type\":\"Hash\", \
                                                                            \"value\":\"995159031\", \
                                                                            \"data_type\":\"String\" \
                                                                        } \
                                                                        ], \
                                                      \"outbound_message_type\":4 \
                                                  } \
                                              } \
                                              ] \
                                    }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"subscription_success" type:MPEventTypeTransaction];
    event.customAttributes = @{@"plan":@"premium", @"plan_color":@"gold", @"boolean":@YES};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)];
    MPEvent *eventCopy = (MPEvent *)kitFilter.originalEventCopy;
    

    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertNotNil(forwardEvent);
    XCTAssertEqualObjects(forwardEvent.name, @"new_premium_subscriber");
    XCTAssertNotNil(forwardEvent.customAttributes);
    XCTAssertEqual(forwardEvent.customAttributes.count, 3);
    XCTAssertNotNil(kitFilter.appliedProjections);
    XCTAssertEqualObjects(eventCopy.name, @"subscription_success");
    XCTAssertNotNil(eventCopy.customAttributes);
    XCTAssertEqual(eventCopy.customAttributes.count, 3);
}

- (void)testForwardAppsFlyerCommerceEvent {
    [self setUserAttributesAndIdentities];

    NSString *configurationStr =  @"{ \
                                        \"id\":92, \
                                        \"as\":{ \
                                            \"devKey\":\"INVALID_DEV_KEY\", \
                                            \"appleAppId\":\"INVALID_APPLE_APP_ID\" \
                                        }, \
                                        \"hs\":{ \
                                        }, \
                                        \"pr\":[ \
                                              { \
                                                  \"id\":144, \
                                                  \"pmmid\":24, \
                                                  \"matches\":[{ \
                                                      \"message_type\":4, \
                                                      \"event_match_type\":\"String\", \
                                                      \"event\":\"Subscription_success\", \
                                                      \"attribute_key\":\"Plan\", \
                                                      \"attribute_values\":[\"Premium\"] \
                                                  }], \
                                                  \"behavior\":{ \
                                                      \"append_unmapped_as_is\":false \
                                                  }, \
                                                  \"action\":{ \
                                                      \"projected_event_name\":\"new_premium_subscriber\", \
                                                      \"attribute_maps\":[ \
                                                      ], \
                                                      \"outbound_message_type\":4 \
                                                  } \
                                              }, \
                                            { \
                                                \"id\":147, \
                                                \"pmid\":352, \
                                                \"matches\":[{ \
                                                    \"message_type\":16, \
                                                    \"event_match_type\":\"Hash\", \
                                                    \"event\":\"1567\" \
                                                }], \
                                                \"behavior\":{ \
                                                    \"append_unmapped_as_is\":true \
                                                }, \
                                                \"action\":{ \
                                                    \"projected_event_name\":\"af_add_to_cart\", \
                                                    \"attribute_maps\":[ \
                                                                      { \
                                                                          \"projected_attribute_name\":\"af_content_type\", \
                                                                          \"match_type\":\"Hash\", \
                                                                          \"value\":\"-1847184355\", \
                                                                          \"data_type\":\"String\", \
                                                                          \"property\":\"ProductField\" \
                                                                      }, \
                                                                      { \
                                                                          \"projected_attribute_name\":\"af_currency\", \
                                                                          \"match_type\":\"Hash\", \
                                                                          \"value\":\"-885836579\", \
                                                                          \"data_type\":\"String\", \
                                                                          \"property\":\"EventField\" \
                                                                      }, \
                                                                      { \
                                                                          \"projected_attribute_name\":\"af_content_id\", \
                                                                          \"match_type\":\"Hash\", \
                                                                          \"value\":\"1509242\", \
                                                                          \"data_type\":\"String\", \
                                                                          \"property\":\"ProductField\" \
                                                                      }, \
                                                                      { \
                                                                          \"projected_attribute_name\":\"af_price\", \
                                                                          \"match_type\":\"Hash\", \
                                                                          \"value\":\"2019141258\", \
                                                                          \"data_type\":\"Float\", \
                                                                          \"property\":\"ProductField\" \
                                                                      }, \
                                                                      { \
                                                                          \"projected_attribute_name\":\"af_quantity\", \
                                                                          \"match_type\":\"Hash\", \
                                                                          \"value\":\"1112267690\", \
                                                                          \"data_type\":\"Int\", \
                                                                          \"property\":\"ProductField\" \
                                                                      } \
                                                                      ], \
                                                    \"outbound_message_type\":4 \
                                                } \
                                            }, \
                                              { \
                                                  \"id\":166, \
                                                  \"matches\":[{ \
                                                      \"message_type\":4, \
                                                      \"event_match_type\":\"\", \
                                                      \"event\":\"\" \
                                                  }], \
                                                  \"behavior\":{ \
                                                      \"append_unmapped_as_is\":true, \
                                                      \"is_default\":true \
                                                  }, \
                                                  \"action\":{ \
                                                      \"projected_event_name\":\"\", \
                                                      \"attribute_maps\":[ \
                                                      ], \
                                                      \"outbound_message_type\":4 \
                                                  } \
                                              }, \
                                              { \
                                                  \"id\":156, \
                                                  \"pmid\":350, \
                                                  \"matches\":[{ \
                                                      \"message_type\":4, \
                                                      \"event_match_type\":\"Hash\", \
                                                      \"event\":\"-882445395\" \
                                                  }], \
                                                  \"behavior\":{ \
                                                      \"append_unmapped_as_is\":true \
                                                  }, \
                                                  \"action\":{ \
                                                      \"projected_event_name\":\"af_achievement_unlocked\", \
                                                      \"attribute_maps\":[ \
                                                                        { \
                                                                            \"projected_attribute_name\":\"af_description\", \
                                                                            \"match_type\":\"Hash\", \
                                                                            \"value\":\"995159031\", \
                                                                            \"data_type\":\"String\" \
                                                                        } \
                                                                        ], \
                                                      \"outbound_message_type\":4 \
                                                  } \
                                              } \
                                              ] \
                                    }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @1.23;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forCommerceEvent:commerceEvent];
    MPEvent *commerceEventCopy = (MPEvent *)kitFilter.originalCommerceEventCopy;
    
    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    MPEvent *event = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertEqualObjects(event.customAttributes[@"af_quantity"], @"1");
    XCTAssertEqualObjects(event.customAttributes[@"af_content_id"], @"OutATime");
    XCTAssertEqualObjects(event.customAttributes[@"af_content_type"], @"Time Machine");
    XCTAssertEqualObjects(event.name, @"af_add_to_cart");
    XCTAssertNotNil(kitFilter.appliedProjections);
    XCTAssertEqual(commerceEventCopy.type, MPEventTypeAddToCart);
    
}

- (void)testMatchArrayProjection {
    [self setUserAttributesAndIdentities];

    NSString *configurationStr = @"{ \
                                     \"id\": 92, \
                                     \"as\": { \
                                       \"devKey\": \"INVALID_DEV_KEY\", \
                                       \"appleAppId\": \"INVALID_APPLE_APP_ID\" \
                                     }, \
                                     \"hs\": {}, \
                                     \"pr\": [ \
                                       { \
                                         \"id\": 170, \
                                         \"pmmid\": 29, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"X_NEW_SUBSCRIPTION\", \
                                           \"attribute_maps\": [], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"outcome\", \
                                             \"attribute_values\": [ \
                                               \"new_subscription\" \
                                             ] \
                                           } \
                                         ] \
                                       }, \
                                       { \
                                         \"id\": 171, \
                                         \"pmmid\": 30, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"X_NEW_NOAH_SUBSCRIPTION\", \
                                           \"attribute_maps\": [], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"Outcome\", \
                                             \"attribute_values\": [ \
                                               \"New_subscription\" \
                                             ] \
                                           }, \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"plan_id\", \
                                             \"attribute_values\": [ \
                                               \"3\", \
                                               \"8\" \
                                             ] \
                                           } \
                                         ] \
                                       } \
                                     ] \
                                   }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    MPEvent *event = [[MPEvent alloc] initWithName:@"SUBSCRIPTION_END" type:MPEventTypeTransaction];
    event.customAttributes = @{@"plan_id":@"3", @"outcome":@"new_subscription"};
    NSMutableArray<NSString *> *foundEventNames = [NSMutableArray arrayWithCapacity:2];

    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)];

    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertNotNil(forwardEvent);
    XCTAssertNotNil(forwardEvent.customAttributes);
    XCTAssertEqual(forwardEvent.customAttributes.count, 2);
    MPEvent *eventCopy = (MPEvent *)kitFilter.originalEventCopy;
    
    [foundEventNames addObject:forwardEvent.name];
    
    if (foundEventNames.count == 2) {
        XCTAssertTrue([foundEventNames containsObject:@"X_NEW_SUBSCRIPTION"]);
        XCTAssertTrue([foundEventNames containsObject:@"X_NEW_NOAH_SUBSCRIPTION"]);
    }
    XCTAssertNotNil(kitFilter.appliedProjections);
    XCTAssertEqual(kitFilter.appliedProjections.count, 2);
    XCTAssertEqualObjects(eventCopy.name, @"SUBSCRIPTION_END");
}

- (void)testEventProjectionAcceptsNilCustomAttributesAtSwiftBoundary {
    NSDictionary *projection = @{
        @"id": @700,
        @"behavior": @{@"append_unmapped_as_is": @YES},
        @"action": @{
            @"projected_event_name": @"Projected Event",
            @"attribute_maps": @[],
            @"outbound_message_type": @(MPMessageTypeEvent)
        },
        @"matches": @[@{
            @"message_type": @(MPMessageTypeEvent),
            @"event_match_type": @"String",
            @"event": @"Original Event"
        }]
    };
    MPKitConfiguration *configuration = [[MPKitConfiguration alloc] initWithDictionary:@{
        @"id": @92,
        @"as": @{},
        @"hs": @{},
        @"pr": @[projection]
    }];
    kitContainer.kitConfigurations[@92] = configuration;
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPEvent *event = [[MPEvent alloc] initWithName:@"Original Event" type:MPEventTypeOther];

    [kitContainer project:kitRegister
                    event:event
              messageType:MPMessageTypeEvent
        completionHandler:^(NSArray<MPEvent *> *projectedEvents, NSArray<MPKitProjectionSnapshot *> *appliedProjections) {
            XCTAssertEqual(projectedEvents.count, 1);
            XCTAssertEqualObjects(projectedEvents.firstObject.name, @"Projected Event");
            XCTAssertNil(projectedEvents.firstObject.customAttributes);
            XCTAssertEqual(appliedProjections.count, 1);
        }];
}

- (void)testNonMatchingCommerceProjectionReturnsOriginalEventWithoutAppliedProjection {
    NSDictionary *projection = @{
        @"id": @701,
        @"behavior": @{@"append_unmapped_as_is": @YES},
        @"action": @{
            @"projected_event_name": @"Projected Commerce Event",
            @"attribute_maps": @[],
            @"outbound_message_type": @(MPMessageTypeEvent)
        },
        @"matches": @[@{
            @"message_type": @(MPMessageTypeCommerceEvent),
            @"event_match_type": @"Hash",
            @"event": @"1572"
        }]
    };
    MPKitConfiguration *configuration = [[MPKitConfiguration alloc] initWithDictionary:@{
        @"id": @92,
        @"as": @{},
        @"hs": @{},
        @"pr": @[projection]
    }];
    kitContainer.kitConfigurations[@92] = configuration;
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPProduct *product = [[MPProduct alloc] initWithName:@"Product" sku:@"sku" quantity:@1 price:@1];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];

    [kitContainer project:kitRegister
             commerceEvent:commerceEvent
         completionHandler:^(NSArray<MPCommerceEvent *> *projectedCommerceEvents,
                             NSArray<MPEvent *> *projectedEvents,
                             NSArray<MPKitProjectionSnapshot *> *appliedProjections) {
             XCTAssertEqual(projectedCommerceEvents.count, 1);
             XCTAssertEqual(projectedCommerceEvents.firstObject, commerceEvent);
             XCTAssertEqual(projectedEvents.count, 0);
             XCTAssertEqual(appliedProjections.count, 0);
         }];
}

- (void)testScreenViewProjectionToBaseEvent {
    [self setUserAttributesAndIdentities];

    NSString *configurationStr = @"{ \
                                     \"id\": 92, \
                                     \"as\": { \
                                       \"devKey\": \"INVALID_DEV_KEY\", \
                                       \"appleAppId\": \"INVALID_APPLE_APP_ID\" \
                                     }, \
                                     \"hs\": {}, \
                                     \"pr\": [ \
                                       { \
                                         \"id\": 170, \
                                         \"pmmid\": 29, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"X_NEW_SUBSCRIPTION\", \
                                           \"attribute_maps\": [], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 3, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"outcome\", \
                                             \"attribute_values\": [ \
                                               \"new_subscription\" \
                                             ] \
                                           } \
                                         ] \
                                       }, \
                                       { \
                                         \"id\": 171, \
                                         \"pmmid\": 30, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"X_NEW_NOAH_SUBSCRIPTION\", \
                                           \"attribute_maps\": [], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"Outcome\", \
                                             \"attribute_values\": [ \
                                               \"New_subscription\" \
                                             ] \
                                           }, \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"plan_id\", \
                                             \"attribute_values\": [ \
                                               \"3\", \
                                               \"8\" \
                                             ] \
                                           } \
                                         ] \
                                       } \
                                     ] \
                                   }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    MPEvent *event = [[MPEvent alloc] initWithName:@"SUBSCRIPTION_END" type:MPEventTypeTransaction];
    event.customAttributes = @{@"plan_id":@"3", @"outcome":@"new_subscription"};

    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] logBaseEvent:OCMOCK_ANY];
    [(id <MPKitProtocol>)[kitWrapperMock reject] logScreen:OCMOCK_ANY];
    
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logScreen:)];
    MPEvent *eventCopy = (MPEvent *)kitFilter.originalEventCopy;
    
    [kitWrapperMock verifyWithDelay:5.0];

    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    XCTAssertNotNil(kitFilter.appliedProjections);
    XCTAssertEqualObjects(eventCopy.name, @"SUBSCRIPTION_END");
}

- (void)testNonMatchingMatchArrayProjection {
    [self setUserAttributesAndIdentities];

    NSString *configurationStr = @"{ \
                                     \"id\": 92, \
                                     \"as\": { \
                                       \"devKey\": \"INVALID_DEV_KEY\", \
                                       \"appleAppId\": \"INVALID_APPLE_APP_ID\" \
                                     }, \
                                     \"hs\": {}, \
                                     \"pr\": [ \
                                       { \
                                         \"id\": 170, \
                                         \"pmmid\": 29, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"X_NEW_MALE_SUBSCRIPTION\", \
                                           \"attribute_maps\": [], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"outcome\", \
                                             \"attribute_values\": [ \
                                               \"new_subscription\" \
                                             ] \
                                           }, \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"gender\", \
                                             \"attribute_values\": [ \
                                               \"male\" \
                                             ] \
                                           } \
                                         ] \
                                       } \
                                     ] \
                                   }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    MPEvent *event = [[MPEvent alloc] initWithName:@"SUBSCRIPTION_END" type:MPEventTypeTransaction];
    event.customAttributes = @{@"plan_id":@"3", @"outcome":@"new_subscription", @"gender":@"female"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)];
    
    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertNotNil(forwardEvent);
    XCTAssertNotEqualObjects(forwardEvent.name, @"X_NEW_MALE_SUBSCRIPTION");
    XCTAssertEqualObjects(forwardEvent.name, @"SUBSCRIPTION_END");
}

- (void)testNonMatchingAttributeArrayProjection {
    [self setUserAttributesAndIdentities];

    NSString *configurationStr = @"{ \
                                     \"id\": 92, \
                                     \"as\": { \
                                       \"devKey\": \"INVALID_DEV_KEY\", \
                                       \"appleAppId\": \"INVALID_APPLE_APP_ID\" \
                                     }, \
                                     \"hs\": {}, \
                                     \"pr\": [ \
                                       { \
                                         \"id\": 170, \
                                         \"pmmid\": 29, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"X_NEW_SUBSCRIPTION\", \
                                           \"attribute_maps\": [], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"outcome\", \
                                             \"attribute_values\": [ \
                                               \"new_subscription\" \
                                             ] \
                                           } \
                                         ] \
                                       } \
                                     ] \
                                   }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];

    MPEvent *event = [[MPEvent alloc] initWithName:@"SUBSCRIPTION_END" type:MPEventTypeTransaction];
    event.customAttributes = @{@"outcome":@"not_new_subscription"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)];
    
    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertNotNil(forwardEvent);
    XCTAssertNotEqualObjects(forwardEvent.name, @"X_NEW_SUBSCRIPTION");
    XCTAssertEqualObjects(forwardEvent.name, @"SUBSCRIPTION_END");
}

- (void)testHashProjection {
    [self setUserAttributesAndIdentities];
    
    NSString *configurationStr =  @"{ \
                                        \"id\":92, \
                                        \"as\":{ \
                                            \"devKey\":\"INVALID_DEV_KEY\", \
                                            \"appleAppId\":\"INVALID_APPLE_APP_ID\" \
                                        }, \
                                        \"hs\":{ \
                                        }, \
                                        \"pr\":[ \
                                          { \
                                            \"id\": 146, \
                                            \"pmid\": 351, \
                                            \"behavior\": { \
                                              \"append_unmapped_as_is\": true \
                                            }, \
                                            \"action\": { \
                                              \"projected_event_name\": \"af_add_payment_info\", \
                                              \"attribute_maps\": [ \
                                                { \
                                                  \"projected_attribute_name\": \"af_success\", \
                                                  \"match_type\": \"Static\", \
                                                  \"value\": \"True\", \
                                                  \"data_type\": \"Bool\" \
                                                } \
                                              ], \
                                              \"outbound_message_type\": 4 \
                                            }, \
                                            \"matches\": [ \
                                              { \
                                                \"message_type\": 4, \
                                                \"event_match_type\": \"Hash\", \
                                                \"event\": \"-1602069210\" \
                                              } \
                                            ] \
                                          } \
                                        ] \
                                    }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"test_string" type:MPEventTypeOther];
    event.customAttributes = @{@"plan":@"premium"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)];
    
    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertNotNil(forwardEvent);
    XCTAssertEqualObjects(forwardEvent.name, @"af_add_payment_info");
    XCTAssertNotNil(forwardEvent.customAttributes);
    XCTAssertEqual(forwardEvent.customAttributes.count, 2);
    XCTAssertEqualObjects(forwardEvent.customAttributes[@"af_success"], @"True");
}

- (void)testAttributeHashProjection {
    [self setUserAttributesAndIdentities];
    
    NSString *configurationStr =  @"{ \
                                        \"id\":92, \
                                        \"as\":{ \
                                            \"devKey\":\"INVALID_DEV_KEY\", \
                                            \"appleAppId\":\"INVALID_APPLE_APP_ID\" \
                                        }, \
                                        \"hs\":{ \
                                        }, \
                                        \"pr\":[ \
                                          { \
                                            \"id\": 156, \
                                            \"pmid\": 350, \
                                            \"behavior\": { \
                                              \"append_unmapped_as_is\": true \
                                            }, \
                                            \"action\": { \
                                              \"projected_event_name\": \"af_achievement_unlocked\", \
                                              \"attribute_maps\": [ \
                                                { \
                                                  \"projected_attribute_name\": \"af_description\", \
                                                  \"match_type\": \"Hash\", \
                                                  \"value\": \"-1289016075\", \
                                                  \"data_type\": \"String\" \
                                                } \
                                              ], \
                                              \"outbound_message_type\": 4 \
                                            }, \
                                            \"matches\": [ \
                                              { \
                                                \"message_type\": 4, \
                                                \"event_match_type\": \"Hash\", \
                                                \"event\": \"-1602069210\" \
                                              } \
                                            ] \
                                          } \
                                        ] \
                                    }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"test_string" type:MPEventTypeOther];
    event.customAttributes = @{@"test_description":@"this is a description"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)];
    
    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertNotNil(forwardEvent);
    XCTAssertEqualObjects(forwardEvent.name, @"af_achievement_unlocked");
    XCTAssertNotNil(forwardEvent.customAttributes);
    XCTAssertEqual(forwardEvent.customAttributes.count, 1);
    XCTAssertEqualObjects(forwardEvent.customAttributes[@"af_description"], @"this is a description");
}

// The projections above carry data_type as a name ("String", "Bool"), which parses to 0 and
// clamps to MPDataTypeString. Only a numeric code reaches the typed branches of
// transformValue:dataType:, so the tests below configure data_type that way.
- (void)configureKitWithTypedAttributeProjections {
    NSString *configurationStr = @"{ \
                                     \"id\": 92, \
                                     \"as\": { \
                                       \"devKey\": \"INVALID_DEV_KEY\", \
                                       \"appleAppId\": \"INVALID_APPLE_APP_ID\" \
                                     }, \
                                     \"hs\": {}, \
                                     \"pr\": [ \
                                       { \
                                         \"id\": 180, \
                                         \"pmid\": 360, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"typed_projection\", \
                                           \"attribute_maps\": [ \
                                             { \
                                               \"projected_attribute_name\": \"p_count\", \
                                               \"match_type\": \"String\", \
                                               \"value\": \"count\", \
                                               \"data_type\": 2 \
                                             }, \
                                             { \
                                               \"projected_attribute_name\": \"p_flag\", \
                                               \"match_type\": \"String\", \
                                               \"value\": \"flag\", \
                                               \"data_type\": 3 \
                                             }, \
                                             { \
                                               \"projected_attribute_name\": \"p_ratio\", \
                                               \"match_type\": \"String\", \
                                               \"value\": \"ratio\", \
                                               \"data_type\": 4 \
                                             }, \
                                             { \
                                               \"projected_attribute_name\": \"p_total\", \
                                               \"match_type\": \"String\", \
                                               \"value\": \"total\", \
                                               \"data_type\": 5 \
                                             }, \
                                             { \
                                               \"projected_attribute_name\": \"p_when\", \
                                               \"match_type\": \"String\", \
                                               \"value\": \"when\", \
                                               \"data_type\": 2 \
                                             }, \
                                             { \
                                               \"projected_attribute_name\": \"p_items\", \
                                               \"match_type\": \"String\", \
                                               \"value\": \"items\", \
                                               \"data_type\": 3 \
                                             } \
                                           ], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"typed_event\" \
                                           } \
                                         ] \
                                       } \
                                     ] \
                                   }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:@[configurationDictionary]];
}

- (void)testValueTransformationOfNonStringValues {
    id transformedValue;
    
    // A zero NSNumber reaches isEqualToString: in the Int, Long and Float branches, and any
    // NSNumber at all reaches caseInsensitiveCompare: in the Bool branch.
    transformedValue = [kitContainer transformValue:@0 dataType:MPDataTypeInt];
    XCTAssertEqualObjects(transformedValue, @0);
    
    transformedValue = [kitContainer transformValue:@0 dataType:MPDataTypeLong];
    XCTAssertEqualObjects(transformedValue, @0);
    
    transformedValue = [kitContainer transformValue:@0.0 dataType:MPDataTypeFloat];
    XCTAssertNotNil(transformedValue);
    XCTAssertEqual([transformedValue floatValue], 0.0);
    
    transformedValue = [kitContainer transformValue:@25 dataType:MPDataTypeInt];
    XCTAssertEqualObjects(transformedValue, @25);
    
    transformedValue = [kitContainer transformValue:@YES dataType:MPDataTypeBool];
    XCTAssertEqualObjects(transformedValue, @YES);
    
    transformedValue = [kitContainer transformValue:@NO dataType:MPDataTypeBool];
    XCTAssertEqualObjects(transformedValue, @NO);
    
    // Classes with no numeric or boolean reading take the same path an unparseable string does.
    transformedValue = [kitContainer transformValue:@[@"a"] dataType:MPDataTypeInt];
    XCTAssertNil(transformedValue);
    
    transformedValue = [kitContainer transformValue:@{@"a":@"b"} dataType:MPDataTypeFloat];
    XCTAssertEqualObjects(transformedValue, [NSNull null]);
    
    transformedValue = [kitContainer transformValue:[NSDate date] dataType:MPDataTypeBool];
    XCTAssertEqualObjects(transformedValue, @NO);
    
    // A String projection messages no selector, so it keeps passing the value through as-is.
    transformedValue = [kitContainer transformValue:@25 dataType:MPDataTypeString];
    XCTAssertEqualObjects(transformedValue, @25);
}

- (void)testTypedProjectionOfNonStringAttributeValues {
    [self setUserAttributesAndIdentities];
    [self configureKitWithTypedAttributeProjections];
    
    NSDate *when = [NSDate dateWithTimeIntervalSince1970:0];
    MPEvent *event = [[MPEvent alloc] initWithName:@"typed_event" type:MPEventTypeOther];
    event.customAttributes = @{@"count":@0,
                               @"flag":@NO,
                               @"ratio":@0.0,
                               @"total":@25,
                               @"when":when,
                               @"items":@[@"a", @"b"]};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = nil;
    XCTAssertNoThrow((kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)]));
    
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertEqualObjects(forwardEvent.name, @"typed_projection");
    
    NSDictionary *projected = forwardEvent.customAttributes;
    XCTAssertEqualObjects(projected[@"p_count"], @0);
    XCTAssertEqualObjects(projected[@"p_flag"], @NO);
    XCTAssertEqualObjects(projected[@"p_total"], @25);
    XCTAssertEqualObjects(projected[@"p_items"], @NO);
    XCTAssertNotNil(projected[@"p_ratio"]);
    XCTAssertEqual([projected[@"p_ratio"] floatValue], 0.0);
    
    // A date has no numeric reading, so the Int projection declines it and the original
    // attribute is left in place rather than a wrong value being projected.
    XCTAssertNil(projected[@"p_when"]);
    XCTAssertEqualObjects(projected[@"when"], when);
}

- (void)testProjectionMatchWithNullAttributeValue {
    [self setUserAttributesAndIdentities];
    
    NSString *configurationStr = @"{ \
                                     \"id\": 92, \
                                     \"as\": { \
                                       \"devKey\": \"INVALID_DEV_KEY\", \
                                       \"appleAppId\": \"INVALID_APPLE_APP_ID\" \
                                     }, \
                                     \"hs\": {}, \
                                     \"pr\": [ \
                                       { \
                                         \"id\": 181, \
                                         \"pmid\": 361, \
                                         \"behavior\": { \
                                           \"append_unmapped_as_is\": true \
                                         }, \
                                         \"action\": { \
                                           \"projected_event_name\": \"X_NEW_SUBSCRIPTION\", \
                                           \"attribute_maps\": [], \
                                           \"outbound_message_type\": 4 \
                                         }, \
                                         \"matches\": [ \
                                           { \
                                             \"message_type\": 4, \
                                             \"event_match_type\": \"String\", \
                                             \"event\": \"SUBSCRIPTION_END\", \
                                             \"attribute_key\": \"outcome\", \
                                             \"attribute_values\": [ \
                                               \"new_subscription\" \
                                             ] \
                                           } \
                                         ] \
                                       } \
                                     ] \
                                   }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:@[configurationDictionary]];
    
    // transformValuesToString keeps an NSNull as NSNull, so the match below compares the
    // configured values against an NSNull rather than a string.
    MPEvent *event = [[MPEvent alloc] initWithName:@"SUBSCRIPTION_END" type:MPEventTypeTransaction];
    event.customAttributes = @{@"outcome":[NSNull null], @"plan_id":@"3"};
    XCTAssertEqualObjects(event.customAttributes[@"outcome"], [NSNull null]);
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = nil;
    XCTAssertNoThrow((kitFilter = [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)]));
    
    // An NSNull matches no configured value, so the projection does not apply and the event is
    // forwarded under its original name.
    MPEvent *forwardEvent = (MPEvent *)kitFilter.forwardEvent;
    XCTAssertEqualObjects(forwardEvent.name, @"SUBSCRIPTION_END");
}

- (void)testProjectionExceptionReleasesTheKitsLock {
    [self setUserAttributesAndIdentities];
    [self configureKitWithTypedAttributeProjections];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"typed_event" type:MPEventTypeOther];
    event.customAttributes = @{@"count":@0};
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    
    // Projecting holds the container's kit lock, so the boundary has to release it on the way
    // out. Nothing in the projection engine raises on real input any more, so the only way to
    // reach that path is to make the transform raise. The projection engine calls the value
    // transformer directly, so the raise has to be installed on MPKitValueTransformer rather
    // than on the container method that forwards to it.
    Method method = class_getInstanceMethod([MPKitValueTransformer class], @selector(transformValue:dataType:));
    IMP originalImplementation = method_getImplementation(method);
    IMP raisingImplementation = imp_implementationWithBlock(^id (id transformer, id value, NSInteger dataType) {
        [NSException raise:NSInvalidArgumentException format:@"forced projection failure"];
        return nil;
    });
    
    @try {
        method_setImplementation(method, raisingImplementation);
        XCTAssertNoThrow([kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)]);
    } @finally {
        method_setImplementation(method, originalImplementation);
    }
    
    // This second projection has to take the same semaphore, so it would never complete if the
    // exception had escaped while holding it.
    XCTestExpectation *expectation = [self expectationWithDescription:@"a later projection still completes"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        [kitContainer filter:kitRegister forEvent:event selector:@selector(logEvent:)];
        [expectation fulfill];
    });
    [self waitForExpectations:@[expectation] timeout:5.0];
}

- (void)testAllocation {    
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    XCTAssertNotNil(localKitContainer);
}

- (void)testLaunchConfigurationLookupReturnsOnlyRequestedKit {
    NSDictionary *firstConfiguration = @{@"id": @42, @"as": @{}};
    NSDictionary *secondConfiguration = @{@"id": @92, @"as": @{}};
    [kitContainer configureKits:@[firstConfiguration, secondConfiguration]];

    XCTAssertEqualObjects([kitContainer launchConfigurationForKitCode:@92], secondConfiguration);
    XCTAssertNil([kitContainer launchConfigurationForKitCode:@181]);
}

- (void)testExpandedCommerceEventProjection {
    [self setUserAttributesAndIdentities];
    
    NSString *configurationStr =  @"{ \
                                        \"id\":92, \
                                        \"as\":{ \
                                            \"devKey\":\"INVALID_DEV_KEY\", \
                                            \"appleAppId\":\"INVALID_APPLE_APP_ID\" \
                                        }, \
                                        \"hs\":{ \
                                        }, \
                                        \"pr\":[ \
                                          { \
                                            \"id\": 157, \
                                            \"pmid\": 504, \
                                            \"behavior\": { \
                                              \"append_unmapped_as_is\": true \
                                            }, \
                                            \"action\": { \
                                              \"projected_event_name\": \"af_content_view\", \
                                              \"attribute_maps\": [ \
                                                 { \
                                                    \"projected_attribute_name\":\"af_price\", \
                                                    \"match_type\":\"Hash\", \
                                                    \"value\":\"-1000582050\", \
                                                    \"data_type\":\"Float\", \
                                                    \"property\":\"ProductAttribute\" \
                                                 }, \
                                                 { \
                                                    \"projected_attribute_name\":\"af_content_type\", \
                                                    \"match_type\":\"Hash\", \
                                                    \"value\":\"-1702675751\", \
                                                    \"data_type\":\"String\", \
                                                    \"property\":\"ProductAttribute\" \
                                                 }, \
                                                 { \
                                                    \"projected_attribute_name\":\"af_currency\", \
                                                    \"match_type\":\"Hash\", \
                                                    \"value\":\"881337592\", \
                                                    \"data_type\":\"String\", \
                                                    \"property\":\"EventField\" \
                                                 }, \
                                                 { \
                                                    \"projected_attribute_name\":\"af_content_id\", \
                                                    \"match_type\":\"Hash\", \
                                                    \"value\":\"1788759301\", \
                                                    \"data_type\":\"String\", \
                                                    \"property\":\"ProductAttribute\" \
                                                 } \
                                              ], \
                                              \"outbound_message_type\": 4 \
                                            }, \
                                            \"matches\": [ \
                                              { \
                                                \"message_type\": 16, \
                                                \"event_match_type\": \"Hash\", \
                                                \"event\": \"1572\" \
                                              } \
                                            ] \
                                          } \
                                        ] \
                                    }";
    
    NSData *configurationData = [configurationStr dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *configurationDictionary = [NSJSONSerialization JSONObjectWithData:configurationData options:0 error:nil];
    NSArray *configurations = @[configurationDictionary];
    
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"product name" sku:@"product sku" quantity:@1 price:@45];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionViewDetail product:product];
    commerceEvent.customAttributes = @{ @"foo attr 1": @"foo attr value 1"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    MPKitFilter *kitFilter = [kitContainer filter:kitRegister forCommerceEvent:commerceEvent];
    
    XCTAssert([kitFilter.forwardEvent isKindOfClass:[MPEvent class]]);
    XCTAssertEqualObjects(((MPEvent *)kitFilter.forwardEvent).name, @"af_content_view");
    XCTAssertEqualObjects(((MPEvent *)kitFilter.forwardEvent).customAttributes, @{ @"foo attr 1": @"foo attr value 1"});
}

- (void)testShouldDelayUploadMaxTime {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    [localKitContainer setKitsInitialized:NO];
    XCTAssertFalse([localKitContainer shouldDelayUpload:0]);
    XCTAssertTrue([localKitContainer shouldDelayUpload:10000]);
}

- (void)testIsDisabledByConsentKitFilterGPDR {
    MPConsentKitFilter *filter = [[MPConsentKitFilter alloc] init];
    
    filter.shouldIncludeOnMatch = YES;
    
    MPConsentKitFilterItem *item = [[MPConsentKitFilterItem alloc] init];
    item.consented = YES;
    item.javascriptHash = -1729075708;
    
    NSMutableArray<MPConsentKitFilterItem *> *filterItems = [NSMutableArray array];
    [filterItems addObject:item];
    
    filter.filterItems = [filterItems copy];
    
    BOOL isDisabled = [[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter];
    XCTAssertTrue(isDisabled);
    
    filter.shouldIncludeOnMatch = NO;
    isDisabled = [[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter];
    XCTAssertFalse(isDisabled);
    
    filter.shouldIncludeOnMatch = YES;
    
    MPConsentState *state = [[MPConsentState alloc] init];
    
    NSMutableDictionary<NSString *,MPGDPRConsent *> *gdprState = [NSMutableDictionary dictionary];
    
    MPGDPRConsent *gdprConsent = [[MPGDPRConsent alloc] init];
    
    gdprConsent.consented = YES;
    gdprConsent.document = @"foo-document-1";
    
    NSDate *date = [NSDate date];
    gdprConsent.timestamp = date;
    
    gdprConsent.location = @"foo-location-1";
    gdprConsent.hardwareId = @"foo-hardware-id-1";
    
    gdprState[@"Processing"] = gdprConsent;
    
    [state setGDPRConsentState:[gdprState copy]];
    
    [MPPersistenceUtilities setConsentState:state forMpid:[MPPersistenceUtilities mpId]];
    MParticle.sharedInstance.identity.currentUser.consentState = state;
    
    isDisabled = [[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter];
    XCTAssertFalse(isDisabled);
    
    filter.shouldIncludeOnMatch = NO;
    isDisabled = [[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter];
    XCTAssertTrue(isDisabled);
}

- (void)testIsDisabledByConsentKitFilterCCPA {
    MPConsentKitFilter *filter = [[MPConsentKitFilter alloc] init];
    
    filter.shouldIncludeOnMatch = YES;
    
    MPConsentKitFilterItem *item = [[MPConsentKitFilterItem alloc] init];
    item.consented = YES;
    item.javascriptHash = -575335347;
    
    NSMutableArray<MPConsentKitFilterItem *> *filterItems = [NSMutableArray array];
    [filterItems addObject:item];
    
    filter.filterItems = [filterItems copy];
    
    MPConsentState *state = [[MPConsentState alloc] init];
        
    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    
    ccpaConsent.consented = YES;
    ccpaConsent.document = @"foo-document-1";
    
    NSDate *date = [NSDate date];
    ccpaConsent.timestamp = date;
    
    ccpaConsent.location = @"foo-location-1";
    ccpaConsent.hardwareId = @"foo-hardware-id-1";
        
    [state setCCPAConsentState: [ccpaConsent copy]];
    
    [MPPersistenceUtilities setConsentState:state forMpid:[MPPersistenceUtilities mpId]];
    MParticle.sharedInstance.identity.currentUser.consentState = state;
    
    BOOL isDisabled = [[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter];
    XCTAssertFalse(isDisabled);
    
    filter.shouldIncludeOnMatch = NO;
    isDisabled = [[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter];
    XCTAssertTrue(isDisabled);
}

- (void)testIsDisabledByConsentKitFilterUsesDeviceConsent {
    MPConsentKitFilter *filter = [[MPConsentKitFilter alloc] init];
    filter.shouldIncludeOnMatch = YES;

    MPConsentKitFilterItem *item = [[MPConsentKitFilterItem alloc] init];
    item.consented = YES;
    item.javascriptHash = -1729075708;
    filter.filterItems = @[item];

    // User-level consent does NOT match the filter (not consented) -> kit disabled.
    MPConsentState *userState = [[MPConsentState alloc] init];
    MPGDPRConsent *userConsent = [[MPGDPRConsent alloc] init];
    userConsent.consented = NO;
    userConsent.document = @"user-document";
    [userState addGDPRConsentState:userConsent purpose:@"Processing"];

    [MPPersistenceUtilities setConsentState:userState forMpid:[MPPersistenceUtilities mpId]];
    MParticle.sharedInstance.identity.currentUser.consentState = userState;

    XCTAssertTrue([[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter]);

    // Device-level consent matches the filter (consented) -> supersedes user, kit enabled.
    MPConsentState *deviceState = [[MPConsentState alloc] init];
    MPGDPRConsent *deviceConsent = [[MPGDPRConsent alloc] init];
    deviceConsent.consented = YES;
    deviceConsent.document = @"device-document";
    [deviceState addGDPRConsentState:deviceConsent purpose:@"Processing"];
    [MParticle sharedInstance].deviceConsentState = deviceState;

    XCTAssertFalse([[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter]);

    // Clearing device consent reverts to user-level behavior.
    [MParticle sharedInstance].deviceConsentState = nil;
    XCTAssertTrue([[MParticle sharedInstance].kitContainer_PRIVATE isDisabledByConsentKitFilter:filter]);
}

- (void)testInitializeKitsWhenNilSupportedKits {
    MPKitContainer_PRIVATE *kitContainer = [[MPKitContainer_PRIVATE alloc] init];
    id mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    [[[mockAdapter stub] andReturn:nil] supportedKits];
    [kitContainer initializeKits];
    XCTAssertTrue(kitContainer.kitsInitialized);
}

- (void)testInitializeKitsWhenEmptySupportedKits {
    MPKitContainer_PRIVATE *kitContainer = [[MPKitContainer_PRIVATE alloc] init];
    id mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    [[[mockAdapter stub] andReturn:@[]] supportedKits];
    [kitContainer initializeKits];
    XCTAssertTrue(kitContainer.kitsInitialized);
}

- (void)testInitializeKitsWhenNonemptySupportedKits {
    MPKitContainer_PRIVATE *kitContainer = [[MPKitContainer_PRIVATE alloc] init];
    id mockAdapter = OCMPartialMock(kitContainer.executionAdapter);
    [[[mockAdapter stub] andReturn:@[@123]] supportedKits];
    [kitContainer initializeKits];
    XCTAssertFalse(kitContainer.kitsInitialized);
}

- (void)testConfigureKitsKeepsAnExistingConfigurationWhenAnEntryCannotBeParsed {
    NSDictionary *usable = @{@"id": @42, @"as": @{@"secretKey": @"MySecretKey"}};
    [kitContainer configureKits:nil];
    [kitContainer configureKits:@[usable]];
    XCTAssertNotNil(kitContainer.kitConfigurations[@42], @"Precondition: kit 42 is configured");
    XCTAssertEqual([kitContainer activeKitsRegistry].count, 1, @"Precondition: kit 42 is running");

    // A supported, numerically identified entry whose contents are not JSON-representable. The
    // parser rejects it by returning nil rather than raising, so the id check that guards
    // initializeKits has to guard this loop too - storing nil here removes the live configuration.
    NSDictionary *unparseable = @{@"id": @42, @"when": [NSDate date]};
    XCTAssertNil([[MPKitConfiguration alloc] initWithDictionary:unparseable],
                 @"Precondition: this entry parses to nil without raising");

    [kitContainer configureKits:@[unparseable]];

    XCTAssertNotNil(kitContainer.kitConfigurations[@42],
                    @"An entry that cannot be parsed must not evict the configuration it would have replaced");
    // Keeping the stored configuration is only half of it. The server did name this kit, so it is
    // not one of the absent kits that the end of configureKits tears down.
    XCTAssertEqual([kitContainer activeKitsRegistry].count, 1,
                   @"An entry that cannot be parsed must not deactivate the kit it names");
    XCTAssertEqualObjects([kitContainer activeKitsRegistry].firstObject.code, @42);
}

- (void)testConfigureKitsToleratesAWrongTypedIdWhileAKitIsRunning {
    [kitContainer configureKits:nil];
    [kitContainer configureKits:@[@{@"id": @42, @"as": @{@"secretKey": @"MySecretKey"}}]];
    XCTAssertEqual([kitContainer activeKitsRegistry].count, 1, @"Precondition: kit 42 is running");

    // Every entry is compared against the running kits so they are not torn down, and a malformed
    // entry can carry an id of any type. The comparison is only reached when something is running,
    // which is why this needs a configured kit first.
    NSArray *stringIdentified = @[@{@"id": @"42", @"as": @{}}];
    XCTAssertNoThrow([kitContainer configureKits:stringIdentified]);

    // The entry names no numeric kit, so kit 42 is absent from these instructions and stops.
    XCTAssertEqual([kitContainer activeKitsRegistry].count, 0);
}

- (void)testLaunchConfigurationToleratesANonObjectEntry {
    // configureKits publishes the array to originalConfig before it skips anything, and
    // launchConfigurationForKitCode: subscripts every element of that array by key.
    [kitContainer configureKits:nil];
    [kitContainer configureKits:@[@"not-an-object", @{@"id": @42, @"as": @{@"secretKey": @"MySecretKey"}}]];

    XCTAssertNoThrow([kitContainer launchConfigurationForKitCode:@42]);
    XCTAssertEqualObjects([kitContainer launchConfigurationForKitCode:@42][@"id"], @42);
}

- (void)testInitializeKitsSkipsUnusableCachedConfigurations {
    // The cached eks array is replayed on the message queue at every start, before any refresh can
    // replace it, so an entry the parser rejects has to be skipped. Keying kitConfigurations by a
    // nil integrationId would raise here and make the crash recur at every launch.
    NSArray *kitConfigs = @[
        @"not-an-object",
        @{@"as": @{@"appId": @"entry carrying no id"}}
    ];
    NSDictionary *configuration = @{kMPRemoteConfigKitsKey: kitConfigs,
                                    kMPRemoteConfigRampKey: @100,
                                    kMPRemoteConfigSessionTimeoutKey: @112};
    [MPUserDefaultsConnector.userDefaults setConfiguration:configuration
                                                      eTag:@"unusable-kit-entries"
                                          requestTimestamp:[[NSDate date] timeIntervalSince1970]
                                                currentAge:0
                                                    maxAge:nil];

    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    id mockAdapter = OCMPartialMock(localKitContainer.executionAdapter);
    [[[mockAdapter stub] andReturn:@[@42]] supportedKits];

    XCTAssertNoThrow([localKitContainer initializeKits]);
    XCTAssertEqual(localKitContainer.kitConfigurations.count, 0);

    // The configuration above is persisted, so leaving it in place would hand the poisoned eks
    // array to every later test in this process.
    [MPUserDefaultsConnector.userDefaults deleteConfiguration];
}

// message_type is remote configuration indexing a fixed-length array, and both entry points parse
// the same server payload. A value the array cannot hold has to be dropped rather than sizing the
// index, on whichever path the configuration happens to arrive by.
- (NSDictionary *)kitConfigurationSpanningTheMessageTypeRange {
    return @{
        @"id": @42,
        @"as": @{@"secretKey": @"MySecretKey"},
        @"pr": @[
            @{@"id": @1, @"action": @{@"projected_event_name": @"Kept"}, @"matches": @[@{@"message_type": @(MPMessageTypeEvent)}]},
            @{@"id": @2, @"action": @{@"projected_event_name": @"Media"}, @"matches": @[@{@"message_type": @20}]},
            @{@"id": @3, @"action": @{@"projected_event_name": @"Over"}, @"matches": @[@{@"message_type": @21}]},
            @{@"id": @4, @"action": @{@"projected_event_name": @"Way over"}, @"matches": @[@{@"message_type": @100}]},
            @{@"id": @5, @"action": @{@"projected_event_name": @"Negative"}, @"matches": @[@{@"message_type": @"-1"}]},
        ]
    };
}

- (void)assertMessageTypeRangeIsRespectedFor:(MPKitContainer_PRIVATE *)container {
    MPKitConfiguration *kitConfiguration = container.kitConfigurations[@42];
    XCTAssertNotNil(kitConfiguration, @"The kit must still be configured");
    XCTAssertTrue([kitConfiguration.configuredMessageTypeProjections[MPMessageTypeEvent] boolValue],
                  @"The in-range projection must still be applied");
    XCTAssertTrue([kitConfiguration.configuredMessageTypeProjections[20] boolValue],
                  @"Media occupies the slot one past the nominal length and is still valid");
    XCTAssertEqual(kitConfiguration.configuredMessageTypeProjections.count, (NSUInteger)21,
                   @"Nothing beyond media may size the array");
    XCTAssertEqual(kitConfiguration.defaultProjections.count,
                   kitConfiguration.configuredMessageTypeProjections.count,
                   @"The forwarding path indexes one array after measuring the other");
    XCTAssertEqual(kitConfiguration.projections.count, 2, @"Only the two usable projections survive");
}

- (void)testOutOfRangeMessageTypesAreDroppedOnTheConfigureKitsPath {
    [kitContainer configureKits:nil];
    XCTAssertNoThrow([kitContainer configureKits:@[[self kitConfigurationSpanningTheMessageTypeRange]]]);
    [self assertMessageTypeRangeIsRespectedFor:kitContainer];
}

- (void)testOutOfRangeMessageTypesAreDroppedOnTheInitializeKitsPath {
    NSDictionary *configuration = @{kMPRemoteConfigKitsKey: @[[self kitConfigurationSpanningTheMessageTypeRange]],
                                    kMPRemoteConfigRampKey: @100,
                                    kMPRemoteConfigSessionTimeoutKey: @112};
    [MPUserDefaultsConnector.userDefaults setConfiguration:configuration
                                                      eTag:@"message-type-range"
                                          requestTimestamp:[[NSDate date] timeIntervalSince1970]
                                                currentAge:0
                                                    maxAge:nil];

    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    id mockAdapter = OCMPartialMock(localKitContainer.executionAdapter);
    [[[mockAdapter stub] andReturn:@[@42]] supportedKits];

    XCTAssertNoThrow([localKitContainer initializeKits]);
    [self assertMessageTypeRangeIsRespectedFor:localKitContainer];

    [MPUserDefaultsConnector.userDefaults deleteConfiguration];
}

// Parsing a kit configuration logs through the SDK's logger, so the app's log level and custom
// logger apply on both paths that build one from server configuration.
- (BOOL)SDKLoggerReceivesOutOfRangeProjectionWhilePerforming:(void (^)(void))work {
    MParticle *mParticle = [MParticle sharedInstance];
    MPILogLevel previousLogLevel = mParticle.logLevel;
    void (^previousCustomLogger)(NSString *) = [mParticle.customLogger copy];
    __block BOOL logged = NO;
    mParticle.logLevel = MPILogLevelError;
    mParticle.customLogger = ^(NSString *message) {
        if ([message isEqualToString:@"mParticle -> Ignoring projection with out-of-range message type: 100"]) {
            logged = YES;
        }
    };

    work();

    mParticle.customLogger = previousCustomLogger;
    mParticle.logLevel = previousLogLevel;
    return logged;
}

- (void)testConfigureKitsParsesWithTheSDKLogger {
    [kitContainer configureKits:nil];

    XCTAssertTrue([self SDKLoggerReceivesOutOfRangeProjectionWhilePerforming:^{
        [self->kitContainer configureKits:@[[self kitConfigurationSpanningTheMessageTypeRange]]];
    }]);
}

- (void)testInitializeKitsParsesWithTheSDKLogger {
    NSDictionary *configuration = @{kMPRemoteConfigKitsKey: @[[self kitConfigurationSpanningTheMessageTypeRange]],
                                    kMPRemoteConfigRampKey: @100,
                                    kMPRemoteConfigSessionTimeoutKey: @112};
    [MPUserDefaultsConnector.userDefaults setConfiguration:configuration
                                                      eTag:@"sdk-logger"
                                          requestTimestamp:[[NSDate date] timeIntervalSince1970]
                                                currentAge:0
                                                    maxAge:nil];
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    id mockAdapter = OCMPartialMock(localKitContainer.executionAdapter);
    [[[mockAdapter stub] andReturn:@[@42]] supportedKits];

    XCTAssertTrue([self SDKLoggerReceivesOutOfRangeProjectionWhilePerforming:^{
        [localKitContainer initializeKits];
    }]);

    [MPUserDefaultsConnector.userDefaults deleteConfiguration];
}

- (void)testConfigureKitsAppliesTheKitIdentityFilterToTheForwardedIdentities {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    NSArray *userIdentities = @[@{@"n":@(MPUserIdentityEmail),
                                  @"i":@"example",
                                  @"dfs":MPCurrentEpochInMilliseconds,
                                  @"f":@NO},
                                @{@"n":@(MPUserIdentityCustomerId),
                                  @"i":@"12345",
                                  @"dfs":MPCurrentEpochInMilliseconds,
                                  @"f":@NO},
                                @{@"n":@(MPIdentityIOSAdvertiserId),
                                  @"i":@"00000000-0000-0000-0000-000000000001",
                                  @"dfs":MPCurrentEpochInMilliseconds,
                                  @"f":@NO}];
    userDefaults[kMPUserIdentityArrayKey] = userIdentities;

    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"IdentityRecordingTest" className:@"MPIdentityRecordingTestKit"];
    self.identityTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];

    NSString *emailType = [[NSString alloc] initWithFormat:@"%lu", (unsigned long)MPUserIdentityEmail];
    NSArray *blockingEmail = @[@{@"id":@123459,
                                 @"as":@{@"appId":@"MyAppId"},
                                 @"hs":@{@"uid":@{emailType:@0}}}];
    [kitContainer configureKits:nil];
    [kitContainer configureKits:blockingEmail];

    MPIdentityRecordingTestKit *kit = (MPIdentityRecordingTestKit *)registration.wrapperInstance;
    XCTAssertNotNil(kit, @"The kit should have been started by the configuration.");
    XCTAssertEqualObjects(kit.receivedIdentities[@(MPUserIdentityCustomerId)], @"12345", @"An unfiltered identity should still reach the kit.");
    XCTAssertNil(kit.receivedIdentities[@(MPUserIdentityEmail)], @"A kit whose configuration blocks an identity type should not receive it when configured.");
    XCTAssertNil(kit.receivedIdentities[@(MPIdentityIOSAdvertiserId)], @"A device identity does not reach a kit through any later path and should not reach it here.");

    // The same running kit, reconfigured without the filter: the email now arrives, the device identity still does not.
    kit.receivedIdentities = nil;
    NSArray *allowingEmail = @[@{@"id":@123459,
                                 @"as":@{@"appId":@"MyAppId"}}];
    [kitContainer configureKits:allowingEmail];

    XCTAssertEqual(registration.wrapperInstance, kit, @"The reconfiguration should keep the running instance.");
    XCTAssertEqualObjects(kit.receivedIdentities[@(MPUserIdentityEmail)], @"example");
    XCTAssertEqualObjects(kit.receivedIdentities[@(MPUserIdentityCustomerId)], @"12345");
    XCTAssertNil(kit.receivedIdentities[@(MPIdentityIOSAdvertiserId)]);

    [userDefaults removeMPObjectForKey:kMPUserIdentityArrayKey];
}

- (MPKitRegister *)registerIdentityRecordingKitWithStoredIdentity {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    userDefaults[kMPUserIdentityArrayKey] = @[@{@"n":@(MPUserIdentityCustomerId),
                                                @"i":@"12345",
                                                @"dfs":MPCurrentEpochInMilliseconds,
                                                @"f":@NO}];
    userDefaults[kMPUserAttributeKey] = @{@"Dinosaur":@"T-Rex"};
    [userDefaults removeMPObjectForKey:kMPSynchedUserAttributesKey];

    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"IdentityRecordingTest" className:@"MPIdentityRecordingTestKit"];
    self.identityTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    return registration;
}

- (void)removeStoredIdentityAndAttributes {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    [userDefaults removeMPObjectForKey:kMPUserIdentityArrayKey];
    [userDefaults removeMPObjectForKey:kMPUserAttributeKey];
    [userDefaults removeMPObjectForKey:kMPSynchedUserAttributesKey];
}

- (void)testConfigureKitsSendsNoStoredUserDataToAKitThatExcludesTheAnonymousUser {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    BOOL wasLoggedIn = currentUser.isLoggedIn;
    currentUser.isLoggedIn = NO;
    MPKitRegister *registration = [self registerIdentityRecordingKitWithStoredIdentity];

    NSArray *includingAnonymous = @[@{@"id":@123459,
                                      @"as":@{@"appId":@"MyAppId"}}];
    NSArray *excludingAnonymous = @[@{@"id":@123459,
                                      @"as":@{@"appId":@"MyAppId"},
                                      @"eau":@true}];
    [kitContainer configureKits:nil];
    [kitContainer configureKits:includingAnonymous];

    MPIdentityRecordingTestKit *kit = (MPIdentityRecordingTestKit *)registration.wrapperInstance;
    XCTAssertNotNil(kit, @"Precondition: the kit holds an instance");
    kit.receivedIdentities = nil;
    kit.userAttributes = nil;
    [MPUserDefaultsConnector.userDefaults removeMPObjectForKey:kMPSynchedUserAttributesKey];

    [kitContainer configureKits:excludingAnonymous];

    XCTAssertEqual(registration.wrapperInstance, kit, @"Precondition: the running instance is kept");
    XCTAssertNil(kit.receivedIdentities, @"A kit that excludes anonymous users must not receive the anonymous user's identities.");
    XCTAssertNil(kit.userAttributes, @"The kit must not receive the anonymous user's attributes.");
    XCTAssertFalse([MPUserDefaultsConnector.userDefaults[kMPSynchedUserAttributesKey] containsObject:@123459],
                   @"The attributes were not sent, so they must not be marked as sent.");

    // Once the user is logged in the gate opens, and the next pass sends what was held back.
    currentUser.isLoggedIn = YES;
    [kitContainer configureKits:excludingAnonymous];

    XCTAssertEqualObjects(kit.receivedIdentities[@(MPUserIdentityCustomerId)], @"12345");
    XCTAssertEqualObjects(kit.userAttributes, (@{@"Dinosaur":@"T-Rex"}));
    XCTAssertTrue([MPUserDefaultsConnector.userDefaults[kMPSynchedUserAttributesKey] containsObject:@123459]);

    currentUser.isLoggedIn = wasLoggedIn;
    [self removeStoredIdentityAndAttributes];
}

- (void)testConfigureKitsSendsNoStoredUserDataToAKitItDisablesInTheSamePass {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    BOOL wasLoggedIn = currentUser.isLoggedIn;
    currentUser.isLoggedIn = YES;
    MPKitRegister *registration = [self registerIdentityRecordingKitWithStoredIdentity];

    NSArray *configuration = @[@{@"id":@123459,
                                 @"as":@{@"appId":@"MyAppId"}}];
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configuration];

    MPIdentityRecordingTestKit *kit = (MPIdentityRecordingTestKit *)registration.wrapperInstance;
    XCTAssertEqualObjects(kit.receivedIdentities[@(MPUserIdentityCustomerId)], @"12345", @"Precondition: an enabled kit receives the identity");

    kit.receivedIdentities = nil;
    kitContainer.disabledKits = @[@123459];
    [kitContainer configureKits:configuration];

    XCTAssertNil(registration.wrapperInstance, @"Precondition: the pass detaches the disabled kit");
    XCTAssertNil(kit.receivedIdentities, @"A kit detached as disabled must not receive identities in the same pass.");

    kitContainer.disabledKits = nil;
    currentUser.isLoggedIn = wasLoggedIn;
    [self removeStoredIdentityAndAttributes];
}

- (void)testConfigureKitsTearsDownAGatedKitTheServerNoLongerNames {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    BOOL wasLoggedIn = currentUser.isLoggedIn;
    currentUser.isLoggedIn = NO;
    MPKitRegister *registration = [self registerIdentityRecordingKitWithStoredIdentity];

    [kitContainer configureKits:nil];
    [kitContainer configureKits:@[@{@"id":@42, @"as":@{@"appId":@"MyAppId"}},
                                  @{@"id":@123459, @"as":@{@"appId":@"MyAppId"}}]];
    [kitContainer configureKits:@[@{@"id":@42, @"as":@{@"appId":@"MyAppId"}},
                                  @{@"id":@123459, @"as":@{@"appId":@"MyAppId"}, @"eau":@true}]];

    XCTAssertNotNil(registration.wrapperInstance, @"Precondition: the gated kit holds an instance");
    XCTAssertFalse([[[kitContainer activeKitsRegistry] valueForKey:@"code"] containsObject:@123459],
                   @"Precondition: the kit is gated for the anonymous user");

    // The server stops naming the kit while it is gated.
    [kitContainer configureKits:@[@{@"id":@42, @"as":@{@"appId":@"MyAppId"}}]];

    XCTAssertNil(registration.wrapperInstance, @"A kit the server no longer names must be torn down even while it is gated.");

    // Logging in opens the anonymous-user gate, and the removed kit must not come back.
    currentUser.isLoggedIn = YES;
    XCTAssertFalse([[[kitContainer activeKitsRegistry] valueForKey:@"code"] containsObject:@123459],
                   @"A removed kit must not resume receiving data once its gate opens.");

    currentUser.isLoggedIn = wasLoggedIn;
    [self removeStoredIdentityAndAttributes];
}

#if TARGET_OS_IOS == 1
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
- (void)testAttemptToLogEventToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"test_string" type:MPEventTypeOther];
    event.customAttributes = @{@"plan":@"premium"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forEvent:event selector:@selector(logEvent:)];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] logBaseEvent:OCMOCK_ANY];
    // MPKitAppsFlyerTest supports logBaseEvent: so only it should be called on the kit
    [(id <MPKitProtocol>)[kitWrapperMock reject] logEvent:OCMOCK_ANY];


    [localKitContainer attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:@selector(logEvent:) parameters:nil messageType:MPMessageTypeEvent userInfo:[[NSDictionary alloc] init]];
    
    [kitWrapperMock verifyWithDelay:5.0];
}
#pragma clang diagnostic pop

- (void)testAttemptToLogBaseEventToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"test_string" type:MPEventTypeOther];
    event.customAttributes = @{@"plan":@"premium"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forEvent:event selector:@selector(logBaseEvent:)];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] logBaseEvent:OCMOCK_ANY];
    
    [localKitContainer attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:@selector(logBaseEvent:) parameters:nil messageType:MPMessageTypeEvent userInfo:[[NSDictionary alloc] init]];
    
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testAttemptToLogBaseEventMediaTypeToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"test_string" type:MPEventTypeMedia];
    event.customAttributes = @{@"plan":@"premium"};
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forEvent:event selector:@selector(logBaseEvent:)];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] logBaseEvent:OCMOCK_ANY];
    
    [localKitContainer attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:@selector(logBaseEvent:) parameters:nil messageType:MPMessageTypeEvent userInfo:[[NSDictionary alloc] init]];
    
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testAttemptToSetOptOutToKitTrue {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forEvent:nil selector:@selector(setOptOut:)];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] setOptOut:YES];
    
    MPForwardQueueParameters *optOutParameters = [[MPForwardQueueParameters alloc] init];
    [optOutParameters addParameter:@(1)];
    
    [localKitContainer attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:@selector(setOptOut:) parameters:optOutParameters messageType:MPMessageTypeOptOut userInfo:@{@"state":@(1)}];
    
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testAttemptToSetOptOutToKitFalse {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forEvent:nil selector:@selector(setOptOut:)];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] setOptOut:FALSE];
    
    MPForwardQueueParameters *optOutParameters = [[MPForwardQueueParameters alloc] init];
    NSNumber *optOutStatus = @(0);
    [optOutParameters addParameter:optOutStatus];
    
    [localKitContainer attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:@selector(setOptOut:) parameters:optOutParameters messageType:MPMessageTypeOptOut userInfo:@{@"state":optOutStatus}];
    
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testAttemptToSetWrapperSdkPreservesScalarValue {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"Rokt" className:@"MPKitRokt"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forEvent:nil selector:@selector(setWrapperSdk:version:)];
    NSString *version = @"2.4.1";
    __block MPWrapperSdk receivedWrapperSdk = MPWrapperSdkNone;

    id wrapperRecorder = [[kitWrapperMock expect] ignoringNonObjectArgs];
    id<MPKitProtocol> wrapperExpectation = [wrapperRecorder andDo:^(NSInvocation *invocation) {
        [invocation getArgument:&receivedWrapperSdk atIndex:2];
    }];
    [wrapperExpectation setWrapperSdk:MPWrapperSdkNone version:version];

    MPForwardQueueParameters *parameters = [[MPForwardQueueParameters alloc]
        initWithParameters:@[@(MPWrapperSdkXamarin), version]];
    [localKitContainer attemptToLogEventToKit:kitRegisterMock
                                    kitFilter:kitFilter
                                     selector:@selector(setWrapperSdk:version:)
                                   parameters:parameters
                                  messageType:MPMessageTypeUnknown
                                     userInfo:nil];

    [kitWrapperMock verifyWithDelay:5.0];
    XCTAssertEqual(receivedWrapperSdk, MPWrapperSdkXamarin);
}

- (void)testAttemptToLogEventContainsKitExceptions {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"Throwing Kit" className:@"ThrowingKit"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    XCTestExpectation *invoked = [self expectationWithDescription:@"Kit method invoked"];

    id<MPKitProtocol> exceptionStub = [[kitWrapperMock stub] andDo:^(NSInvocation *invocation) {
        [invoked fulfill];
        @throw [NSException exceptionWithName:@"KitException" reason:@"Test exception" userInfo:nil];
    }];
    [exceptionStub beginSession];

    [localKitContainer attemptToLogEventToKit:kitRegisterMock
                                    kitFilter:nil
                                     selector:@selector(beginSession)
                                   parameters:nil
                                  messageType:MPMessageTypeUnknown
                                     userInfo:nil];

    [self waitForExpectations:@[invoked] timeout:5.0];
}

- (void)testAttemptToLegacyOpenURLToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    SEL selector = @selector(openURL:sourceApplication:annotation:);
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forBaseEvent:nil forSelector:selector];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] openURL:OCMOCK_ANY sourceApplication:OCMOCK_ANY annotation:OCMOCK_ANY];
    
    NSArray *parameters = @[
                            [NSURL URLWithString:@"https://www.example.com"],
                            @"test-source-application-1",
                            @{@"test-annotation-key-1":@"test-annotation-value-1"}
                            ];
    MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] initWithParameters:parameters];
    [localKitContainer attemptToLogEventToKit:kitRegisterMock kitFilter:kitFilter selector:selector parameters:queueParameters messageType:MPMessageTypeUnknown userInfo:nil];
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testAttemptToOpenURLToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    SEL selector = @selector(openURL:options:);
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forBaseEvent:nil forSelector:selector];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] openURL:OCMOCK_ANY options:OCMOCK_ANY];
    
    MPForwardQueueParameters *queueParameters = nil;
    NSArray *parameters = @[
                            [NSURL URLWithString:@"https://www.example.com"],
                            @{
                                UIApplicationOpenURLOptionsSourceApplicationKey:@"test-source-application-1",
                                UIApplicationOpenURLOptionsAnnotationKey:@{@"test-annotation-key-1": @"test-annotation-value-1"}
                                }
                            ];
    queueParameters = [[MPForwardQueueParameters alloc] initWithParameters:parameters];
    
    [localKitContainer attemptToLogEventToKit:kitRegisterMock kitFilter:kitFilter selector:selector parameters:queueParameters messageType:MPMessageTypeUnknown userInfo:nil];
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testAttemptToContinueUserActivityToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    SEL selector = @selector(continueUserActivity:restorationHandler:);
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    MPKitFilter *kitFilter = [kitContainer filter:kitRegisterMock forBaseEvent:nil forSelector:selector];
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] continueUserActivity:OCMOCK_ANY restorationHandler:OCMOCK_ANY];
    
    NSUserActivity *userActivity = [[NSUserActivity alloc] initWithActivityType:@"test-activity-type-1"];
    userActivity.webpageURL = [NSURL URLWithString:@"https://www.example.com"];
    void(^restorationHandler)(NSArray * restorableObjects) = ^(NSArray * restorableObjects) {
        
    };
    NSArray *parameters = @[
                            userActivity,
                            restorationHandler
                            ];
    MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] initWithParameters:parameters];
    [localKitContainer attemptToLogEventToKit:kitRegisterMock kitFilter:kitFilter selector:selector parameters:queueParameters messageType:MPMessageTypeUnknown userInfo:nil];
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testAttemptToSurveyToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
    NSDictionary *userAttributes = @{@"membership":@"gold"};
    [queueParameters addParameter:userAttributes];
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] surveyURLWithUserAttributes:userAttributes];
    
    [localKitContainer attemptToLogEventToKit:kitRegister kitFilter:nil selector:@selector(surveyURLWithUserAttributes:) parameters:queueParameters messageType:MPMessageTypeUnknown userInfo:[[NSDictionary alloc] init]];
    
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testKitDispatchTargetMatchesSupportedSelectorsAndTypeEncodings {
    NSArray<NSString *> *expectedSelectors = @[
        @"beginSession",
        @"beginTimedEvent:",
        @"clearSession",
        @"close",
        @"continueUserActivity:restorationHandler:",
        @"didUpdateUserActivity:",
        @"endSession",
        @"endTimedEvent:",
        @"events:onEvent:",
        @"failedToRegisterForUserNotifications:",
        @"globalEvents:",
        @"handleActionWithIdentifier:forRemoteNotification:",
        @"handleActionWithIdentifier:forRemoteNotification:withResponseInfo:",
        @"leaveBreadcrumb:",
        @"logBaseEvent:",
        @"logCommerceEvent:",
        @"logError:eventInfo:",
        @"logEvent:",
        @"logException:",
        @"logLTVIncrease:event:",
        @"logScreen:",
        @"openURL:options:",
        @"openURL:sourceApplication:annotation:",
        @"purchaseFinalized:catalogItemId:success:",
        @"receivedUserNotification:",
        @"registerPaymentExtension:",
        @"selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:",
        @"selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:",
        @"setATTStatus:withATTStatusTimestampMillis:",
        @"setDeviceToken:",
        @"setOptOut:",
        @"setSession:",
        @"setSessionId:",
        @"setWrapperSdk:version:",
        @"shouldDelayMParticleUpload",
        @"surveyURLWithUserAttributes:"
    ];
    NSDictionary<NSString *, NSString *> *dispatchMethods = MPOptionalMethodTypes(@protocol(MPKitDispatchTarget));
    NSDictionary<NSString *, NSString *> *kitMethods = MPOptionalMethodTypes(@protocol(MPKitProtocol));
    NSSet<NSString *> *expectedSelectorSet = [NSSet setWithArray:expectedSelectors];
    NSSet<NSString *> *dispatchSelectorSet = [NSSet setWithArray:dispatchMethods.allKeys];

    XCTAssertEqualObjects(dispatchSelectorSet, expectedSelectorSet);

    for (NSString *selectorName in expectedSelectors) {
        XCTAssertNotNil(kitMethods[selectorName], @"%@ is missing from MPKitProtocol", selectorName);
        XCTAssertEqualObjects(dispatchMethods[selectorName], kitMethods[selectorName],
                              @"%@ has mismatched type encodings", selectorName);
    }
}

- (void)testAttemptToShouldDelayEventToKit {
    MPKitContainer_PRIVATE *localKitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"AppsFlyer" className:@"MPKitAppsFlyerTest"];
    id kitWrapperMock = OCMProtocolMock(@protocol(MPKitProtocol));
    id kitRegisterMock = OCMPartialMock(kitRegister);
    OCMStub([kitRegisterMock wrapperInstance]).andReturn(kitWrapperMock);
    
    [(id <MPKitProtocol>)[kitWrapperMock expect] shouldDelayMParticleUpload];
    
    [localKitContainer attemptToLogEventToKit:kitRegister kitFilter:nil selector:@selector(shouldDelayMParticleUpload) parameters:nil messageType:MPMessageTypeUnknown userInfo:[[NSDictionary alloc] init]];
    
    [kitWrapperMock verifyWithDelay:5.0];
}

- (void)testRegisterSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKit = [[MPKitTestClassSideloaded alloc] init];
    id sideloadedKitMock = OCMPartialMock(sideloadedKit);
    [(id <MPKitProtocol>)[sideloadedKitMock expect] didFinishLaunchingWithConfiguration:OCMOCK_ANY];
    
    kitContainer.sideloadedKits = @[[[MPSideloadedKit alloc] initWithKitInstance:sideloadedKit]];
    [kitContainer initializeKits];
    
    [sideloadedKitMock verifyWithDelay:5.0];
}

- (void)testServerConfigurationCannotAddressASideloadedKit {
    MPKitTestClassSideloaded *sideloadedKit = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloaded = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKit];
    [sideloaded addEventTypeFilterWithEventType:MPEventTypeClick];
    kitContainer.sideloadedKits = @[sideloaded];
    [kitContainer initializeKits];

    NSNumber *sideloadedCode = sideloadedKit.sideloadedKitCode;
    MPKitConfiguration *localConfiguration = kitContainer.kitConfigurations[sideloadedCode];
    XCTAssertNotNil(localConfiguration);
    XCTAssertEqualObjects(localConfiguration.filters, [sideloaded getKitFilters]);

    // A server entry under the sideloaded code, with its own settings and no filters: the code is
    // predictable, so the entry must not replace the developer's local configuration.
    NSArray *configurations = @[@{@"id":sideloadedCode, @"as":@{@"injected":@"1"}, @"hs":@{}}];
    [kitContainer configureKits:configurations];

    MPKitConfiguration *configuration = kitContainer.kitConfigurations[sideloadedCode];
    XCTAssertEqual(configuration, localConfiguration);
    XCTAssertEqualObjects(configuration.filters, [sideloaded getKitFilters]);
    XCTAssertNil(configuration.configuration[@"injected"]);

    // The predicate names this test's instance, not any register that an earlier test left behind.
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@ AND wrapperInstance == %@", sideloadedCode, sideloadedKit];
    XCTAssertEqual([[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] count], (NSUInteger)1);
}

- (void)testSameMpidLoginReplayKeepsSideloadedKitStartedAfterServerConfiguration {
    MParticle *sdk = [MParticle sharedInstance];
    MPIdentityApi *identity = sdk.identity;
    MParticleUser *previousUser = identity.currentUser;
    NSNumber *previousMpid = [MPPersistenceUtilities mpId];
    BOOL previousOptOut = sdk.stateMachine.optOut;
    NSNumber *mpid = @10043;
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    id previousLastIdentifiedDate = [userDefaults mpObjectForKey:kMPLastIdentifiedDate userId:mpid];
    [self addTeardownBlock:^{
        [self->kitContainer removeAllSideloadedKits];
        identity.currentUser = previousUser;
        [MPPersistenceUtilities setMpid:previousMpid];
        sdk.stateMachine.optOut = previousOptOut;
        [userDefaults setMPObject:previousLastIdentifiedDate forKey:kMPLastIdentifiedDate userId:mpid];
    }];
    [MPPersistenceUtilities setMpid:mpid];
    MParticleUser *anonymousUser = [[MParticleUser alloc] init];
    [anonymousUser setUserId:mpid];
    identity.currentUser = anonymousUser;
    sdk.stateMachine.optOut = NO;

    [kitContainer removeAllSideloadedKits];
    [kitContainer configureKits:@[@{@"id":@42, @"as":@{@"appId":@"MyAppId"}, @"eau":@true}]];
    NSPredicate *serverKitPredicate = [NSPredicate predicateWithFormat:@"code == %@", @42];
    id<MPExtensionKitProtocol> serverRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:serverKitPredicate] anyObject];
    XCTAssertNil(serverRegister.wrapperInstance);

    MPKitTestClassSideloaded *kit = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloaded = [[MPSideloadedKit alloc] initWithKitInstance:kit];
    [sideloaded addEventTypeFilterWithEventType:MPEventTypeClick];
    kitContainer.sideloadedKits = @[sideloaded];
    // Simulate startup reaching local kit initialization after the server config was applied.
    kitContainer.kitsInitialized = NO;
    [kitContainer initializeKits];

    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"wrapperInstance == %@", kit];
    id<MPExtensionKitProtocol> registration = [[[kitContainer activeKitsRegistry] filteredArrayUsingPredicate:predicate] firstObject];
    MPKitConfiguration *localConfiguration = kitContainer.kitConfigurations[kit.sideloadedKitCode];
    MPKitConfiguration *serverConfiguration = kitContainer.kitConfigurations[@42];
    XCTAssertNotNil(registration);
    XCTAssertNotNil(serverConfiguration);
    XCTAssertEqualObjects(localConfiguration.filters, [sideloaded getKitFilters]);

    // Stub only the network so the actual login response drives the configuration replay.
    MPIdentityHTTPSuccessResponse *response = [[MPIdentityHTTPSuccessResponse alloc] init];
    response.mpid = mpid;
    response.isLoggedIn = YES;
    id network = OCMClassMock([MPNetworkCommunication_PRIVATE class]);
    id identityMock = OCMPartialMock(identity);
    OCMStub([identityMock networkCommunication]).andReturn(network);
    OCMStub([(MPNetworkCommunication_PRIVATE *)network login:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        void (^__unsafe_unretained completion)(MPIdentityHTTPBaseSuccessResponse *, NSError *) = nil;
        [invocation getArgument:&completion atIndex:3];
        completion(response, nil);
    });
    XCTestExpectation *loginComplete = [self expectationWithDescription:@"Same-MPID login completed"];
    [identity login:[MPIdentityApiRequest requestWithEmptyUser] completion:^(MPIdentityApiResult *result, NSError *error) {
        XCTAssertNil(error);
        XCTAssertEqualObjects(result.user.userId, mpid);
        XCTAssertTrue(result.user.isLoggedIn);
        [loginComplete fulfill];
    }];
    [self waitForExpectations:@[loginComplete] timeout:DEFAULT_TIMEOUT];
    [identityMock stopMocking];
    [network stopMocking];
    [self waitForKitConfigurationOnMain];

    // Replay rebuilds the server configuration but must not detach or reconfigure the local kit.
    XCTAssertNotNil(kitContainer.kitConfigurations[@42]);
    XCTAssertNotEqual(kitContainer.kitConfigurations[@42], serverConfiguration);
    XCTAssertNotNil(serverRegister.wrapperInstance);
    XCTAssertEqual(registration.wrapperInstance, kit);
    XCTAssertEqual(kitContainer.kitConfigurations[kit.sideloadedKitCode], localConfiguration);
    XCTAssertTrue([[kitContainer activeKitsRegistry] containsObject:registration]);
}

- (void)waitForKitConfigurationOnMain {
    XCTestExpectation *applied = [self expectationWithDescription:@"Kit configuration work on the main queue completed"];
    dispatch_async(dispatch_get_main_queue(), ^{ [applied fulfill]; });
    [self waitForExpectations:@[applied] timeout:DEFAULT_TIMEOUT];
}

- (void)applyKitReplayTestConfiguration:(NSDictionary *)configuration fromServer:(BOOL)fromServer {
    id<MPUserDefaultsConnectorProtocol> connector = (id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init];
    XCTAssertNotNil([[MPResponseConfig alloc] initWithConfiguration:configuration dataReceivedFromServer:fromServer connector:connector]);
    [self waitForKitConfigurationOnMain];
}

- (void)testServerConfigurationWithoutAKitListKeepsRemovedKitInactiveAfterLogin {
    MParticle *sdk = [MParticle sharedInstance];
    MPIdentityApi *identity = sdk.identity;
    MParticleUser *previousUser = identity.currentUser;
    NSNumber *previousMpid = [MPPersistenceUtilities mpId];
    BOOL previousOptOut = sdk.stateMachine.optOut;
    NSNumber *mpid = @10042;
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    id previousLastIdentifiedDate = [userDefaults mpObjectForKey:kMPLastIdentifiedDate userId:mpid];
    [self addTeardownBlock:^{
        [self->kitContainer removeAllSideloadedKits];
        identity.currentUser = previousUser;
        [MPPersistenceUtilities setMpid:previousMpid];
        sdk.stateMachine.optOut = previousOptOut;
        [userDefaults setMPObject:previousLastIdentifiedDate forKey:kMPLastIdentifiedDate userId:mpid];
    }];
    [MPPersistenceUtilities setMpid:mpid];
    MParticleUser *anonymousUser = [[MParticleUser alloc] init];
    [anonymousUser setUserId:mpid];
    identity.currentUser = anonymousUser;
    sdk.stateMachine.optOut = NO;

    [kitContainer removeAllSideloadedKits];
    MPKitTestClassSideloaded *localKit = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloaded = [[MPSideloadedKit alloc] initWithKitInstance:localKit];
    [sideloaded addEventTypeFilterWithEventType:MPEventTypeClick];
    kitContainer.sideloadedKits = @[sideloaded];
    [kitContainer initializeKits];
    MPKitConfiguration *localConfiguration = kitContainer.kitConfigurations[localKit.sideloadedKitCode];
    XCTAssertNotNil(localConfiguration);
    NSPredicate *localKitPredicate = [NSPredicate predicateWithFormat:@"wrapperInstance == %@", localKit];
    id<MPExtensionKitProtocol> localRegister = [[[kitContainer activeKitsRegistry] filteredArrayUsingPredicate:localKitPredicate] firstObject];
    XCTAssertNotNil(localRegister);

    NSArray *serverKits = @[@{@"id": @42, @"as": @{@"appId": @"test-app"}}];
    [self applyKitReplayTestConfiguration:@{kMPMessageTypeKey: @"ac", kMPRemoteConfigKitsKey: serverKits} fromServer:YES];
    NSPredicate *serverKitPredicate = [NSPredicate predicateWithFormat:@"code == %@", @42];
    id<MPExtensionKitProtocol> serverRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:serverKitPredicate] anyObject];
    XCTAssertNotNil(serverRegister.wrapperInstance);
    XCTAssertNotNil([kitContainer launchConfigurationForKitCode:@42]);

    NSDictionary *noKits = @{kMPMessageTypeKey: @"ac"};
    [self applyKitReplayTestConfiguration:noKits fromServer:NO];
    XCTAssertNotNil([kitContainer launchConfigurationForKitCode:@42], @"Restoring other settings is not a server update");

    [self applyKitReplayTestConfiguration:noKits fromServer:YES];
    XCTAssertNil(serverRegister.wrapperInstance);
    XCTAssertNil([kitContainer launchConfigurationForKitCode:@42]);

    MPIdentityHTTPSuccessResponse *response = [[MPIdentityHTTPSuccessResponse alloc] init];
    response.mpid = mpid;
    response.isLoggedIn = YES;
    id network = OCMClassMock([MPNetworkCommunication_PRIVATE class]);
    id identityMock = OCMPartialMock(identity);
    OCMStub([identityMock networkCommunication]).andReturn(network);
    OCMStub([(MPNetworkCommunication_PRIVATE *)network login:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        void (^__unsafe_unretained completion)(MPIdentityHTTPBaseSuccessResponse *, NSError *) = nil;
        [invocation getArgument:&completion atIndex:3];
        completion(response, nil);
    });

    XCTestExpectation *loggedIn = [self expectationWithDescription:@"Same-user login completed"];
    [identity login:[MPIdentityApiRequest requestWithEmptyUser] completion:^(MPIdentityApiResult *result, NSError *error) {
        XCTAssertNil(error);
        XCTAssertEqualObjects(result.user.userId, mpid);
        XCTAssertTrue(result.user.isLoggedIn);
        [loggedIn fulfill];
    }];
    // The login handler queues the replay before it queues the completion, both on main.
    [self waitForExpectations:@[loggedIn] timeout:DEFAULT_TIMEOUT];
    [identityMock stopMocking];
    [network stopMocking];

    XCTAssertNil(serverRegister.wrapperInstance);
    XCTAssertEqual(localRegister.wrapperInstance, localKit);
    XCTAssertTrue([[kitContainer activeKitsRegistry] containsObject:localRegister]);
    XCTAssertEqual(kitContainer.kitConfigurations[localKit.sideloadedKitCode], localConfiguration);
}

- (void)testEmptyServerKitListClearsReplayConfigurationEvenWhileOptedOut {
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    BOOL previousOptOut = stateMachine.optOut;
    [self addTeardownBlock:^{ stateMachine.optOut = previousOptOut; }];
    stateMachine.optOut = NO;
    [kitContainer configureKits:@[@{@"id": @42, @"as": @{@"appId": @"test-app"}}]];
    XCTAssertNotNil([kitContainer launchConfigurationForKitCode:@42]);

    stateMachine.optOut = YES;
    [kitContainer reconfigureKits];
    [self waitForKitConfigurationOnMain];
    XCTAssertNotNil([kitContainer launchConfigurationForKitCode:@42], @"Opt-out alone is not a server clear");

    [self applyKitReplayTestConfiguration:@{kMPMessageTypeKey: @"ac", kMPRemoteConfigKitsKey: @[]} fromServer:YES];
    XCTAssertNil([kitContainer launchConfigurationForKitCode:@42]);
}

- (void)testOptOutConfigArrivalThenOptInRestartsKitsAndForwardsPlacement {
    MParticle *instance = [MParticle sharedInstance];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    BOOL previousOptOut = stateMachine.optOut;
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];

    gCapturedScopedScreenViewIds = [NSMutableArray array];
    gCapturedPlacementIdentifiers = [NSMutableArray array];

    @try {
        stateMachine.optOut = NO;
        [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @"initial"}}]];
        XCTAssertTrue([[kitContainer activeKitsRegistry] containsObject:registration]);

        // Opt out and receive a new server kit config while opted out.
        instance.optOut = YES;
        [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @"updated"}}]];
        XCTAssertFalse([[kitContainer activeKitsRegistry] containsObject:registration]);
        XCTAssertEqualObjects([kitContainer launchConfigurationForKitCode:@123463][@"as"][@"test"], @"updated");

        // No offer request may be forwarded while opted out.
        id containerMock = OCMPartialMock(kitContainer);
        @try {
            SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
            OCMReject([containerMock forwardSDKCall:placementSelector
                                              event:[OCMArg any]
                                         parameters:[OCMArg any]
                                        messageType:MPMessageTypeEvent
                                           userInfo:[OCMArg any]]);
            [instance.rokt selectPlacements:@"while-opted-out" attributes:@{}];
            [self waitForKitConfigurationOnMain];
            OCMVerifyAll(containerMock);
        } @finally {
            [containerMock stopMocking];
        }
        XCTAssertEqualObjects(gCapturedPlacementIdentifiers, @[]);

        // Opt back in and immediately request a placement without waiting for another config fetch.
        XCTestExpectation *placementForwarded = [self expectationWithDescription:@"post opt-in placement reaches restarted kit"];
        gOnScopedPlacementInvoked = ^{
            [placementForwarded fulfill];
        };
        instance.optOut = NO;
        [instance.rokt selectPlacements:@"after-opt-in" attributes:@{}];

        [self waitForExpectations:@[placementForwarded] timeout:5.0];
        [self waitForKitConfigurationOnMain];

        XCTAssertTrue([[kitContainer activeKitsRegistry] containsObject:registration]);
        MPKitTestClass *restartedKit = (MPKitTestClass *)registration.wrapperInstance;
        XCTAssertEqualObjects(restartedKit.configuration[@"test"], @"updated");
        XCTAssertEqualObjects([kitContainer launchConfigurationForKitCode:@123463][@"as"][@"test"], @"updated");
        XCTAssertEqualObjects(gCapturedPlacementIdentifiers, (@[@"after-opt-in"]));
    } @finally {
        gOnScopedPlacementInvoked = nil;
        gCapturedPlacementIdentifiers = nil;
        gCapturedScopedScreenViewIds = nil;
        stateMachine.optOut = previousOptOut;
        [self waitForKitConfigurationOnMain];
    }
}

- (void)testQueuedOptInIsDroppedWhenUserOptsOutBeforeReplay {
    MParticle *instance = [MParticle sharedInstance];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    BOOL previousOptOut = stateMachine.optOut;
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"OptOutReplayTest" className:@"MPOptOutReplayTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];

    @try {
        stateMachine.optOut = NO;
        [kitContainer configureKits:@[@{@"id": @123465, @"as": @{@"test": @"initial"}}]];
        XCTAssertTrue([[kitContainer activeKitsRegistry] containsObject:registration]);

        MPOptOutReplayTestKit *kit = (MPOptOutReplayTestKit *)registration.wrapperInstance;
        XCTAssertNotNil(kit);

        stateMachine.optOut = YES;
        kitContainer.kitsInitialized = NO;

        MPForwardQueueParameters *optInParameters = [[MPForwardQueueParameters alloc] init];
        [optInParameters addParameter:@(NO)];
        [kitContainer forwardSDKCall:@selector(setOptOut:)
                               event:nil
                          parameters:optInParameters
                         messageType:MPMessageTypeOptOut
                            userInfo:@{@"state": @(NO)}];

        MPForwardQueueParameters *optOutParameters = [[MPForwardQueueParameters alloc] init];
        [optOutParameters addParameter:@(YES)];
        [kitContainer forwardSDKCall:@selector(setOptOut:)
                               event:nil
                          parameters:optOutParameters
                         messageType:MPMessageTypeOptOut
                            userInfo:@{@"state": @(YES)}];

        XCTAssertEqual(kitContainer.forwardQueue.count, (NSUInteger)2);

        // Drain three main-queue hops: replayQueuedItems, item dispatch, and attemptToLogEventToKit.
        kitContainer.kitsInitialized = YES;
        [self waitForKitConfigurationOnMain];
        [self waitForKitConfigurationOnMain];
        [self waitForKitConfigurationOnMain];

        XCTAssertEqualObjects(kit.receivedOptOuts, (@[@(YES)]));
    } @finally {
        stateMachine.optOut = previousOptOut;
        [self waitForKitConfigurationOnMain];
    }
}

- (void)testCachedServerConfigurationCannotAddressASideloadedKit {
    // The cached response is re-applied at every launch by initializeKits, after the sideloaded
    // kits are registered, so an entry under the predictable code must be ignored there too.
    NSDictionary *configuration = @{kMPRemoteConfigKitsKey:@[@{@"id":@1000000000, @"as":@{@"injected":@"1"}, @"hs":@{}}],
                                     kMPRemoteConfigCustomModuleSettingsKey:[NSNull null],
                                     kMPRemoteConfigRampKey:@100,
                                     kMPRemoteConfigTriggerKey:[NSNull null],
                                     kMPRemoteConfigExceptionHandlingModeKey:kMPRemoteConfigExceptionHandlingModeForce,
                                     kMPRemoteConfigSessionTimeoutKey:@112};
    [MPUserDefaultsConnector.userDefaults setConfiguration:configuration eTag:@"etag" requestTimestamp:[[NSDate date] timeIntervalSince1970] currentAge:0 maxAge:nil];

    MPKitTestClassSideloaded *sideloadedKit = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloaded = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKit];
    [sideloaded addEventTypeFilterWithEventType:MPEventTypeClick];
    kitContainer.sideloadedKits = @[sideloaded];
    [kitContainer initializeKits];

    NSNumber *sideloadedCode = sideloadedKit.sideloadedKitCode;
    XCTAssertEqualObjects(sideloadedCode, @1000000000);
    MPKitConfiguration *stored = kitContainer.kitConfigurations[sideloadedCode];
    XCTAssertNotNil(stored);
    XCTAssertEqualObjects(stored.filters, [sideloaded getKitFilters]);
    XCTAssertNil(stored.configuration[@"injected"]);
    [MPUserDefaultsConnector.userDefaults deleteConfiguration];
}

- (void)testRegisterMultipleSideloadedKits {
    MPKitTestClassSideloaded *sideloadedKit1 = [[MPKitTestClassSideloaded alloc] init];
    id sideloadedKitMock1 = OCMPartialMock(sideloadedKit1);
    [(id <MPKitProtocol>)[sideloadedKitMock1 expect] didFinishLaunchingWithConfiguration:OCMOCK_ANY];
    
    MPKitTestClassSideloaded *sideloadedKit2 = [[MPKitTestClassSideloaded alloc] init];
    id sideloadedKitMock2 = OCMPartialMock(sideloadedKit2);
    [(id <MPKitProtocol>)[sideloadedKitMock2 expect] didFinishLaunchingWithConfiguration:OCMOCK_ANY];
    
    MPKitTestClassSideloaded *sideloadedKit3 = [[MPKitTestClassSideloaded alloc] init];
    id sideloadedKitMock3 = OCMPartialMock(sideloadedKit3);
    [(id <MPKitProtocol>)[sideloadedKitMock3 expect] didFinishLaunchingWithConfiguration:OCMOCK_ANY];
    
    kitContainer.sideloadedKits = @[[[MPSideloadedKit alloc] initWithKitInstance:sideloadedKit1],
                                    [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKit2],
                                    [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKit3]];
    [kitContainer initializeKits];
    
    [sideloadedKitMock1 verifyWithDelay:5.0];
    [sideloadedKitMock2 verifyWithDelay:5.0];
    [sideloadedKitMock3 verifyWithDelay:5.0];
}

- (void)testConfigureKits {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addEventTypeFilterWithEventType:MPEventTypeClick];
    
    MPKitTestClassSideloaded *sideloadedKitInstance2 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit2 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance2];
    [sideloadedKit2 addScreenNameFilterWithScreenName:@"test"];
    
    MPKitTestClassSideloaded *sideloadedKitInstance3 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit3 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance3];
    [sideloadedKit3 addUserIdentityFilterWithUserIdentity:MPUserIdentityGoogle];
    
    kitContainer.sideloadedKits = @[sideloadedKit1,
                                    sideloadedKit2,
                                    sideloadedKit3];
    [kitContainer initializeKits];
    
    MPKitConfiguration *config1 = kitContainer.kitConfigurations[@1000000000];
    MPKitConfiguration *config2 = kitContainer.kitConfigurations[@1000000001];
    MPKitConfiguration *config3 = kitContainer.kitConfigurations[@1000000002];
    
    XCTAssertEqualObjects(config1.filters, [sideloadedKit1 getKitFilters]);
    XCTAssertEqualObjects(config2.filters, [sideloadedKit2 getKitFilters]);
    XCTAssertEqualObjects(config3.filters, [sideloadedKit3 getKitFilters]);
}

- (void)testForwardEventToSideloadedKit {
    MPEvent *event = [[MPEvent alloc] initWithName:@"test event" type:MPEventTypeOther];

    MPKitTestClassSideloaded *sideloadedKit = [[MPKitTestClassSideloaded alloc] init];
    id sideloadedKitMock = OCMPartialMock(sideloadedKit);
    [(id <MPKitProtocol>)[sideloadedKitMock expect] logBaseEvent:OCMOCK_ANY];
    
    // Must be dispatched async to main thread due to OCMock weirdness
    // NOTE: Without this, it runs fine alone but when running the all tests
    //       it fails. Seems to possibly have something to do with other tests
    //       calling [kitContainer configureKits:nil] even though that
    //       shouldn't matter since the whole thing is reconstructed in setUp...
    dispatch_async(dispatch_get_main_queue(), ^{
        self->kitContainer.sideloadedKits = @[[[MPSideloadedKit alloc] initWithKitInstance:sideloadedKit]];
        [self->kitContainer initializeKits];
        
        [[MParticle sharedInstance] logEvent:event];
    });
    
    [sideloadedKitMock verifyWithDelay:10.0];
}

- (void)testAppInfoContainsSideloadKitsFlag {
    [MPUserDefaultsConnector.userDefaults setSideloadedKitsCount:3];
    
    MPApplication_PRIVATE *application = [[MPApplication_PRIVATE alloc] initWithStateMachine:(id<MPApplicationStateMachineProtocol>)MParticle.sharedInstance.stateMachine
                                                                               userDefaults:(id<MPApplicationMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults
                                                                                environment:[MPStateMachine_PRIVATE environment]
                                                                           deploymentTarget:__IPHONE_OS_VERSION_MIN_REQUIRED
                                                                                   buildSDK:__IPHONE_OS_VERSION_MAX_ALLOWED];
    NSDictionary *dict = [application dictionaryRepresentation];
    
    XCTAssertEqualObjects(dict[@"sideloaded_kits_count"], @3);
}

- (void)testFilterEventTypeForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addEventTypeFilterWithEventType:MPEventTypeOther];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Dinosaur Run" type:MPEventTypeOther];
    event.duration = @2;
    event.customAttributes = @{@"speed":@25,
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter event: %@", event);
    XCTAssertNil(kitFilter.filteredAttributes, @"Filtered attributes should have been nil.");
}

- (void)testFilterMessageTypeForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addMessageTypeFilterWithMessageTypeConstant:kMPMessageTypeStringEvent];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Dinosaur Run" type:MPEventTypeOther];
    event.duration = @2;
    event.customAttributes = @{@"speed":@25,
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter event: %@", event);
    XCTAssertNil(kitFilter.filteredAttributes, @"Filtered attributes should have been nil.");
}

- (void)testFilterEventTypeNavigationForSideloadedKitForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addEventTypeFilterWithEventType:MPEventTypeNavigation];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Dinosaur Run" type:MPEventTypeNavigation];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logScreen:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertFalse(kitFilter.shouldFilter, @"Event type filtering should not be taking place for screen events.");
    
    kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Non-screen event should have been filtered by event type");
}

- (void)testFilterScreenNameForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addScreenNameFilterWithScreenName:@"Home"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@ AND wrapperInstance == %@", sideloadedKitInstance1.sideloadedKitCode, sideloadedKitInstance1];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    XCTAssertNotNil(registeredKit);

    MPEvent *screen = [[MPEvent alloc] initWithName:@"Home" type:MPEventTypeNavigation];
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:screen selector:@selector(logScreen:)];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"A screen name filter should be signaling to filter the screen it names.");

    MPEvent *otherScreen = [[MPEvent alloc] initWithName:@"Settings" type:MPEventTypeNavigation];
    kitFilter = [kitContainer filter:registeredKit forEvent:otherScreen selector:@selector(logScreen:)];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertFalse(kitFilter.shouldFilter, @"A screen name filter should leave a screen it does not name alone.");
}

- (void)testFilterScreenAttributeForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addScreenAttributeFilterWithScreenName:@"Home" customAttributeKey:@"secret"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@ AND wrapperInstance == %@", sideloadedKitInstance1.sideloadedKitCode, sideloadedKitInstance1];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    XCTAssertNotNil(registeredKit);

    MPEvent *screen = [[MPEvent alloc] initWithName:@"Home" type:MPEventTypeNavigation];
    screen.customAttributes = @{@"secret":@"hidden",
                                @"keep":@"shown"};
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:screen selector:@selector(logScreen:)];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertFalse(kitFilter.shouldFilter, @"An attribute filter should not filter the whole screen.");
    XCTAssertNil(kitFilter.filteredAttributes[@"secret"], @"A screen attribute filter should drop the attribute it names.");
    XCTAssertEqualObjects(kitFilter.filteredAttributes[@"keep"], @"shown", @"A screen attribute filter should keep the other attributes.");
}

- (void)testConditionalForwardingForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 setEventAttributeConditionalForwardingWithAttributeName:@"tier" attributeValue:@"gold" onlyForward:YES];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@ AND wrapperInstance == %@", sideloadedKitInstance1.sideloadedKitCode, sideloadedKitInstance1];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    XCTAssertNotNil(registeredKit);

    MPEvent *silverEvent = [[MPEvent alloc] initWithName:@"Purchase" type:MPEventTypeTransaction];
    silverEvent.customAttributes = @{@"tier":@"silver"};
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:silverEvent selector:@selector(logEvent:)];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Conditional forwarding should filter an event without the forwarded value.");

    MPEvent *goldEvent = [[MPEvent alloc] initWithName:@"Purchase" type:MPEventTypeTransaction];
    goldEvent.customAttributes = @{@"tier":@"gold"};
    kitFilter = [kitContainer filter:registeredKit forEvent:goldEvent selector:@selector(logEvent:)];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertFalse(kitFilter.shouldFilter, @"An event carrying the forwarded value should pass.");
}

- (void)testFilterCommerceEventAppFamilyAttributeForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAppFamilyAttributeFilterWithAttributeKey:@"Key1"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@ AND wrapperInstance == %@", sideloadedKitInstance1.sideloadedKitCode, sideloadedKitInstance1];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    XCTAssertNotNil(registeredKit);

    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product[@"Key1"] = @"val1";
    product[@"key_number"] = @"1";
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertFalse(kitFilter.shouldFilter, @"An attribute filter should not filter the whole commerce event.");
    MPProduct *forwardedProduct = kitFilter.forwardCommerceEvent.products.firstObject;
    XCTAssertNotNil(forwardedProduct, @"The forwarded commerce event should still carry the product.");
    XCTAssertNil(forwardedProduct[@"Key1"], @"An app family attribute filter should drop the attribute it names.");
    XCTAssertEqualObjects(forwardedProduct[@"key_number"], @"1", @"An app family attribute filter should keep the other attributes.");
}

- (void)testFilterEventNameForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addEventNameFilterWithEventType:MPEventTypeTransaction eventName:@"Purchase"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Purchase" type:MPEventTypeTransaction];
    event.duration = @2;
    event.customAttributes = @{@"Product":@"Running shoes",
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter event: %@", event);
}

- (void)testFilterEventNameAndAttributesForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addEventAttributeFilterWithEventType:(MPEventType)MPEventTypeTransaction eventName:@"Purchase" customAttributeKey:@"Product"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    MPEvent *event = [[MPEvent alloc] initWithName:@"Purchase" type:MPEventTypeTransaction];
    event.duration = @2;
    event.customAttributes = @{@"Product":@"Running shoes",
                   @"modality":@"sprinting"};
    event.category = @"Olympic Games";
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forEvent:event selector:@selector(logEvent:)];
    
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertEqual(kitFilter.filteredAttributes.count, 1, @"There should be only one attribute in the list.");
    XCTAssertEqualObjects(kitFilter.filteredAttributes[@"modality"], @"sprinting", @"Not filtering the correct attribute.");
}

- (void)testFilterForSelectorForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addMessageTypeFilterWithMessageTypeConstant:kMPMessageTypeStringScreenView];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forBaseEvent:(MPBaseEvent *)nil forSelector:@selector(logScreen:)];
    XCTAssertNotNil(kitFilter, @"Should not have been nil.");
}

- (void)testFilterForUserAttributeForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addUserAttributeFilterWithUserAttributeKey:@"Shoe Size"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    NSString *key = @"Shoe Size";
    NSString *value = @"11";
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:value];
    XCTAssertNotNil(kitFilter);
    XCTAssertTrue(kitFilter.shouldFilter);
    
    key = @"teeth";
    value = @"sharp";
    kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:value];
    XCTAssertNil(kitFilter);
    
    key = nil;
    kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:value];
    XCTAssertNil(kitFilter);
    
    key = @"Shoe Size";
    NSMutableArray *values = [@[@"9", @"10", @"11"] mutableCopy];
    kitFilter = [kitContainer filter:registeredKit forUserAttributeKey:key value:values];
    XCTAssertNotNil(kitFilter);
    
    key = @"Dinosaur";
    values = [@[@"T-Rex", @"Short arms", @"Omnivore"] mutableCopy];

    [kitContainer forwardSDKCall:@selector(setUserAttribute:values:)
                userAttributeKey:key
                           value:values
                      kitHandler:^(id<MPKitProtocol> _Nonnull kit, MPKitConfiguration *kitConfig) {
        XCTAssertNotNil(kit);
        
        MPKitExecStatus *execStatus = [kit setUserAttribute:key values:values];
        XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
        
    }];
}

- (void)testNotForwardUserAttributeListForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addUserAttributeFilterWithUserAttributeKey:@"Shoe Size"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSString *key = @"Shoe Size";
    NSMutableArray *values = [@[@"9", @"10", @"11"] mutableCopy];

    [kitContainer forwardSDKCall:@selector(setUserAttribute:values:)
                userAttributeKey:key
                           value:values
                      kitHandler:^(id<MPKitProtocol> _Nonnull kit, MPKitConfiguration *kitConfig) {
                          NSAssert(false, @"This line should never be executed.");
                      }];
}

- (void)testFilterForUserAttributesForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addUserAttributeFilterWithUserAttributeKey:@"$Age"];
    [sideloadedKit1 addUserAttributeFilterWithUserAttributeKey:@"member_since"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];

    
    NSDictionary *userAttributes = @{@"$Age":@24,
                                     @"member_since":[NSDate date],
                                     @"arms":@"short",
                                     @"growl":@"loud",
                                     @"teeth":@"sharp"};
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forUserAttributes:userAttributes];
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter user attribute.");
    XCTAssertEqual(kitFilter.filteredAttributes[@"arms"], @"short", @"User attribute should not have been filtered.");
    XCTAssertEqual(kitFilter.filteredAttributes[@"growl"], @"loud", @"User attribute should not have been filtered.");
    XCTAssertEqual(kitFilter.filteredAttributes[@"teeth"], @"sharp", @"User attribute should not have been filtered.");
    XCTAssertNil(kitFilter.filteredAttributes[@"$Age"], @"User attribute should have been filtered.");
    XCTAssertNil(kitFilter.filteredAttributes[@"member_since"], @"User attribute should have been filtered.");

    userAttributes = @{@"$Age":@24,
                       @"member_since":[NSDate date]
                       };
    
    kitFilter = [kitContainer filter:registeredKit forUserAttributes:userAttributes];
    XCTAssertNil(kitFilter, @"Filter should have been nil.");
    
    kitFilter = [kitContainer filter:registeredKit forUserAttributes:nil];
    XCTAssertNil(kitFilter, @"Filter should have been nil.");
}

- (void)testFilterForUserIdentityForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addUserIdentityFilterWithUserIdentity:MPUserIdentityEmail];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    NSString *identityString = @"earl.sinclair@shortarmsdinosaurs.com";
    MPUserIdentity identityType = MPUserIdentityEmail;
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forUserIdentityKey:identityString identityType:identityType];
    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
    XCTAssertTrue(kitFilter.shouldFilter, @"Filter should be signaling to filter user identity.");
    
    identityType = MPUserIdentityCustomerId;
    kitFilter = [kitContainer filter:registeredKit forUserIdentityKey:identityString identityType:identityType];
    XCTAssertNil(kitFilter, @"Filter should have been nil.");
}

- (void)testFilterCommerceEvent_EventTypeForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addEventTypeFilterWithEventType:MPEventTypeAddToCart];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [registeredKits anyObject];

    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    product[@"key1"] = @"val1";
    product[@"key_number"] = @"1";
    product[@"key_bool"] = @"YES";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent, @"Commerce event should not have been nil.");
    XCTAssertEqual(commerceEvent.products.count, 1, @"Incorrect product count.");
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    commerceEvent.customAttributes = @{@"key_string": @"val_string", @"key_number": @"3.14"};
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @1.23;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes, @"Transaction attributes should not have been nil.");

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
}

- (void)testFilterCommerceEvent_EntityTypeForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventEntityTypeFilterWithCommerceEventKind:MPCommerceEventKindProduct];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [registeredKits anyObject];

    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    product[@"key1"] = @"val1";
    product[@"key_number"] = @"1";
    product[@"key_bool"] = @"YES";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent, @"Commerce event should not have been nil.");
    XCTAssertEqual(commerceEvent.products.count, 1, @"Incorrect product count.");
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    commerceEvent.customAttributes = @{@"key_string": @"val_string", @"key_number": @"3.14"};
    
    product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"trds" quantity:@1 price:@7.89];
    product.brand = @"Gallifrey Tardis";
    product.category = @"Time Machine";
    product.position = 2;
    product.variant = @"Police Box";
    
    [commerceEvent addProduct:product];
    XCTAssertEqual(commerceEvent.products.count, 2, @"Incorrect product count.");
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @1.23;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes, @"Transaction attributes should not have been nil.");

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
}

- (void)testFilterCommerceEvent_OtherForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAppFamilyAttributeFilterWithAttributeKey:@"key1"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    id registeredKit = [registeredKits anyObject];
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    product[@"key1"] = @"val1";
    product[@"key_number"] = @"1";
    product[@"key_bool"] = @"YES";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent, @"Commerce event should not have been nil.");
    XCTAssertEqual(commerceEvent.products.count, 1, @"Incorrect product count.");
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    commerceEvent.customAttributes = @{@"key_string": @"val_string", @"key_number": @"3.14"};
    
    product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"trds" quantity:@1 price:@7.89];
    product.brand = @"Gallifrey Tardis";
    product.category = @"Time Machine";
    product.position = 2;
    product.variant = @"Police Box";
    
    [commerceEvent addProduct:product];
    XCTAssertEqual(commerceEvent.products.count, 2, @"Incorrect product count.");
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @1.23;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes, @"Transaction attributes should not have been nil.");
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];

    XCTAssertNotNil(kitFilter, @"Filter should not have been nil.");
}

- (void)testFilterCommerceEvent_TransactionAttributesForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAttributeFilterWithEventType:MPEventTypeAddToCart eventAttributeKey:@"Affiliation"];
    [sideloadedKit1 addCommerceEventAttributeFilterWithEventType:MPEventTypeAddToCart eventAttributeKey:@"Total Amount"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.couponCode = @"88mph";
    product.position = 1;
    product.variant = @"It depends";
    
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    XCTAssertNotNil(commerceEvent);
    XCTAssertEqual(commerceEvent.products.count, 1);
    
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.screenName = @"Time Traveling";
    commerceEvent.checkoutStep = 1;
    
    product = [[MPProduct alloc] initWithName:@"Tardis" sku:@"trds" quantity:@1 price:@7.89];
    product.brand = @"Gallifrey Tardis";
    product.category = @"Time Machine";
    product.position = 2;
    product.variant = @"Police Box";
    
    [commerceEvent addProduct:product];
    XCTAssertEqual(commerceEvent.products.count, 2);
    
    MPTransactionAttributes *transactionAttributes = [[MPTransactionAttributes alloc] init];
    transactionAttributes.affiliation = @"Doctor";
    transactionAttributes.shipping = @3;
    transactionAttributes.tax = @4.56;
    transactionAttributes.revenue = @18;
    transactionAttributes.transactionId = @"42";
    commerceEvent.transactionAttributes = transactionAttributes;
    XCTAssertNotNil(commerceEvent.transactionAttributes);
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];
    
    XCTAssertNotNil(kitFilter);
    XCTAssertNotNil(kitFilter.forwardCommerceEvent);
    XCTAssertNotNil(kitFilter.forwardCommerceEvent.transactionAttributes);
    XCTAssertNil(kitFilter.forwardCommerceEvent.transactionAttributes.affiliation);
    XCTAssertNil(kitFilter.forwardCommerceEvent.transactionAttributes.revenue);
    XCTAssertEqualObjects(kitFilter.forwardCommerceEvent.transactionAttributes.shipping, @3);
    XCTAssertEqualObjects(kitFilter.forwardCommerceEvent.transactionAttributes.tax, @4.56);
    XCTAssertEqualObjects(kitFilter.forwardCommerceEvent.transactionAttributes.transactionId, @"42");
}

- (void)testFilterCommerceEvent_AttributeFilterWithholdsTypedFieldsForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAttributeFilterWithEventType:MPEventTypeAddToCart eventAttributeKey:@"Currency Code"];
    [sideloadedKit1 addCommerceEventAttributeFilterWithEventType:MPEventTypeAddToCart eventAttributeKey:@"Checkout Options"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    commerceEvent.currency = @"EUR";
    commerceEvent.checkoutOptions = @"option 1";
    commerceEvent.productListName = @"Summer";
    commerceEvent.productListSource = @"Search";
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];
    
    MPCommerceEvent *forwardCommerceEvent = kitFilter.forwardCommerceEvent;
    XCTAssertNotNil(forwardCommerceEvent);
    XCTAssertNil(forwardCommerceEvent.currency);
    XCTAssertNil(forwardCommerceEvent.checkoutOptions);
    XCTAssertNil(forwardCommerceEvent.beautifiedAttributes[@"Currency Code"]);
    XCTAssertNil(forwardCommerceEvent.beautifiedAttributes[@"Checkout Options"]);
    XCTAssertEqualObjects(forwardCommerceEvent.productListName, @"Summer");
    XCTAssertEqualObjects(forwardCommerceEvent.productListSource, @"Search");
    
    // The event the SDK keeps for itself is unchanged.
    XCTAssertEqualObjects(commerceEvent.currency, @"EUR");
    XCTAssertEqualObjects(commerceEvent.checkoutOptions, @"option 1");
}

- (void)testFilterCommerceEvent_AppFamilyFilterWithholdsTypedProductFieldsForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAppFamilyAttributeFilterWithAttributeKey:@"Brand"];
    [sideloadedKit1 addCommerceEventAppFamilyAttributeFilterWithAttributeKey:@"Category"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"OutATime" quantity:@1 price:@4.32];
    product.brand = @"DLC";
    product.category = @"Time Machine";
    product.variant = @"It depends";
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];
    
    MPProduct *forwardProduct = kitFilter.forwardCommerceEvent.products.firstObject;
    XCTAssertNotNil(forwardProduct);
    XCTAssertNil(forwardProduct.brand);
    XCTAssertNil(forwardProduct.category);
    XCTAssertEqualObjects(forwardProduct.variant, @"It depends");
    XCTAssertEqualObjects(forwardProduct.name, @"DeLorean");
    
    // The product the SDK keeps for itself is unchanged.
    XCTAssertEqualObjects(product.brand, @"DLC");
    XCTAssertEqualObjects(product.category, @"Time Machine");
}

- (void)testFilterCommerceEvent_AppFamilyFilterWithholdsTypedPromotionFieldsForSideloadedKit {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAppFamilyAttributeFilterWithAttributeKey:@"Creative"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];
    
    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];
    
    MPPromotion *promotion = [[MPPromotion alloc] init];
    promotion.creative = @"ACME";
    promotion.name = @"Bird Seed";
    promotion.position = @"bottom";
    promotion.promotionId = @"catch_a_roadrunner";
    MPPromotionContainer *promotionContainer = [[MPPromotionContainer alloc] initWithAction:MPPromotionActionClick promotion:promotion];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithPromotionContainer:promotionContainer];
    
    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];
    
    MPPromotion *forwardPromotion = kitFilter.forwardCommerceEvent.promotionContainer.promotions.firstObject;
    XCTAssertNotNil(forwardPromotion);
    XCTAssertNil(forwardPromotion.creative);
    XCTAssertEqualObjects(forwardPromotion.name, @"Bird Seed");
    XCTAssertEqualObjects(forwardPromotion.position, @"bottom");
    XCTAssertEqualObjects(forwardPromotion.promotionId, @"catch_a_roadrunner");
    
    // The promotion the SDK keeps for itself is unchanged.
    XCTAssertEqualObjects(promotion.creative, @"ACME");
}

- (void)testFilterCommerceEvent_BlockedCurrencyDoesNotDefaultToUSDInExpandedInstructions {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAttributeFilterWithEventType:MPEventTypePurchase eventAttributeKey:@"Currency Code"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    MPProduct *product = [[MPProduct alloc] initWithName:@"DeLorean" sku:@"DMC-12" quantity:@1 price:@88.0];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    commerceEvent.currency = @"EUR";

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];
    XCTAssertNil(kitFilter.forwardCommerceEvent.currency);

    NSArray<MPCommerceEventInstruction *> *instructions = [kitFilter.forwardCommerceEvent expandedInstructions];
    MPCommerceEventInstruction *totalInstruction = nil;
    for (MPCommerceEventInstruction *instruction in instructions) {
        if (instruction.instruction == MPCommerceInstructionEvent && [instruction.event.name hasSuffix:@"Total"]) {
            totalInstruction = instruction;
            break;
        }
    }
    XCTAssertNotNil(totalInstruction);
    XCTAssertNil(totalInstruction.event.customAttributes[kMPExpCECurrency]);
    XCTAssertEqualObjects(commerceEvent.currency, @"EUR");
}

- (void)testFilterCommerceEvent_ImpressionProductsStayDistinctWhenWithheldFieldsMatch {
    MPKitTestClassSideloaded *sideloadedKitInstance1 = [[MPKitTestClassSideloaded alloc] init];
    MPSideloadedKit *sideloadedKit1 = [[MPSideloadedKit alloc] initWithKitInstance:sideloadedKitInstance1];
    [sideloadedKit1 addCommerceEventAppFamilyAttributeFilterWithAttributeKey:@"Id"];
    [sideloadedKit1 addCommerceEventAppFamilyAttributeFilterWithAttributeKey:@"Name"];
    kitContainer.sideloadedKits = @[sideloadedKit1];
    [kitContainer initializeKits];

    NSSet<id<MPExtensionProtocol>> *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == 1000000000"];
    id registeredKit = [[registeredKits filteredSetUsingPredicate:predicate] anyObject];

    MPProduct *firstProduct = [[MPProduct alloc] initWithName:@"Widget A" sku:@"SKU-1" quantity:@1 price:@10.0];
    MPProduct *secondProduct = [[MPProduct alloc] initWithName:@"Widget B" sku:@"SKU-2" quantity:@1 price:@10.0];
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithImpressionName:@"Featured" product:firstProduct];
    [commerceEvent addImpression:secondProduct listName:@"Featured"];

    MPKitFilter *kitFilter = [kitContainer filter:registeredKit forCommerceEvent:commerceEvent];
    MPCommerceEvent *forwarded = kitFilter.forwardCommerceEvent;
    NSSet<MPProduct *> *filteredImpressions = forwarded.impressions[@"Featured"];
    XCTAssertEqual(filteredImpressions.count, 2U);
    for (MPProduct *filteredProduct in filteredImpressions) {
        XCTAssertEqualObjects(filteredProduct.sku, @"");
        XCTAssertEqualObjects(filteredProduct.name, @"");
    }

    MPCommerceEvent *copy = [forwarded copy];
    MPProduct *thirdProduct = [[MPProduct alloc] initWithName:@"Widget C" sku:@"SKU-3" quantity:@1 price:@10.0];
    [forwarded addImpression:thirdProduct listName:@"Featured"];
    [forwarded addImpression:[thirdProduct copy] listName:@"Featured"];
    XCTAssertTrue([forwarded.impressions[@"Featured"] containsObject:thirdProduct]);
    XCTAssertEqual(forwarded.impressions[@"Featured"].count, 3U);
    XCTAssertEqual(copy.impressions[@"Featured"].count, 2U);

    NSMutableSet<MPProduct *> *mutableImpressions = [forwarded.impressions[@"Featured"] mutableCopy];
    XCTAssertEqual(mutableImpressions.count, 3U);
    [mutableImpressions removeObject:thirdProduct];
    XCTAssertEqual(mutableImpressions.count, 2U);
    NSSet<MPProduct *> *immutableCopy = [mutableImpressions copy];
    XCTAssertEqual(immutableCopy.count, 2U);
    [mutableImpressions addObject:thirdProduct];
    XCTAssertEqual(mutableImpressions.count, 3U);

    NSArray<MPProduct *> *filteredPair = filteredImpressions.allObjects;
    [mutableImpressions removeObject:filteredPair.lastObject];
    XCTAssertEqual(mutableImpressions.count, 2U);
    XCTAssertEqual([mutableImpressions.allObjects indexOfObjectIdenticalTo:filteredPair.lastObject], NSNotFound);
    XCTAssertNotEqual([mutableImpressions.allObjects indexOfObjectIdenticalTo:filteredPair.firstObject], NSNotFound);
    XCTAssertEqual(forwarded.impressions[@"Featured"].count, 3U);

    MPProduct *fourthProduct = [[MPProduct alloc] initWithName:@"Widget D" sku:@"SKU-4" quantity:@1 price:@10.0];
    [copy addImpression:fourthProduct listName:@"Featured"];
    XCTAssertEqual(copy.impressions[@"Featured"].count, 3U);
    XCTAssertTrue([copy.impressions[@"Featured"] containsObject:fourthProduct]);
    XCTAssertFalse([forwarded.impressions[@"Featured"] containsObject:fourthProduct]);
    XCTAssertEqual(commerceEvent.impressions[@"Featured"].count, 2U);
}

#endif

#pragma mark - Thread Safety Tests

- (void)testActiveKitsRegistryThreadSafety {
    // This stress test verifies that activeKitsRegistry doesn't crash when
    // called concurrently with configureKits: modifications.
    // Race conditions are non-deterministic, so this test increases the
    // likelihood of catching issues but cannot guarantee detection.
    
    MPKitContainer_PRIVATE *kitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    NSArray *configurations = @[
        @{
            @"id": @42,
            @"as": @{
                @"appId": @"MyAppId"
            }
        },
        @{
            @"id": @314,
            @"as": @{
                @"appId": @"MyAppId"
            }
        }
    ];
    
    // Initial configuration
    [kitContainer configureKits:nil];
    [kitContainer configureKits:configurations];
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"Thread safety stress test"];
    
    dispatch_group_t group = dispatch_group_create();
    dispatch_queue_t concurrentQueue = dispatch_queue_create("com.mparticle.test.concurrent", DISPATCH_QUEUE_CONCURRENT);
    
    NSInteger iterations = 100;
    // Shared across four concurrent blocks, so it is guarded rather than a plain
    // __block BOOL - an unsynchronized flag is itself a data race, and reporting
    // failures off the main thread is not safe with XCTest.
    NSLock *errorLock = [[NSLock alloc] init];
    __block NSException *firstException = nil;
    __block NSString *firstExceptionSource = nil;

    BOOL (^hasFailed)(void) = ^BOOL{
        [errorLock lock];
        BOOL failed = firstException != nil;
        [errorLock unlock];
        return failed;
    };

    void (^recordException)(NSException *, NSString *) = ^(NSException *exception, NSString *source) {
        [errorLock lock];
        if (firstException == nil) {
            firstException = exception;
            firstExceptionSource = source;
        }
        [errorLock unlock];
    };

    // Multiple threads reading activeKitsRegistry
    for (NSInteger i = 0; i < 3; i++) {
        dispatch_group_async(group, concurrentQueue, ^{
            for (NSInteger j = 0; j < iterations && !hasFailed(); j++) {
                @try {
                    NSArray *activeKits = [kitContainer activeKitsRegistry];
                    // Access the returned array to ensure objects are valid
                    for (id<MPExtensionKitProtocol> kit in activeKits) {
                        (void)kit.code;
                    }
                } @catch (NSException *exception) {
                    recordException(exception, @"activeKitsRegistry");
                }
            }
        });
    }
    
    // Thread modifying kits configuration
    dispatch_group_async(group, concurrentQueue, ^{
        for (NSInteger j = 0; j < iterations && !hasFailed(); j++) {
            @try {
                [kitContainer configureKits:nil];
                [kitContainer configureKits:configurations];
            } @catch (NSException *exception) {
                recordException(exception, @"configureKits");
            }
        }
    });
    
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        [errorLock lock];
        NSException *exception = firstException;
        NSString *source = firstExceptionSource;
        [errorLock unlock];

        if (exception != nil) {
            XCTFail(@"Exception in %@: %@", source, exception);
        }
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:30 handler:nil];
}

- (void)testBracketForKitThreadSafety {
    // This stress test verifies that bracketForKit: doesn't crash when
    // called concurrently with updateBracketsWithConfiguration: modifications.
    // Race conditions are non-deterministic, so this test increases the
    // likelihood of catching issues but cannot guarantee detection.
    
    MPKitContainer_PRIVATE *kitContainer = [[MPKitContainer_PRIVATE alloc] init];
    
    NSArray *integrationIds = @[@42, @314, @123, @456];
    NSDictionary *bracketConfig = @{
        @"lo": @0,
        @"hi": @100
    };
    
    // Initialize some brackets
    for (NSNumber *integrationId in integrationIds) {
        [kitContainer updateBracketsWithConfiguration:bracketConfig integrationId:integrationId];
    }
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"Bracket thread safety stress test"];
    
    dispatch_group_t group = dispatch_group_create();
    dispatch_queue_t concurrentQueue = dispatch_queue_create("com.mparticle.test.brackets", DISPATCH_QUEUE_CONCURRENT);
    
    NSInteger iterations = 100;
    // Shared across four concurrent blocks, so it is guarded rather than a plain
    // __block BOOL - an unsynchronized flag is itself a data race, and reporting
    // failures off the main thread is not safe with XCTest.
    NSLock *errorLock = [[NSLock alloc] init];
    __block NSException *firstException = nil;
    __block NSString *firstExceptionSource = nil;

    BOOL (^hasFailed)(void) = ^BOOL{
        [errorLock lock];
        BOOL failed = firstException != nil;
        [errorLock unlock];
        return failed;
    };

    void (^recordException)(NSException *, NSString *) = ^(NSException *exception, NSString *source) {
        [errorLock lock];
        if (firstException == nil) {
            firstException = exception;
            firstExceptionSource = source;
        }
        [errorLock unlock];
    };

    // Multiple threads reading brackets
    for (NSInteger i = 0; i < 3; i++) {
        dispatch_group_async(group, concurrentQueue, ^{
            for (NSInteger j = 0; j < iterations && !hasFailed(); j++) {
                @try {
                    for (NSNumber *integrationId in integrationIds) {
                        id bracket = [kitContainer bracketForKit:integrationId];
                        (void)bracket; // Use the result to prevent optimization
                    }
                } @catch (NSException *exception) {
                    recordException(exception, @"bracketForKit");
                }
            }
        });
    }

    // Thread modifying brackets
    dispatch_group_async(group, concurrentQueue, ^{
        for (NSInteger j = 0; j < iterations && !hasFailed(); j++) {
            @try {
                for (NSNumber *integrationId in integrationIds) {
                    // Alternate between adding and removing brackets
                    if (j % 2 == 0) {
                        [kitContainer updateBracketsWithConfiguration:bracketConfig integrationId:integrationId];
                    } else {
                        [kitContainer updateBracketsWithConfiguration:nil integrationId:integrationId];
                    }
                }
            } @catch (NSException *exception) {
                recordException(exception, @"updateBracketsWithConfiguration");
            }
        }
    });

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        [errorLock lock];
        NSException *exception = firstException;
        NSString *source = firstExceptionSource;
        [errorLock unlock];

        if (exception != nil) {
            XCTFail(@"Exception in %@: %@", source, exception);
        }
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:30 handler:nil];
}


- (MPConsentState *)consentStateWithMarketing:(BOOL)consented includeCCPA:(BOOL)includeCCPA {
    MPConsentState *state = [[MPConsentState alloc] init];
    MPGDPRConsent *gdpr = [[MPGDPRConsent alloc] init];
    gdpr.consented = consented;
    [state addGDPRConsentState:gdpr purpose:@"marketing"];
    if (includeCCPA) {
        MPCCPAConsent *ccpa = [[MPCCPAConsent alloc] init];
        ccpa.consented = YES;
        [state setCCPAConsentState:ccpa];
    }
    return state;
}

- (MPKitRegister *)registerConsentReplayTestKit {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ConsentReplayTest" className:@"MPConsentReplayTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    return registration;
}

- (void)drainConsentReplayQueue {
    XCTestExpectation *drained = [self expectationWithDescription:@"Consent replay queue drained"];
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            dispatch_async(dispatch_get_main_queue(), ^{ [drained fulfill]; });
        });
    });
    [self waitForExpectations:@[drained] timeout:5];
}

- (void)testConsentFilterKeepsBothRegulationsWithoutPurposeFilters {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ConsentReplayTest" className:@"MPConsentReplayTestKit"];
    for (NSDictionary *hashes in @[@{}, @{@"pur": @{}}]) {
        kitContainer.kitConfigurations[@123456] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @123456, @"as": @{}, @"hs": hashes}];
        MPConsentState *state = [self consentStateWithMarketing:NO includeCCPA:YES];
        MPKitFilter *filter = [kitContainer filter:registration forConsentState:state];
        XCTAssertFalse(filter.shouldFilter);
        XCTAssertNotNil(filter.forwardConsentState.ccpaConsentState);
        XCTAssertNotNil(filter.forwardConsentState.gdprConsentState[@"marketing"]);
        XCTAssertFalse(filter.forwardConsentState.gdprConsentState[@"marketing"].consented);
    }
}

- (void)testConsentRegulationAndPurposeFiltersAreIndependent {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ConsentReplayTest" className:@"MPConsentReplayTestKit"];
    MPIHasher *hasher = [[kitContainer valueForKey:@"executionAdapter"] valueForKey:@"hasher"];
    NSString *gdpr = [hasher hashConsentPurpose:kMPConsentGDPRRegulationType purpose:@""];
    NSString *ccpa = [hasher hashConsentPurpose:kMPConsentCCPARegulationType purpose:kMPConsentCCPAPurposeName];
    NSString *marketing = [hasher hashConsentPurpose:kMPConsentGDPRRegulationType purpose:@"marketing"];
    NSArray *cases = @[
        @{@"hs": @{@"reg": @{ccpa: @0}}, @"gdpr": @YES, @"ccpa": @NO},
        @{@"hs": @{@"reg": @{gdpr: @0}}, @"gdpr": @NO, @"ccpa": @YES},
        @{@"hs": @{@"pur": @{marketing: @0}}, @"gdpr": @NO, @"ccpa": @YES},
        @{@"hs": @{@"reg": @{ccpa: @0}, @"pur": @{marketing: @0}}, @"gdpr": @NO, @"ccpa": @NO}
    ];
    for (NSDictionary *testCase in cases) {
        kitContainer.kitConfigurations[@123456] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @123456, @"as": @{}, @"hs": testCase[@"hs"]}];
        MPConsentState *state = [self consentStateWithMarketing:NO includeCCPA:YES];
        MPKitFilter *filter = [kitContainer filter:registration forConsentState:state];
        BOOL expectsGDPR = [testCase[@"gdpr"] boolValue];
        BOOL expectsCCPA = [testCase[@"ccpa"] boolValue];
        XCTAssertEqual(filter.forwardConsentState.gdprConsentState.count > 0, expectsGDPR);
        XCTAssertEqual(filter.forwardConsentState.ccpaConsentState != nil, expectsCCPA);
        XCTAssertEqual(filter.shouldFilter, !expectsGDPR && !expectsCCPA);
        XCTAssertEqual(state.gdprConsentState.count, 1U);
        XCTAssertNotNil(state.ccpaConsentState);
    }
}

- (void)testConsentReplayOnConfigurationAndIdentityUsesDeviceState {
    MPKitRegister *registration = [self registerConsentReplayTestKit];
    MPConsentState *userState = [self consentStateWithMarketing:YES includeCCPA:NO];
    MPConsentState *deviceState = [self consentStateWithMarketing:NO includeCCPA:NO];
    NSNumber *userId = [MParticle sharedInstance].identity.currentUser.userId;
    [MPPersistenceUtilities setConsentState:userState forMpid:userId];
    [MPPersistenceUtilities setDeviceConsentState:deviceState];
    NSArray *configuration = @[@{@"id": @123456, @"as": @{@"test": @YES}}];
    [kitContainer configureKits:configuration];
    MPConsentReplayTestKit *kit = (id)registration.wrapperInstance;
    XCTAssertNotNil(kit);
    [kitContainer forwardIdentitySDKCall:@selector(onLoginComplete:request:) kitHandler:^(id<MPKitProtocol> wrapper, MPKitConfiguration *config) {
        FilteredMParticleUser *user = [[FilteredMParticleUser alloc] initWithMParticleUser:[MParticle sharedInstance].identity.currentUser kitConfiguration:config];
        FilteredMPIdentityApiRequest *request = [[FilteredMPIdentityApiRequest alloc] initWithIdentityRequest:[MPIdentityApiRequest requestWithEmptyUser] kitConfiguration:config];
        [wrapper onLoginComplete:user request:request];
    }];
    [self drainConsentReplayQueue];
    XCTAssertGreaterThan(kit.receivedConsent.count, 0U);
    XCTAssertFalse(kit.receivedConsent.lastObject.gdprConsentState[@"marketing"].consented);
    XCTAssertTrue(kit.receivedConsentAfterIdentity);
    [kit.receivedConsent removeAllObjects];
    [MPPersistenceUtilities setDeviceConsentState:nil];
    [kitContainer configureKits:configuration];
    [self drainConsentReplayQueue];
    XCTAssertTrue(kit.receivedConsent.lastObject.gdprConsentState[@"marketing"].consented);
}

- (void)testOptedInActivationReplaysFilteredConsent {
    MPKitRegister *registration = [self registerConsentReplayTestKit];
    MPConsentReplayTestKit *kit = [[MPConsentReplayTestKit alloc] init];
    registration.wrapperInstance = kit;
    [kit didFinishLaunchingWithConfiguration:@{}];
    MPIHasher *hasher = [[kitContainer valueForKey:@"executionAdapter"] valueForKey:@"hasher"];
    NSString *hash = [hasher hashConsentPurpose:kMPConsentGDPRRegulationType purpose:@"marketing"];
    kitContainer.kitConfigurations[@123456] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @123456, @"hs": @{@"pur": @{hash: @0}}}];
    [MPPersistenceUtilities setDeviceConsentState:[self consentStateWithMarketing:NO includeCCPA:NO]];
    [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeActiveNotification object:nil userInfo:@{mParticleKitInstanceKey: @123456}];
    [self drainConsentReplayQueue];
    XCTAssertEqual(kit.receivedConsent.count, 0U);
    kitContainer.kitConfigurations[@123456] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @123456}];
    [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeActiveNotification object:nil userInfo:@{mParticleKitInstanceKey: @123456}];
    [self drainConsentReplayQueue];
    XCTAssertEqual(kit.receivedConsent.count, 1U);
}

- (void)testConsentReplaySkipsFailedLaunch {
    MPKitRegister *registration = [self registerConsentReplayTestKit];
    MPConsentReplayTestKit *kit = [[MPConsentReplayTestKit alloc] init];
    registration.wrapperInstance = kit;
    [kit didFinishLaunchingWithConfiguration:@{}];
    kitContainer.kitConfigurations[@123456] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @123456}];
    [MPPersistenceUtilities setDeviceConsentState:[self consentStateWithMarketing:NO includeCCPA:NO]];
    id mock = OCMPartialMock(kit);
    NSException *exception = [NSException exceptionWithName:NSInvalidArgumentException reason:@"Invalid launch configuration" userInfo:nil];
    OCMStub([mock didFinishLaunchingWithConfiguration:[OCMArg any]]).andThrow(exception);
    XCTAssertNoThrow([kitContainer launchKitRegister:registration withConfiguration:@{}]);
    [self drainConsentReplayQueue];
    XCTAssertEqual(kit.receivedConsent.count, 0U);
    [mock stopMocking];

    [kitContainer launchKitRegister:registration withConfiguration:@{}];
    [self drainConsentReplayQueue];
    XCTAssertGreaterThan(kit.receivedConsent.count, 0U);
}

- (void)testConsentReplaySkipsFailedIdentityCallback {
    MPKitRegister *registration = [self registerConsentReplayTestKit];
    [kitContainer configureKits:@[@{@"id": @123456, @"as": @{@"test": @YES}}]];
    [self drainConsentReplayQueue];
    MPConsentReplayTestKit *kit = (id)registration.wrapperInstance;
    [kit.receivedConsent removeAllObjects];
    [MPPersistenceUtilities setDeviceConsentState:[self consentStateWithMarketing:NO includeCCPA:NO]];
    __block NSUInteger calls = 0;
    XCTAssertNoThrow([kitContainer forwardIdentitySDKCall:@selector(onLoginComplete:request:) kitHandler:^(id<MPKitProtocol> wrapper, MPKitConfiguration *configuration) {
        calls++;
        @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"Invalid identity configuration" userInfo:nil];
    }]);
    [self drainConsentReplayQueue];
    XCTAssertEqual(calls, 1U);
    XCTAssertEqual(kit.receivedConsent.count, 0U);

    [kitContainer forwardIdentitySDKCall:@selector(onLoginComplete:request:) kitHandler:^(id<MPKitProtocol> wrapper, MPKitConfiguration *configuration) {
        kit.identityCompleted = YES;
    }];
    [self drainConsentReplayQueue];
    XCTAssertGreaterThan(kit.receivedConsent.count, 0U);
    XCTAssertTrue(kit.receivedConsentAfterIdentity);
}

- (void)testConsentReplayYieldsToConfigurationWaitingForMainQueue {
    MPKitRegister *registration = [self registerConsentReplayTestKit];
    NSArray *configuration = @[@{@"id": @123456, @"as": @{@"test": @YES}}];
    [kitContainer configureKits:configuration];
    [self drainConsentReplayQueue];
    MPConsentReplayTestKit *kit = (id)registration.wrapperInstance;
    id mock = OCMPartialMock(kit);
    dispatch_semaphore_t mainQueueContinued = dispatch_semaphore_create(0);
    __block long waitResult = -1;
    OCMStub([mock setConfiguration:[OCMArg any]]).andDo(^(NSInvocation *invocation) {
        // configureKits holds kitsSemaphore here. Make a replay run before
        // the main-queue work that this background configuration needs.
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->kitContainer scheduleConsentReplayForKit:registration];
            dispatch_async(dispatch_get_main_queue(), ^{
                dispatch_semaphore_signal(mainQueueContinued);
            });
        });
        waitResult = dispatch_semaphore_wait(mainQueueContinued, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
    });
    XCTestExpectation *configured = [self expectationWithDescription:@"Background configuration completed"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        [self->kitContainer configureKits:configuration];
        dispatch_async(dispatch_get_main_queue(), ^{ [configured fulfill]; });
    });
    [self waitForExpectations:@[configured] timeout:5];
    XCTAssertEqual(waitResult, 0L, @"Consent replay must not block the main queue on kitsSemaphore");
    [mock stopMocking];
}

- (void)testConsentReplayDropsStaleWrappersUsersAndDisabledKits {
    MPKitRegister *registration = [self registerConsentReplayTestKit];
    MPConsentReplayTestKit *kit = [[MPConsentReplayTestKit alloc] init];
    [kit didFinishLaunchingWithConfiguration:@{}];
    registration.wrapperInstance = kit;
    kitContainer.kitConfigurations[@123456] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @123456}];
    [MPPersistenceUtilities setDeviceConsentState:[self consentStateWithMarketing:NO includeCCPA:NO]];
    [kitContainer scheduleConsentReplayForKit:registration];
    registration.wrapperInstance = [[MPConsentReplayTestKit alloc] init];
    [self drainConsentReplayQueue];
    XCTAssertEqual(kit.receivedConsent.count, 0U);
    registration.wrapperInstance = kit;
    [kitContainer scheduleConsentReplayForKit:registration];
    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;
    NSNumber *originalId = user.userId;
    [user setValue:@(originalId.longLongValue + 1) forKey:@"userId"];
    [self drainConsentReplayQueue];
    XCTAssertEqual(kit.receivedConsent.count, 0U);
    [user setValue:originalId forKey:@"userId"];
    [kitContainer scheduleConsentReplayForKit:registration];
    kitContainer.disabledKits = @[@123456];
    [self drainConsentReplayQueue];
    XCTAssertEqual(kit.receivedConsent.count, 0U);
}

- (void)testConsentReplayRequiresExplicitOptIn {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"OtherKit" className:@"MPLegacyConsentTestKit"];
    MPLegacyConsentTestKit *legacy = [[MPLegacyConsentTestKit alloc] init];
    registration.wrapperInstance = legacy;
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    [legacy didFinishLaunchingWithConfiguration:@{}];
    kitContainer.kitConfigurations[@123457] = [[MPKitConfiguration alloc] initWithDictionary:@{@"id": @123457}];
    [MPPersistenceUtilities setDeviceConsentState:[self consentStateWithMarketing:YES includeCCPA:NO]];
    [kitContainer scheduleConsentReplayForKit:registration];
    [self drainConsentReplayQueue];
    XCTAssertEqual(legacy.consentCalls, 0U);

    id wrapper = OCMProtocolMock(@protocol(MPKitProtocol));
    OCMStub([wrapper supportsConsentStateReplay]).andReturn(NO);
    OCMStub([wrapper started]).andReturn(YES);
    registration.wrapperInstance = wrapper;
    OCMReject([(id<MPKitProtocol>)wrapper setConsentState:[OCMArg any]]);
    [kitContainer scheduleConsentReplayForKit:registration];
    [self drainConsentReplayQueue];
}


- (void)testCachedConfigurationAndDelayedActivationReplayConsent {
    for (NSString *className in @[@"MPConsentReplayTestKit", @"MPDelayedConsentReplayTestKit"]) {
        MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ConsentReplayTest" className:className];
        self.consentTestRegister = registration;
        [MPKitContainer_PRIVATE registerKit:registration];
        [MPPersistenceUtilities setDeviceConsentState:[self consentStateWithMarketing:NO includeCCPA:NO]];
        id defaults = OCMPartialMock(MPUserDefaultsConnector.userDefaults);
        NSArray *cachedConfiguration = @[@{@"id": @123456, @"as": @{@"test": @YES}}];
        OCMStub([defaults getKitConfigurations]).andReturn(cachedConfiguration);
        kitContainer.kitsInitialized = NO;
        [kitContainer initializeKits];
        [self drainConsentReplayQueue];
        MPConsentReplayTestKit *kit = (id)registration.wrapperInstance;
        XCTAssertNotNil(kit);
        if ([className isEqualToString:@"MPDelayedConsentReplayTestKit"]) {
            XCTAssertEqual(kit.receivedConsent.count, 0U);
            [kit start];
            [self drainConsentReplayQueue];
        }
        XCTAssertGreaterThan(kit.receivedConsent.count, 0U);
        XCTAssertFalse(kit.receivedConsent.lastObject.gdprConsentState[@"marketing"].consented);
        [defaults stopMocking];
        [MPKitContainer_PRIVATE removeRegisteredKit:registration];
    }
}


- (void)testUnconfiguredKitDoesNotReceiveUnfilteredConsent {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"Unconfigured" className:@"MPConsentReplayTestKit"];
    MPKitFilter *filter = [kitContainer filter:registration forConsentState:[self consentStateWithMarketing:YES includeCCPA:YES]];
    XCTAssertTrue(filter.shouldFilter);
    XCTAssertNil(filter.forwardConsentState);
}

#pragma mark Kit launch reentry

- (void)testConsentReadDuringKitLaunchFromServerConfigDoesNotBlockMainThread {
    MPKitRegister *reader = [[MPKitRegister alloc] initWithName:@"LaunchConsentReader" className:@"MPLaunchConsentReaderTestKit"];
    self.consentTestRegister = reader;
    [MPKitContainer_PRIVATE registerKit:reader];
    atomic_store(&gLaunchConsentEntered, false);
    atomic_store(&gLaunchConsentReturned, false);
    id adapter = kitContainer.executionAdapter;
    dispatch_semaphore_t kitsSemaphore = (dispatch_semaphore_t)object_getIvar(adapter, class_getInstanceVariable([adapter class], "kitsSemaphore"));
    XCTAssertNotNil(kitsSemaphore);

    // On a regression the main thread never returns from configureKits:, so a watchdog releases
    // kitsSemaphore once to turn the hang into a failure.
    __block BOOL released = NO;
    dispatch_semaphore_t configureReturned = dispatch_semaphore_create(0);
    dispatch_semaphore_t watchdogFinished = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        if (dispatch_semaphore_wait(configureReturned, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) != 0 &&
            atomic_load(&gLaunchConsentEntered) && !atomic_load(&gLaunchConsentReturned)) {
            released = YES;
            dispatch_semaphore_signal(kitsSemaphore);
        }
        dispatch_semaphore_signal(watchdogFinished);
    });

    // A kit that is not running yet (e.g. on a fresh install) is launched inside configureKits:.
    [kitContainer configureKits:@[@{@"id": @123458, @"as": @{@"key": @"value"}}]];
    dispatch_semaphore_signal(configureReturned);
    dispatch_semaphore_wait(watchdogFinished, DISPATCH_TIME_FOREVER);
    if (released) {
        dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW);
    }

    XCTAssertTrue(atomic_load(&gLaunchConsentEntered));
    XCTAssertFalse(released, @"consentState blocked on kitsSemaphore held by configureKits:");
}

- (void)testReconfigureKitsDuringKitLaunchFromServerConfigDoesNotBlockMainThread {
    MPKitRegister *reconfigurer = [[MPKitRegister alloc] initWithName:@"LaunchReconfigurer" className:@"MPLaunchReconfigureTestKit"];
    self.consentTestRegister = reconfigurer;
    [MPKitContainer_PRIVATE registerKit:reconfigurer];
    atomic_store(&gLaunchReconfigureEntered, false);
    atomic_store(&gLaunchReconfigureReturned, false);
    id adapter = kitContainer.executionAdapter;
    dispatch_semaphore_t kitsSemaphore = (dispatch_semaphore_t)object_getIvar(adapter, class_getInstanceVariable([adapter class], "kitsSemaphore"));
    XCTAssertNotNil(kitsSemaphore);

    // On a regression the main thread never returns from configureKits:, so a watchdog releases
    // kitsSemaphore once to turn the hang into a failure.
    __block BOOL released = NO;
    dispatch_semaphore_t configureReturned = dispatch_semaphore_create(0);
    dispatch_semaphore_t watchdogFinished = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        if (dispatch_semaphore_wait(configureReturned, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) != 0 &&
            atomic_load(&gLaunchReconfigureEntered) && !atomic_load(&gLaunchReconfigureReturned)) {
            released = YES;
            dispatch_semaphore_signal(kitsSemaphore);
        }
        dispatch_semaphore_signal(watchdogFinished);
    });

    [kitContainer configureKits:@[@{@"id": @123460, @"as": @{@"key": @"value"}}]];
    dispatch_semaphore_signal(configureReturned);
    dispatch_semaphore_wait(watchdogFinished, DISPATCH_TIME_FOREVER);
    if (released) {
        dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW);
    }
    // Let the deferred reconfigure run against this container rather than during a later test.
    [self drainConsentReplayQueue];

    XCTAssertTrue(atomic_load(&gLaunchReconfigureEntered));
    XCTAssertFalse(released, @"reconfigureKits blocked on kitsSemaphore held by configureKits:");
}

- (void)testActiveKitsRegistryWithoutWaitingReturnsRegistryWhenUnlocked {
    [self registerConsentReplayTestKit];
    [kitContainer configureKits:@[@{@"id": @123456, @"as": @{@"test": @YES}}]];

    NSArray *activeKits = [kitContainer activeKitsRegistryWithoutWaiting];

    XCTAssertGreaterThan(activeKits.count, 0);
    XCTAssertEqualObjects(activeKits, [kitContainer activeKitsRegistry]);
}

#pragma mark Kit exceptions during configuration

- (void)testKitRaisingFromSetConfigurationDoesNotLeaveKitsSemaphoreHeld {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"RaisingConfiguration" className:@"MPRaisingConfigurationTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    id adapter = kitContainer.executionAdapter;
    dispatch_semaphore_t kitsSemaphore = (dispatch_semaphore_t)object_getIvar(adapter, class_getInstanceVariable([adapter class], "kitsSemaphore"));
    XCTAssertNotNil(kitsSemaphore);

    // The first pass launches the kit; the second sends setConfiguration: to the running kit.
    NSArray *configurations = @[@{@"id": @123459, @"as": @{@"key": @"value"}}];
    [kitContainer configureKits:configurations];
    XCTAssertNoThrow([kitContainer configureKits:configurations]);

    BOOL acquired = dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW) == 0;
    XCTAssertTrue(acquired, @"kitsSemaphore left held after a kit raised inside configureKits:");
    if (acquired) {
        dispatch_semaphore_signal(kitsSemaphore);
    }
}

- (void)testKitRaisingFromStartedDoesNotLeaveKitsSemaphoreHeld {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"RaisingStarted" className:@"MPRaisingStartedTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    id adapter = kitContainer.executionAdapter;
    dispatch_semaphore_t kitsSemaphore = (dispatch_semaphore_t)object_getIvar(adapter, class_getInstanceVariable([adapter class], "kitsSemaphore"));
    XCTAssertNotNil(kitsSemaphore);

    // The first pass reads started after launching the kit, the second while listing the active kits.
    NSArray *configurations = @[@{@"id": @123461, @"as": @{@"key": @"value"}}];
    for (NSUInteger pass = 0; pass < 2; pass++) {
        XCTAssertNoThrow([kitContainer configureKits:configurations]);
        BOOL acquired = dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW) == 0;
        XCTAssertTrue(acquired, @"kitsSemaphore left held after a kit raised from started (pass %lu)", (unsigned long)pass);
        // Release a leaked hold too, so work this container queued cannot block later tests.
        dispatch_semaphore_signal(kitsSemaphore);
        if (!acquired) {
            break;
        }
    }
    [self drainConsentReplayQueue];
}

- (void)testKitsInitializedBlockQueryingKitsFromServerConfigDoesNotBlockMainThread {
    [self registerConsentReplayTestKit];
    atomic_store(&gKitsInitializedBlockEntered, false);
    atomic_store(&gKitsInitializedBlockReturned, false);
    id adapter = kitContainer.executionAdapter;
    dispatch_semaphore_t kitsSemaphore = (dispatch_semaphore_t)object_getIvar(adapter, class_getInstanceVariable([adapter class], "kitsSemaphore"));
    XCTAssertNotNil(kitsSemaphore);

    // With nothing cached (a fresh install) the block waits for the first server configuration.
    kitContainer.kitsInitialized = NO;
    [[MParticle sharedInstance] onKitsInitialized:^{
        atomic_store(&gKitsInitializedBlockEntered, true);
        (void)[[MParticle sharedInstance] isKitActive:@123456];
        atomic_store(&gKitsInitializedBlockReturned, true);
    }];

    // On a regression the main thread never returns from configureKits:, so a watchdog releases
    // kitsSemaphore once to turn the hang into a failure.
    __block BOOL released = NO;
    dispatch_semaphore_t configureReturned = dispatch_semaphore_create(0);
    dispatch_semaphore_t watchdogFinished = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        if (dispatch_semaphore_wait(configureReturned, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) != 0 &&
            atomic_load(&gKitsInitializedBlockEntered) && !atomic_load(&gKitsInitializedBlockReturned)) {
            released = YES;
            dispatch_semaphore_signal(kitsSemaphore);
        }
        dispatch_semaphore_signal(watchdogFinished);
    });

    [kitContainer configureKits:@[@{@"id": @123456, @"as": @{@"test": @YES}}]];
    dispatch_semaphore_signal(configureReturned);
    dispatch_semaphore_wait(watchdogFinished, DISPATCH_TIME_FOREVER);
    if (released) {
        dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW);
    }
    [self drainConsentReplayQueue];

    XCTAssertTrue(atomic_load(&gKitsInitializedBlockEntered));
    XCTAssertFalse(released, @"An onKitsInitialized: block blocked on kitsSemaphore held by configureKits:");
}

#pragma mark Kit batching

- (void)testHasKitBatchingKitsFollowsActiveKits {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"BatchingTest" className:@"MPBatchingTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];

    XCTAssertFalse([kitContainer hasKitBatchingKits]);

    [kitContainer configureKits:@[@{@"id": @123462, @"as": @{@"test": @YES}}]];
    XCTAssertTrue([kitContainer hasKitBatchingKits]);

    [kitContainer configureKits:@[]];
    XCTAssertFalse([kitContainer hasKitBatchingKits]);
}

#pragma mark Scoped placement screen view ID forwarding

- (void)testForwardSDKCallReestablishesScopedPlacementScreenViewIdForActiveKit {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];

    gCapturedScopedScreenViewIds = [NSMutableArray array];
    XCTestExpectation *invocationsDone = [self expectationWithDescription:@"both placement calls reach kit"];
    invocationsDone.expectedFulfillmentCount = 2;
    gOnScopedPlacementInvoked = ^{
        [invocationsDone fulfill];
    };

    uint64_t generation = [[MParticle sharedInstance].stateMachine screenViewIdGeneration];

    MPForwardQueueParameters *placementParams = [[MPForwardQueueParameters alloc] init];
    [placementParams addParameter:@"placement-1"];
    [placementParams addParameter:@{}];
    [placementParams addParameter:nil];
    [placementParams addParameter:nil];
    [placementParams addParameter:nil];
    [placementParams addParameter:nil];
    placementParams.scopedScreenViewId = @"sv-active-1";
    placementParams.scopedScreenViewIdGeneration = @(generation);

    [kitContainer forwardSDKCall:@selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:)
                           event:nil
                      parameters:placementParams
                     messageType:MPMessageTypeEvent
                        userInfo:nil];

    MPForwardQueueParameters *shoppableParams = [[MPForwardQueueParameters alloc] init];
    [shoppableParams addParameter:@"shoppable-1"];
    [shoppableParams addParameter:@{}];
    [shoppableParams addParameter:nil];
    [shoppableParams addParameter:nil];
    shoppableParams.scopedScreenViewId = @"sv-shoppable-1";
    shoppableParams.scopedScreenViewIdGeneration = @(generation);

    [kitContainer forwardSDKCall:@selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:)
                           event:nil
                      parameters:shoppableParams
                     messageType:MPMessageTypeEvent
                        userInfo:nil];

    [self waitForExpectations:@[invocationsDone] timeout:5.0];
    gOnScopedPlacementInvoked = nil;

    XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[@"sv-active-1", @"sv-shoppable-1"]));
    XCTAssertNil([[MParticle sharedInstance] mp_currentScopedPlacementScreenViewId]);
}

- (void)testForwardSDKCallReplayReestablishesScopedPlacementScreenViewIdAndDropsStaleGeneration {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    kitContainer.kitsInitialized = NO;

    gCapturedScopedScreenViewIds = [NSMutableArray array];
    XCTestExpectation *replaysDone = [self expectationWithDescription:@"both queued placement calls replay"];
    replaysDone.expectedFulfillmentCount = 2;
    gOnScopedPlacementInvoked = ^{
        [replaysDone fulfill];
    };

    uint64_t generation = [[MParticle sharedInstance].stateMachine screenViewIdGeneration];

    MPForwardQueueParameters *validQueued = [[MPForwardQueueParameters alloc] init];
    [validQueued addParameter:@"queued-valid"];
    [validQueued addParameter:@{}];
    [validQueued addParameter:nil];
    [validQueued addParameter:nil];
    [validQueued addParameter:nil];
    [validQueued addParameter:nil];
    validQueued.scopedScreenViewId = @"sv-queued-valid";
    validQueued.scopedScreenViewIdGeneration = @(generation);

    MPForwardQueueParameters *staleQueued = [[MPForwardQueueParameters alloc] init];
    [staleQueued addParameter:@"queued-stale"];
    [staleQueued addParameter:@{}];
    [staleQueued addParameter:nil];
    [staleQueued addParameter:nil];
    [staleQueued addParameter:nil];
    [staleQueued addParameter:nil];
    staleQueued.scopedScreenViewId = @"sv-queued-stale";
    staleQueued.scopedScreenViewIdGeneration = @(generation + 1);

    SEL placementSel = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    [kitContainer forwardSDKCall:placementSel event:nil parameters:validQueued messageType:MPMessageTypeEvent userInfo:nil];
    [kitContainer forwardSDKCall:placementSel event:nil parameters:staleQueued messageType:MPMessageTypeEvent userInfo:nil];

    [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];
    [self waitForExpectations:@[replaysDone] timeout:5.0];
    gOnScopedPlacementInvoked = nil;

    XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[@"sv-queued-valid", [NSNull null]]));
    XCTAssertNil([[MParticle sharedInstance] mp_currentScopedPlacementScreenViewId]);
}

- (void)testForwardSDKCallResolvesWrapperRouteKeyScreenViewIdAndEnforcesDispatchGuards {
    MParticle *instance = [MParticle sharedInstance];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    MParticleUser *currentUser = instance.identity.currentUser;
    MPAutoScreenTracker *tracker = [MPAutoScreenTracker shared];

    SEL reportSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    XCTAssertTrue([instance respondsToSelector:reportSelector]);

    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];

    BOOL wasEnabled = tracker.isEnabled;
    BOOL wasOptOut = stateMachine.optOut;
    NSNumber *originalUserId = currentUser.userId;
    BOOL (^previousSceneOverride)(UIWindowScene *) = MPAutoScreenTracker.isWindowSceneEligibleOverride;

    MPAutoScreenTracker.isWindowSceneEligibleOverride = ^BOOL(UIWindowScene *scene) { return YES; };
    stateMachine.optOut = NO;
    [currentUser setUserId:@101];
    [stateMachine clearScreenViewIds];
    [tracker resetAllState];
    [tracker configureWrapperEmitCallback:nil];
    [tracker attachStateMachine:stateMachine];
    [tracker setEnabled:YES installSwizzles:NO];

    UIViewController *hostController = [[UIViewController alloc] init];
    UIApplication *app = [MPApplication_PRIVATE sharedUIApplication];
    UIWindowScene *activeScene = app ? [MPAutoScreenTracker eligibleWindowSceneInApplication:app] : nil;
    UIWindow *window = activeScene
        ? [[UIWindow alloc] initWithWindowScene:activeScene]
        : [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    window.frame = activeScene ? activeScene.coordinateSpace.bounds : CGRectMake(0, 0, 320, 480);
    window.rootViewController = hostController;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];

    typedef void (*WrapperRouteIMP)(id, SEL, NSString * _Nullable, NSString * _Nullable, NSDictionary<NSString *, id> * _Nullable, UIViewController * _Nullable);
    WrapperRouteIMP reportIMP = (WrapperRouteIMP)[instance methodForSelector:reportSelector];
    SEL placementSel = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);

    MPForwardQueueParameters * (^makeParams)(NSString *, NSString *, uint64_t, NSNumber *, NSString *) =
        ^MPForwardQueueParameters *(NSString *identifier,
                                    NSString *nativeScreenViewId,
                                    uint64_t generation,
                                    NSNumber *userId,
                                    NSString *routeKey) {
            MPForwardQueueParameters *params = [[MPForwardQueueParameters alloc] init];
            [params addParameter:identifier];
            [params addParameter:@{}];
            [params addParameter:nil];
            [params addParameter:nil];
            [params addParameter:nil];
            [params addParameter:nil];
            params.scopedScreenViewId = nativeScreenViewId;
            params.scopedScreenViewIdGeneration = @(generation);
            params.scopedScreenViewIdUserId = userId;
            if (routeKey != nil) {
                MPForwardQueueParametersSetWrapperRouteKey(params, routeKey);
            }
            return params;
        };

    @try {
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/1", @{@"sku": @"1"}, hostController);

        dispatch_queue_t messageQueue = [MParticle messageQueue];
        if (messageQueue != nil) {
            dispatch_semaphore_t drained = dispatch_semaphore_create(0);
            dispatch_async(messageQueue, ^{
                dispatch_semaphore_signal(drained);
            });
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
            while (dispatch_semaphore_wait(drained, DISPATCH_TIME_NOW) != 0 &&
                   [[NSDate date] compare:deadline] == NSOrderedAscending) {
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
            }
        }

        NSString *routeScreenViewId = [tracker screenViewIdForWrapperRouteKey:@"/product/1" stateMachine:stateMachine];
        XCTAssertNotNil(routeScreenViewId);
        XCTAssertNotEqualObjects(routeScreenViewId, @"sv-native-reported");

        uint64_t generation = [stateMachine screenViewIdGeneration];

        // Phase 1: with AutoLogPageView on (no manual latch, not opted out), reported route overrides
        // native ID, unknown route omits screen_view_id, nil/blank route falls back to native ID,
        // and stale generation drops both route and native IDs.
        gCapturedScopedScreenViewIds = [NSMutableArray array];
        XCTestExpectation *phase1Done = [self expectationWithDescription:@"phase 1 placement calls reach kit"];
        phase1Done.expectedFulfillmentCount = 5;
        gOnScopedPlacementInvoked = ^{
            [phase1Done fulfill];
        };

        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-reported", @"sv-native-reported", generation, @101, @"/product/1")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-unreported", @"sv-native-unreported", generation, @101, @"/product/unreported")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-none", @"sv-native-none", generation, @101, nil)
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-blank", @"sv-native-blank", generation, @101, @"")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-stale-gen", @"sv-native-stale-gen", generation + 1, @101, @"/product/1")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];

        [self waitForExpectations:@[phase1Done] timeout:5.0];
        gOnScopedPlacementInvoked = nil;
        XCTAssertEqualObjects(gCapturedScopedScreenViewIds,
                              (@[routeScreenViewId, [NSNull null], @"sv-native-none", @"sv-native-blank", [NSNull null]]));

        [tracker setEnabled:NO installSwizzles:NO];
        gCapturedScopedScreenViewIds = [NSMutableArray array];
        XCTestExpectation *phase1bDone = [self expectationWithDescription:@"phase 1b auto-off placement reaches kit"];
        gOnScopedPlacementInvoked = ^{
            [phase1bDone fulfill];
        };
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-flag-off", @"sv-native-flag-off", generation, @101, @"/product/unreported")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        [self waitForExpectations:@[phase1bDone] timeout:5.0];
        gOnScopedPlacementInvoked = nil;
        XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[@"sv-native-flag-off"]));
        [tracker setEnabled:YES installSwizzles:NO];

        __block BOOL simulateManualLatch = YES;
        [tracker configureCallbacksWithIsOptedOut:nil
                                  isManualLatched:^BOOL { return simulateManualLatch; }
                                             emit:nil];
        gCapturedScopedScreenViewIds = [NSMutableArray array];
        XCTestExpectation *phase1cDone = [self expectationWithDescription:@"phase 1c manual-latch placement reaches kit"];
        gOnScopedPlacementInvoked = ^{
            [phase1cDone fulfill];
        };
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-manual", @"sv-manual-page", generation, @101, @"/product/unreported")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        [self waitForExpectations:@[phase1cDone] timeout:5.0];
        gOnScopedPlacementInvoked = nil;
        XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[@"sv-manual-page"]));
        simulateManualLatch = NO;
        [tracker resetManualLatchedProvider];

        // Phase 2: user mismatch drops both route and native IDs.
        [currentUser setUserId:@202];
        gCapturedScopedScreenViewIds = [NSMutableArray array];
        XCTestExpectation *phase2Done = [self expectationWithDescription:@"phase 2 user mismatch placement reaches kit"];
        gOnScopedPlacementInvoked = ^{
            [phase2Done fulfill];
        };

        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-wrong-user", @"sv-native-wrong-user", generation, @101, @"/product/1")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];

        [self waitForExpectations:@[phase2Done] timeout:5.0];
        gOnScopedPlacementInvoked = nil;
        XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[[NSNull null]]));
        [currentUser setUserId:@101];

        // Phase 3: opt-out drops both route and native IDs even with current generation and user.
        stateMachine.optOut = YES;
        uint64_t optOutGeneration = [stateMachine screenViewIdGeneration];
        gCapturedScopedScreenViewIds = [NSMutableArray array];
        XCTestExpectation *phase3Done = [self expectationWithDescription:@"phase 3 opt-out placement reaches kit"];
        gOnScopedPlacementInvoked = ^{
            [phase3Done fulfill];
        };

        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"route-opt-out", @"sv-native-optout", optOutGeneration, @101, @"/product/1")
                         messageType:MPMessageTypeEvent
                            userInfo:nil];

        [self waitForExpectations:@[phase3Done] timeout:5.0];
        gOnScopedPlacementInvoked = nil;
        XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[[NSNull null]]));
        XCTAssertNil([[MParticle sharedInstance] mp_currentScopedPlacementScreenViewId]);
    } @finally {
        gOnScopedPlacementInvoked = nil;
        MPAutoScreenTracker.isWindowSceneEligibleOverride = previousSceneOverride;
        [tracker resetManualLatchedProvider];
        [tracker setEnabled:wasEnabled installSwizzles:NO];
        [tracker resetAllState];
        [stateMachine clearScreenViewIds];
        stateMachine.optOut = wasOptOut;
        [currentUser setUserId:originalUserId];
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

- (void)testForwardSDKCallPreservesScopedScreenViewIdAcrossUserZeroStartupAndDropsUserChanges {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];

    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    MPIdentityApi *identity = [MParticle sharedInstance].identity;
    MParticleUser *originalUser = identity.currentUser;
    NSNumber *originalMpid = [MPPersistenceUtilities mpId];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    id previousLastIdentifiedDate = [userDefaults mpObjectForKey:kMPLastIdentifiedDate userId:@101];
    id previousIsLoggedIn = [userDefaults mpObjectForKey:kMPIsLoggedInKey userId:@101];
    BOOL wasOptOut = stateMachine.optOut;
    SEL placementSel = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);

    MParticleUser * (^makeUser)(NSNumber *) = ^MParticleUser *(NSNumber *userId) {
        MParticleUser *user = [[MParticleUser alloc] init];
        [user setUserId:userId];
        return user;
    };

    MPForwardQueueParameters * (^makeParams)(NSString *, NSString *, uint64_t, NSNumber *, NSNumber *) =
        ^MPForwardQueueParameters *(NSString *identifier,
                                    NSString *scopedId,
                                    uint64_t generation,
                                    NSNumber *userId,
                                    NSNumber *switchGeneration) {
            MPForwardQueueParameters *params = [[MPForwardQueueParameters alloc] init];
            [params addParameter:identifier];
            [params addParameter:@{}];
            [params addParameter:nil];
            [params addParameter:nil];
            [params addParameter:nil];
            [params addParameter:nil];
            params.scopedScreenViewId = scopedId;
            params.scopedScreenViewIdGeneration = @(generation);
            params.scopedScreenViewIdUserId = userId;
            if (switchGeneration != nil) {
                MPForwardQueueParametersSetScopedUserSwitchGeneration(params, switchGeneration.unsignedLongLongValue);
            }
            return params;
        };

    id (^dispatchAndWait)(MPForwardQueueParameters *, NSString *) =
        ^id (MPForwardQueueParameters *params, NSString *label) {
            gCapturedScopedScreenViewIds = [NSMutableArray array];
            XCTestExpectation *done = [self expectationWithDescription:label];
            gOnScopedPlacementInvoked = ^{
                [done fulfill];
            };
            [kitContainer forwardSDKCall:placementSel
                                   event:nil
                              parameters:params
                             messageType:MPMessageTypeEvent
                                userInfo:nil];
            [self waitForExpectations:@[done] timeout:5.0];
            gOnScopedPlacementInvoked = nil;
            XCTAssertEqual(gCapturedScopedScreenViewIds.count, (NSUInteger)1, @"%@", label);
            return gCapturedScopedScreenViewIds.firstObject;
        };

    @try {
        stateMachine.optOut = NO;
        uint64_t generation = [stateMachine screenViewIdGeneration];

        identity.currentUser = makeUser(@0);
        uint64_t startupSwitchGen = [identity mp_nonZeroUserSwitchGeneration];

        // Unknown startup user (0) transitioning to first real user (101) preserves the scoped ID.
        identity.currentUser = makeUser(@101);
        XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-zero-to-101", @"sv-from-user-zero", generation, @0, @(startupSwitchGen)),
                                              @"user 0 to 101 placement reaches kit"),
                              @"sv-from-user-zero");

        // Startup placement captured at 0, then 101 -> 202 before dispatch, drops the scoped ID.
        identity.currentUser = makeUser(@202);
        XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-zero-after-switch", @"sv-from-user-zero-switched", generation, @0, @(startupSwitchGen)),
                                              @"user 0 after 101->202 placement reaches kit"),
                              [NSNull null]);

        // Direct caller with user 0 and no switch generation keeps the base mismatch check.
        XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-zero-no-switch-gen", @"sv-user-zero-no-gen", generation, @0, nil),
                                              @"user 0 without switch gen placement reaches kit"),
                              [NSNull null]);

        // Startup placement captured at 0 across logout (from 0 or same-MPID logged-out -> logged-out) drops the ID.
        MPIdentityHTTPSuccessResponse *firstLogoutResponse = [[MPIdentityHTTPSuccessResponse alloc] init];
        firstLogoutResponse.mpid = @101;
        firstLogoutResponse.isLoggedIn = NO;
        id logoutNetwork = OCMClassMock([MPNetworkCommunication_PRIVATE class]);
        id logoutIdentityMock = OCMPartialMock(identity);
        OCMStub([logoutIdentityMock networkCommunication]).andReturn(logoutNetwork);
        OCMStub([(MPNetworkCommunication_PRIVATE *)logoutNetwork logout:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
            void (^__unsafe_unretained completion)(MPIdentityHTTPBaseSuccessResponse *, NSError *) = nil;
            [invocation getArgument:&completion atIndex:3];
            completion(firstLogoutResponse, nil);
        });
        @try {
            identity.currentUser = makeUser(@0);
            uint64_t beforeFirstLogoutGen = [identity mp_nonZeroUserSwitchGeneration];
            XCTestExpectation *firstLogoutDone = [self expectationWithDescription:@"logout from 0 completed"];
            [identity logout:[MPIdentityApiRequest requestWithEmptyUser] completion:^(MPIdentityApiResult *result, NSError *error) {
                XCTAssertNil(error);
                [firstLogoutDone fulfill];
            }];
            [self waitForExpectations:@[firstLogoutDone] timeout:5.0];
            XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-zero-first-logout", @"sv-user-zero-first-logout", generation, @0, @(beforeFirstLogoutGen)),
                                                  @"user 0 after logout from 0 reaches kit"),
                                  [NSNull null]);

            // Same-MPID logout when already logged out still advances the generation and drops the ID.
            MParticleUser *loggedOutUser = makeUser(@101);
            loggedOutUser.isLoggedIn = NO;
            identity.currentUser = loggedOutUser;
            uint64_t beforeSameMpidLogoutGen = [identity mp_nonZeroUserSwitchGeneration];
            XCTestExpectation *sameMpidLogoutDone = [self expectationWithDescription:@"same-MPID logout completed"];
            [identity logout:[MPIdentityApiRequest requestWithEmptyUser] completion:^(MPIdentityApiResult *result, NSError *error) {
                XCTAssertNil(error);
                [sameMpidLogoutDone fulfill];
            }];
            [self waitForExpectations:@[sameMpidLogoutDone] timeout:5.0];
            XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-zero-after-logout", @"sv-user-zero-logout", generation, @0, @(beforeSameMpidLogoutGen)),
                                                  @"user 0 after same-MPID logout reaches kit"),
                                  [NSNull null]);
        } @finally {
            [logoutIdentityMock stopMocking];
            [logoutNetwork stopMocking];
        }

        // Anonymous identify followed by same-MPID login drops the startup placement.
        MParticleUser *anonUser = makeUser(@101);
        anonUser.isLoggedIn = NO;
        identity.currentUser = anonUser;
        uint64_t beforeLoginGen = [identity mp_nonZeroUserSwitchGeneration];
        MParticleUser *loggedInUser = makeUser(@101);
        loggedInUser.isLoggedIn = YES;
        identity.currentUser = loggedInUser;
        XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-zero-after-login", @"sv-user-zero-login", generation, @0, @(beforeLoginGen)),
                                              @"user 0 after same-MPID login reaches kit"),
                              [NSNull null]);

        // Real user A transitioning to real user B still drops the scoped ID.
        identity.currentUser = makeUser(@202);
        XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-101-to-202", @"sv-user-101-to-202", generation, @101, nil),
                                              @"user 101 to 202 placement reaches kit"),
                              [NSNull null]);

        // Real user A transitioning back to 0 still drops the scoped ID.
        identity.currentUser = makeUser(@0);
        XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-101-to-0", @"sv-user-101-to-0", generation, @101, nil),
                                              @"user 101 to 0 placement reaches kit"),
                              [NSNull null]);

        // Opt-out still drops the scoped ID even when captured under user 0.
        stateMachine.optOut = YES;
        uint64_t optOutGeneration = [stateMachine screenViewIdGeneration];
        uint64_t optOutSwitchGen = [identity mp_nonZeroUserSwitchGeneration];
        identity.currentUser = makeUser(@101);
        XCTAssertEqualObjects(dispatchAndWait(makeParams(@"user-zero-opt-out", @"sv-user-zero-optout", optOutGeneration, @0, @(optOutSwitchGen)),
                                              @"opt-out user 0 placement reaches kit"),
                              [NSNull null]);

        XCTAssertNil([[MParticle sharedInstance] mp_currentScopedPlacementScreenViewId]);
    } @finally {
        gOnScopedPlacementInvoked = nil;
        stateMachine.optOut = wasOptOut;
        identity.currentUser = originalUser;
        if (originalMpid != nil) {
            [MPPersistenceUtilities setMpid:originalMpid];
        }
        [userDefaults setMPObject:previousLastIdentifiedDate forKey:kMPLastIdentifiedDate userId:@101];
        [userDefaults setMPObject:previousIsLoggedIn forKey:kMPIsLoggedInKey userId:@101];
    }
}

- (void)testForwardSDKCallReplayPreservesUserZeroStartupAndDropsAfterUserSwitch {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];

    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    MPIdentityApi *identity = [MParticle sharedInstance].identity;
    MParticleUser *originalUser = identity.currentUser;
    BOOL wasOptOut = stateMachine.optOut;
    SEL placementSel = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);

    MParticleUser * (^makeUser)(NSNumber *) = ^MParticleUser *(NSNumber *userId) {
        MParticleUser *user = [[MParticleUser alloc] init];
        [user setUserId:userId];
        return user;
    };

    MPForwardQueueParameters * (^makeParams)(NSString *, NSString *, uint64_t, uint64_t) =
        ^MPForwardQueueParameters *(NSString *identifier,
                                    NSString *scopedId,
                                    uint64_t generation,
                                    uint64_t switchGeneration) {
            MPForwardQueueParameters *params = [[MPForwardQueueParameters alloc] init];
            [params addParameter:identifier];
            [params addParameter:@{}];
            [params addParameter:nil];
            [params addParameter:nil];
            [params addParameter:nil];
            [params addParameter:nil];
            params.scopedScreenViewId = scopedId;
            params.scopedScreenViewIdGeneration = @(generation);
            params.scopedScreenViewIdUserId = @0;
            MPForwardQueueParametersSetScopedUserSwitchGeneration(params, switchGeneration);
            return params;
        };

    @try {
        stateMachine.optOut = NO;
        uint64_t generation = [stateMachine screenViewIdGeneration];

        // Queue while uninitialized under user 0; replay after 0 -> 101 preserves the ID.
        kitContainer.kitsInitialized = NO;
        identity.currentUser = makeUser(@0);
        uint64_t startupSwitchGen = [identity mp_nonZeroUserSwitchGeneration];
        gCapturedScopedScreenViewIds = [NSMutableArray array];
        XCTestExpectation *replayPreserved = [self expectationWithDescription:@"pre-init replay 0->101"];
        gOnScopedPlacementInvoked = ^{
            [replayPreserved fulfill];
        };
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"replay-zero-to-101", @"sv-replay-zero-to-101", generation, startupSwitchGen)
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        identity.currentUser = makeUser(@101);
        [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];
        [self waitForExpectations:@[replayPreserved] timeout:5.0];
        gOnScopedPlacementInvoked = nil;
        XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[@"sv-replay-zero-to-101"]));

        // Queue while uninitialized under user 0; replay after 0 -> 101 -> 202 drops the ID.
        kitContainer.kitsInitialized = NO;
        identity.currentUser = makeUser(@0);
        uint64_t switchedGen = [identity mp_nonZeroUserSwitchGeneration];
        gCapturedScopedScreenViewIds = [NSMutableArray array];
        XCTestExpectation *replayDropped = [self expectationWithDescription:@"pre-init replay 0->101->202"];
        gOnScopedPlacementInvoked = ^{
            [replayDropped fulfill];
        };
        [kitContainer forwardSDKCall:placementSel
                               event:nil
                          parameters:makeParams(@"replay-zero-after-switch", @"sv-replay-switched", generation, switchedGen)
                         messageType:MPMessageTypeEvent
                            userInfo:nil];
        identity.currentUser = makeUser(@101);
        identity.currentUser = makeUser(@202);
        [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];
        [self waitForExpectations:@[replayDropped] timeout:5.0];
        gOnScopedPlacementInvoked = nil;
        XCTAssertEqualObjects(gCapturedScopedScreenViewIds, (@[[NSNull null]]));
    } @finally {
        gOnScopedPlacementInvoked = nil;
        stateMachine.optOut = wasOptOut;
        identity.currentUser = originalUser;
    }
}

- (void)testSameUserLogoutStopsOnlyRadarKitExcludedAsAnonymousUser {
    MPKitRegister *radarRegistration = [[MPKitRegister alloc] initWithName:@"RadarAnonymousLogoutStopTest" className:@"MPRadarAnonymousLogoutStopTestKit"];
    self.consentTestRegister = radarRegistration;
    [MPKitContainer_PRIVATE registerKit:radarRegistration];

    MPKitRegister *otherRegistration = [[MPKitRegister alloc] initWithName:@"AnonymousLogoutStopTest" className:@"MPAnonymousLogoutStopTestKit"];
    self.identityTestRegister = otherRegistration;
    [MPKitContainer_PRIVATE registerKit:otherRegistration];

    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    BOOL previousLoggedIn = currentUser.isLoggedIn;
    __block NSNumber *inactiveKitCode = nil;
    id observer = [[NSNotificationCenter defaultCenter] addObserverForName:mParticleKitDidBecomeInactiveNotification
                                                                    object:nil
                                                                     queue:nil
                                                                usingBlock:^(NSNotification * _Nonnull note) {
        inactiveKitCode = note.userInfo[mParticleKitInstanceKey];
    }];
    @try {
        [currentUser setValue:@YES forKey:@"isLoggedIn"];
        NSArray<NSDictionary *> *configs = @[
            @{@"id": @(MPKitInstanceRadar), @"eau": @YES, @"as": @{@"test": @YES}},
            @{@"id": @123464, @"eau": @YES, @"as": @{@"test": @YES}}
        ];
        [kitContainer configureKits:configs];
        MPRadarAnonymousLogoutStopTestKit *radarKit = (MPRadarAnonymousLogoutStopTestKit *)radarRegistration.wrapperInstance;
        MPAnonymousLogoutStopTestKit *otherKit = (MPAnonymousLogoutStopTestKit *)otherRegistration.wrapperInstance;
        XCTAssertNotNil(radarKit);
        XCTAssertTrue(radarKit.started);
        XCTAssertNotNil(otherKit);
        XCTAssertTrue(otherKit.started);

        // Simulate logout retaining the same MPID (user becomes anonymous, reconfigureKits is skipped).
        [currentUser setValue:@NO forKey:@"isLoggedIn"];
        [kitContainer forwardIdentitySDKCall:@selector(onLogoutComplete:request:) kitHandler:^(id<MPKitProtocol> wrapper, MPKitConfiguration *config) {
            FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:currentUser kitConfiguration:config];
            FilteredMPIdentityApiRequest *filteredRequest = [[FilteredMPIdentityApiRequest alloc] initWithIdentityRequest:[MPIdentityApiRequest requestWithEmptyUser] kitConfiguration:config];
            [wrapper onLogoutComplete:filteredUser request:filteredRequest];
        }];

        // Radar is detached and torn down via teardownDetachedWrapperInstance:forIntegrationId:.
        XCTAssertEqual(radarKit.logoutCallCount, 0);
        XCTAssertEqual(radarKit.stopCallCount, 1);
        XCTAssertFalse(radarKit.started);
        XCTAssertNil(radarRegistration.wrapperInstance);
        XCTAssertEqualObjects(inactiveKitCode, @(MPKitInstanceRadar));

        // Other excludeAnonymousUsers kits keep their existing logout lifecycle untouched.
        XCTAssertEqual(otherKit.logoutCallCount, 0);
        XCTAssertEqual(otherKit.stopCallCount, 0);
        XCTAssertTrue(otherKit.started);
        XCTAssertEqual(otherRegistration.wrapperInstance, otherKit);

        // Logging back in should instantiate and start a fresh Radar wrapper instance.
        [currentUser setValue:@YES forKey:@"isLoggedIn"];
        [kitContainer configureKits:configs];
        MPRadarAnonymousLogoutStopTestKit *restartedRadarKit = (MPRadarAnonymousLogoutStopTestKit *)radarRegistration.wrapperInstance;
        XCTAssertNotNil(restartedRadarKit);
        XCTAssertNotEqual(restartedRadarKit, radarKit);
        XCTAssertTrue(restartedRadarKit.started);
    } @finally {
        [[NSNotificationCenter defaultCenter] removeObserver:observer];
        [currentUser setValue:@(previousLoggedIn) forKey:@"isLoggedIn"];
    }
}

#pragma mark Off-main kit configuration preparation

- (NSArray<NSDictionary *> *)syntheticLargeKitConfigurationsForKitId:(NSNumber *)kitId
                                                         filterCount:(NSUInteger)filterCount
                                                     projectionCount:(NSUInteger)projectionCount {
    NSMutableDictionary<NSString *, NSNumber *> *eventAttributeFilters =
        [[NSMutableDictionary alloc] initWithCapacity:filterCount];
    for (NSUInteger i = 0; i < filterCount; i++) {
        eventAttributeFilters[[NSString stringWithFormat:@"%lu", (unsigned long)(1000000 + i)]] = @(i % 2);
    }

    NSMutableArray<NSDictionary *> *projections = [[NSMutableArray alloc] initWithCapacity:projectionCount];
    for (NSUInteger i = 0; i < projectionCount; i++) {
        [projections addObject:@{
            @"id": @(i + 1),
            @"matches": @[
                @{
                    @"message_type": @4,
                    @"event": [NSString stringWithFormat:@"SyntheticEvent_%lu", (unsigned long)i],
                    @"attribute_key": [NSString stringWithFormat:@"attr_%lu", (unsigned long)i]
                }
            ],
            @"behavior": @{
                @"max_custom_params": @10,
                @"append_unmapped_as_is": @YES,
                @"is_default": @NO
            },
            @"action": @{
                @"outbound_message_type": @4,
                @"outbound_event_name": [NSString stringWithFormat:@"MappedEvent_%lu", (unsigned long)i],
                @"attribute_maps": @[
                    @{
                        @"match_type": @"String",
                        @"value": [NSString stringWithFormat:@"attr_%lu", (unsigned long)i],
                        @"projected_attribute_name": [NSString stringWithFormat:@"out_%lu", (unsigned long)i],
                        @"data_type": @1,
                        @"is_required": @NO
                    }
                ]
            }
        }];
    }

    return @[
        @{
            @"id": kitId,
            @"as": @{@"appKey": @"synthetic-key", @"mode": @"benchmark"},
            @"hs": @{@"ea": eventAttributeFilters},
            @"pr": projections
        }
    ];
}

- (void)testPrepareKitConfigurationsFiltersUnsupportedSideloadedAndMalformedEntries {
    NSArray *rawConfigurations = @[
        @"not-a-dictionary",
        @{@"id": @(1000000001), @"as": @{@"key": @"sideloaded"}},
        @{@"id": @999999, @"as": @{@"key": @"unsupported"}},
        @{@"id": @42, @"as": @{@"secretKey": @"synthetic-first", @"sendTransactionData": @"true"}},
        @{@"id": @42, @"as": @{@"secretKey": @"synthetic-second", @"sendTransactionData": @"false"}},
        @{@"id": @42, @"as": @{@"badDate": [NSDate date]}}
    ];

    NSArray *prepared = [kitContainer prepareKitConfigurations:rawConfigurations];

    XCTAssertEqual(prepared.count, rawConfigurations.count);
    XCTAssertFalse([prepared[0] isKindOfClass:[MPKitConfiguration class]]);
    XCTAssertFalse([prepared[1] isKindOfClass:[MPKitConfiguration class]]);
    XCTAssertFalse([prepared[2] isKindOfClass:[MPKitConfiguration class]]);
    XCTAssertTrue([prepared[3] isKindOfClass:[MPKitConfiguration class]]);
    XCTAssertTrue([prepared[4] isKindOfClass:[MPKitConfiguration class]]);
    XCTAssertEqualObjects(prepared[5], [NSNull null]);

    MPLog *silentLogger = [[MPLog alloc] initWithLogLevel:MPILogLevelNone];
    MPKitConfiguration *directFirst = [[MPKitConfiguration alloc] initWithDictionary:rawConfigurations[3] logger:silentLogger];
    MPKitConfiguration *directSecond = [[MPKitConfiguration alloc] initWithDictionary:rawConfigurations[4] logger:silentLogger];
    XCTAssertEqualObjects(((MPKitConfiguration *)prepared[3]).configurationHash, directFirst.configurationHash);
    XCTAssertEqualObjects(((MPKitConfiguration *)prepared[4]).configurationHash, directSecond.configurationHash);
    XCTAssertNotEqualObjects(((MPKitConfiguration *)prepared[3]).configurationHash,
                             ((MPKitConfiguration *)prepared[4]).configurationHash);
}

- (void)testPreparedKitConfigurationPreservesDeadlockSafetyOrderingAndTeardown {
    MPKitRegister *reader = [[MPKitRegister alloc] initWithName:@"LaunchConsentReader"
                                                      className:@"MPLaunchConsentReaderTestKit"];
    self.consentTestRegister = reader;
    [MPKitContainer_PRIVATE registerKit:reader];
    atomic_store(&gLaunchConsentEntered, false);
    atomic_store(&gLaunchConsentReturned, false);

    id adapter = kitContainer.executionAdapter;
    dispatch_semaphore_t kitsSemaphore =
        (dispatch_semaphore_t)object_getIvar(adapter, class_getInstanceVariable([adapter class], "kitsSemaphore"));
    XCTAssertNotNil(kitsSemaphore);

    kitContainer.kitsInitialized = NO;
    XCTestExpectation *initializedExpectation = [self expectationWithDescription:@"onKitsInitialized called"];
    __block BOOL initializedOnMain = NO;
    __block BOOL kitActiveInCallback = NO;
    __block BOOL watchdogReleased = NO;
    dispatch_semaphore_t callbackDone = dispatch_semaphore_create(0);
    dispatch_semaphore_t watchdogFinished = dispatch_semaphore_create(0);

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        if (dispatch_semaphore_wait(callbackDone, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)) != 0 &&
            atomic_load(&gLaunchConsentEntered) && !atomic_load(&gLaunchConsentReturned)) {
            watchdogReleased = YES;
            dispatch_semaphore_signal(kitsSemaphore);
        }
        dispatch_semaphore_signal(watchdogFinished);
    });

    [[MParticle sharedInstance] onKitsInitialized:^{
        initializedOnMain = [NSThread isMainThread];
        kitActiveInCallback = [[MParticle sharedInstance] isKitActive:@123458];
        dispatch_semaphore_signal(callbackDone);
        [initializedExpectation fulfill];
    }];

    NSDictionary *serverConfig = @{
        @"eks": @[@{@"id": @123458, @"as": @{@"key": @"value"}}],
        @"rp": @100
    };
    id<MPUserDefaultsConnectorProtocol> realConnector =
        (id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init];
    __block BOOL preparedOffMain = NO;
    __block NSArray *preparedSnapshot = nil;
    __block BOOL appliedOnMain = NO;
    XCTestExpectation *responseInitDone = [self expectationWithDescription:@"MPResponseConfig init finished"];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        preparedOffMain = ![NSThread isMainThread];
        preparedSnapshot = [realConnector prepareKitConfigurations:serverConfig[@"eks"]];
        dispatch_async(dispatch_get_main_queue(), ^{
            appliedOnMain = [NSThread isMainThread];
            [realConnector configureKits:serverConfig[@"eks"] preparedConfigurations:preparedSnapshot];
        });
        [responseInitDone fulfill];
    });

    [self waitForExpectations:@[initializedExpectation, responseInitDone] timeout:5.0];
    dispatch_semaphore_wait(watchdogFinished, DISPATCH_TIME_FOREVER);
    if (watchdogReleased) {
        dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW);
    }

    XCTAssertFalse(watchdogReleased, @"Prepared kit configuration deadlocked on kitsSemaphore");
    XCTAssertTrue(preparedOffMain, @"Preparation must run off the main thread");
    XCTAssertTrue(appliedOnMain, @"Application must run on the main thread");
    XCTAssertEqual(preparedSnapshot.count, 1U);
    XCTAssertTrue([preparedSnapshot[0] isKindOfClass:[MPKitConfiguration class]]);
    XCTAssertEqual(kitContainer.kitConfigurations[@123458], preparedSnapshot[0],
                   @"configureKits must reuse the off-main prepared MPKitConfiguration instance");
    XCTAssertTrue(atomic_load(&gLaunchConsentEntered));
    XCTAssertTrue(atomic_load(&gLaunchConsentReturned));
    XCTAssertTrue(initializedOnMain);
    XCTAssertTrue(kitActiveInCallback);

    // Removing the kit from server config tears it down and completes deferred teardown.
    XCTestExpectation *teardownDone = [self expectationWithDescription:@"removed kit torn down"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *emptyPrepared = [self->kitContainer prepareKitConfigurations:@[]];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->kitContainer configureKits:@[] preparedConfigurations:emptyPrepared];
            [MPKitContainer_PRIVATE notifyWhenKitTeardownComplete:dispatch_get_main_queue() block:^{
                [teardownDone fulfill];
            }];
        });
    });
    [self waitForExpectations:@[teardownDone] timeout:5.0];
    XCTAssertNil(reader.wrapperInstance);
}

- (void)testPreparedKitConfigurationReducesMainThreadTimeForLargeSyntheticConfig {
    // Warm up the kit so both measurements compare steady-state updates on the same running kit.
    [kitContainer configureKits:nil];
    NSArray<NSDictionary *> *warmupConfigs =
        [self syntheticLargeKitConfigurationsForKitId:@42 filterCount:2000 projectionCount:50];
    [kitContainer configureKits:warmupConfigs];

    const NSUInteger iterations = 5;
    double syncMainTotalMs = 0.0;
    for (NSUInteger i = 0; i < iterations; i++) {
        NSArray<NSDictionary *> *syncConfigs =
            [self syntheticLargeKitConfigurationsForKitId:@42 filterCount:(2000 + i) projectionCount:50];
        CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
        [kitContainer configureKits:syncConfigs];
        syncMainTotalMs += (CFAbsoluteTimeGetCurrent() - start) * 1000.0;
    }
    double syncMainAvgMs = syncMainTotalMs / (double)iterations;

    __block double offMainPrepareTotalMs = 0.0;
    __block double preparedMainTotalMs = 0.0;

    for (NSUInteger i = 0; i < iterations; i++) {
        NSArray<NSDictionary *> *iterConfigs =
            [self syntheticLargeKitConfigurationsForKitId:@42 filterCount:(2010 + i) projectionCount:50];
        XCTestExpectation *passDone = [self expectationWithDescription:@"prepared pass finished"];
        __block MPKitConfiguration *preparedObj = nil;
        __block MPKitConfiguration *appliedObj = nil;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            CFAbsoluteTime prepStart = CFAbsoluteTimeGetCurrent();
            NSArray *prepared = [self->kitContainer prepareKitConfigurations:iterConfigs];
            offMainPrepareTotalMs += (CFAbsoluteTimeGetCurrent() - prepStart) * 1000.0;
            preparedObj = (MPKitConfiguration *)prepared.firstObject;
            dispatch_async(dispatch_get_main_queue(), ^{
                CFAbsoluteTime applyStart = CFAbsoluteTimeGetCurrent();
                [self->kitContainer configureKits:iterConfigs preparedConfigurations:prepared];
                preparedMainTotalMs += (CFAbsoluteTimeGetCurrent() - applyStart) * 1000.0;
                appliedObj = self->kitContainer.kitConfigurations[@42];
                [passDone fulfill];
            });
        });
        [self waitForExpectations:@[passDone] timeout:10.0];
        XCTAssertTrue([preparedObj isKindOfClass:[MPKitConfiguration class]]);
        XCTAssertEqual(appliedObj, preparedObj,
                       @"Prepared pass must install the exact off-main MPKitConfiguration without re-parsing");
    }

    double offMainPrepareAvgMs = offMainPrepareTotalMs / (double)iterations;
    double preparedMainAvgMs = preparedMainTotalMs / (double)iterations;

    NSLog(@"KIT_CONFIG_PROFILE iterations=%lu sync_main_avg_ms=%.3f off_main_prepare_avg_ms=%.3f prepared_main_avg_ms=%.3f",
          (unsigned long)iterations, syncMainAvgMs, offMainPrepareAvgMs, preparedMainAvgMs);

    XCTAssertGreaterThan(offMainPrepareAvgMs, 0.0);
}

- (void)testColdStartTimeoutSkipsKitReplayAndAllowsSecondOffer {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];
    // Drain the replay scheduled by configureKits before resetting kitsInitialized to NO.
    XCTestExpectation *setupDrained = [self expectationWithDescription:@"configureKits replay drained"];
    dispatch_async(dispatch_get_main_queue(), ^{
        [setupDrained fulfill];
    });
    [self waitForExpectations:@[setupDrained] timeout:5.0];
    kitContainer.kitsInitialized = NO;

    id mockInstance = OCMPartialMock([MParticle sharedInstance]);
    [[[mockInstance stub] andReturn:kitContainer] kitContainer_PRIVATE];
    [[[mockInstance stub] andReturn:mockInstance] sharedInstance];

    __block NSInteger kitInvokedCount = 0;
    __block XCTestExpectation *secondOfferExp = nil;
    gOnScopedPlacementInvoked = ^{
        kitInvokedCount += 1;
        if (secondOfferExp) {
            [secondOfferExp fulfill];
        }
    };

    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.25];
    MPRokt *rokt = [[MPRokt alloc] init];
    @try {
        XCTestExpectation *failureExp = [self expectationWithDescription:@"cold-start timeout fires for queued kit placement"];
        __block NSInteger failureCount = 0;
        [rokt selectPlacements:@"real-container-timeout"
                    attributes:@{@"sandbox": @"true"}
                 embeddedViews:nil
                        config:nil
                       onEvent:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                failureCount += 1;
                [failureExp fulfill];
            }
        }];

        XCTestExpectation *queuedExp = [self expectationWithDescription:@"placement enqueued into real kit forward queue"];
        dispatch_async([MParticle messageQueue], ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                [queuedExp fulfill];
            });
        });
        [self waitForExpectations:@[queuedExp] timeout:5.0];
        XCTAssertEqual(kitContainer.forwardQueue.count, (NSUInteger)1);

        [self waitForExpectations:@[failureExp] timeout:5.0];
        XCTAssertEqual(failureCount, 1);

        // Late kits initialization replays the queue, but the timed-out placement must be skipped.
        kitContainer.kitsInitialized = YES;
        XCTestExpectation *replayedExp = [self expectationWithDescription:@"queued replay and kit dispatch drained"];
        dispatch_async(dispatch_get_main_queue(), ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    [replayedExp fulfill];
                });
            });
        });
        [self waitForExpectations:@[replayedExp] timeout:5.0];
        XCTAssertEqual(kitInvokedCount, 0, @"timed-out placement must not be invoked after kits initialize");

        // Second offer after the failure must reach the kit normally.
        secondOfferExp = [self expectationWithDescription:@"second offer delivered after timeout"];
        [rokt selectPlacements:@"second-offer-after-failure"
                    attributes:@{@"sandbox": @"true"}
                 embeddedViews:nil
                        config:nil
                       onEvent:nil];
        [self waitForExpectations:@[secondOfferExp] timeout:5.0];
        XCTAssertEqual(kitInvokedCount, 1);
        XCTAssertEqual(failureCount, 1, @"PlacementFailure must be emitted only once");
    } @finally {
        gOnScopedPlacementInvoked = nil;
        [MPRokt setColdStartTimeoutOverride:previousOverride];
        [mockInstance stopMocking];
    }
}

- (void)testColdStartTimelyConfigSendsOfferWithoutFailure {
    MPKitRegister *registration = [[MPKitRegister alloc] initWithName:@"ScopedPlacementTest" className:@"MPScopedPlacementTestKit"];
    self.consentTestRegister = registration;
    [MPKitContainer_PRIVATE registerKit:registration];
    [kitContainer configureKits:@[@{@"id": @123463, @"as": @{@"test": @YES}}]];
    XCTestExpectation *setupDrained = [self expectationWithDescription:@"configureKits replay drained"];
    dispatch_async(dispatch_get_main_queue(), ^{
        [setupDrained fulfill];
    });
    [self waitForExpectations:@[setupDrained] timeout:5.0];
    kitContainer.kitsInitialized = NO;

    id mockInstance = OCMPartialMock([MParticle sharedInstance]);
    [[[mockInstance stub] andReturn:kitContainer] kitContainer_PRIVATE];
    [[[mockInstance stub] andReturn:mockInstance] sharedInstance];

    XCTestExpectation *offerExp = [self expectationWithDescription:@"timely offer reaches kit"];
    __block NSInteger kitInvokedCount = 0;
    gOnScopedPlacementInvoked = ^{
        kitInvokedCount += 1;
        [offerExp fulfill];
    };

    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.8];
    MPRokt *rokt = [[MPRokt alloc] init];
    @try {
        XCTestExpectation *noFailureExp = [self expectationWithDescription:@"timely offer emits no PlacementFailure"];
        noFailureExp.inverted = YES;
        [rokt selectPlacements:@"timely-offer"
                    attributes:@{@"sandbox": @"true"}
                 embeddedViews:nil
                        config:nil
                       onEvent:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [noFailureExp fulfill];
            }
        }];

        kitContainer.kitsInitialized = YES;
        [self waitForExpectations:@[offerExp] timeout:5.0];
        XCTAssertEqual(kitInvokedCount, 1);

        [self waitForExpectations:@[noFailureExp] timeout:1.0];
    } @finally {
        gOnScopedPlacementInvoked = nil;
        [MPRokt setColdStartTimeoutOverride:previousOverride];
        [mockInstance stopMocking];
    }
}

@end
