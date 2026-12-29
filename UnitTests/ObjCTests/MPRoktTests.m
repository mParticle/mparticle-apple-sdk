#import <XCTest/XCTest.h>
#import <OCMock/OCMock.h>
@import RoktContracts;
#import "MParticle.h"
#import "MPBackendController.h"
#import "MParticleUser.h"
#import "MPIdentityApi.h"
#import "MPKitContainer+MParticlePrivate.h"
#import "MPIConstants.h"
#import "MPUserDefaultsConnector.h"
#import "MPAutoScreenTracker.h"
#import "MPRoktSession.h"
@import mParticle_Apple_SDK_Swift;

@interface MPRokt (MPRoktColdStartTests)
+ (NSTimeInterval)coldStartTimeoutOverride;
+ (void)setColdStartTimeoutOverride:(NSTimeInterval)override;
+ (NSTimeInterval)effectiveColdStartTimeout;
@end

@interface MPIdentityApi (MPRoktTests)
- (MPNetworkCommunication_PRIVATE *)networkCommunication;
@end

@interface MPKitContainer_PRIVATE (MParticlePrivateTests)
- (nullable NSDictionary *)launchConfigurationForKitCode:(nonnull NSNumber *)kitCode;
@end

@interface MPStateMachine_PRIVATE (MPRoktTests)
- (BOOL)mp_hasActivePlacementWindow;
- (BOOL)mp_shouldDeferEarlyPlacements;
@end

@interface MParticle (MPRoktTests)
- (nullable NSString *)mp_logWrapperScreen:(NSString *)screenName
                                attributes:(nullable NSDictionary<NSString *, id> *)attributes
                                controller:(nullable UIViewController *)controller
                                     scene:(nullable UIWindowScene *)scene
                                completion:(nullable void (^)(BOOL))completion;
- (void)mp_resolveEarlyPlacementScreenViewIdWithCallerId:(nullable NSString *)callerId
                                              completion:(void (^)(NSString * _Nullable screenViewId, BOOL cancelled))completion;
@end

@interface MPRoktModalHostViewController : UIViewController
@property (nonatomic, strong, nullable) UIViewController *stubbedPresentedController;
@property (nonatomic, weak, nullable) UIViewController *stubbedPresentingController;
@end

@implementation MPRoktModalHostViewController
- (UIViewController *)presentedViewController {
    return self.stubbedPresentedController ?: [super presentedViewController];
}
- (UIViewController *)presentingViewController {
    return self.stubbedPresentingController ?: [super presentingViewController];
}
@end

// Rokt kit identifier for testing
static NSNumber * const kTestRoktKitId = @181;

// Forward/drain values are ceilings: the wait returns as soon as it is satisfied, so they are
// paid only on failure. The negative value is spent in full on every run — keep it small.
static const NSTimeInterval kMPRoktForwardTimeout = 5.0;
static const NSTimeInterval kMPRoktNegativeTimeout = 0.3;
static const NSTimeInterval kMPRoktDrainTimeout = 5.0;

// Test helper class that simulates a kit with getSessionId and handleURLCallback methods
@interface MPRoktTestKitInstance : NSObject <MPRoktKitDispatchTarget>
@property (nonatomic, copy) NSString *sessionIdToReturn;
@property (nonatomic, strong) MPRoktSession *sessionToReturn;
@property (nonatomic, copy) NSString *lastDiagnosticCode;
@property (nonatomic, assign) BOOL handleURLCallbackReturn;
@property (nonatomic, strong) NSURL *lastHandleURLCallbackURL;
- (NSString *)getSessionId;
- (MPRoktSession *)getSession;
- (void)logMParticleApiDiagnostic:(NSString *)code;
- (BOOL)handleURLCallback:(NSURL *)url;
@end

@implementation MPRoktTestKitInstance
- (NSString *)getSessionId {
    return self.sessionIdToReturn;
}
- (MPRoktSession *)getSession {
    return self.sessionToReturn;
}
- (void)logMParticleApiDiagnostic:(NSString *)code {
    self.lastDiagnosticCode = code;
}
- (BOOL)handleURLCallback:(NSURL *)url {
    self.lastHandleURLCallbackURL = url;
    return self.handleURLCallbackReturn;
}
@end

@interface MPRoktNonconformingKitInstance : NSObject
@property (nonatomic, copy) NSString *sessionIdToReturn;
@property (nonatomic, strong) MPRoktSession *sessionToReturn;
@property (nonatomic, copy) NSString *lastDiagnosticCode;
@property (nonatomic, assign) BOOL handleURLCallbackReturn;
- (NSString *)getSessionId;
- (MPRoktSession *)getSession;
- (void)logMParticleApiDiagnostic:(NSString *)code;
- (BOOL)handleURLCallback:(NSURL *)url;
@end

@implementation MPRoktNonconformingKitInstance
- (NSString *)getSessionId {
    return self.sessionIdToReturn;
}
- (MPRoktSession *)getSession {
    return self.sessionToReturn;
}
- (void)logMParticleApiDiagnostic:(NSString *)code {
    self.lastDiagnosticCode = code;
}
- (BOOL)handleURLCallback:(NSURL *)url {
    return self.handleURLCallbackReturn;
}
@end

@interface MPRokt (Testing)
- (void)logRoktApiDiagnostic:(NSString *)code;
- (void)deferPlacementWithStateMachine:(id<MPStateMachineProtocol>)stateMachine
                    capturedGeneration:(uint64_t)capturedGeneration
                        capturedUserId:(NSNumber * _Nullable)capturedUserId
               placementCancelSequence:(uint64_t)capturedCancelSequence
                           forwardBody:(void (^)(NSString * _Nullable resolvedScreenViewId))forwardBody;
- (void)deferPlacementWithStateMachine:(id<MPStateMachineProtocol>)stateMachine
                    capturedGeneration:(uint64_t)capturedGeneration
                        capturedUserId:(NSNumber * _Nullable)capturedUserId
          capturedUserSwitchGeneration:(uint64_t)capturedUserSwitchGeneration
               placementCancelSequence:(uint64_t)capturedCancelSequence
                           forwardBody:(void (^)(NSString * _Nullable resolvedScreenViewId))forwardBody;
@end

@interface MParticleUser ()
- (void)setUserId:(NSNumber *)userId;
@end

@interface MPIdentityApi ()
@property (strong, readwrite, nonnull) MParticleUser *currentUser;
- (uint64_t)mp_nonZeroUserSwitchGeneration;
@end

@interface MParticle ()
@property (nonatomic, strong, readonly) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong, nonnull) MPBackendController_PRIVATE *backendController;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
+ (dispatch_queue_t)messageQueue;
@end

// A shared CI runner can miss a sub-second budget for work that hops through
// [MParticle messageQueue]. XCTest and OCMock both return as soon as the expectation
// is satisfied, so a generous ceiling costs nothing when the machine is fast and stops
// a slow moment from failing every async test in this class at once.
static const NSTimeInterval kMPRoktAsyncTimeout = 5.0;
// A rejection has to wait out its whole window to prove the call never came, so it
// stays tighter - but still five times the old budget.
static const NSTimeInterval kMPRoktRejectionWindow = 1.0;

@interface MPRoktTests : XCTestCase
@property (nonatomic, strong) MPRokt *rokt;
@property (nonatomic, strong) id mockRokt;
@property (nonatomic, strong) id mockInstance;
@property (nonatomic, strong) id mockContainer;
@property (nonatomic, strong) id identityMock;
@property (nonatomic, strong) id mockApiResult;
@end

@implementation MPRoktTests

- (void)setUp {
    [super setUp];
    self.rokt = [[MPRokt alloc] init];
    self.mockRokt = OCMPartialMock(self.rokt);
}

// Waits for work already queued on the SDK's message queue to finish, spinning the main
// run loop so blocks that queue back onto main can also complete. Bounded, so a wedged
// queue slows teardown instead of hanging the suite.
- (void)mp_drainSDKWork {
    dispatch_queue_t messageQueue = [MParticle messageQueue];
    if (messageQueue == nil) {
        return;
    }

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

- (void)tearDown {
    [self drainPendingAsyncWork];
    // Stop the partial mock before releasing the object it wraps, not after.
    [self.mockRokt stopMocking];
    self.rokt = nil;
    [self.mockInstance stopMocking];
    [self.mockContainer stopMocking];
    [self.identityMock stopMocking];
    [self.mockApiResult stopMocking];
    self.mockRokt = nil;
    self.mockInstance = nil;
    self.mockContainer = nil;
    self.identityMock = nil;
    self.mockApiResult = nil;
    [super tearDown];
}

/// Dispatched work can outlive its test: if a forward or clearSession block lands after tearDown
/// stops the mocks, OCMock raises on a queue XCTest cannot catch and the process aborts. Both
/// queues are serial, so a sentinel drains them; two passes, as either can dispatch onto the other.
- (void)drainPendingAsyncWork {
    for (NSUInteger pass = 0; pass < 2; pass++) {
        [self drainSerialQueue:[MParticle messageQueue] named:@"mParticle message queue"];
        [self drainMainQueue];
    }
}

- (void)drainSerialQueue:(dispatch_queue_t)queue named:(NSString *)name {
    dispatch_semaphore_t drained = dispatch_semaphore_create(0);
    dispatch_async(queue, ^{
        dispatch_semaphore_signal(drained);
    });
    // Bounded rather than dispatch_sync: a stalled queue should fail slowly, not deadlock the run.
    if (dispatch_semaphore_wait(drained, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktDrainTimeout * NSEC_PER_SEC))) != 0) {
        XCTFail(@"%@ did not drain within %.0fs; a dispatched block may outlive its mocks", name, kMPRoktDrainTimeout);
    }
}

- (void)drainMainQueue {
    // Tests run on the main thread, so spin the run loop instead of blocking on a semaphore.
    __block BOOL drained = NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        drained = YES;
    });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:kMPRoktDrainTimeout];
    while (!drained && [deadline timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    if (!drained) {
        XCTFail(@"main queue did not drain within %.0fs; a dispatched block may outlive its mocks", kMPRoktDrainTimeout);
    }
}

- (void)testSelectPlacementsSimpleWithValidParameters {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;

    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.identityMock = OCMClassMock([MPIdentityApi class]);
    OCMStub([(MParticle *)self.mockInstance identity]).andReturn(self.identityMock);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    [[[self.identityMock stub] andReturn:currentUser] currentUser];

    self.mockApiResult = OCMClassMock([MPIdentityApiResult class]);
    OCMStub([self.mockApiResult user]).andReturn(currentUser);
    
    [[[self.identityMock stub] andDo:^(NSInvocation *invocation) {
        void (^completion)(MPIdentityApiResult * _Nullable, NSError * _Nullable);
        [invocation getArgument:&completion atIndex:3];
        completion(self.mockApiResult, nil);
    }] identify:[OCMArg any] completion:[OCMArg any]];

    // Set up test parameters
    NSString *identifier = @"testView";
    NSDictionary *attributes = @{@"email": @"test@gmail.com", @"sandbox": @"false"};
    
    // Capture time before calling selectPlacements
    long long timeBeforeCall = (long long)([[NSDate date] timeIntervalSince1970] * 1000);
    
    // Set up expectations for kit container
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertEqualObjects(params[1], attributes);
        XCTAssertNil(params[2]);
        XCTAssertNil(params[3]);
        XCTAssertNil(params[4]);
        // Verify placement options
        RoktPlacementOptions *options = params[5];
        XCTAssertNotNil(options);
        XCTAssertTrue(options.jointSdkSelectPlacements >= timeBeforeCall);
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });
    
    // Execute method
    [self.rokt selectPlacements:identifier
                     attributes:attributes];
    
    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsExpandedWithValidParameters {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    
    // Set up test parameters
    NSString *identifier = @"testView";
    NSDictionary *attributes = @{@"key": @"value"};
    NSDictionary *finalAttributes = @{@"key": @"value"};
    RoktEmbeddedView *exampleView = [[RoktEmbeddedView alloc] initWithFrame:CGRectZero];
    NSDictionary *embeddedViews = @{@"placement": exampleView};
    
    // Create onEvent callback block
    void (^exampleOnEvent)(RoktEvent * _Nonnull) = ^(RoktEvent * _Nonnull event) {
        // Handle event
    };
    
    RoktConfigBuilder *builder = [[RoktConfigBuilder alloc] init];
    [builder colorMode:RoktColorModeDark];
    RoktCacheConfig *cacheConfig = [[RoktCacheConfig alloc] initWithCacheDuration:60*10 cacheAttributes:@{@"test": @"test"}];
    [builder cacheConfig:cacheConfig];
    RoktConfig *roktConfig = [builder build];
    
    // Capture time before calling selectPlacements
    long long timeBeforeCall = (long long)([[NSDate date] timeIntervalSince1970] * 1000);
    
    // Set up expectations for kit container
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertEqualObjects(params[1], finalAttributes);
        XCTAssertEqualObjects(params[2], embeddedViews);
        XCTAssertEqualObjects(params[3], roktConfig);
        XCTAssertNotNil(params[4]); // onEvent callback should be set
        // Verify placement options
        RoktPlacementOptions *options = params[5];
        XCTAssertNotNil(options);
        XCTAssertTrue(options.jointSdkSelectPlacements >= timeBeforeCall);
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });
    
    // Execute method
    [self.rokt selectPlacements:identifier
                     attributes:attributes
                  embeddedViews:embeddedViews
                         config:roktConfig
                        onEvent:exampleOnEvent];
    
    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsExpandedWithNilParameters {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    
    // Set up test parameters
    NSString *identifier = @"testView";
    
    // Set up expectations BEFORE calling selectPlacements
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    
    SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    NSDictionary *finalAttributes = @{};

    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertEqualObjects(params[1], finalAttributes);
        XCTAssertNil(params[2]);
        XCTAssertNil(params[3]);
        XCTAssertNil(params[4]);
        // Verify placement options exists
        RoktPlacementOptions *options = params[5];
        XCTAssertNotNil(options);
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });
    
    // Execute method with nil parameters
    [self.rokt selectPlacements:identifier
                     attributes:nil
                  embeddedViews:nil
                         config:nil
                        onEvent:nil];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    
    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)mp_stubSharedInstanceWithOriginalConfig:(NSArray *)kitConfig kitsInitialized:(BOOL)kitsInitialized {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    NSDictionary *roktConfiguration = nil;
    for (NSDictionary *configuration in kitConfig) {
        if ([configuration[@"id"] isEqualToNumber:kTestRoktKitId]) {
            roktConfiguration = configuration;
            break;
        }
    }
    [[[self.mockContainer stub] andReturn:roktConfiguration] launchConfigurationForKitCode:kTestRoktKitId];
    [[[self.mockContainer stub] andReturnValue:OCMOCK_VALUE(kitsInitialized)] kitsInitialized];
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
}

- (XCTestExpectation *)mp_expectSelectPlacementsForwardWithIdentifier:(NSString *)identifier
                                                   unmappedAttributes:(NSDictionary *)attributes {
    XCTestExpectation *expectation = [self expectationWithDescription:@"forwarded to kit container"];
    SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        NSDictionary *forwarded = params[1];
        for (NSString *key in attributes) {
            XCTAssertEqualObjects(forwarded[key], attributes[key], @"unmapped key %@ should be preserved", key);
        }
        XCTAssertNil(forwarded[@"sandbox"]);
        XCTAssertNotNil(params[5]);
        return YES;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    return expectation;
}

- (void)testSelectPlacementsSimpleWithNilMappingForwardsUnmappedAttributes {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSString *identifier = @"testView";
    NSDictionary *attributes = @{@"f.name": @"Brandon"};
    [self mp_expectSelectPlacementsForwardWithIdentifier:identifier unmappedAttributes:attributes];

    [self.rokt selectPlacements:identifier attributes:attributes];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsForwardsWhenOriginalConfigEmptyBeforeKitsInitialized {
    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:NO];
    NSDictionary *attributes = @{@"f.name": @"Brandon"};
    [self mp_expectSelectPlacementsForwardWithIdentifier:@"checkout" unmappedAttributes:attributes];

    [self.rokt selectPlacements:@"checkout" attributes:attributes];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsForwardsWhenKitsInitializedFromCacheButOriginalConfigEmpty {
    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:YES];
    NSDictionary *attributes = @{@"f.name": @"Brandon"};
    [self mp_expectSelectPlacementsForwardWithIdentifier:@"checkout" unmappedAttributes:attributes];

    [self.rokt selectPlacements:@"checkout" attributes:attributes];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsForwardsWhenOriginalConfigLacksKit181 {
    NSArray *kitConfig = @[@{@"id": @80, kMPRemoteConfigKitConfigurationKey: @{}}];
    [self mp_stubSharedInstanceWithOriginalConfig:kitConfig kitsInitialized:YES];
    NSDictionary *attributes = @{@"f.name": @"Brandon"};
    [self mp_expectSelectPlacementsForwardWithIdentifier:@"checkout" unmappedAttributes:attributes];

    [self.rokt selectPlacements:@"checkout" attributes:attributes];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsForwardsWhenKit181IsInOriginalConfigEvenWithoutAttributeMap {
    NSArray *kitConfig = @[@{
        @"id": kTestRoktKitId,
        kMPRemoteConfigKitConfigurationKey: @{}
    }];
    [self mp_stubSharedInstanceWithOriginalConfig:kitConfig kitsInitialized:YES];

    XCTestExpectation *expectation = [self expectationWithDescription:@"forwarded to kit container"];
    SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg isNotNil]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [self.rokt selectPlacements:@"checkout" attributes:@{@"f.name": @"Brandon"}];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsWithNilMappingDoesNotInvokeOnEventWithPlacementFailure {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSString *identifier = @"testView";
    NSDictionary *attributes = @{@"f.name": @"Brandon"};
    XCTestExpectation *forwarded = [self mp_expectSelectPlacementsForwardWithIdentifier:identifier unmappedAttributes:attributes];

    XCTestExpectation *noFailure = [self expectationWithDescription:@"onEvent must not fire from core"];
    noFailure.inverted = YES;

    [self.rokt selectPlacements:identifier
                     attributes:attributes
                  embeddedViews:nil
                         config:nil
                        onEvent:^(RoktEvent * _Nonnull event) {
        [noFailure fulfill];
    }];

    [self waitForExpectations:@[forwarded] timeout:kMPRoktForwardTimeout];
    [self waitForExpectations:@[noFailure] timeout:kMPRoktNegativeTimeout];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsWithNilMappingAndNilOnEventDoesNotCrash {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSString *identifier = @"testView";
    NSDictionary *attributes = @{@"f.name": @"Brandon"};
    [self mp_expectSelectPlacementsForwardWithIdentifier:identifier unmappedAttributes:attributes];

    XCTAssertNoThrow([self.rokt selectPlacements:identifier attributes:attributes]);

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testPurchaseFinalized {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Set up test parameters
    NSString *identifier = @"testonversion";
    NSString *catalogItemId = @"testcatalogItemId";
    BOOL success = YES;
    
    // Set up expectations for kit container
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(purchaseFinalized:catalogItemId:success:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertEqualObjects(params[1], catalogItemId);
        XCTAssertEqualObjects(params[2], @(success));
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });
    
    // Execute method
    [[MParticle sharedInstance].rokt purchaseFinalized:identifier catalogItemId:catalogItemId success:success];
    
    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)testEventsWithIdentifier {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Set up test parameters
    NSString *identifier = @"testPlacementId";
    __block BOOL callbackInvoked = NO;
    __block RoktEvent *receivedEvent = nil;

    void (^onEventCallback)(RoktEvent *) = ^(RoktEvent *event) {
        callbackInvoked = YES;
        receivedEvent = event;
    };

    // Set up expectations for kit container
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(events:onEvent:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertEqualObjects(params[1], onEventCallback);
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    // Execute method
    [self.rokt events:identifier onEvent:onEventCallback];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)testEventsWithIdentifierWithNilCallback {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Set up test parameters
    NSString *identifier = @"testPlacementId";

    // Set up expectations for kit container
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(events:onEvent:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertNil(params[1]);
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    // Execute method with nil callback
    [self.rokt events:identifier onEvent:nil];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)testEventsWithIdentifierCallbackInvocation {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Set up test parameters
    NSString *identifier = @"testPlacementId";
    __block BOOL callbackInvoked = NO;
    __block RoktEvent *receivedEvent = nil;

    void (^onEventCallback)(RoktEvent *) = ^(RoktEvent *event) {
        callbackInvoked = YES;
        receivedEvent = event;
    };

    // Set up expectations for kit container to simulate callback invocation
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(events:onEvent:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        // Simulate the kit calling the callback
        void (^capturedCallback)(RoktEvent *) = params[1];
        if (capturedCallback) {
            RoktPlacementReady *testEvent = [[RoktPlacementReady alloc] initWithIdentifier:identifier];
            capturedCallback(testEvent);
        }
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    // Execute method
    [self.rokt events:identifier onEvent:onEventCallback];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify callback was invoked
    XCTAssertTrue(callbackInvoked, @"Callback should have been invoked");
    XCTAssertNotNil(receivedEvent, @"Should have received an event");
    XCTAssertTrue([receivedEvent isKindOfClass:[RoktPlacementReady class]], @"Should receive the correct event type");

    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)testGlobalEvents {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Set up test parameters
    void (^onEventCallback)(RoktEvent *) = ^(RoktEvent *event) {
        // Handle global event
    };

    // Set up expectations for kit container
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(globalEvents:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                      event:nil
                                 parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertNotNil(params[0]);
        return true;
    }]
                                messageType:MPMessageTypeEvent
                                   userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    // Execute method
    [self.rokt globalEvents:onEventCallback];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify
    OCMVerifyAll(self.mockContainer);
}

- (void)testGlobalEventsCallbackInvocation {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    
    // Set up test parameters
    __block BOOL callbackInvoked = NO;
    __block RoktEvent *receivedEvent = nil;
    
    void (^onEventCallback)(RoktEvent *) = ^(RoktEvent *event) {
        callbackInvoked = YES;
        receivedEvent = event;
    };
    
    // Set up expectations for kit container to simulate callback invocation
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(globalEvents:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        // Simulate the kit calling the callback with InitComplete event
        void (^capturedCallback)(RoktEvent *) = params[0];
        if (capturedCallback) {
            RoktInitComplete *testEvent = [[RoktInitComplete alloc] initWithSuccess:YES];
            capturedCallback(testEvent);
        }
        return true;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });
    
    // Execute method
    [self.rokt globalEvents:onEventCallback];
    
    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    
    // Verify callback was invoked
    XCTAssertTrue(callbackInvoked, @"Callback should have been invoked");
    XCTAssertNotNil(receivedEvent, @"Should have received an event");
    XCTAssertTrue([receivedEvent isKindOfClass:[RoktInitComplete class]], @"Should receive the correct event type");
    XCTAssertTrue(((RoktInitComplete *)receivedEvent).success, @"InitComplete event should indicate success");
    
    // Verify
    OCMVerifyAll(self.mockContainer);
}

#pragma mark - registerPaymentExtension & selectShoppableAds

- (void)testRegisterPaymentExtensionForwardsToKitContainer {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wat-protocol"
    id paymentExtension = OCMProtocolMock(@protocol(RoktPaymentExtension));
#pragma clang diagnostic pop

    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for message queue forward"];
    SEL roktSelector = @selector(registerPaymentExtension:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], paymentExtension);
        return YES;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [self.rokt registerPaymentExtension:paymentExtension];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectShoppableAdsShortForwardsToKitWithValidParameters {
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;

    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.identityMock = OCMClassMock([MPIdentityApi class]);
    OCMStub([(MParticle *)self.mockInstance identity]).andReturn(self.identityMock);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    [[[self.identityMock stub] andReturn:currentUser] currentUser];

    self.mockApiResult = OCMClassMock([MPIdentityApiResult class]);
    OCMStub([self.mockApiResult user]).andReturn(currentUser);
    [[[self.identityMock stub] andDo:^(NSInvocation *invocation) {
        void (^completion)(MPIdentityApiResult * _Nullable, NSError * _Nullable);
        [invocation getArgument:&completion atIndex:3];
        completion(self.mockApiResult, nil);
    }] identify:[OCMArg any] completion:[OCMArg any]];

    NSString *identifier = @"shoppableView";
    NSDictionary *attributes = @{@"email": @"test@gmail.com", @"sandbox": @"false"};

    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for shoppable forward"];
    SEL roktSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertEqualObjects(params[1], attributes);
        XCTAssertNil(params[2]);
        XCTAssertNil(params[3]);
        return YES;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [self.rokt selectShoppableAds:identifier attributes:attributes];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectShoppableAdsFullForwardsToKitWithConfigAndCallback {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSString *identifier = @"shoppableView";
    NSDictionary *attributes = @{@"key": @"value"};
    NSDictionary *finalAttributes = @{@"key": @"value"};

    void (^exampleOnEvent)(RoktEvent * _Nonnull) = ^(RoktEvent * _Nonnull event) {
    };

    RoktConfigBuilder *builder = [[RoktConfigBuilder alloc] init];
    [builder colorMode:RoktColorModeDark];
    RoktConfig *roktConfig = [builder build];

    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for shoppable forward"];
    SEL roktSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        XCTAssertEqualObjects(params[1], finalAttributes);
        XCTAssertEqualObjects(params[2], roktConfig);
        XCTAssertEqualObjects(params[3], exampleOnEvent);
        return YES;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [self.rokt selectShoppableAds:identifier
                       attributes:attributes
                           config:roktConfig
                          onEvent:exampleOnEvent];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectShoppableAdsWithNilMappingForwardsUnmappedAttributes {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSString *identifier = @"shoppableView";
    NSDictionary *attributes = @{@"f.name": @"Brandon"};
    XCTestExpectation *expectation = [self expectationWithDescription:@"forwarded shoppable ads"];
    SEL roktSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], identifier);
        NSDictionary *forwarded = params[1];
        XCTAssertEqualObjects(forwarded[@"f.name"], @"Brandon");
        XCTAssertNil(forwarded[@"sandbox"]);
        return YES;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [self.rokt selectShoppableAds:identifier attributes:attributes];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectShoppableAdsWithNilMappingDoesNotInvokeOnEventWithPlacementFailure {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSString *identifier = @"shoppableView";
    XCTestExpectation *forwarded = [self expectationWithDescription:@"forwarded shoppable ads"];
    SEL roktSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg isNotNil]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [forwarded fulfill];
    });

    XCTestExpectation *noFailure = [self expectationWithDescription:@"onEvent must not fire from core"];
    noFailure.inverted = YES;

    [self.rokt selectShoppableAds:identifier
                       attributes:@{@"f.name": @"Brandon"}
                           config:nil
                          onEvent:^(RoktEvent * _Nonnull event) {
        [noFailure fulfill];
    }];

    [self waitForExpectations:@[forwarded] timeout:kMPRoktForwardTimeout];
    [self waitForExpectations:@[noFailure] timeout:kMPRoktNegativeTimeout];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectPlacementsSnapshotsMutableAttributesBeforeDeferredForward {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSMutableDictionary<NSString *, NSString *> *mutableAttributes = [@{
        @"screen_view_id": @"screen-id-A",
        @"step": @"initial"
    } mutableCopy];

    XCTestExpectation *forwarded = [self expectationWithDescription:@"selectPlacements forwarded"];
    SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    id parametersMatcher = [OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        NSDictionary<NSString *, NSString *> *forwardedAttributes = params[1];
        XCTAssertEqualObjects(forwardedAttributes[@"screen_view_id"], @"screen-id-A");
        XCTAssertEqualObjects(forwardedAttributes[@"step"], @"initial");
        XCTAssertEqualObjects(params.scopedScreenViewId, @"screen-id-A");
        return YES;
    }];
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:parametersMatcher
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [forwarded fulfill];
    });

    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
    });

    [self.rokt selectPlacements:@"testView" attributes:mutableAttributes];
    mutableAttributes[@"screen_view_id"] = @"screen-id-B";
    mutableAttributes[@"step"] = @"mutated";
    dispatch_semaphore_signal(release);

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSelectShoppableAdsSnapshotsMutableAttributesBeforeDeferredForward {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    NSMutableDictionary<NSString *, NSString *> *mutableAttributes = [@{
        @"screen_view_id": @"screen-id-A",
        @"step": @"initial"
    } mutableCopy];

    XCTestExpectation *forwarded = [self expectationWithDescription:@"selectShoppableAds forwarded"];
    SEL roktSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    id parametersMatcher = [OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        NSDictionary<NSString *, NSString *> *forwardedAttributes = params[1];
        XCTAssertEqualObjects(forwardedAttributes[@"screen_view_id"], @"screen-id-A");
        XCTAssertEqualObjects(forwardedAttributes[@"step"], @"initial");
        XCTAssertEqualObjects(params.scopedScreenViewId, @"screen-id-A");
        return YES;
    }];
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:parametersMatcher
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [forwarded fulfill];
    });

    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
    });

    [self.rokt selectShoppableAds:@"shoppableView" attributes:mutableAttributes];
    mutableAttributes[@"screen_view_id"] = @"screen-id-B";
    mutableAttributes[@"step"] = @"mutated";
    dispatch_semaphore_signal(release);

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

#pragma mark - confirmUser nil-user path

- (void)testIdentityCurrentUserGetterNeverReturnsNil {
    MParticleUser *user = [MParticle sharedInstance].identity.currentUser;
    XCTAssertNotNil(user, @"iOS currentUser synthesizes an MParticleUser from persisted MPID; a nil-user Android-style guard would not fire after identity is accessed");
}

#pragma mark - mapPlacementAttributes

#pragma mark - setSession Tests

- (void)testSetSessionForwardsToKitContainer {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    MPRoktSession *session = [[MPRoktSession alloc] initWithSessionId:@"sid"
                                                         sessionToken:@"jwt"
                                                            expiresAt:@(123)];

    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(setSession:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], session);
        return true;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [self.rokt setSession:session];

    // Longer than the 0.2s used for main-queue forwards: setSession goes through
    // [MParticle messageQueue], which may already have work queued ahead of it.
    [self waitForExpectationsWithTimeout:2.0 handler:nil];
    OCMVerifyAll(self.mockContainer);
}

- (void)testSetSessionThenSelectPlacementsForwardsSessionFirst {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    [self.mockContainer setExpectationOrderMatters:YES];

    MPRoktSession *session = [[MPRoktSession alloc] initWithSessionId:@"sid"
                                                         sessionToken:@"jwt"
                                                            expiresAt:@(123)];
    XCTestExpectation *sessionForwarded = [self expectationWithDescription:@"setSession forwarded"];
    XCTestExpectation *placementForwarded = [self expectationWithDescription:@"selectPlacements forwarded"];

    OCMExpect([self.mockContainer forwardSDKCall:@selector(setSession:)
                                           event:nil
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [sessionForwarded fulfill];
    });
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:placementSelector
                                           event:nil
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [placementForwarded fulfill];
    });

    [self.rokt setSession:session];
    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];

    [self waitForExpectationsWithTimeout:2.0 handler:nil];
    OCMVerifyAll(self.mockContainer);
}

#pragma mark - Forward routing

- (void)mp_stubRunningKitContainerWithLockFree:(BOOL)lockFree {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockContainer stub] andReturnValue:OCMOCK_VALUE(YES)] kitsInitialized];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(lockFree ? @[] : nil);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
}

- (void)testSelectPlacementsForwardsBeforeReturningWhenKitsAreRunning {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    __block BOOL forwarded = NO;
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        forwarded = YES;
    });

    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];

    XCTAssertTrue(forwarded, @"a placement must not wait behind the message queue once kits are running");
}

- (void)testSelectPlacementsSkipsForwardingWhenOptedOut {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] optOut];
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMReject([self.mockContainer forwardSDKCall:placementSelector
                                           event:[OCMArg any]
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:[OCMArg any]]);

    @try {
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
        [self drainPendingAsyncWork];
        OCMVerifyAll(self.mockContainer);
    } @finally {
        [stateMachineMock stopMocking];
    }
}

- (void)testSelectShoppableAdsSkipsForwardingWhenOptedOut {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] optOut];
    SEL shoppableSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMReject([self.mockContainer forwardSDKCall:shoppableSelector
                                           event:[OCMArg any]
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:[OCMArg any]]);

    @try {
        [self.rokt selectShoppableAds:@"shoppableView" attributes:@{@"sandbox": @"true"}];
        [self drainPendingAsyncWork];
        OCMVerifyAll(self.mockContainer);
    } @finally {
        [stateMachineMock stopMocking];
    }
}

- (void)testQueuedSelectPlacementsSkipsForwardingWhenOptedOutBeforeDispatch {
    [self mp_stubRunningKitContainerWithLockFree:NO];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    __block BOOL isOptedOut = NO;
    [[[stateMachineMock stub] andDo:^(NSInvocation *invocation) {
        [invocation setReturnValue:&isOptedOut];
    }] optOut];
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMReject([self.mockContainer forwardSDKCall:placementSelector
                                           event:[OCMArg any]
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:[OCMArg any]]);

    dispatch_semaphore_t gate = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(gate, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
    });

    @try {
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true", @"screen_view_id": @"sv-caller"}];
        isOptedOut = YES;
        dispatch_semaphore_signal(gate);
        [self drainPendingAsyncWork];
        OCMVerifyAll(self.mockContainer);
    } @finally {
        dispatch_semaphore_signal(gate);
        [stateMachineMock stopMocking];
    }
}

- (void)testQueuedSelectShoppableAdsSkipsForwardingWhenOptedOutBeforeDispatch {
    [self mp_stubRunningKitContainerWithLockFree:NO];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    __block BOOL isOptedOut = NO;
    [[[stateMachineMock stub] andDo:^(NSInvocation *invocation) {
        [invocation setReturnValue:&isOptedOut];
    }] optOut];
    SEL shoppableSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMReject([self.mockContainer forwardSDKCall:shoppableSelector
                                           event:[OCMArg any]
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:[OCMArg any]]);

    dispatch_semaphore_t gate = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(gate, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
    });

    @try {
        [self.rokt selectShoppableAds:@"shoppableView" attributes:@{@"sandbox": @"true", @"screen_view_id": @"sv-caller"}];
        isOptedOut = YES;
        dispatch_semaphore_signal(gate);
        [self drainPendingAsyncWork];
        OCMVerifyAll(self.mockContainer);
    } @finally {
        dispatch_semaphore_signal(gate);
        [stateMachineMock stopMocking];
    }
}

- (void)testSelectPlacementsFlagOffForwardsBeforeReturningWithActiveWindow {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];
    [[[stateMachineMock stub] andReturn:@"sync-screen-id"] resolvePlacementScreenViewIdWithCallerId:nil];

    __block BOOL forwarded = NO;
    __block NSString *forwardedScreenViewId = nil;
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained MPForwardQueueParameters *params = nil;
        [invocation getArgument:&params atIndex:4];
        forwardedScreenViewId = params.scopedScreenViewId;
        forwarded = YES;
    });

    @try {
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
        XCTAssertTrue(forwarded, @"with AutoLogPageView off and an active window, selectPlacements must forward synchronously");
        XCTAssertEqualObjects(forwardedScreenViewId, @"sync-screen-id");
    } @finally {
        [stateMachineMock stopMocking];
    }
}

- (void)testSelectShoppableAdsFlagOffForwardsBeforeReturningWithActiveWindow {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];

    __block BOOL forwarded = NO;
    SEL shoppableSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMStub([self.mockContainer forwardSDKCall:shoppableSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        forwarded = YES;
    });

    @try {
        [self.rokt selectShoppableAds:@"shoppableView" attributes:@{@"sandbox": @"true"}];
        XCTAssertTrue(forwarded, @"with AutoLogPageView off and an active window, selectShoppableAds must forward synchronously");
    } @finally {
        [stateMachineMock stopMocking];
    }
}

- (void)testFlagOffOfferDoesNotInstallAppearanceHooks {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    id trackerClassMock = OCMClassMock([MPAutoScreenTracker class]);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];
    OCMReject(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded]));

    __block BOOL placementForwarded = NO;
    __block BOOL shoppableForwarded = NO;
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    SEL shoppableSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        placementForwarded = YES;
    });
    OCMStub([self.mockContainer forwardSDKCall:shoppableSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        shoppableForwarded = YES;
    });

    @try {
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
        [self.rokt selectShoppableAds:@"shoppableView" attributes:@{@"sandbox": @"true"}];
        XCTAssertTrue(placementForwarded);
        XCTAssertTrue(shoppableForwarded);
        OCMVerifyAll(trackerClassMock);
    } @finally {
        [trackerClassMock stopMocking];
        [stateMachineMock stopMocking];
    }
}

- (void)testFlagOffClearSessionAfterOfferKeepsOffer {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];

    NSMutableArray<NSString *> *order = [NSMutableArray array];
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:placementSelector
                                           event:nil
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        @synchronized (order) {
            [order addObject:@"placement"];
        }
    });
    OCMExpect([self.mockContainer forwardSDKCall:@selector(clearSession)
                                           event:nil
                                      parameters:nil
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        @synchronized (order) {
            [order addObject:@"clearSession"];
        }
    });

    @try {
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
        [self.rokt clearSession];
        [self drainPendingAsyncWork];

        XCTAssertEqualObjects(order, (@[@"placement", @"clearSession"]));
        OCMVerifyAll(self.mockContainer);
    } @finally {
        [stateMachineMock stopMocking];
    }
}

- (void)testFlagOnOfferStillWaitsWithActiveWindow {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    NSTimeInterval previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride;
    MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0;
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];

    __block BOOL placementForwarded = NO;
    __block BOOL shoppableForwarded = NO;
    XCTestExpectation *placementExp = [self expectationWithDescription:@"flag-on selectPlacements forwards asynchronously"];
    XCTestExpectation *shoppableExp = [self expectationWithDescription:@"flag-on selectShoppableAds forwards asynchronously"];
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    SEL shoppableSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        placementForwarded = YES;
        [placementExp fulfill];
    });
    OCMStub([self.mockContainer forwardSDKCall:shoppableSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        shoppableForwarded = YES;
        [shoppableExp fulfill];
    });

    @try {
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
        XCTAssertFalse(placementForwarded, @"with AutoLogPageView on and an active window, selectPlacements must defer");

        [self waitForExpectations:@[placementExp] timeout:kMPRoktForwardTimeout];
        [self drainPendingAsyncWork];

        [self.rokt selectShoppableAds:@"shoppableView" attributes:@{@"sandbox": @"true"}];
        XCTAssertFalse(shoppableForwarded, @"with AutoLogPageView on and an active window, selectShoppableAds must defer");

        [self waitForExpectations:@[shoppableExp] timeout:kMPRoktForwardTimeout];
        [self drainPendingAsyncWork];
    } @finally {
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout;
        [stateMachineMock stopMocking];
    }
}

- (void)testUnresolvedConfigDefersOffersAndInstallsAppearanceHooks {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    id trackerClassMock = OCMClassMock([MPAutoScreenTracker class]);
    NSTimeInterval previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride;
    MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0;
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];
    __block NSInteger installHooksCallCount = 0;
    OCMStub(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded])).andDo(^(NSInvocation *invocation) {
        installHooksCallCount += 1;
    });

    __block BOOL placementForwarded = NO;
    __block BOOL shoppableForwarded = NO;
    XCTestExpectation *placementExp = [self expectationWithDescription:@"unresolved config selectPlacements forwards asynchronously"];
    XCTestExpectation *shoppableExp = [self expectationWithDescription:@"unresolved config selectShoppableAds forwards asynchronously"];
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    SEL shoppableSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        placementForwarded = YES;
        [placementExp fulfill];
    });
    OCMStub([self.mockContainer forwardSDKCall:shoppableSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        shoppableForwarded = YES;
        [shoppableExp fulfill];
    });

    @try {
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
        XCTAssertFalse(placementForwarded, @"while config is unresolved, selectPlacements must defer even when enableAutoLogPageView defaults to NO");

        [self waitForExpectations:@[placementExp] timeout:kMPRoktForwardTimeout];
        [self drainPendingAsyncWork];

        [self.rokt selectShoppableAds:@"shoppableView" attributes:@{@"sandbox": @"true"}];
        XCTAssertFalse(shoppableForwarded, @"while config is unresolved, selectShoppableAds must defer even when enableAutoLogPageView defaults to NO");

        [self waitForExpectations:@[shoppableExp] timeout:kMPRoktForwardTimeout];
        [self drainPendingAsyncWork];
        XCTAssertEqual(installHooksCallCount, 2, @"both unresolved-config deferred offers must install appearance hooks");
    } @finally {
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout;
        [trackerClassMock stopMocking];
        [stateMachineMock stopMocking];
    }
}

- (void)testSelectPlacementsQueuesBeforeKitsAreInitialized {
    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:NO];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    __block BOOL forwarded = NO;
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        forwarded = YES;
    });

    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    XCTAssertFalse(forwarded, @"before kits are initialized the placement is buffered on the message queue");

    [self drainPendingAsyncWork];
    XCTAssertTrue(forwarded);
}

- (void)testSelectPlacementsQueuesWhileKitsLockIsBusy {
    [self mp_stubRunningKitContainerWithLockFree:NO];
    __block BOOL forwarded = NO;
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        forwarded = YES;
    });

    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    XCTAssertFalse(forwarded, @"a busy kits lock (for example a kit calling back in from its launch) must not be waited on");

    [self drainPendingAsyncWork];
    XCTAssertTrue(forwarded);
}

- (void)testSelectPlacementsQueuesWhileCallsQueuedBeforeInitAwaitReplay {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    __block BOOL replayPending = YES;
    OCMStub([self.mockContainer hasUnreplayedForwards]).andDo(^(NSInvocation *invocation) {
        BOOL value = replayPending;
        [invocation setReturnValue:&value];
    });
    __block BOOL forwarded = NO;
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        forwarded = YES;
    });

    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    XCTAssertFalse(forwarded, @"a placement must not overtake a session call still waiting for the kits replay");

    [self drainPendingAsyncWork];
    XCTAssertFalse(forwarded, @"the queued placement must keep waiting until the replay has handed its calls on");

    replayPending = NO;
    [self drainPendingAsyncWork];
    XCTAssertTrue(forwarded);
}

- (void)testSelectPlacementsDoesNotWaitForPendingUserChange {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    __block BOOL userChanged = NO;
    __block BOOL changeSeenByPlacement = YES;
    __block BOOL forwarded = NO;
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        changeSeenByPlacement = userChanged;
        forwarded = YES;
    });
    MParticleUser *user = [[MParticleUser alloc] init];
    id mockBackend = OCMClassMock([MPBackendController_PRIVATE class]);
    OCMStub([mockBackend setUserAttribute:@"tier"
                                    value:@"gold"
                                timestamp:[OCMArg any]
                        completionHandler:[OCMArg any]]).andDo(^(NSInvocation *invocation) {
        userChanged = YES;
    });
    [user setValue:mockBackend forKey:@"backendController"];

    // Hold the message queue, as an upload or identity request in flight would, so the user
    // change is still pending when the placement is made.
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
    });
    [user setUserAttribute:@"tier" value:@"gold"];
    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    XCTAssertTrue(forwarded, @"a placement must not wait for a user attribute or identity change still in flight");
    XCTAssertFalse(changeSeenByPlacement);

    dispatch_semaphore_signal(release);
    [self drainPendingAsyncWork];
    XCTAssertTrue(userChanged, @"the user change still runs on the message queue");
}

- (void)testSelectPlacementsLogsWhileIdentityRequestIsInFlight {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockContainer stub] andReturnValue:OCMOCK_VALUE(YES)] kitsInitialized];
    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);
    MPRoktTestKitInstance *kitInstance = [[MPRoktTestKitInstance alloc] init];
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[mockKitRegister]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockNetwork = OCMClassMock([MPNetworkCommunication_PRIVATE class]);
    id identity = OCMPartialMock([[MPIdentityApi alloc] init]);
    OCMStub([identity networkCommunication]).andReturn(mockNetwork);
    MPILogLevel originalLevel = instance.logLevel;
    void (^originalLogger)(NSString *) = instance.customLogger;
    NSMutableArray<NSString *> *warnings = [NSMutableArray array];
    instance.logLevel = MPILogLevelWarning;
    instance.customLogger = ^(NSString *message) {
        @synchronized (warnings) {
            [warnings addObject:message];
        }
    };
    [self addTeardownBlock:^{
        instance.logLevel = originalLevel;
        instance.customLogger = originalLogger;
        [identity stopMocking];
    }];
    BOOL (^loggedInFlightWarning)(void) = ^BOOL {
        @synchronized (warnings) {
            for (NSString *message in warnings) {
                if ([message containsString:@"selectPlacements ran while an identity request was in flight"]) {
                    return YES;
                }
            }
            return NO;
        }
    };

    // Hold the message queue, as an upload in flight would, so the login is still waiting there.
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
    });
    [identity login:[MPIdentityApiRequest requestWithEmptyUser] completion:nil];
    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    XCTAssertTrue(loggedInFlightWarning());
    XCTAssertEqualObjects(kitInstance.lastDiagnosticCode, @"SELECT_PLACEMENTS",
                          @"the warning is not sent as a public API diagnostic");

    dispatch_semaphore_signal(release);
    [self drainPendingAsyncWork];
    @synchronized (warnings) {
        [warnings removeAllObjects];
    }
    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    XCTAssertFalse(loggedInFlightWarning(), @"nothing is logged once the identity request has finished");
}

- (void)testEventsThenSelectPlacementsReachKitInOrder {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    [self.mockContainer setExpectationOrderMatters:YES];
    OCMExpect([self.mockContainer forwardSDKCall:@selector(events:onEvent:)
                                           event:nil
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]);
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:placementSelector
                                           event:nil
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]);

    [self.rokt events:@"RoktLayout" onEvent:^(RoktEvent * _Nonnull event) {}];
    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    [self drainPendingAsyncWork];

    OCMVerifyAll(self.mockContainer);
}

- (void)testCloseThenSelectPlacementsReachKitInOrder {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    [self.mockContainer setExpectationOrderMatters:YES];
    OCMExpect([self.mockContainer forwardSDKCall:@selector(close)
                                           event:nil
                                      parameters:nil
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]);
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:placementSelector
                                           event:nil
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]);

    [self.rokt close];
    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    [self drainPendingAsyncWork];

    OCMVerifyAll(self.mockContainer);
}

- (void)testDeferredPlacementDroppedByClearSessionAndPreservedByClose {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MParticle *instance = [MParticle sharedInstance];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    BOOL wasOptOut = stateMachine.optOut;
    NSTimeInterval previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride;
    // Set optOut = YES so resolveEarlyPlacementScreenViewId completes on the next main-loop pass
    // without depending on an active host window, while still reaching forwardBody unless cancelled.
    stateMachine.optOut = YES;
    MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0;

    @try {
        uint64_t generation = [stateMachine screenViewIdGeneration];
        NSNumber *userId = [[[MParticle sharedInstance] identity] currentUser].userId;

        NSMutableArray<NSString *> *closedOrder = [NSMutableArray array];
        XCTestExpectation *closedPlacementExp = [self expectationWithDescription:@"deferred placement before close forwards"];
        XCTestExpectation *closeForwardedExp = [self expectationWithDescription:@"close forwards after deferred placement"];
        OCMExpect([self.mockContainer forwardSDKCall:@selector(close)
                                               event:nil
                                          parameters:nil
                                         messageType:MPMessageTypeEvent
                                            userInfo:nil]).andDo(^(NSInvocation *invocation) {
            @synchronized (closedOrder) {
                [closedOrder addObject:@"close"];
            }
            [closeForwardedExp fulfill];
        });
        OCMExpect([self.mockContainer forwardSDKCall:@selector(clearSession)
                                               event:nil
                                          parameters:nil
                                         messageType:MPMessageTypeEvent
                                            userInfo:nil]);

        MPRokt *closedRokt = [[MPRokt alloc] init];
        __block BOOL closedPlacementForwarded = NO;
        [closedRokt deferPlacementWithStateMachine:stateMachine
                                capturedGeneration:generation
                                    capturedUserId:userId
                           placementCancelSequence:0
                                       forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            closedPlacementForwarded = YES;
            @synchronized (closedOrder) {
                [closedOrder addObject:@"placement"];
            }
            [closedPlacementExp fulfill];
        }];
        [closedRokt close];

        MPRokt *clearedRokt = [[MPRokt alloc] init];
        __block BOOL clearedPlacementForwarded = NO;
        [clearedRokt deferPlacementWithStateMachine:stateMachine
                                 capturedGeneration:generation
                                     capturedUserId:userId
                            placementCancelSequence:0
                                        forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            clearedPlacementForwarded = YES;
        }];
        [clearedRokt clearSession];

        MPRokt *controlRokt = [[MPRokt alloc] init];
        XCTestExpectation *controlForwarded = [self expectationWithDescription:@"uncancelled deferred placement forwards"];
        __block BOOL controlPlacementForwarded = NO;
        [controlRokt deferPlacementWithStateMachine:stateMachine
                                 capturedGeneration:generation
                                     capturedUserId:userId
                            placementCancelSequence:0
                                        forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            controlPlacementForwarded = YES;
            [controlForwarded fulfill];
        }];

        [self waitForExpectations:@[closedPlacementExp, closeForwardedExp, controlForwarded] timeout:kMPRoktForwardTimeout];
        [self drainPendingAsyncWork];

        XCTAssertTrue(controlPlacementForwarded);
        XCTAssertTrue(closedPlacementForwarded, @"close must keep deferred placements in queue order instead of dropping them");
        XCTAssertEqualObjects(closedOrder, (@[@"placement", @"close"]));
        XCTAssertFalse(clearedPlacementForwarded, @"clearSession must drop deferred placements requested before clearSession");
        OCMVerifyAll(self.mockContainer);
    } @finally {
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout;
        stateMachine.optOut = wasOptOut;
    }
}

- (void)testDeferredPlacementOrderedBeforeSameTurnSetSession {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MParticle *instance = [MParticle sharedInstance];
    MPStateMachine_PRIVATE *stateMachine = instance.stateMachine;
    BOOL wasOptOut = stateMachine.optOut;
    NSTimeInterval previousTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride;
    // Set optOut = YES so resolveEarlyPlacementScreenViewId completes on the next main-loop pass
    // without depending on an active host window, keeping the deferred slot unresolved during this turn.
    stateMachine.optOut = YES;
    MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.0;

    @try {
        uint64_t generation = [stateMachine screenViewIdGeneration];
        NSNumber *userId = [[[MParticle sharedInstance] identity] currentUser].userId;
        MPRoktSession *session = [[MPRoktSession alloc] initWithSessionId:@"sid"
                                                             sessionToken:@"jwt"
                                                                expiresAt:@(123)];

        NSMutableArray<NSString *> *order = [NSMutableArray array];
        XCTestExpectation *placementForwarded = [self expectationWithDescription:@"deferred placement forwarded"];
        XCTestExpectation *setSessionForwardedExp = [self expectationWithDescription:@"setSession forwarded after placement"];
        __block BOOL setSessionForwarded = NO;

        OCMExpect([self.mockContainer forwardSDKCall:@selector(setSession:)
                                               event:nil
                                          parameters:[OCMArg any]
                                         messageType:MPMessageTypeEvent
                                            userInfo:nil]).andDo(^(NSInvocation *invocation) {
            setSessionForwarded = YES;
            @synchronized (order) {
                [order addObject:@"setSession"];
            }
            [setSessionForwardedExp fulfill];
        });

        MPRokt *orderedRokt = [[MPRokt alloc] init];
        [orderedRokt deferPlacementWithStateMachine:stateMachine
                                 capturedGeneration:generation
                                     capturedUserId:userId
                            placementCancelSequence:0
                                        forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            @synchronized (order) {
                [order addObject:@"placement"];
            }
            [placementForwarded fulfill];
        }];
        [orderedRokt setSession:session];

        XCTAssertFalse(setSessionForwarded, @"setSession must wait behind an unresolved deferred placement");

        [self waitForExpectations:@[placementForwarded, setSessionForwardedExp] timeout:kMPRoktForwardTimeout];
        [self drainPendingAsyncWork];
        XCTAssertEqualObjects(order, (@[@"placement", @"setSession"]));

        NSMutableArray<NSString *> *cancelOrder = [NSMutableArray array];
        OCMExpect([self.mockContainer forwardSDKCall:@selector(setSessionId:)
                                               event:nil
                                          parameters:[OCMArg any]
                                         messageType:MPMessageTypeEvent
                                            userInfo:nil]).andDo(^(NSInvocation *invocation) {
            @synchronized (cancelOrder) {
                [cancelOrder addObject:@"setSessionId"];
            }
        });
        OCMExpect([self.mockContainer forwardSDKCall:@selector(clearSession)
                                               event:nil
                                          parameters:nil
                                         messageType:MPMessageTypeEvent
                                            userInfo:nil]).andDo(^(NSInvocation *invocation) {
            @synchronized (cancelOrder) {
                [cancelOrder addObject:@"clearSession"];
            }
        });

        MPRokt *cancelledRokt = [[MPRokt alloc] init];
        __block BOOL cancelledPlacementForwarded = NO;
        [cancelledRokt deferPlacementWithStateMachine:stateMachine
                                   capturedGeneration:generation
                                       capturedUserId:userId
                              placementCancelSequence:0
                                          forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            cancelledPlacementForwarded = YES;
        }];
        [cancelledRokt setSessionId:@"sid-2"];
        [cancelledRokt clearSession];

        [self drainPendingAsyncWork];
        XCTAssertFalse(cancelledPlacementForwarded, @"clearSession must still drop an earlier deferred placement without blocking setSessionId");
        XCTAssertEqualObjects(cancelOrder, (@[@"setSessionId", @"clearSession"]));
        OCMVerifyAll(self.mockContainer);
    } @finally {
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousTimeout;
        stateMachine.optOut = wasOptOut;
    }
}

- (void)testDeferredPlacementPreservesScreenViewIdAcrossUserZeroStartupAndDropsUserChanges {
    MParticle *instance = [MParticle sharedInstance];
    MPIdentityApi *identity = instance.identity;
    MParticleUser *originalUser = identity.currentUser;

    MParticleUser * (^makeUser)(NSNumber *) = ^MParticleUser *(NSNumber *userId) {
        MParticleUser *user = [[MParticleUser alloc] init];
        [user setUserId:userId];
        return user;
    };

    self.mockInstance = OCMPartialMock(instance);
    id stateMachineMock = OCMProtocolMock(@protocol(MPStateMachineProtocol));
    uint64_t generation = 7;
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(generation)] screenViewIdGeneration];
    [[[stateMachineMock stub] andReturn:@"sv-deferred"] resolvePlacementScreenViewIdWithCallerId:nil];
    [[[self.mockInstance stub] andReturn:stateMachineMock] stateMachine];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    @try {
        identity.currentUser = makeUser(@0);
        uint64_t startupSwitchGen = [identity mp_nonZeroUserSwitchGeneration];

        // User 0 -> first real user (101) preserves the deferred screen_view_id.
        identity.currentUser = makeUser(@101);
        XCTestExpectation *zeroToRealExp = [self expectationWithDescription:@"user 0 to 101 deferred placement"];
        __block NSString *zeroToRealId = nil;
        MPRokt *zeroToRealRokt = [[MPRokt alloc] init];
        [zeroToRealRokt deferPlacementWithStateMachine:stateMachineMock
                                    capturedGeneration:generation
                                        capturedUserId:@0
                          capturedUserSwitchGeneration:startupSwitchGen
                               placementCancelSequence:0
                                           forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            zeroToRealId = resolvedScreenViewId;
            [zeroToRealExp fulfill];
        }];
        [self waitForExpectations:@[zeroToRealExp] timeout:kMPRoktForwardTimeout];
        XCTAssertEqualObjects(zeroToRealId, @"sv-deferred");

        // User 0 placement after 101 -> 202 drops the deferred screen_view_id.
        identity.currentUser = makeUser(@202);
        XCTestExpectation *zeroAfterSwitchExp = [self expectationWithDescription:@"user 0 after 101->202 deferred placement"];
        __block NSString *zeroAfterSwitchId = @"sentinel";
        MPRokt *zeroAfterSwitchRokt = [[MPRokt alloc] init];
        [zeroAfterSwitchRokt deferPlacementWithStateMachine:stateMachineMock
                                         capturedGeneration:generation
                                             capturedUserId:@0
                               capturedUserSwitchGeneration:startupSwitchGen
                                    placementCancelSequence:0
                                                forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            zeroAfterSwitchId = resolvedScreenViewId;
            [zeroAfterSwitchExp fulfill];
        }];
        [self waitForExpectations:@[zeroAfterSwitchExp] timeout:kMPRoktForwardTimeout];
        XCTAssertNil(zeroAfterSwitchId);

        // Real user A -> real user B still drops the deferred screen_view_id.
        XCTestExpectation *userSwitchExp = [self expectationWithDescription:@"user 101 to 202 deferred placement"];
        __block NSString *userSwitchId = @"sentinel";
        MPRokt *userSwitchRokt = [[MPRokt alloc] init];
        [userSwitchRokt deferPlacementWithStateMachine:stateMachineMock
                                    capturedGeneration:generation
                                        capturedUserId:@101
                               placementCancelSequence:0
                                           forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            userSwitchId = resolvedScreenViewId;
            [userSwitchExp fulfill];
        }];
        [self waitForExpectations:@[userSwitchExp] timeout:kMPRoktForwardTimeout];
        XCTAssertNil(userSwitchId);

        // Real user A -> user 0 still drops the deferred screen_view_id.
        identity.currentUser = makeUser(@0);
        XCTestExpectation *logoutExp = [self expectationWithDescription:@"user 101 to 0 deferred placement"];
        __block NSString *logoutId = @"sentinel";
        MPRokt *logoutRokt = [[MPRokt alloc] init];
        [logoutRokt deferPlacementWithStateMachine:stateMachineMock
                                capturedGeneration:generation
                                    capturedUserId:@101
                           placementCancelSequence:0
                                       forwardBody:^(NSString * _Nullable resolvedScreenViewId) {
            logoutId = resolvedScreenViewId;
            [logoutExp fulfill];
        }];
        [self waitForExpectations:@[logoutExp] timeout:kMPRoktForwardTimeout];
        XCTAssertNil(logoutId);
    } @finally {
        identity.currentUser = originalUser;
        [stateMachineMock stopMocking];
    }
}

- (void)testSelectPlacementsKeepsCapturedZeroAndSwitchGenerationWithoutRebinding {
    MParticle *instance = [MParticle sharedInstance];
    MPIdentityApi *identity = instance.identity;
    MParticleUser *originalUser = identity.currentUser;

    MParticleUser * (^makeUser)(NSNumber *) = ^MParticleUser *(NSNumber *userId) {
        MParticleUser *user = [[MParticleUser alloc] init];
        [user setUserId:userId];
        return user;
    };

    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    __block NSNumber *forwardedUserId = @(-1);
    __block NSNumber *forwardedSwitchGen = nil;
    __block NSString *forwardedScreenViewId = nil;
    XCTestExpectation *forwardedExp = [self expectationWithDescription:@"selectPlacements forwarded"];
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        forwardedScreenViewId = params.scopedScreenViewId;
        forwardedUserId = params.scopedScreenViewIdUserId;
        forwardedSwitchGen = MPForwardQueueParametersGetScopedUserSwitchGeneration(params);
        return YES;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [forwardedExp fulfill];
    });

    @try {
        identity.currentUser = makeUser(@0);
        uint64_t startupSwitchGen = [identity mp_nonZeroUserSwitchGeneration];
        dispatch_semaphore_t release = dispatch_semaphore_create(0);
        __block long gateWaitResult = -1;
        dispatch_async([MParticle messageQueue], ^{
            gateWaitResult = dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
        });

        [self.rokt selectPlacements:@"testView" attributes:@{@"screen_view_id": @"sv-startup"}];
        identity.currentUser = makeUser(@101);
        identity.currentUser = makeUser(@202);
        dispatch_semaphore_signal(release);

        [self waitForExpectations:@[forwardedExp] timeout:kMPRoktForwardTimeout];
        XCTAssertEqual(gateWaitResult, 0, @"messageQueue gate must not time out before the user switch runs");
        XCTAssertEqualObjects(forwardedScreenViewId, @"sv-startup");
        XCTAssertEqualObjects(forwardedUserId, @0);
        XCTAssertEqualObjects(forwardedSwitchGen, @(startupSwitchGen));
        XCTAssertNotEqual([identity mp_nonZeroUserSwitchGeneration], startupSwitchGen);
        OCMVerifyAll(self.mockContainer);
    } @finally {
        identity.currentUser = originalUser;
    }
}

- (void)testQueuedClearSessionStillReachesKitBeforeLaterPlacement {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    __block BOOL kitsInitialized = NO;
    OCMStub([self.mockContainer kitsInitialized]).andDo(^(NSInvocation *invocation) {
        BOOL value = kitsInitialized;
        [invocation setReturnValue:&value];
    });
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    [self.mockContainer setExpectationOrderMatters:YES];

    XCTestExpectation *clearForwarded = [self expectationWithDescription:@"clearSession forwarded"];
    XCTestExpectation *placementForwarded = [self expectationWithDescription:@"selectPlacements forwarded"];
    OCMExpect([self.mockContainer forwardSDKCall:@selector(clearSession)
                                           event:nil
                                      parameters:nil
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [clearForwarded fulfill];
    });
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMExpect([self.mockContainer forwardSDKCall:placementSelector
                                           event:nil
                                      parameters:[OCMArg any]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [placementForwarded fulfill];
    });

    // Hold the message queue so the queued clearSession is still pending when kits come up.
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    dispatch_async([MParticle messageQueue], ^{
        dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
    });
    [self.rokt clearSession];
    kitsInitialized = YES;
    [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
    dispatch_semaphore_signal(release);

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];
    OCMVerifyAll(self.mockContainer);
}

#pragma mark - setSessionId Tests

- (void)testSetSessionIdForwardsToKitContainer {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Set up test parameters
    NSString *sessionId = @"test-session-id-12345";

    // Set up expectations for kit container
    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    SEL roktSelector = @selector(setSessionId:);
    OCMExpect([self.mockContainer forwardSDKCall:roktSelector
                                           event:nil
                                      parameters:[OCMArg checkWithBlock:^BOOL(MPForwardQueueParameters *params) {
        XCTAssertEqualObjects(params[0], sessionId);
        return true;
    }]
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    // Execute method
    [self.rokt setSessionId:sessionId];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    // Verify
    OCMVerifyAll(self.mockContainer);
}

#pragma mark - clearSession Tests

- (void)testClearSessionLogsApiDiagnostic {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);
    MPRoktTestKitInstance *kitInstance = [[MPRoktTestKitInstance alloc] init];
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[mockKitRegister]);

    [self.rokt clearSession];

    // The diagnostic is recorded synchronously, before the forward is dispatched, so it is
    // observable as soon as the call returns.
    XCTAssertEqualObjects(kitInstance.lastDiagnosticCode, @"ROKT_CLEAR_SESSION");
}

- (void)testClearSessionForwardsToKitContainer {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[]);

    XCTestExpectation *expectation = [self expectationWithDescription:@"Wait for async operation"];
    OCMExpect([self.mockContainer forwardSDKCall:@selector(clearSession)
                                           event:nil
                                      parameters:nil
                                     messageType:MPMessageTypeEvent
                                        userInfo:nil]).andDo(^(NSInvocation *invocation) {
        [expectation fulfill];
    });

    [self.rokt clearSession];

    [self waitForExpectationsWithTimeout:kMPRoktForwardTimeout handler:nil];

    OCMVerifyAll(self.mockContainer);
}

#pragma mark - Public API Diagnostics Tests

- (void)testLogRoktApiDiagnosticForwardsToActiveRoktKit {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);
    MPRoktTestKitInstance *kitInstance = [[MPRoktTestKitInstance alloc] init];
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[mockKitRegister]);

    [self.rokt logRoktApiDiagnostic:@"LOG_EVENT"];

    XCTAssertEqualObjects(kitInstance.lastDiagnosticCode, @"LOG_EVENT");
}

- (void)testLogRoktApiDiagnosticDoesNothingWithoutActiveRoktKit {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);

    [self.rokt logRoktApiDiagnostic:@"LOG_EVENT"];

    OCMVerify([self.mockContainer activeKitsRegistryWithoutWaiting]);
}

#pragma mark - getSessionId Tests

- (void)testGetSessionIdReturnsSessionIdFromKit {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Create a mock kit register with Rokt kit code
    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);

    // Create a real kit instance that responds to getSessionId
    NSString *expectedSessionId = @"mock-session-id-67890";
    MPRoktTestKitInstance *kitInstance = [[MPRoktTestKitInstance alloc] init];
    kitInstance.sessionIdToReturn = expectedSessionId;
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);

    // Return the mock kit register from activeKitsRegistry
    NSArray *activeKits = @[mockKitRegister];
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(activeKits);

    // Execute method
    NSString *result = [self.rokt getSessionId];

    // Verify
    XCTAssertEqualObjects(result, expectedSessionId, @"Should return the session id from the kit");
}

- (void)testGetSessionIdReturnsNilWhenKitInstanceIsNil {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // Create a mock kit register with Rokt kit code but nil wrapperInstance
    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);
    OCMStub([mockKitRegister wrapperInstance]).andReturn(nil);

    // Return the mock kit register from activeKitsRegistry
    NSArray *activeKits = @[mockKitRegister];
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(activeKits);

    // Execute method
    NSString *result = [self.rokt getSessionId];

    // Verify
    XCTAssertNil(result, @"Should return nil when kit wrapper instance is nil");
}

#pragma mark - getSession Tests

- (void)testGetSessionReturnsTokenBearingSessionFromKit {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);

    // The token and its expiry are what getSessionId cannot carry, so they are what this asserts:
    // a session that arrives without them identifies the customer but authorizes nothing.
    MPRoktTestKitInstance *kitInstance = [[MPRoktTestKitInstance alloc] init];
    kitInstance.sessionToReturn = [[MPRoktSession alloc] initWithSessionId:@"sid"
                                                             sessionToken:@"jwt"
                                                                expiresAt:@(123)];
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[mockKitRegister]);

    MPRoktSession *result = [self.rokt getSession];

    XCTAssertEqualObjects(result.sessionId, @"sid");
    XCTAssertEqualObjects(result.sessionToken, @"jwt");
    XCTAssertEqualObjects(result.expiresAt, @(123));
}

- (void)testGetSessionReturnsNilWhenTheKitDoesNotImplementIt {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);

    // An older kit predating the token-bearing session. It must read as absent rather than
    // raising, because the core asks every registered Rokt kit without knowing its version.
    OCMStub([mockKitRegister wrapperInstance]).andReturn([[NSObject alloc] init]);
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[mockKitRegister]);

    XCTAssertNil([self.rokt getSession]);
}

- (void)testGetSessionRejectsAKitThatDoesNotAdoptTheDispatchProtocol {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);

    // Implements the selector but does not adopt the protocol. The header promises such a kit is
    // rejected without being invoked, which getSessionId has always honoured and getSession did
    // not: it was reached by selector alone, so any object answering the name would be called.
    MPRoktNonconformingKitInstance *kitInstance = [[MPRoktNonconformingKitInstance alloc] init];
    kitInstance.sessionToReturn = [[MPRoktSession alloc] initWithSessionId:@"sid"
                                                             sessionToken:@"jwt"
                                                                expiresAt:@(123)];
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[mockKitRegister]);

    XCTAssertNil([self.rokt getSession]);
}

#pragma mark - handleURLCallback Tests

- (void)testHandleURLCallbackReturnsYESWhenKitClaimsURL {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);

    MPRoktTestKitInstance *kitInstance = [[MPRoktTestKitInstance alloc] init];
    kitInstance.handleURLCallbackReturn = YES;
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);

    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[mockKitRegister]);

    NSURL *url = [NSURL URLWithString:@"myapp://afterpay-redirect?token=abc"];
    BOOL result = [self.rokt handleURLCallback:url];

    XCTAssertTrue(result, @"Should return YES when the kit claims the URL");
    XCTAssertEqualObjects(kitInstance.lastHandleURLCallbackURL, url, @"Kit should have received the URL");
}

- (void)testHandleURLCallbackReturnsNOWhenKitDoesNotClaimURL {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);

    MPRoktTestKitInstance *kitInstance = [[MPRoktTestKitInstance alloc] init];
    kitInstance.handleURLCallbackReturn = NO;
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);

    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[mockKitRegister]);

    NSURL *url = [NSURL URLWithString:@"myapp://unrelated"];
    BOOL result = [self.rokt handleURLCallback:url];

    XCTAssertFalse(result, @"Should return NO when the kit does not claim the URL");
}

- (void)testHandleURLCallbackReturnsNOWhenNoActiveKits {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[]);

    NSURL *url = [NSURL URLWithString:@"myapp://afterpay-redirect"];
    BOOL result = [self.rokt handleURLCallback:url];

    XCTAssertFalse(result, @"Should return NO when no kits are active");
}

- (void)testHandleURLCallbackReturnsNOWhenRoktKitNotRegistered {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    // A non-Rokt kit is registered
    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(@999);
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[mockKitRegister]);

    NSURL *url = [NSURL URLWithString:@"myapp://afterpay-redirect"];
    BOOL result = [self.rokt handleURLCallback:url];

    XCTAssertFalse(result, @"Should return NO when the Rokt Kit is not registered");
}

- (void)testHandleURLCallbackReturnsNOForNilURL {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnonnull"
    BOOL result = [self.rokt handleURLCallback:nil];
#pragma clang diagnostic pop
    XCTAssertFalse(result, @"Should return NO when url is nil");
}

- (void)testDispatchIgnoresSelectorImplementationsWithoutProtocolConformance {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    id mockKitRegister = OCMProtocolMock(@protocol(MPExtensionKitProtocol));
    OCMStub([(id<MPExtensionKitProtocol>)mockKitRegister code]).andReturn(kTestRoktKitId);

    MPRoktNonconformingKitInstance *kitInstance = [[MPRoktNonconformingKitInstance alloc] init];
    kitInstance.sessionIdToReturn = @"should-not-be-used";
    kitInstance.handleURLCallbackReturn = YES;
    OCMStub([mockKitRegister wrapperInstance]).andReturn(kitInstance);
    OCMStub([self.mockContainer activeKitsRegistry]).andReturn(@[mockKitRegister]);
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[mockKitRegister]);

    XCTAssertNil([self.rokt getSessionId]);
    XCTAssertFalse([self.rokt handleURLCallback:[NSURL URLWithString:@"myapp://afterpay-redirect"]]);

    [self.rokt logRoktApiDiagnostic:@"SELECT_PLACEMENTS"];
    XCTAssertNil(kitInstance.lastDiagnosticCode);
}

#pragma mark - Wrapper Route SPI Screen View ID Correlation

- (void)testSelectPlacementsResolvesScreenViewIdFromWrapperRouteSPI {
    MParticle *instance = [MParticle sharedInstance];
    SEL reportSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    XCTAssertTrue([instance respondsToSelector:reportSelector],
                  @"MParticle must expose undocumented host-required wrapper route selector for IMP dispatch");
    SEL selectWithRouteSelector = NSSelectorFromString(@"mp_selectPlacements:attributes:embeddedViews:config:onEvent:routeKey:");
    XCTAssertTrue([self.rokt respondsToSelector:selectWithRouteSelector],
                  @"MPRokt must expose undocumented routeKey placement selector for IMP dispatch");

    MPAutoScreenTracker *tracker = [MPAutoScreenTracker shared];
    BOOL wasEnabled = tracker.isEnabled;
    BOOL wasOptOut = instance.stateMachine.optOut;
    BOOL (^previousSceneOverride)(UIWindowScene *) = MPAutoScreenTracker.isWindowSceneEligibleOverride;
    MPAutoScreenTracker.isWindowSceneEligibleOverride = ^BOOL(UIWindowScene *scene) { return YES; };
    instance.stateMachine.optOut = NO;
    [instance.stateMachine clearScreenViewIds];
    [tracker resetAllState];
    [tracker configureWrapperEmitCallback:nil];
    [tracker attachStateMachine:instance.stateMachine];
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

    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    [[[self.mockContainer stub] andReturnValue:OCMOCK_VALUE(YES)] kitsInitialized];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    typedef void (*WrapperRouteIMP)(id, SEL, NSString * _Nullable, NSString * _Nullable, NSDictionary<NSString *, id> * _Nullable, UIViewController * _Nullable);
    WrapperRouteIMP reportIMP = (WrapperRouteIMP)[instance methodForSelector:reportSelector];
    typedef void (*SelectRouteIMP)(id, SEL, NSString *, NSDictionary<NSString *, NSString *> * _Nullable, NSDictionary<NSString *, RoktEmbeddedView *> * _Nullable, RoktConfig * _Nullable, void (^ _Nullable)(RoktEvent *), NSString * _Nullable);
    SelectRouteIMP selectRouteIMP = (SelectRouteIMP)[self.rokt methodForSelector:selectWithRouteSelector];

    @try {
        // Report first wrapper route via undocumented host-required SPI.
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/1", @{@"sku": @"1"}, hostController);
        [self mp_drainSDKWork];

        NSString *firstScreenViewId = [tracker screenViewIdForWrapperRouteKey:@"/product/1" stateMachine:instance.stateMachine];
        XCTAssertNotNil(firstScreenViewId);
        NSString *resolvedFirst = [instance.stateMachine resolvePlacementScreenViewIdWithCallerId:nil];
        if (resolvedFirst != nil) {
            XCTAssertEqualObjects(resolvedFirst, firstScreenViewId);
        }
        XCTAssertFalse([instance.stateMachine isManualScreenLoggingLatched],
                       @"Wrapper route SPI must not trip native manual screen logging latch");

        __block NSString *firstPlacementScreenViewId = nil;
        __block NSString *capturedRouteKey = nil;
        __block NSNumber *capturedGeneration = nil;
        SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
        id stubToken = OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                                            event:nil
                                                       parameters:[OCMArg any]
                                                      messageType:MPMessageTypeEvent
                                                         userInfo:nil]).andDo(^(NSInvocation *invocation) {
            __unsafe_unretained MPForwardQueueParameters *params = nil;
            [invocation getArgument:&params atIndex:4];
            firstPlacementScreenViewId = params.scopedScreenViewId;
            capturedRouteKey = MPForwardQueueParametersGetWrapperRouteKey(params);
            capturedGeneration = params.scopedScreenViewIdGeneration;
        });
        (void)stubToken;

        selectRouteIMP(self.rokt, selectWithRouteSelector, @"RoktLayout", @{@"sandbox": @"true"}, nil, nil, nil, @"/product/1");
        // In unhosted xctest, resolvePlacementScreenViewIdWithCallerId:nil has no resolved UIWindow snapshot;
        // dispatch-time routeKey -> screen_view_id resolution is unconditionally covered in MPKitContainerTests.
        if (resolvedFirst != nil) {
            XCTAssertEqualObjects(firstPlacementScreenViewId, firstScreenViewId);
        }
        XCTAssertEqualObjects(capturedRouteKey, @"/product/1");
        XCTAssertEqualObjects(capturedGeneration, @([instance.stateMachine screenViewIdGeneration]));

        // Report a new routeKey with the same masked screenName; must mint a new screen_view_id
        // while preserving /product/1's ID for in-flight placements keyed to /product/1.
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/2", @{@"sku": @"2"}, hostController);
        [self mp_drainSDKWork];

        NSString *secondScreenViewId = [tracker screenViewIdForWrapperRouteKey:@"/product/2" stateMachine:instance.stateMachine];
        XCTAssertNotNil(secondScreenViewId);
        XCTAssertNotEqualObjects(secondScreenViewId, firstScreenViewId);
        XCTAssertEqualObjects([tracker screenViewIdForWrapperRouteKey:@"/product/1" stateMachine:instance.stateMachine],
                              firstScreenViewId);
        NSString *resolvedSecond = [instance.stateMachine resolvePlacementScreenViewIdWithCallerId:nil];
        if (resolvedSecond != nil) {
            XCTAssertEqualObjects(resolvedSecond, secondScreenViewId);
        }

        // Plain no-route selectPlacements: falls back to the current active screen_view_id.
        firstPlacementScreenViewId = nil;
        capturedRouteKey = nil;
        [self.rokt selectPlacements:@"RoktLayout" attributes:@{@"sandbox": @"true"}];
        if (resolvedSecond != nil) {
            XCTAssertEqualObjects(firstPlacementScreenViewId, secondScreenViewId);
        }
        XCTAssertNil(capturedRouteKey);

        [tracker setEnabled:NO installSwizzles:NO];
        MPWrapperRouteScreenViewIdStatus status = MPWrapperRouteScreenViewIdStatusResolved;
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/product/1" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusFallbackAllowed);
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/unknown" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusFallbackAllowed);
        [tracker setEnabled:YES installSwizzles:NO];

        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/unknown" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusUnknownRouteKey);

        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusFallbackAllowed);
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"   " stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusFallbackAllowed);
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:nil stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusFallbackAllowed);

        firstPlacementScreenViewId = nil;
        capturedRouteKey = nil;
        selectRouteIMP(self.rokt, selectWithRouteSelector, @"RoktLayout", @{@"screen_view_id": @"sv-caller-explicit"}, nil, nil, nil, @"/unknown");
        XCTAssertEqualObjects(firstPlacementScreenViewId, @"sv-caller-explicit");
        XCTAssertNil(capturedRouteKey);

        reportIMP(instance, reportSelector, @"/product/:id", @"/product/optout-live", @{@"sku": @"8"}, hostController);
        [self mp_drainSDKWork];
        XCTAssertNotNil([tracker screenViewIdForWrapperRouteKey:@"/product/optout-live" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        instance.stateMachine.optOut = YES;
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/product/optout-live" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusOptedOut);
        instance.stateMachine.optOut = NO;

        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-no-track", @{@"sku": @"9"}, hostController);
        [self mp_drainSDKWork];
        XCTAssertNotNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-no-track" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        [tracker setNoTrack:YES forController:hostController];
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-no-track", @{@"sku": @"10"}, hostController);
        [tracker setNoTrack:NO forController:hostController];
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-no-track" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusUnknownRouteKey);

        reportIMP(instance, reportSelector, @"/product/live-x", @"/product/live-x", nil, hostController);
        [self mp_drainSDKWork];
        NSString *visibleId = [tracker screenViewIdForWrapperRouteKey:@"/product/live-x" stateMachine:instance.stateMachine status:&status];
        XCTAssertNotNil(visibleId);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        reportIMP(instance, reportSelector, @"/product/live-y", @"/product/live-y", nil, hostController);
        [self mp_drainSDKWork];
        UIViewController *unattachedHost = [[UIViewController alloc] init];
        reportIMP(instance, reportSelector, @"/product/unattached", @"/product/live-x", nil, unattachedHost);
        XCTAssertEqualObjects([tracker screenViewIdForWrapperRouteKey:@"/product/live-x" stateMachine:instance.stateMachine status:&status],
                              visibleId);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);

        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-blank", @{@"sku": @"11"}, hostController);
        [self mp_drainSDKWork];
        XCTAssertNotNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-blank" stateMachine:instance.stateMachine]);
        reportIMP(instance, reportSelector, @"", @"/product/drop-blank", @{@"sku": @"12"}, hostController);
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-blank" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusUnknownRouteKey);
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-blank", @{@"sku": @"11"}, hostController);
        [self mp_drainSDKWork];
        XCTAssertNotNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-blank" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);

        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-optout", @{@"sku": @"13"}, hostController);
        [self mp_drainSDKWork];
        XCTAssertNotNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-optout" stateMachine:instance.stateMachine]);
        instance.stateMachine.optOut = YES;
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-optout", @{@"sku": @"14"}, hostController);
        instance.stateMachine.optOut = NO;
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-optout" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusUnknownRouteKey);

        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-manual", @{@"sku": @"15"}, hostController);
        [self mp_drainSDKWork];
        XCTAssertNotNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-manual" stateMachine:instance.stateMachine]);
        __block BOOL manualLatched = YES;
        [tracker configureCallbacksWithIsOptedOut:nil
                                  isManualLatched:^BOOL { return manualLatched; }
                                             emit:nil];
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/drop-manual", @{@"sku": @"16"}, hostController);
        manualLatched = NO;
        [tracker resetManualLatchedProvider];
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/product/drop-manual" stateMachine:instance.stateMachine status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusUnknownRouteKey);
    } @finally {
        MPAutoScreenTracker.isWindowSceneEligibleOverride = previousSceneOverride;
        [tracker resetManualLatchedProvider];
        [tracker setEnabled:wasEnabled installSwizzles:NO];
        [tracker resetAllState];
        [instance.stateMachine clearScreenViewIds];
        instance.stateMachine.optOut = wasOptOut;
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

- (void)testReReportingEmittedWrapperRouteUnderModalPreservesIdAndDoesNotReemit {
    MParticle *instance = [MParticle sharedInstance];
    SEL reportSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    typedef void (*WrapperRouteIMP)(id, SEL, NSString * _Nullable, NSString * _Nullable, NSDictionary<NSString *, id> * _Nullable, UIViewController * _Nullable);
    WrapperRouteIMP reportIMP = (WrapperRouteIMP)[instance methodForSelector:reportSelector];

    MPAutoScreenTracker *tracker = [MPAutoScreenTracker shared];
    BOOL wasEnabled = tracker.isEnabled;
    BOOL wasOptOut = instance.stateMachine.optOut;
    BOOL (^previousSceneOverride)(UIWindowScene *) = MPAutoScreenTracker.isWindowSceneEligibleOverride;
    MPAutoScreenTracker.isWindowSceneEligibleOverride = ^BOOL(UIWindowScene *scene) { return YES; };
    instance.stateMachine.optOut = NO;
    [instance.stateMachine clearScreenViewIds];
    [tracker resetAllState];
    [tracker configureWrapperEmitCallback:nil];
    [tracker attachStateMachine:instance.stateMachine];
    [tracker setEnabled:YES installSwizzles:NO];

    MPRoktModalHostViewController *hostController = [[MPRoktModalHostViewController alloc] init];
    UIApplication *app = [MPApplication_PRIVATE sharedUIApplication];
    UIWindowScene *activeScene = app ? [MPAutoScreenTracker eligibleWindowSceneInApplication:app] : nil;
    UIWindow *window = activeScene
        ? [[UIWindow alloc] initWithWindowScene:activeScene]
        : [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    window.frame = activeScene ? activeScene.coordinateSpace.bounds : CGRectMake(0, 0, 320, 480);
    window.rootViewController = hostController;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];

    self.mockInstance = OCMPartialMock(instance);
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    NSMutableArray<NSString *> *emittedIds = [NSMutableArray array];
    OCMStub([(MParticle *)self.mockInstance mp_logWrapperScreen:[OCMArg any]
                                                     attributes:[OCMArg any]
                                                     controller:[OCMArg any]
                                                          scene:[OCMArg any]
                                                     completion:[OCMArg any]]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained void (^completion)(BOOL) = nil;
        [invocation getArgument:&completion atIndex:6];
        NSString *mintedId = [@"sv-modal-" stringByAppendingString:@(emittedIds.count + 1).stringValue];
        [emittedIds addObject:mintedId];
        if (completion) {
            completion(YES);
        }
        __unsafe_unretained NSString *returnId = mintedId;
        [invocation setReturnValue:&returnId];
    });

    @try {
        reportIMP(instance, reportSelector, @"/product/:id", @"/product/modal-keep", @{@"sku": @"1"}, hostController);
        [self mp_drainSDKWork];

        MPWrapperRouteScreenViewIdStatus status = MPWrapperRouteScreenViewIdStatusUnknownRouteKey;
        NSString *initialId = [tracker screenViewIdForWrapperRouteKey:@"/product/modal-keep"
                                                         stateMachine:instance.stateMachine
                                                               status:&status];
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        XCTAssertEqualObjects(initialId, @"sv-modal-1");
        XCTAssertEqual(emittedIds.count, 1u);

        UIViewController *modal = [[UIViewController alloc] init];
        modal.modalPresentationStyle = UIModalPresentationFullScreen;
        hostController.stubbedPresentedController = modal;

        reportIMP(instance, reportSelector, @"/product/:id", @"/product/modal-keep", @{@"sku": @"1"}, hostController);
        [self mp_drainSDKWork];

        NSString *coveredId = [tracker screenViewIdForWrapperRouteKey:@"/product/modal-keep"
                                                         stateMachine:instance.stateMachine
                                                               status:&status];
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        XCTAssertEqualObjects(coveredId, initialId);
        XCTAssertEqual(emittedIds.count, 1u);

        hostController.stubbedPresentedController = nil;
        [tracker evaluateVisibleScreenNowWithRoot:hostController scene:activeScene];
        [self mp_drainSDKWork];

        NSString *afterDismissId = [tracker screenViewIdForWrapperRouteKey:@"/product/modal-keep"
                                                              stateMachine:instance.stateMachine
                                                                    status:&status];
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        XCTAssertEqualObjects(afterDismissId, initialId);
        XCTAssertEqual(emittedIds.count, 1u);
    } @finally {
        hostController.stubbedPresentedController = nil;
        MPAutoScreenTracker.isWindowSceneEligibleOverride = previousSceneOverride;
        [tracker resetManualLatchedProvider];
        [tracker setEnabled:wasEnabled installSwizzles:NO];
        [tracker resetAllState];
        [instance.stateMachine clearScreenViewIds];
        instance.stateMachine.optOut = wasOptOut;
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

- (void)testWrapperRouteMovesScreenViewIdOwnerToNewController {
    MParticle *instance = [MParticle sharedInstance];
    SEL reportSelector = NSSelectorFromString(@"mp_reportWrapperRoute:routeKey:attributes:hostController:");
    typedef void (*WrapperRouteIMP)(id, SEL, NSString * _Nullable, NSString * _Nullable, NSDictionary<NSString *, id> * _Nullable, UIViewController * _Nullable);
    WrapperRouteIMP reportIMP = (WrapperRouteIMP)[instance methodForSelector:reportSelector];

    MPAutoScreenTracker *tracker = [MPAutoScreenTracker shared];
    BOOL wasEnabled = tracker.isEnabled;
    BOOL wasOptOut = instance.stateMachine.optOut;
    BOOL (^previousSceneOverride)(UIWindowScene *) = MPAutoScreenTracker.isWindowSceneEligibleOverride;
    MPAutoScreenTracker.isWindowSceneEligibleOverride = ^BOOL(UIWindowScene *scene) { return YES; };
    instance.stateMachine.optOut = NO;
    [instance.stateMachine clearScreenViewIds];
    [tracker resetAllState];
    [tracker configureWrapperEmitCallback:nil];
    [tracker attachStateMachine:instance.stateMachine];
    [tracker setEnabled:YES installSwizzles:NO];

    MPRoktModalHostViewController *hostController = [[MPRoktModalHostViewController alloc] init];
    MPRoktModalHostViewController *secondHost = [[MPRoktModalHostViewController alloc] init];
    UIApplication *app = [MPApplication_PRIVATE sharedUIApplication];
    UIWindowScene *activeScene = app ? [MPAutoScreenTracker eligibleWindowSceneInApplication:app] : nil;
    UIWindow *window = activeScene
        ? [[UIWindow alloc] initWithWindowScene:activeScene]
        : [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    window.frame = activeScene ? activeScene.coordinateSpace.bounds : CGRectMake(0, 0, 320, 480);
    window.rootViewController = hostController;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];

    self.mockInstance = OCMPartialMock(instance);
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];
    NSMutableArray<NSString *> *emittedIds = [NSMutableArray array];
    NSMutableArray<UIViewController *> *emittedControllers = [NSMutableArray array];
    OCMStub([(MParticle *)self.mockInstance mp_logWrapperScreen:[OCMArg any]
                                                     attributes:[OCMArg any]
                                                     controller:[OCMArg any]
                                                          scene:[OCMArg any]
                                                     completion:[OCMArg any]]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained UIViewController *ctrl = nil;
        __unsafe_unretained void (^completion)(BOOL) = nil;
        [invocation getArgument:&ctrl atIndex:4];
        [invocation getArgument:&completion atIndex:6];
        NSString *mintedId = [@"sv-move-" stringByAppendingString:@(emittedIds.count + 1).stringValue];
        [emittedIds addObject:mintedId];
        if (ctrl) {
            [emittedControllers addObject:ctrl];
        }
        if (completion) {
            completion(YES);
        }
        __unsafe_unretained NSString *returnId = mintedId;
        [invocation setReturnValue:&returnId];
    });

    @try {
        reportIMP(instance, reportSelector, @"/modal", @"/modal/move-owner", nil, hostController);
        [self mp_drainSDKWork];

        MPWrapperRouteScreenViewIdStatus status = MPWrapperRouteScreenViewIdStatusUnknownRouteKey;
        XCTAssertEqualObjects([tracker screenViewIdForWrapperRouteKey:@"/modal/move-owner"
                                                         stateMachine:instance.stateMachine
                                                               status:&status],
                              @"sv-move-1");
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        XCTAssertEqual(emittedIds.count, 1u);

        secondHost.view.frame = window.bounds;
        [window addSubview:secondHost.view];
        hostController.stubbedPresentedController = secondHost;
        secondHost.stubbedPresentingController = hostController;

        reportIMP(instance, reportSelector, @"/modal", @"/modal/move-owner", nil, secondHost);
        [self mp_drainSDKWork];
        XCTAssertEqual(emittedIds.count, 1u);
        XCTAssertEqualObjects([tracker screenViewIdForWrapperRouteKey:@"/modal/move-owner"
                                                         stateMachine:instance.stateMachine
                                                               status:&status],
                              @"sv-move-1");
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);

        // Clean-up for the old controller must not clear the moved route's screen-view id or trigger re-emit.
        reportIMP(instance, reportSelector, @"", @"/modal/move-owner", nil, hostController);
        [tracker evaluateVisibleScreenNowWithRoot:hostController scene:activeScene];
        [self mp_drainSDKWork];
        XCTAssertEqualObjects([tracker screenViewIdForWrapperRouteKey:@"/modal/move-owner"
                                                         stateMachine:instance.stateMachine
                                                               status:&status],
                              @"sv-move-1");
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
        XCTAssertEqual(emittedIds.count, 1u);

        // Clean-up for the new controller must clear the screen-view id and mark the route for re-emit.
        reportIMP(instance, reportSelector, @"", @"/modal/move-owner", nil, secondHost);
        XCTAssertNil([tracker screenViewIdForWrapperRouteKey:@"/modal/move-owner"
                                                stateMachine:instance.stateMachine
                                                      status:&status]);
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusUnknownRouteKey);

        [tracker evaluateVisibleScreenNowWithRoot:hostController scene:activeScene];
        [self mp_drainSDKWork];
        XCTAssertEqual(emittedIds.count, 2u);
        XCTAssertEqual(emittedControllers.lastObject, secondHost);
        XCTAssertEqualObjects([tracker screenViewIdForWrapperRouteKey:@"/modal/move-owner"
                                                         stateMachine:instance.stateMachine
                                                               status:&status],
                              @"sv-move-2");
        XCTAssertEqual(status, MPWrapperRouteScreenViewIdStatusResolved);
    } @finally {
        hostController.stubbedPresentedController = nil;
        secondHost.stubbedPresentingController = nil;
        [secondHost.view removeFromSuperview];
        MPAutoScreenTracker.isWindowSceneEligibleOverride = previousSceneOverride;
        [tracker resetManualLatchedProvider];
        [tracker setEnabled:wasEnabled installSwizzles:NO];
        [tracker resetAllState];
        [instance.stateMachine clearScreenViewIds];
        instance.stateMachine.optOut = wasOptOut;
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

#pragma mark - Cold-Start Config Timeout Tests (S7)

- (void)testColdStartDefaultTimeoutIsThreeSeconds {
    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    @try {
        [MPRokt setColdStartTimeoutOverride:-1.0];
        XCTAssertEqualWithAccuracy([MPRokt effectiveColdStartTimeout], 3.0, 0.001);
    } @finally {
        [MPRokt setColdStartTimeoutOverride:previousOverride];
    }
}

- (void)testSelectPlacementsTimesOutDuringSlowConfigAndDropsLateForward {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    __block BOOL kitsInitialized = NO;
    OCMStub([self.mockContainer kitsInitialized]).andDo(^(NSInvocation *invocation) {
        BOOL value = kitsInitialized;
        [invocation setReturnValue:&value];
    });
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    NSMutableArray<MPForwardQueueParameters *> *capturedParams = [NSMutableArray array];
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained MPForwardQueueParameters *params = nil;
        [invocation getArgument:&params atIndex:4];
        if (params) {
            [capturedParams addObject:params];
        }
    });

    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.15];
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    __block BOOL semaphoreSignaled = NO;
    @try {
        // Hold the message queue like a slow synchronous /config fetch (8s in production).
        dispatch_async([MParticle messageQueue], ^{
            dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
        });

        XCTestExpectation *failureExp = [self expectationWithDescription:@"selectPlacements emits PlacementFailure on timeout"];
        NSMutableArray<RoktEvent *> *receivedEvents = [NSMutableArray array];
        [self.rokt selectPlacements:@"checkout"
                         attributes:@{@"sandbox": @"true"}
                      embeddedViews:nil
                             config:nil
                            onEvent:^(RoktEvent * _Nonnull event) {
            [receivedEvents addObject:event];
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [failureExp fulfill];
            }
        }];

        [self waitForExpectations:@[failureExp] timeout:kMPRoktForwardTimeout];
        XCTAssertEqual(receivedEvents.count, 1u);
        XCTAssertTrue([receivedEvents.firstObject isKindOfClass:[RoktPlacementFailure class]]);
        XCTAssertEqualObjects(((RoktPlacementFailure *)receivedEvents.firstObject).identifier, @"checkout");
        XCTAssertEqual(capturedParams.count, 0u);

        // Unblock the slow config request and mark kits initialized: the timed-out offer must carry a finished guard.
        kitsInitialized = YES;
        dispatch_semaphore_signal(release);
        semaphoreSignaled = YES;
        [self drainPendingAsyncWork];
        XCTAssertEqual(capturedParams.count, 1u);
        XCTAssertFalse(MPForwardQueueParametersConsumeColdStartWait(capturedParams.firstObject),
                       @"timed-out placement guard must be finished so attemptToLogEventToKit skips it");
        XCTAssertEqual(receivedEvents.count, 1u, @"PlacementFailure must be emitted only once");

        // Subsequent placements after kits are initialized must carry no cold-start guard.
        [self.rokt selectPlacements:@"checkout-after" attributes:@{@"sandbox": @"true"}];
        [self drainPendingAsyncWork];
        XCTAssertEqual(capturedParams.count, 2u);
        XCTAssertTrue(MPForwardQueueParametersConsumeColdStartWait(capturedParams.lastObject));
    } @finally {
        if (!semaphoreSignaled) {
            dispatch_semaphore_signal(release);
        }
        [MPRokt setColdStartTimeoutOverride:previousOverride];
    }
}

- (void)testEventsSubscriberReceivesPlacementFailureWhenColdStartSelectPlacementsTimesOut {
    MParticle *instance = [MParticle sharedInstance];
    self.mockInstance = OCMPartialMock(instance);
    self.mockContainer = OCMClassMock([MPKitContainer_PRIVATE class]);
    __block BOOL kitsInitialized = NO;
    OCMStub([self.mockContainer kitsInitialized]).andDo(^(NSInvocation *invocation) {
        BOOL value = kitsInitialized;
        [invocation setReturnValue:&value];
    });
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    [[[self.mockInstance stub] andReturn:self.mockContainer] kitContainer_PRIVATE];
    [[[self.mockInstance stub] andReturn:self.mockInstance] sharedInstance];

    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    __block MPForwardQueueParameters *capturedLateParams = nil;
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained MPForwardQueueParameters *params = nil;
        [invocation getArgument:&params atIndex:4];
        capturedLateParams = params;
    });
    OCMStub([self.mockContainer forwardSDKCall:@selector(events:onEvent:)
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]);

    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.15];
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    __block BOOL semaphoreSignaled = NO;
    @try {
        dispatch_async([MParticle messageQueue], ^{
            dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
        });

        XCTestExpectation *failureExp = [self expectationWithDescription:@"events subscriber receives PlacementFailure"];
        NSMutableArray<RoktEvent *> *eventsReceived = [NSMutableArray array];
        [self.rokt events:@"wrapper-placement" onEvent:^(RoktEvent * _Nonnull event) {
            [eventsReceived addObject:event];
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [failureExp fulfill];
            }
        }];
        // Wrappers (Flutter, Cordova, React Native) pass onEvent:nil to selectPlacements.
        [self.rokt selectPlacements:@"wrapper-placement"
                         attributes:@{@"sandbox": @"true"}
                      embeddedViews:nil
                             config:nil
                            onEvent:nil];

        [self waitForExpectations:@[failureExp] timeout:kMPRoktForwardTimeout];
        XCTAssertEqual(eventsReceived.count, 1u);
        XCTAssertEqualObjects(((RoktPlacementFailure *)eventsReceived.firstObject).identifier, @"wrapper-placement");
        XCTAssertNil(capturedLateParams);

        kitsInitialized = YES;
        dispatch_semaphore_signal(release);
        semaphoreSignaled = YES;
        [self drainPendingAsyncWork];
        XCTAssertNotNil(capturedLateParams);
        XCTAssertFalse(MPForwardQueueParametersConsumeColdStartWait(capturedLateParams),
                       @"timed-out wrapper placement guard must be finished so replay skips it");
    } @finally {
        if (!semaphoreSignaled) {
            dispatch_semaphore_signal(release);
        }
        [MPRokt setColdStartTimeoutOverride:previousOverride];
    }
}

- (void)testQueuedForwardGuardDropsPlacementAfterTimeoutAndAllowsUnguardedParameters {
    MPForwardQueueParameters *unguarded = [[MPForwardQueueParameters alloc] init];
    XCTAssertTrue(MPForwardQueueParametersConsumeColdStartWait(unguarded));
    XCTAssertTrue(MPForwardQueueParametersConsumeColdStartWait(nil));

    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:NO];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    __block MPForwardQueueParameters *capturedParameters = nil;
    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.6];
    @try {
        XCTestExpectation *capturedExp = [self expectationWithDescription:@"queued placement parameters captured before timeout"];
        XCTestExpectation *failureExp = [self expectationWithDescription:@"queued placement times out before kit replay"];
        OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                             event:nil
                                        parameters:[OCMArg any]
                                       messageType:MPMessageTypeEvent
                                          userInfo:nil]).andDo(^(NSInvocation *invocation) {
            __unsafe_unretained MPForwardQueueParameters *params = nil;
            [invocation getArgument:&params atIndex:4];
            capturedParameters = params;
            [capturedExp fulfill];
        });
        [self.rokt selectPlacements:@"queued-timeout"
                         attributes:@{@"sandbox": @"true"}
                      embeddedViews:nil
                             config:nil
                            onEvent:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [failureExp fulfill];
            }
        }];
        [self waitForExpectations:@[capturedExp] timeout:kMPRoktForwardTimeout];
        XCTAssertNotNil(capturedParameters);

        [self waitForExpectations:@[failureExp] timeout:kMPRoktForwardTimeout];
        XCTAssertFalse(MPForwardQueueParametersConsumeColdStartWait(capturedParameters),
                       @"replay path must drop a placement whose cold-start wait already timed out");
    } @finally {
        [MPRokt setColdStartTimeoutOverride:previousOverride];
    }
}

- (void)testSelectShoppableAdsTimesOutDuringSlowConfig {
    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:NO];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    SEL shoppableSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
    __block MPForwardQueueParameters *capturedLateParams = nil;
    OCMStub([self.mockContainer forwardSDKCall:shoppableSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained MPForwardQueueParameters *params = nil;
        [invocation getArgument:&params atIndex:4];
        capturedLateParams = params;
    });

    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.15];
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    __block BOOL semaphoreSignaled = NO;
    @try {
        dispatch_async([MParticle messageQueue], ^{
            dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
        });

        XCTestExpectation *failureExp = [self expectationWithDescription:@"selectShoppableAds emits PlacementFailure on timeout"];
        [self.rokt selectShoppableAds:@"shoppable-timeout"
                           attributes:@{@"sandbox": @"true"}
                               config:nil
                              onEvent:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [failureExp fulfill];
            }
        }];
        [self waitForExpectations:@[failureExp] timeout:kMPRoktForwardTimeout];
        XCTAssertNil(capturedLateParams);

        dispatch_semaphore_signal(release);
        semaphoreSignaled = YES;
        [self drainPendingAsyncWork];
        XCTAssertNotNil(capturedLateParams);
        XCTAssertFalse(MPForwardQueueParametersConsumeColdStartWait(capturedLateParams));
    } @finally {
        if (!semaphoreSignaled) {
            dispatch_semaphore_signal(release);
        }
        [MPRokt setColdStartTimeoutOverride:previousOverride];
    }
}

- (void)testClearSessionCancelsPendingColdStartWait {
    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:NO];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    id trackerClassMock = OCMClassMock([MPAutoScreenTracker class]);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];
    OCMStub(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded]));
    OCMStub(ClassMethod([trackerClassMock resolveEarlyPlacementScreenViewIdWithStateMachine:[OCMArg any]
                                                                         capturedGeneration:0
                                                                                   deadline:0
                                                                                 completion:[OCMArg any]])).ignoringNonObjectArgs();

    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    __block NSInteger forwardCount = 0;
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        forwardCount += 1;
    });
    OCMStub([self.mockContainer forwardSDKCall:@selector(clearSession)
                                         event:nil
                                    parameters:nil
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]);

    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.15];
    @try {
        XCTestExpectation *noFailureExp = [self expectationWithDescription:@"clearSession suppresses timeout PlacementFailure for deferred cold placement"];
        noFailureExp.inverted = YES;
        [self.rokt selectPlacements:@"cancelled-placement"
                         attributes:@{@"sandbox": @"true"}
                      embeddedViews:nil
                             config:nil
                            onEvent:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [noFailureExp fulfill];
            }
        }];
        [self.rokt clearSession];

        [self waitForExpectations:@[noFailureExp] timeout:kMPRoktNegativeTimeout];
        [self drainPendingAsyncWork];
        XCTAssertEqual(forwardCount, 0);
    } @finally {
        [trackerClassMock stopMocking];
        [stateMachineMock stopMocking];
        [MPRokt setColdStartTimeoutOverride:previousOverride];
    }
}

- (void)testDeferredColdStartPlacementUsesCallTimeBudgetNotPostDeferBudget {
    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:NO];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];

    // Hold appearance deferral open without completing so the test proves the cold-start budget
    // starts at call time instead of after deferral completes.
    id trackerClassMock = OCMClassMock([MPAutoScreenTracker class]);
    __block BOOL deferStarted = NO;
    __block void (^heldDeferCompletion)(NSString * _Nullable) = nil;
    OCMStub(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded]));
    OCMStub(ClassMethod([trackerClassMock resolveEarlyPlacementScreenViewIdWithStateMachine:[OCMArg any]
                                                                         capturedGeneration:0
                                                                                   deadline:0
                                                                                 completion:[OCMArg any]]))
        .ignoringNonObjectArgs()
        .andDo(^(NSInvocation *invocation) {
            __unsafe_unretained void (^completion)(NSString * _Nullable) = nil;
            [invocation getArgument:&completion atIndex:5];
            heldDeferCompletion = [completion copy];
            deferStarted = YES;
        });

    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    __block MPForwardQueueParameters *capturedLateParams = nil;
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained MPForwardQueueParameters *params = nil;
        [invocation getArgument:&params atIndex:4];
        capturedLateParams = params;
    });

    NSTimeInterval previousAppearTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride;
    NSTimeInterval previousColdStartTimeout = [MPRokt coldStartTimeoutOverride];
    MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = 1.5;
    [MPRokt setColdStartTimeoutOverride:0.25];
    @try {
        XCTestExpectation *failureExp = [self expectationWithDescription:@"cold-start timeout fires while deferred for AutoLogPageView"];
        CFTimeInterval start = NSProcessInfo.processInfo.systemUptime;
        __block CFTimeInterval failureTime = 0;
        [self.rokt selectPlacements:@"deferred-slow-config"
                         attributes:@{@"sandbox": @"true"}
                      embeddedViews:nil
                             config:nil
                            onEvent:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                failureTime = NSProcessInfo.processInfo.systemUptime;
                [failureExp fulfill];
            }
        }];
        XCTAssertTrue(deferStarted, @"placement must have entered appearance deferral");
        [self waitForExpectations:@[failureExp] timeout:1.0];
        XCTAssertLessThan(failureTime - start, 1.0, @"cold-start timeout must fire before the appearance deferral completes");
        XCTAssertNil(capturedLateParams);

        // Even when appearance deferral later completes, the guard is already finished so the kit skips it.
        if (heldDeferCompletion) {
            heldDeferCompletion(@"late-screen-id");
            heldDeferCompletion = nil;
        }
        [self drainPendingAsyncWork];
        XCTAssertNotNil(capturedLateParams);
        XCTAssertFalse(MPForwardQueueParametersConsumeColdStartWait(capturedLateParams));
    } @finally {
        heldDeferCompletion = nil;
        [trackerClassMock stopMocking];
        MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride = previousAppearTimeout;
        [MPRokt setColdStartTimeoutOverride:previousColdStartTimeout];
        [stateMachineMock stopMocking];
    }
}

- (void)testGlobalEventsAndEmptyIdentifierSubscriberReceiveColdStartTimeout {
    [self mp_stubSharedInstanceWithOriginalConfig:@[] kitsInitialized:NO];
    OCMStub([self.mockContainer activeKitsRegistryWithoutWaiting]).andReturn(@[]);
    OCMStub([self.mockContainer forwardSDKCall:@selector(events:onEvent:)
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]);
    OCMStub([self.mockContainer forwardSDKCall:@selector(globalEvents:)
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]);
    SEL placementSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
    OCMStub([self.mockContainer forwardSDKCall:placementSelector
                                         event:nil
                                    parameters:[OCMArg any]
                                   messageType:MPMessageTypeEvent
                                      userInfo:nil]);

    NSTimeInterval previousOverride = [MPRokt coldStartTimeoutOverride];
    [MPRokt setColdStartTimeoutOverride:0.15];
    dispatch_semaphore_t release = dispatch_semaphore_create(0);
    __block BOOL semaphoreSignaled = NO;
    @try {
        dispatch_async([MParticle messageQueue], ^{
            dispatch_semaphore_wait(release, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPRoktForwardTimeout * NSEC_PER_SEC)));
        });

        XCTestExpectation *emptyExp = [self expectationWithDescription:@"empty-identifier subscriber receives PlacementFailure"];
        XCTestExpectation *globalExp = [self expectationWithDescription:@"globalEvents subscriber receives PlacementFailure"];
        [self.rokt events:@"" onEvent:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [emptyExp fulfill];
            }
        }];
        [self.rokt globalEvents:^(RoktEvent * _Nonnull event) {
            if ([event isKindOfClass:[RoktPlacementFailure class]]) {
                [globalExp fulfill];
            }
        }];
        [self.rokt selectPlacements:@""
                         attributes:@{@"sandbox": @"true"}
                      embeddedViews:nil
                             config:nil
                            onEvent:nil];

        [self waitForExpectations:@[emptyExp, globalExp] timeout:kMPRoktForwardTimeout];
        dispatch_semaphore_signal(release);
        semaphoreSignaled = YES;
        [self drainPendingAsyncWork];
    } @finally {
        if (!semaphoreSignaled) {
            dispatch_semaphore_signal(release);
        }
        [MPRokt setColdStartTimeoutOverride:previousOverride];
    }
}

- (void)testResolveEarlyPlacementScreenViewIdFlagOffResolvesSynchronouslyWithoutInstallingHooks {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    id trackerClassMock = OCMClassMock([MPAutoScreenTracker class]);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];
    [[[stateMachineMock stub] andReturn:@"sync-layout-id"] resolvePlacementScreenViewIdWithCallerId:nil];
    OCMReject(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded]));

    __block BOOL completed = NO;
    __block NSString *resolvedId = nil;
    __block BOOL cancelled = YES;
    @try {
        [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:nil
                                                                          completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
            completed = YES;
            resolvedId = screenViewId;
            cancelled = didCancel;
        }];
        XCTAssertTrue(completed);
        XCTAssertFalse(cancelled);
        XCTAssertEqualObjects(resolvedId, @"sync-layout-id");
        OCMVerifyAll(trackerClassMock);
    } @finally {
        [trackerClassMock stopMocking];
        [stateMachineMock stopMocking];
    }
}

- (void)testResolveEarlyPlacementScreenViewIdValidCallerAndOffMainBypassDeferral {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    id trackerClassMock = OCMClassMock([MPAutoScreenTracker class]);
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(NO)] optOut];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];
    [[[stateMachineMock stub] andReturn:@"caller-sv-1"] resolvePlacementScreenViewIdWithCallerId:@"caller-sv-1"];
    [[[stateMachineMock stub] andReturn:@"bg-sv-1"] resolvePlacementScreenViewIdWithCallerId:nil];
    OCMReject(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded]));

    @try {
        __block BOOL callerCompleted = NO;
        __block NSString *callerResolved = nil;
        __block BOOL callerCancelled = YES;
        [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:@"caller-sv-1"
                                                                          completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
            callerCompleted = YES;
            callerResolved = screenViewId;
            callerCancelled = didCancel;
        }];
        XCTAssertTrue(callerCompleted);
        XCTAssertFalse(callerCancelled);
        XCTAssertEqualObjects(callerResolved, @"caller-sv-1");

        XCTestExpectation *bgExp = [self expectationWithDescription:@"off-main early placement lookup resolves synchronously"];
        __block BOOL bgCompletedBeforeReturn = NO;
        __block NSString *bgResolved = nil;
        __block BOOL bgCancelled = YES;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            __block BOOL completedInline = NO;
            [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:nil
                                                                              completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
                completedInline = YES;
                bgResolved = screenViewId;
                bgCancelled = didCancel;
            }];
            bgCompletedBeforeReturn = completedInline;
            [bgExp fulfill];
        });
        [self waitForExpectations:@[bgExp] timeout:kMPRoktAsyncTimeout];
        XCTAssertTrue(bgCompletedBeforeReturn);
        XCTAssertFalse(bgCancelled);
        XCTAssertEqualObjects(bgResolved, @"bg-sv-1");
        OCMVerifyAll(trackerClassMock);
    } @finally {
        [trackerClassMock stopMocking];
        [stateMachineMock stopMocking];
    }
}

- (void)testResolveEarlyPlacementScreenViewIdFlagOnDefersAndValidatesState {
    [self mp_stubRunningKitContainerWithLockFree:YES];
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    id stateMachineMock = OCMPartialMock(stateMachine);
    id trackerClassMock = OCMClassMock([MPAutoScreenTracker class]);
    MPIdentityApi *identity = [MParticle sharedInstance].identity;
    MParticleUser *originalUser = identity.currentUser;
    MParticleUser * (^makeUser)(NSNumber *) = ^MParticleUser *(NSNumber *userId) {
        MParticleUser *user = [[MParticleUser alloc] init];
        [user setUserId:userId];
        return user;
    };

    __block BOOL liveOptOut = NO;
    __block uint64_t liveGeneration = 7;
    __block NSMutableArray<void (^)(NSString * _Nullable)> *capturedCompletions = [NSMutableArray array];

    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] enableAutoLogPageView];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_shouldDeferEarlyPlacements];
    [[[stateMachineMock stub] andReturnValue:OCMOCK_VALUE(YES)] mp_hasActivePlacementWindow];
    [[[stateMachineMock stub] andDo:^(NSInvocation *invocation) {
        [invocation setReturnValue:&liveOptOut];
    }] optOut];
    [[[stateMachineMock stub] andDo:^(NSInvocation *invocation) {
        [invocation setReturnValue:&liveGeneration];
    }] screenViewIdGeneration];

    OCMStub(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded]));
    OCMStub(ClassMethod([trackerClassMock resolveEarlyPlacementScreenViewIdWithStateMachine:[OCMArg any]
                                                                         capturedGeneration:0
                                                                                   deadline:0
                                                                                 completion:[OCMArg isNotNil]])).ignoringNonObjectArgs().andDo(^(NSInvocation *invocation) {
        __unsafe_unretained void (^captured)(NSString * _Nullable) = nil;
        [invocation getArgument:&captured atIndex:5];
        if (captured) {
            [capturedCompletions addObject:[captured copy]];
        }
    });

    @try {
        identity.currentUser = makeUser(@0);
        __block BOOL didComplete = NO;
        __block NSString *resolved = nil;
        __block BOOL cancelled = YES;
        [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:nil
                                                                          completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
            didComplete = YES;
            resolved = screenViewId;
            cancelled = didCancel;
        }];
        XCTAssertFalse(didComplete);
        XCTAssertEqual(capturedCompletions.count, 1u);
        if (capturedCompletions.count == 1u) {
            // User 0 -> first real user preserves the deferred screen_view_id.
            identity.currentUser = makeUser(@101);
            capturedCompletions[0](@"deferred-layout-id");
            XCTAssertTrue(didComplete);
            XCTAssertFalse(cancelled);
            XCTAssertEqualObjects(resolved, @"deferred-layout-id");
        }

        // Known user switch preserves the page ID at core; the kit enforces ownership at handoff.
        resolved = @"sentinel";
        cancelled = YES;
        [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:nil
                                                                          completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
            resolved = screenViewId;
            cancelled = didCancel;
        }];
        XCTAssertEqual(capturedCompletions.count, 2u);
        if (capturedCompletions.count == 2u) {
            identity.currentUser = makeUser(@202);
            capturedCompletions[1](@"deferred-layout-id");
            XCTAssertFalse(cancelled);
            XCTAssertEqualObjects(resolved, @"deferred-layout-id");
        }

        // Ordinary missing ID is reported as not cancelled.
        resolved = @"sentinel";
        cancelled = YES;
        [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:nil
                                                                          completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
            resolved = screenViewId;
            cancelled = didCancel;
        }];
        XCTAssertEqual(capturedCompletions.count, 3u);
        if (capturedCompletions.count == 3u) {
            capturedCompletions[2](nil);
            XCTAssertFalse(cancelled);
            XCTAssertNil(resolved);
        }

        // Generation change (for example opt-out and back in) reports cancellation.
        resolved = @"sentinel";
        cancelled = NO;
        [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:nil
                                                                          completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
            resolved = screenViewId;
            cancelled = didCancel;
        }];
        XCTAssertEqual(capturedCompletions.count, 4u);
        if (capturedCompletions.count == 4u) {
            liveGeneration = 8;
            capturedCompletions[3](@"deferred-layout-id");
            XCTAssertTrue(cancelled);
            XCTAssertNil(resolved);
        }

        // Opt-out during the wait reports cancellation.
        resolved = @"sentinel";
        cancelled = NO;
        [[MParticle sharedInstance] mp_resolveEarlyPlacementScreenViewIdWithCallerId:nil
                                                                          completion:^(NSString * _Nullable screenViewId, BOOL didCancel) {
            resolved = screenViewId;
            cancelled = didCancel;
        }];
        XCTAssertEqual(capturedCompletions.count, 5u);
        if (capturedCompletions.count == 5u) {
            liveOptOut = YES;
            capturedCompletions[4](@"deferred-layout-id");
            XCTAssertTrue(cancelled);
            XCTAssertNil(resolved);
        }

        OCMVerify(ClassMethod([trackerClassMock installAppearanceHooksIfNeeded]));
    } @finally {
        identity.currentUser = originalUser;
        [trackerClassMock stopMocking];
        [stateMachineMock stopMocking];
    }
}

@end
