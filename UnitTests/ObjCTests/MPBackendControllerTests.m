#import <XCTest/XCTest.h>
#import <OCMock/OCMock.h>
#import <objc/runtime.h>
#import "MPBackendController.h"
#import "MPIConstants.h"
#import "MPPersistenceUtilities.h"
#import "MPEvent.h"
#import "MParticleUserNotification.h"
#import "mParticle.h"
#import "MPKitContainer+MParticlePrivate.h"
#import "MPBaseTestCase.h"
#import "MPUserDefaultsConnector.h"

#if TARGET_OS_IOS == 1
#import <CoreLocation/CoreLocation.h>
#endif
@import mParticle_Apple_SDK_Swift;

@interface MParticleUser ()

- (void)setIdentitySync:(NSString *)identityString identityType:(MPIdentity)identityType;
- (void)setUserId:(NSNumber *)userId;

@end

@interface MPIdentityApi ()

@property(nonatomic, strong, readwrite, nonnull) MParticleUser *currentUser;

@end

@interface MPBackendController_PRIVATE (ScreenViewIdTesting)
- (BOOL)isRoktKitPresent;
@end

#pragma mark - MParticle+Tests category
@interface MParticle (Tests)

+ (dispatch_queue_t)messageQueue;
@property (nonatomic, strong, nonnull) MPBackendController_PRIVATE *backendController;
@property (nonatomic, strong) MPPersistenceStorePRIVATE *persistenceStore;
@property (nonatomic, strong) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
@property (nonatomic, strong, nullable) NSString *dataPlanId;
@property (nonatomic, strong, nullable) NSNumber *dataPlanVersion;
@property (nonatomic, strong, nonnull) MParticleOptions *options;
- (void)initializePersistence;
- (MPLog *)getLogger;

@end

#pragma mark - MPKitContainer category for unit tests
@interface MPKitContainer_PRIVATE(Tests)

- (id<MPKitProtocol>)startKit:(NSNumber *)integrationId configuration:(MPKitConfiguration *)kitConfiguration;

@end

#pragma mark - MPBackendController+Tests category
@interface MPBackendController_PRIVATE(Tests)

@property (nonatomic, strong) MPNetworkCommunication_PRIVATE *networkCommunication;
- (MPUploadBuilderContext *)uploadBuilderContext;
@property (nonatomic, strong) NSMutableDictionary *userAttributes;
@property (nonatomic, strong) NSMutableArray *userIdentities;
@property (nonatomic, strong) id<MPBackendPersistence> persistence;
@property (nonatomic, strong, readonly) MPBackendSessionState *sessionState;
- (void)beginUploadTimer;
- (void)endUploadTimer;
- (void)beginSession;

- (NSString *)caseInsensitiveKeyInDictionary:(NSDictionary *)dictionary withKey:(NSString *)key;
- (void)handleApplicationDidFinishLaunching:(NSNotification *)notification;
- (void)handleApplicationDidBecomeActive:(NSNotification *)notification;
- (void)logRemoteNotificationWithNotificationController:(MPNotificationController_PRIVATE *const)notificationController;
- (void)parseConfigResponse:(NSDictionary *)configurationDictionary;
- (void)parseResponseHeader:(NSDictionary *)responseDictionary session:(MPSession *)session;
- (void)processOpenSessionsEndingCurrent:(BOOL)endCurrentSession completionHandler:(dispatch_block_t)completionHandler;
- (void)resetUserIdentitiesFirstTimeUseFlag;
- (void)saveMessage:(MPMessage *)message updateSession:(BOOL)updateSession;
- (void)uploadMessagesFromSession:(MPSession *)session completionHandler:(void(^)(MPSession *uploadedSession))completionHandler;
- (BOOL)checkAttribute:(NSDictionary *)attributesDictionary key:(NSString *)key value:(id)value error:(out NSError *__autoreleasing *)error;
- (BOOL)checkAttribute:(NSDictionary *)attributesDictionary key:(NSString *)key value:(id)value maxValueLength:(NSUInteger)maxValueLength error:(out NSError *__autoreleasing *)error;
- (NSArray *)batchMessageArraysFromMessageArray:(NSArray *)messages maxBatchMessages:(NSInteger)maxBatchMessages maxBatchBytes:(NSInteger)maxBatchBytes maxMessageBytes:(NSInteger)maxMessageBytes;
- (void)backgroundTaskBlock;
- (MPExecStatus)checkForKitsAndUploadWithCompletionHandler:(void (^ _Nullable)(BOOL didShortCircuit))completionHandler;
- (NSMutableArray<NSDictionary<NSString *, id> *> *)userIdentitiesForUserId:(NSNumber *)userId;
- (void)cleanUp:(NSTimeInterval)currentTime;
- (void)processDidFinishLaunching:(NSNotification *)notification;
- (void)beginBackgroundTask;
- (void)endBackgroundTask;
- (instancetype)initWithDelegate:(id<MPBackendControllerDelegate>)delegate
                     persistence:(id<MPBackendPersistence>)persistence;
- (void)beginBackgroundTimeCheckLoop;
- (void)cancelBackgroundTimeCheckLoop;
- (void)endSessionIfTimedOut;
@property NSOperationQueue *backgroundCheckQueue;
@property NSTimeInterval timeOfLastEventInBackground;
@property NSTimeInterval timeAppWentToBackgroundInCurrentSession;

@end

@interface MPBlockingConfigConnector : NSObject <MPConnectorProtocol>

@property (nonatomic, strong) dispatch_semaphore_t gate;
@property (nonatomic, strong) dispatch_semaphore_t returned;
@property (nonatomic, copy, nullable) void (^onStarted)(void);
@property (nonatomic, assign) NSInteger getRequestCount;

@end

@implementation MPBlockingConfigConnector

- (id<MPConnectorResponseProtocol>)responseFromGetRequestToURL:(MPURL *)url {
    void (^callback)(void) = nil;
    @synchronized (self) {
        self.getRequestCount += 1;
        callback = self.onStarted;
    }
    if (callback) {
        callback();
    }
    long waited = dispatch_semaphore_wait(self.gate, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    dispatch_semaphore_signal(self.returned);
    if (waited != 0) {
        MPConnectorResponse *timeout = [[MPConnectorResponse alloc] init];
        timeout.error = [NSError errorWithDomain:@"MPBackendControllerTests" code:-1 userInfo:nil];
        return timeout;
    }

    MPConnectorResponse *response = [[MPConnectorResponse alloc] init];
    response.httpResponse = [[NSHTTPURLResponse alloc] initWithURL:url.url
                                                        statusCode:HTTPStatusCodeSuccess
                                                       HTTPVersion:@"HTTP/1.1"
                                                      headerFields:@{@"ETag": @"etag-s8",
                                                                     @"Cache-Control": @"max-age=600"}];
    response.data = [NSJSONSerialization dataWithJSONObject:@{@"dt": @"ac"} options:0 error:nil];
    return response;
}

- (id<MPConnectorResponseProtocol>)responseFromPostRequestToURL:(MPURL *)url
                                                        message:(nullable NSString *)message
                                               serializedParams:(nullable NSData *)serializedParams
                                                         secret:(nullable NSString *)secret {
    return [[MPConnectorResponse alloc] init];
}

@end

@interface MPBlockingConfigConnectorFactory : NSObject <MPConnectorFactoryProtocol>

@property (nonatomic, strong) NSObject<MPConnectorProtocol> *connector;

@end

@implementation MPBlockingConfigConnectorFactory

- (NSObject<MPConnectorProtocol> *)createConnector {
    return self.connector;
}

@end

#pragma mark - MPBackendControllerTests unit test class
@interface MPBackendControllerTests : MPBaseTestCase <MPBackendControllerDelegate> {
    dispatch_queue_t messageQueue;
}

@property (nonatomic, strong) MPBackendController_PRIVATE *backendController;
@property (nonatomic, strong) MPSession *session;

@end

@implementation MPBackendControllerTests

- (MPUploadBuilderContext *)uploadBuilderContext {
    return [self.backendController uploadBuilderContext];
}

- (void)setUp {
    [super setUp];

    [MPPersistenceUtilities setMpid:@1];
    // Must read messageQueue AFTER [MParticle sharedInstance] triggers singleton
    // recreation, otherwise we get the old executor's queue.
    messageQueue = [MParticle messageQueue];
    
    [MParticle sharedInstance].stateMachine.apiKey = @"unit_test_app_key";
    [MParticle sharedInstance].stateMachine.secret = @"unit_test_secret";
    
    [MParticle sharedInstance].kitContainer_PRIVATE = [[MPKitContainer_PRIVATE alloc] init];
    
    [[MParticle sharedInstance] initializePersistence];
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    [MParticle sharedInstance].backendController =
        [[MPBackendController_PRIVATE alloc] initWithDelegate:(id<MPBackendControllerDelegate>)[MParticle sharedInstance]
                                                 persistence:persistence];
    self.backendController = [MParticle sharedInstance].backendController;
    messageQueue = [MParticle messageQueue];
}

- (void)tearDown {
    [MParticle sharedInstance].stateMachine.launchInfo = nil;
    [super tearDown];
}

- (void)testDefaultInitializerRetainsSession {
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc] init];
    MPSession *session = [[MPSession alloc] initWithStartTime:100 userId:@1];
    backend.session = session;
    XCTAssertEqual(backend.session, session);
}

- (void)testEveryInitializerCreatesStableSessionState {
    NSArray<MPBackendController_PRIVATE *> *backends = @[
        [[MPBackendController_PRIVATE alloc] init],
        [[MPBackendController_PRIVATE alloc] initWithDelegate:self],
        [[MPBackendController_PRIVATE alloc] initWithDelegate:self persistence:self.backendController.persistence]
    ];
    for (MPBackendController_PRIVATE *backend in backends) {
        MPBackendSessionState *state = backend.sessionState;
        XCTAssertNotNil(state);
        XCTAssertEqual(state, backend.sessionState);
        MPSession *session = [[MPSession alloc] initWithStartTime:100 userId:@1];
        backend.session = session;
        XCTAssertEqual(state.session, session);
    }
}

- (void)testUploadTimerOperationsDoNotWaitForSessionTransition {
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc] init];
    backend.uploadInterval = 1;
    dispatch_group_t timers = dispatch_group_create();
    [backend.sessionState withSessionLock:^{
        dispatch_group_async(timers, dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
            [backend beginUploadTimer];
            [backend endUploadTimer];
        });
        XCTAssertEqual(dispatch_group_wait(timers, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)), 0);
        // A callback that is already inside a session transition can also operate the timer.
        [backend beginUploadTimer];
        [backend endUploadTimer];
    }];
    XCTAssertEqual(dispatch_group_wait(timers, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)), 0);
}

- (void)testBackendHostReadsTheLiveSDKInstance {
    MParticle *instance = [MParticle sharedInstance];
    id<MPBackendHost> host = (id<MPBackendHost>)[[MPUserDefaultsConnector alloc] init];
    XCTAssertTrue([host conformsToProtocol:@protocol(MPBackendHost)]);

    instance.dataPlanId = @"plan";
    instance.dataPlanVersion = @2;
    XCTAssertEqualObjects([host dataPlanId], @"plan");
    XCTAssertEqualObjects([host dataPlanVersion], @2);
    // The SDK's shared logger, not the connector's own -logger, which builds a new one per call.
    XCTAssertEqual([host sdkLogger], [instance getLogger]);
    XCTAssertEqual([host stateMachine], instance.stateMachine);
    XCTAssertEqualObjects([host sdkVersion], kMParticleSDKVersion);
    NSDictionary *batch = @{@"batch": @1};
    XCTAssertEqual([host transformBatch:batch], batch);
    XCTAssertEqualObjects([host mpId], [MPPersistenceUtilities mpId]);
    XCTAssertEqual([host automaticSessionTracking], instance.automaticSessionTracking);
    XCTAssertEqual([host messageQueue], [MParticle messageQueue]);
    XCTAssertEqual([host optOut], instance.stateMachine.optOut);
    XCTAssertEqualObjects([host crashMaxPLReportLength], instance.stateMachine.crashMaxPLReportLength);
    XCTAssertEqualObjects([host persistenceMaxAge], instance.persistenceMaxAgeSeconds);
    XCTAssertEqualObjects([host nullUserAttributeValue], kMPNullUserAttributeString);
    XCTAssertEqual([host isDevelopmentEnvironment], [MPStateMachine_PRIVATE environment] == MPEnvironmentDevelopment);
    XCTAssertEqual([host attributeKeyLengthLimit], LIMIT_ATTR_KEY_LENGTH);
    XCTAssertEqual([host attributeValueLengthLimit], LIMIT_ATTR_VALUE_LENGTH);
    XCTAssertNotNil([host userDefaults]);
    XCTAssertNotNil([host uploadBatchLimits]);
    XCTAssertNotNil([host currentUploadSettings]);
    XCTAssertEqual([host openPersistence], instance.persistenceStore);
    [host storeUploadSettingsWithApiKey:@"round-trip-key" secret:@"round-trip-secret" networkOptions:nil];
    XCTAssertEqualObjects([host apiKeyOfUploadSettings:[host lastUploadSettings]], @"round-trip-key");
    XCTAssertNil([host apiKeyOfUploadSettings:[[NSObject alloc] init]]);
    XCTAssertTrue([(id)[host makeNetworkCommunication] isKindOfClass:[MPNetworkCommunication_PRIVATE class]]);
}

- (void)testTheControllerAnswersTheOwnerCallbacksItsCategoryImplements {
    // MPBackendAssemblyOwner's optional requirements are the ones the boundary category implements, so a
    // missing one would be skipped without an error.
    MPBackendController_PRIVATE *controller = [[MPBackendController_PRIVATE alloc] init];
    unsigned int count = 0;
    struct objc_method_description *methods = protocol_copyMethodDescriptionList(@protocol(MPBackendAssemblyOwner), NO, YES, &count);
    XCTAssertGreaterThan(count, 0u);
    for (unsigned int i = 0; i < count; i++) {
        XCTAssertTrue([controller respondsToSelector:methods[i].name], @"%@", NSStringFromSelector(methods[i].name));
    }
    free(methods);
}

- (void)testSessionOwnershipDoesNotPublishStateMachineMirror {
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    stateMachine.currentSession = nil;
    __weak MPSession *weakSession;
    @autoreleasepool {
        MPSession *session = [[MPSession alloc] initWithStartTime:100 userId:@1];
        self.backendController.session = session;
        XCTAssertEqual(self.backendController.session, session);
        XCTAssertNil(stateMachine.currentSession);

        stateMachine.currentSession = session;
        weakSession = session;
        session = nil;
        XCTAssertNotNil(weakSession);
        XCTAssertEqual(self.backendController.session, stateMachine.currentSession);
        self.backendController.session.userId = @2;
        XCTAssertEqualObjects(stateMachine.currentSession.userId, @2);
    }
    XCTAssertNotNil(weakSession);
    self.backendController.session = nil;
    XCTAssertNil(weakSession);
    XCTAssertNil(stateMachine.currentSession);
}

- (void)forwardLogInstall {}

- (void)forwardLogUpdate {}

- (void)configureNetworkPerformanceMeasurement {}

- (void)configureSocialNetwork:(NSNumber *)socialNetworkNumber {}

- (void)sessionDidBegin:(MPSession *)session {}

- (void)sessionDidEnd:(MPSession *)session {}

#if TARGET_OS_IOS == 1
- (NSDictionary *)remoteNotificationDictionary {
    UIMutableUserNotificationAction *dinoHandsUserAction = [[UIMutableUserNotificationAction alloc] init];
    dinoHandsUserAction.identifier = @"DINO_CAB_ACTION_IDENTIFIER";
    dinoHandsUserAction.title = @"Dino Cab";
    dinoHandsUserAction.activationMode = UIUserNotificationActivationModeForeground;
    dinoHandsUserAction.destructive = NO;
    
    UIMutableUserNotificationAction *shortArmsUserAction = [[UIMutableUserNotificationAction alloc] init];
    shortArmsUserAction.identifier = @"DINO_UBER_ACTION_IDENTIFIER";
    shortArmsUserAction.title = @"Dino Uber";
    shortArmsUserAction.activationMode = UIUserNotificationActivationModeBackground;
    shortArmsUserAction.destructive = NO;
    
    UIMutableUserNotificationCategory *dinosaurCategory = [[UIMutableUserNotificationCategory alloc] init];
    dinosaurCategory.identifier = @"DINOSAUR_TRANSPORTATION_CATEGORY";
    [dinosaurCategory setActions:@[dinoHandsUserAction, shortArmsUserAction] forContext:UIUserNotificationActionContextDefault];
    
    // Categories
    NSSet *categories = [NSSet setWithObjects:dinosaurCategory, nil];
    
    UIUserNotificationSettings *userNotificationSettings = [UIUserNotificationSettings settingsForTypes:UIUserNotificationTypeBadge | UIUserNotificationTypeSound | UIUserNotificationTypeAlert
                                                                                             categories:categories];
    
    UIApplication *application = [UIApplication sharedApplication];
    [application registerUserNotificationSettings:userNotificationSettings];
    [application registerForRemoteNotifications];
    
    NSDictionary *remoteNotificationDictionary = @{@"aps":@{
        @"alert":@{
            @"body":@"Your pre-historic ride has arrived.",
            @"show-view":@NO
        },
        @"badge":@1,
        @"sound":@"t-rex_roar.aiff",
        @"category":@"DINOSAUR_TRANSPORTATION_CATEGORY"
    }
    };
    
    return remoteNotificationDictionary;
}

#endif

- (void)testBeginSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Begin session test"];
    dispatch_sync(messageQueue, ^{
        [self.backendController beginSession];
        self.session = self.backendController.session;
        MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
        
        NSMutableArray *sessions = [persistence fetchSessions];
        MPSession *session = [sessions lastObject];
        
        XCTAssertEqualObjects(session, self.session, @"Sessions are not equal.");
        
        NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        MPMessage *message = [messages lastObject];
        
        XCTAssertEqualObjects(message.messageType, @"ss", @"Message type is not session start.");
        
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testEndSession {
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"End session test"];
    dispatch_sync(messageQueue, ^{
        [self.backendController beginSession];
        self.session = self.backendController.session;
        NSMutableArray *sessions = [persistence fetchSessions];
        MPSession *session = [sessions lastObject];
        MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
        XCTAssertEqualObjects(session, stateMachine.currentSession, @"Current session and last session in the database are not equal.");
        
        NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        BOOL containsSessionStart = NO;
        
        for (MPMessage *message in messages) {
            if ([message.messageType isEqualToString:@"ss"]) {
                containsSessionStart = YES;
            }
        }
        
        XCTAssertTrue(containsSessionStart, @"Begin session does not contain a session start message.");
        
        [self.backendController endSession];
        [self.backendController endSession];
        [self.backendController endSession];
        [self.backendController endSession];
        [self.backendController endSession];
        [self.backendController endSession];
        [self.backendController endSession];
        
        messagesDictionary = [persistence fetchMessagesForUploading];
        sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        NSUInteger endSessionCount = 0;
        for (MPMessage *message in messages) {
            if ([message.messageType isEqualToString:@"se"]) {
                ++endSessionCount;
            }
        }
        
        XCTAssertEqual(endSessionCount, 1, @"Logging session end multiple times.");
        
        [persistence deletePreviousSession];
        
        MPSession *previousSession = [persistence fetchPreviousSession];
        XCTAssertNil(previousSession, @"Previous session is not being removed.");
        
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testAutomaticSessionEnd {
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    XCTestExpectation *expectation = [self expectationWithDescription:@"Automatic session end"];
    // Not installed on the SDK: the SDK would then hold the proxy, not the controller that begins
    // the session, and only the SDK's own controller publishes its session.
    id mockBackendController = OCMPartialMock(self.backendController);
    self.backendController = mockBackendController;
    
    // Keep the main run loop available while session work runs on the SDK queue.
    dispatch_async(messageQueue, ^{
        [self.backendController beginSession];
        self.session = self.backendController.session;
        NSMutableArray *sessions = [persistence fetchSessions];
        MPSession *session = [sessions lastObject];
        MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
        XCTAssertEqualObjects(session, stateMachine.currentSession, @"Current session and last session in the database are not equal.");
        
        NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        
        BOOL containsSessionStart = NO;
        
        for (MPMessage *message in messages) {
            if ([message.messageType isEqualToString:@"ss"]) {
                containsSessionStart = YES;
            }
        }
        
        XCTAssertTrue(containsSessionStart, @"Begin session does not contain a session start message.");
        
        [(MPBackendController_PRIVATE *)[mockBackendController expect] waitForKitsAndUploadWithCompletionHandler:OCMOCK_ANY];
        
        [self.backendController processOpenSessionsEndingCurrent:YES completionHandler:nil];
        
        [mockBackendController verify];
        [expectation fulfill];
    });

    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testBackgroundBlock {
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    XCTestExpectation *expectation = [self expectationWithDescription:@"Begin background block test"];
    
    dispatch_async(messageQueue, ^{
        [self.backendController beginSession];
        self.session = self.backendController.session;
        NSMutableArray *sessions = [persistence fetchSessions];
        MPSession *session = [sessions lastObject];
        MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
        XCTAssertEqualObjects(session, stateMachine.currentSession, @"Current session and last session in the database are not equal.");
        
        NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        BOOL containsSessionStart = NO;
        
        for (MPMessage *message in messages) {
            if ([message.messageType isEqualToString:@"ss"]) {
                containsSessionStart = YES;
            }
        }
        XCTAssertTrue(containsSessionStart, @"Begin session does not contain a session start message.");
        
        [self.backendController endSession];
        [self.backendController beginSession];
        session = self.backendController.session;
        sessions = [persistence fetchSessions];
        XCTAssertEqual(sessions.count, 2);
        XCTAssertNotNil(self.backendController.session);
        
        MPMessage *message = [persistence fetchSessionEndMessageInSession:session];
        XCTAssertNil(message);
        
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testSessionStartTimestamp {
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:0];
    [self.backendController beginSessionWithIsManual:NO date:date];
    XCTAssertEqual(self.backendController.session.startTime, date.timeIntervalSince1970);
}

- (void)testCheckAttributeValueEmpty {
    NSError *error = nil;
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo"
                                                         value:[NSNull null]
                                                         error:&error];
    XCTAssertTrue(success);
    XCTAssertNil(error);
    
    error = nil;
    [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo"
                                          value:@""
                                          error:&error];
    XCTAssertTrue(success);
    XCTAssertNil(error);
}

- (void)testCheckAttributeStringAttribute {
    NSError *error = nil;
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:@"bar" error:&error];
    XCTAssert(success);
    XCTAssertNil(error);
}

- (void)testCheckAttributeNumberAttribute {
    NSError *error = nil;
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:@123.0 error:&error];
    XCTAssert(success);
    XCTAssertNil(error);
}

- (void)testCheckAttributeArrayAttribute {
    NSError *error = nil;
    NSArray *arrayValue = @[ @"foo", @"bar"];
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:arrayValue error:&error];
    XCTAssert(success);
    XCTAssertNil(error);
}

- (void)testCheckAttributeArrayValuesTooLongAttribute {
    NSError *error = nil;
    id mockValue = [OCMockObject mockForClass:[NSString class]];
    OCMStub([mockValue length]).andReturn(LIMIT_ATTR_VALUE_LENGTH);
    NSArray *arrayValue = @[@"foo", mockValue];
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:arrayValue error:&error];
    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeValueTooLong, error.code);
}

- (void)testCheckAttributeArrayValueInvalidLongAttribute {
    NSError *error = nil;
    NSArray *arrayValue = @[@"foo", @10.0];

    MParticle *mParticle = [MParticle sharedInstance];
    MPILogLevel previousLogLevel = mParticle.logLevel;
    void (^previousCustomLogger)(NSString *) = [mParticle.customLogger copy];
    __block NSString *logMessage = nil;
    mParticle.logLevel = MPILogLevelError;
    mParticle.customLogger = ^(NSString *message) {
        logMessage = message;
    };

    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:arrayValue error:&error];

    mParticle.customLogger = previousCustomLogger;
    mParticle.logLevel = previousLogLevel;

    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeInvalidDataType, error.code);
    XCTAssertEqualObjects(logMessage, @"mParticle -> Error while setting attribute value list: all user attribute entries in the array must be of type string. Error entry: 10");
}

- (void)testCheckAttributeArrayValuesTooLongLog {
    NSError *error = nil;
    NSString *longValue = [@"a" stringByPaddingToLength:LIMIT_ATTR_VALUE_LENGTH withString:@"a" startingAtIndex:0];
    NSArray *arrayValue = @[@"foo", longValue];

    MParticle *mParticle = [MParticle sharedInstance];
    MPILogLevel previousLogLevel = mParticle.logLevel;
    void (^previousCustomLogger)(NSString *) = [mParticle.customLogger copy];
    __block NSString *logMessage = nil;
    mParticle.logLevel = MPILogLevelError;
    mParticle.customLogger = ^(NSString *message) {
        logMessage = message;
    };

    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:arrayValue error:&error];

    mParticle.customLogger = previousCustomLogger;
    mParticle.logLevel = previousLogLevel;

    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeValueTooLong, error.code);
    XCTAssertEqualObjects(logMessage, @"mParticle -> Error while setting attribute value list: combined length of list values longer than the maximum alowed.");
}


- (void)testCheckAttributeNoMaximum {
    id mockAttributes = [OCMockObject mockForClass:[NSMutableDictionary class]];
    OCMStub([mockAttributes count]).andReturn(200);
    NSError *error = nil;
    BOOL success = [MPBackendController_PRIVATE checkAttribute:mockAttributes key:@"foo" value:@"bar" error:&error];
    XCTAssertTrue(success);
    XCTAssertNil(error);
}

- (void)testCheckAttributeKeyTooLong {
    id mockKey = [OCMockObject mockForClass:[NSString class]];
    OCMStub([mockKey length]).andReturn(LIMIT_ATTR_KEY_LENGTH+1);
    
    NSError *error = nil;
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:mockKey value:@"foo" error:&error];
    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeKeyTooLong, error.code);
}

- (void)testCheckAttributeValueTooLong {
    id mockValue = [OCMockObject mockForClass:[NSString class]];
    OCMStub([mockValue length]).andReturn(LIMIT_ATTR_VALUE_LENGTH+1);
    OCMStub([mockValue stringByTrimmingCharactersInSet:OCMOCK_ANY]).andReturn(@"foo");
    NSError *error = nil;
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:mockValue error:&error];
    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeValueTooLong, error.code);
}

- (void)testCheckAttributeValueNil {
    NSError *error = nil;
    NSString *nilValue = nil;
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:@"foo" value:nilValue error:&error];
    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeNilValue, error.code);
}

- (void)testCheckAttributeKeyNullNil {
    NSError *error = nil;
    NSString *nilKey = (NSString*)[NSNull null];
    BOOL success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:nilKey value:@"foo" error:&error];
    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeInvalidKey, error.code);
    
    error = nil;
    nilKey = nil;
    success = [MPBackendController_PRIVATE checkAttribute:[NSDictionary dictionary] key:nilKey value:@"foo" error:&error];
    XCTAssertFalse(success);
    XCTAssertNotNil(error);
    XCTAssertEqual(MPAttributeValidationErrorCodeInvalidKey, error.code);
}

- (void)testBatchCycle {
    [MParticle sharedInstance].dataPlanId = @"test";
    [MParticle sharedInstance].dataPlanVersion = @(1);
    
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPEvent *event = [[MPEvent alloc] initWithName:@"Unit Test Event" type:MPEventTypeOther];
    event.customAttributes = @{@"key":@"value"};
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    [self.backendController logEvent:event
                   completionHandler:^(MPEvent *event, MPExecStatus execStatus) {}];
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"test"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:1]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    BOOL eventFound = NO;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringEvent]) {
            eventFound = YES;
        }
    }
    XCTAssertTrue(eventFound, @"Message for logEvent is not being saved.");
    
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId] sessionId:[NSNumber numberWithLong:self->_session.sessionId] messages:messages sessionTimeout:100 uploadInterval:100 dataPlanId:@"test" dataPlanVersion:@(1) uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    XCTAssertNotNil(uploadBuilder, @"Upload builder should not have been nil.");
    
    [uploadBuilder withUserAttributes:[self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]] deletedUserAttributes:nil];
    [uploadBuilder withUserIdentities:[self.backendController userIdentitiesForUserId:[MPPersistenceUtilities mpId]]];
    [uploadBuilder build:^(MPUpload *upload) {
        [persistence saveUpload:upload optedOut:NO];
        
        NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"test"];
        NSArray *messageArray =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:1]];
        
        XCTAssertNotNil(messageArray, @"There are no messages in session.");
        
        NSArray *uploads = [persistence fetchUploads];
        XCTAssertGreaterThan(uploads.count, 0, @"Messages are not being transfered to the Uploads table.");
        
        for (MPUpload *upload in uploads) {
            [persistence deleteUpload:upload];
        }
        
        uploads = [persistence fetchUploads];
        XCTAssertNil(uploads, @"Uploads are not being deleted.");
    }];
}

- (void)testPrepareBatchesUsesInjectedPersistenceForEnrichment {
    MPPersistenceStorePRIVATE *sharedStore = MParticle.sharedInstance.persistenceStore;
    MPForwardRecordPRIVATE *sharedRecord = [[MPForwardRecordPRIVATE alloc]
        initWithId:0 dataDictionary:@{@"source": @"shared"} mpid:@1];
    [sharedStore saveForwardRecord:sharedRecord];
    NSArray *sharedRecordsBefore = [sharedStore fetchForwardRecords];
    NSUInteger sharedUploadCount = [sharedStore fetchUploads].count;

    id injectedStore = OCMClassMock([MPPersistenceStorePRIVATE class]);
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc]
        initWithDelegate:nil persistence:injectedStore];
    MPSession *session = [[MPSession alloc] initWithStartTime:100 userId:@1];
    NSNumber *sessionId = @(session.sessionId);
    MPMessage *message = [[[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
        session:session messageInfo:@{@"n": @"injected-store-event"} context:self.messageBuilderContext] build];
    NSMutableDictionary *groups = [@{@1: @{sessionId: @{@"0": @{@0: @[message]}}}} mutableCopy];
    OCMStub([injectedStore fetchMessagesForUploading]).andReturn(groups);

    NSDictionary *applicationInfo = @{@"an": @"injected-app"};
    NSDictionary *deviceInfo = @{@"dmdl": @"injected-device"};
    NSDictionary *storedInfo = @{MPApplicationKeys.kMPApplicationInformationKey: applicationInfo,
                                 kMPDeviceInformationKey: deviceInfo};
    OCMExpect([injectedStore appAndDeviceInfoForSessionId:sessionId]).andReturn(storedInfo);
    MPForwardRecordPRIVATE *injectedRecord = [[MPForwardRecordPRIVATE alloc]
        initWithId:1234 dataDictionary:@{@"source": @"injected"} mpid:@1];
    OCMExpect([injectedStore fetchForwardRecords]).andReturn(@[injectedRecord]);
    OCMExpect([injectedStore deleteForwardRecordsIds:@[@1234]]);
    MPIntegrationAttributes *attributes = [[MPIntegrationAttributes alloc]
        initWithIntegrationId:@77 attributes:@{@"source": @"injected"}];
    OCMExpect([injectedStore fetchIntegrationAttributes]).andReturn(@[attributes]);
    OCMExpect([injectedStore saveUploads:[OCMArg checkWithBlock:^BOOL(NSArray<MPUpload *> *uploads) {
        XCTAssertEqual(uploads.count, 1);
        NSDictionary *batch = [uploads.firstObject dictionaryRepresentation];
        XCTAssertEqualObjects(batch[MPApplicationKeys.kMPApplicationInformationKey], applicationInfo);
        XCTAssertEqualObjects(batch[kMPDeviceInformationKey], deviceInfo);
        XCTAssertEqualObjects(batch[kMPForwardStatsRecord], @[injectedRecord.dataDictionary]);
        XCTAssertEqualObjects(batch[MPIntegrationAttributesKey], [attributes dictionaryRepresentation]);
        return YES;
    }] deleteMessages:@[message] optedOut:NO]).andReturn(YES);
    OCMExpect([injectedStore deleteAllSessionsExcept:[OCMArg any]]);

    [backend prepareBatchesForUpload:[[MPUploadSettings alloc] init]];

    OCMVerifyAll(injectedStore);
    NSArray<MPForwardRecordPRIVATE *> *sharedRecordsAfter = [sharedStore fetchForwardRecords];
    XCTAssertEqual(sharedRecordsAfter.count, sharedRecordsBefore.count);
    XCTAssertEqualObjects(sharedRecordsAfter.firstObject.dataDictionary, sharedRecord.dataDictionary);
    XCTAssertEqual([sharedStore fetchUploads].count, sharedUploadCount);
}

- (void)testUploadBuilderReadsBackendPersistenceAtBuildTime {
    id originalStore = OCMProtocolMock(@protocol(MPBackendPersistence));
    id replacementStore = OCMProtocolMock(@protocol(MPBackendPersistence));
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc]
        initWithDelegate:nil persistence:originalStore];
    MPMessage *message = [[[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
        session:nil messageInfo:@{@"n": @"replacement-store-event"} context:self.messageBuilderContext] build];
    MPUploadBuilder *builder = [[MPUploadBuilder alloc] initWithMpid:@1 sessionId:@42 messages:@[message]
        sessionTimeout:60 uploadInterval:30 dataPlanId:nil dataPlanVersion:nil
        uploadSettings:[[MPUploadSettings alloc] init] context:[backend uploadBuilderContext]];

    OCMReject([originalStore appAndDeviceInfoForSessionId:[OCMArg any]]);
    OCMReject([originalStore fetchForwardRecords]);
    OCMReject([originalStore fetchIntegrationAttributes]);
    NSDictionary *applicationInfo = @{@"an": @"replacement-app"};
    NSDictionary *storedInfo = @{MPApplicationKeys.kMPApplicationInformationKey: applicationInfo,
                                 kMPDeviceInformationKey: @{@"dmdl": @"replacement-device"}};
    OCMExpect([replacementStore appAndDeviceInfoForSessionId:@42]).andReturn(storedInfo);
    OCMExpect([replacementStore fetchForwardRecords]).andReturn(nil);
    OCMExpect([replacementStore fetchIntegrationAttributes]).andReturn(nil);
    backend.persistence = replacementStore;

    __block BOOL completed = NO;
    [builder build:^(MPUpload *upload) {
        completed = YES;
        XCTAssertEqualObjects([upload dictionaryRepresentation][MPApplicationKeys.kMPApplicationInformationKey], applicationInfo);
    }];

    XCTAssertTrue(completed);
    OCMVerifyAll(originalStore);
    OCMVerifyAll(replacementStore);
}

- (void)setAndRemoveUserAttribute:(NSString *)key forUserId:(NSNumber *)userId backend:(MPBackendController_PRIVATE *)backend {
    [MPPersistenceUtilities setMpid:userId];
    [backend setUserAttribute:key value:@"value" timestamp:[NSDate date] completionHandler:nil];
    [backend removeUserAttribute:key timestamp:[NSDate date] completionHandler:nil];
}

- (NSDictionary *)uploadGroupWithSessionId:(NSNumber *)sessionId eventName:(NSString *)eventName {
    MPMessage *message = [[[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
        session:nil messageInfo:@{@"n": eventName} context:self.messageBuilderContext] build];
    return @{sessionId: @{@"0": @{@0: @[message]}}};
}

// Stubs the store's enrichment reads, then records each saved batch's deleted user-attribute keys
// by the batch's user id, NSNull for none.
- (NSMutableDictionary *)recordDeletedUserAttributesSavedTo:(id)store attributesByUser:(NSMutableDictionary *)attributesByUser {
    OCMStub([store appAndDeviceInfoForSessionId:[OCMArg any]]).andReturn(@{});
    OCMStub([store fetchForwardRecords]).andReturn(nil);
    OCMStub([store fetchIntegrationAttributes]).andReturn(nil);
    NSMutableDictionary *deletedKeysByUser = [NSMutableDictionary dictionary];
    OCMStub([store saveUploads:[OCMArg checkWithBlock:^BOOL(NSArray<MPUpload *> *uploads) {
        for (MPUpload *upload in uploads) {
            NSDictionary *batch = [upload dictionaryRepresentation];
            deletedKeysByUser[batch[@"mpid"]] = batch[@"uad"] ?: [NSNull null];
            attributesByUser[batch[@"mpid"]] = batch[@"ua"];
        }
        return YES;
    }] deleteMessages:[OCMArg any] optedOut:NO]).andReturn(YES);
    return deletedKeysByUser;
}

- (NSMutableDictionary *)recordDeletedUserAttributesSavedTo:(id)store {
    return [self recordDeletedUserAttributesSavedTo:store attributesByUser:nil];
}

// A key one user removed must not be sent as a deletion in another user's batch.
- (void)testPrepareBatchesSendsEachUsersDeletedAttributesOnlyInThatUsersBatch {
    id injectedStore = OCMClassMock([MPPersistenceStorePRIVATE class]);
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc]
        initWithDelegate:nil persistence:injectedStore];
    [self setAndRemoveUserAttribute:@"user one key" forUserId:@1 backend:backend];
    [self setAndRemoveUserAttribute:@"user two key" forUserId:@2 backend:backend];
    [MPPersistenceUtilities setMpid:@1];

    NSMutableDictionary *groups = [@{@1: [self uploadGroupWithSessionId:@11 eventName:@"user one event"],
                                     @2: [self uploadGroupWithSessionId:@22 eventName:@"user two event"]} mutableCopy];
    OCMStub([injectedStore fetchMessagesForUploading]).andReturn(groups);
    NSMutableDictionary *deletedKeysByUser = [self recordDeletedUserAttributesSavedTo:injectedStore];

    [backend prepareBatchesForUpload:[[MPUploadSettings alloc] init]];

    XCTAssertEqualObjects(deletedKeysByUser[@1], @[@"user one key"]);
    XCTAssertEqualObjects(deletedKeysByUser[@2], @[@"user two key"]);
}

// Saving one user's batch clears that user's pending deletions only; another user's stay
// pending until a batch of that user's own carries them.
- (void)testSavingOneUsersBatchKeepsAnotherUsersDeletedAttributes {
    id injectedStore = OCMClassMock([MPPersistenceStorePRIVATE class]);
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc]
        initWithDelegate:nil persistence:injectedStore];
    [self setAndRemoveUserAttribute:@"user one key" forUserId:@1 backend:backend];
    [self setAndRemoveUserAttribute:@"user two key" forUserId:@2 backend:backend];
    [MPPersistenceUtilities setMpid:@1];

    __block NSMutableDictionary *pending = [@{@1: [self uploadGroupWithSessionId:@11 eventName:@"user one event"]} mutableCopy];
    OCMStub([injectedStore fetchMessagesForUploading]).andDo(^(NSInvocation *invocation) {
        NSMutableDictionary *groups = pending;
        [invocation setReturnValue:&groups];
    });
    NSMutableDictionary *deletedKeysByUser = [self recordDeletedUserAttributesSavedTo:injectedStore];
    MPUploadSettings *uploadSettings = [[MPUploadSettings alloc] init];

    [backend prepareBatchesForUpload:uploadSettings];
    XCTAssertEqualObjects(deletedKeysByUser[@1], @[@"user one key"]);

    pending = [@{@2: [self uploadGroupWithSessionId:@22 eventName:@"user two event"]} mutableCopy];
    [backend prepareBatchesForUpload:uploadSettings];
    XCTAssertEqualObjects(deletedKeysByUser[@2], @[@"user two key"]);

    pending = [@{@1: [self uploadGroupWithSessionId:@11 eventName:@"user one second event"]} mutableCopy];
    [backend prepareBatchesForUpload:uploadSettings];
    XCTAssertEqualObjects(deletedKeysByUser[@1], [NSNull null], @"User one's deletions were not cleared after its batch was saved");
}

// A batch with no session id carries no deletions, so saving it must leave the user's keys pending
// for that user's next batch with a session.
- (void)testSavingABatchWithNoSessionKeepsThatUsersDeletedAttributes {
    id injectedStore = OCMClassMock([MPPersistenceStorePRIVATE class]);
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc]
        initWithDelegate:nil persistence:injectedStore];
    [self setAndRemoveUserAttribute:@"user one key" forUserId:@1 backend:backend];

    // -1 is the store's marker for messages recorded outside a session.
    __block NSMutableDictionary *pending = [@{@1: [self uploadGroupWithSessionId:@-1 eventName:@"no session event"]} mutableCopy];
    OCMStub([injectedStore fetchMessagesForUploading]).andDo(^(NSInvocation *invocation) {
        NSMutableDictionary *groups = pending;
        [invocation setReturnValue:&groups];
    });
    NSMutableDictionary *deletedKeysByUser = [self recordDeletedUserAttributesSavedTo:injectedStore];
    MPUploadSettings *uploadSettings = [[MPUploadSettings alloc] init];

    [backend prepareBatchesForUpload:uploadSettings];
    XCTAssertEqualObjects(deletedKeysByUser[@1], [NSNull null]);

    pending = [@{@1: [self uploadGroupWithSessionId:@11 eventName:@"session event"]} mutableCopy];
    [backend prepareBatchesForUpload:uploadSettings];
    XCTAssertEqualObjects(deletedKeysByUser[@1], @[@"user one key"], @"Saving the batch with no session dropped the pending deletion");
}

// Only nonconflicting deletions move to the assigned user's batch after identification.
- (void)testOnlyNonconflictingAnonymousDeletionsAreSentInTheAssignedUsersBatch {
    id injectedStore = OCMClassMock([MPPersistenceStorePRIVATE class]);
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc]
        initWithDelegate:nil persistence:injectedStore];
    [self setAndRemoveUserAttribute:@"anonymous key" forUserId:@0 backend:backend];
    [self setAndRemoveUserAttribute:@"Color" forUserId:@0 backend:backend];
    [self setAndRemoveUserAttribute:@"SIZE" forUserId:@0 backend:backend];
    [self setAndRemoveUserAttribute:@"assigned key" forUserId:@5 backend:backend];
    [backend setUserAttribute:@"Color" value:@"blue" timestamp:[NSDate date] completionHandler:nil];
    [backend setUserAttribute:@"Size" value:@"large" timestamp:[NSDate date] completionHandler:nil];
    [backend moveDeletedUserAttributesFromMpidZeroToMpid:@5];

    __block NSMutableDictionary *pending = [@{@5: [self uploadGroupWithSessionId:@55 eventName:@"assigned user event"]} mutableCopy];
    OCMStub([injectedStore fetchMessagesForUploading]).andDo(^(NSInvocation *invocation) {
        NSMutableDictionary *groups = pending;
        [invocation setReturnValue:&groups];
    });
    NSMutableDictionary *attributesByUser = [NSMutableDictionary dictionary];
    NSMutableDictionary *deletedKeysByUser = [self recordDeletedUserAttributesSavedTo:injectedStore attributesByUser:attributesByUser];
    MPUploadSettings *uploadSettings = [[MPUploadSettings alloc] init];

    [backend prepareBatchesForUpload:uploadSettings];
    NSDictionary *assignedAttributes = attributesByUser[@5];
    XCTAssertEqualObjects(assignedAttributes[@"Color"], @"blue");
    XCTAssertEqualObjects(assignedAttributes[@"Size"], @"large");
    NSArray *deletedKeys = deletedKeysByUser[@5];
    NSSet *expectedDeletions = [NSSet setWithArray:@[@"anonymous key", @"assigned key"]];
    XCTAssertEqualObjects([deletedKeys isKindOfClass:NSArray.class] ? [NSSet setWithArray:deletedKeys] : nil, expectedDeletions);

    pending = [@{@5: [self uploadGroupWithSessionId:@55 eventName:@"assigned user second event"]} mutableCopy];
    [backend prepareBatchesForUpload:uploadSettings];
    XCTAssertEqualObjects(deletedKeysByUser[@5], [NSNull null], @"The moved deletions were not cleared after the batch was saved");
}

// A session group whose batches are all dropped (for example by onCreateBatch returning nil)
// builds no uploads, so saving it must leave the user's deleted keys pending for the next upload.
- (void)testSavingASessionGroupWithNoBuiltUploadsKeepsThatUsersDeletedAttributes {
    id injectedStore = OCMClassMock([MPPersistenceStorePRIVATE class]);
    MPBackendController_PRIVATE *backend = [[MPBackendController_PRIVATE alloc]
        initWithDelegate:nil persistence:injectedStore];
    [self setAndRemoveUserAttribute:@"user one key" forUserId:@1 backend:backend];

    __block NSMutableDictionary *pending = [@{@1: [self uploadGroupWithSessionId:@11 eventName:@"dropped session event"]} mutableCopy];
    OCMStub([injectedStore fetchMessagesForUploading]).andDo(^(NSInvocation *invocation) {
        NSMutableDictionary *groups = pending;
        [invocation setReturnValue:&groups];
    });
    NSMutableDictionary *deletedKeysByUser = [self recordDeletedUserAttributesSavedTo:injectedStore];
    MPUploadSettings *uploadSettings = [[MPUploadSettings alloc] init];

    MParticle *mparticle = [MParticle sharedInstance];
    MParticleOptions *originalOptions = mparticle.options;
    MParticleOptions *options = originalOptions ?: [[MParticleOptions alloc] init];
    NSDictionary * _Nullable (^originalHook)(NSDictionary * _Nonnull) = options.onCreateBatch;
    mparticle.options = options;
    @try {
        options.onCreateBatch = ^NSDictionary * _Nullable(NSDictionary * _Nonnull batch) {
            return nil;
        };
        [backend prepareBatchesForUpload:uploadSettings];
    } @finally {
        options.onCreateBatch = originalHook;
        mparticle.options = originalOptions;
    }
    XCTAssertNil(deletedKeysByUser[@1]);

    pending = [@{@1: [self uploadGroupWithSessionId:@11 eventName:@"next session event"]} mutableCopy];
    [backend prepareBatchesForUpload:uploadSettings];
    XCTAssertEqualObjects(deletedKeysByUser[@1], @[@"user one key"], @"Saving a session group with no uploads dropped the pending deletion");
}

- (void)testUploadWithDifferentUser {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    
    //Set up Identity to exist
    [userDefaults setMPObject:[NSDate date] forKey:kMPLastIdentifiedDate userId:@1];
    
    [[MParticle sharedInstance].identity.currentUser setIdentitySync:@"bar-id" identityType:MPIdentityIOSAdvertiserId];
    
    [MParticle sharedInstance].dataPlanId = @"test";
    [MParticle sharedInstance].dataPlanVersion = @(1);
    
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPEvent *event = [[MPEvent alloc] initWithName:@"Unit Test Event" type:MPEventTypeOther];
    event.customAttributes = @{@"key":@"value"};
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    [self.backendController logEvent:event
                   completionHandler:^(MPEvent *event, MPExecStatus execStatus) {}];
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"test"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:1]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    BOOL eventFound = NO;
    NSNumber *mpid;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringEvent]) {
            eventFound = YES;
            mpid = message.userId;
        }
    }
    XCTAssertTrue(eventFound, @"Message for logEvent is not being saved.");
    
    [MPPersistenceUtilities setMpid:@8];
    [userDefaults setMPObject:[NSDate date] forKey:kMPLastIdentifiedDate userId:@8];
    MParticleUser *newUser = [[MParticleUser alloc] init];
    newUser.userId = @8;
    [MParticle sharedInstance].identity.currentUser = newUser;
    XCTAssertEqualObjects([MParticle sharedInstance].identity.currentUser, newUser);
    XCTAssertNil([MParticle sharedInstance].identity.currentUser.identities[@(MPIdentityIOSAdvertiserId)]);
    
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:mpid sessionId:[NSNumber numberWithLong:self->_session.sessionId] messages:messages sessionTimeout:100 uploadInterval:100 dataPlanId:@"test" dataPlanVersion:@(1) uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    XCTAssertNotNil(uploadBuilder, @"Upload builder should not have been nil.");
    
    [uploadBuilder withUserAttributes:[self.backendController userAttributesForUserId:mpid] deletedUserAttributes:nil];
    [uploadBuilder withUserIdentities:[self.backendController userIdentitiesForUserId:mpid]];
    [uploadBuilder build:^(MPUpload *upload) {
        [persistence saveUpload:upload optedOut:NO];
        NSDictionary *uploadDictionary = [NSJSONSerialization JSONObjectWithData:upload.uploadData options:0 error:nil];
        XCTAssertEqualObjects(uploadDictionary[kMPDeviceInformationKey][kMPDeviceAdvertiserIdKey], @"bar-id");
    }];
}

- (void)testLoggingCommerceEvent {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionClick];
    commerceEvent.customAttributes = @{@"key":@"value"};
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    [self.backendController logBaseEvent:commerceEvent
                       completionHandler:^(MPBaseEvent *event, MPExecStatus execStatus) {}];
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean testCommerce = false;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCommerceEvent]) {
            testCommerce = true;
        }
    }
    XCTAssertTrue(testCommerce, @"MPCommerceEvent messages are not being saved.");
}

- (void)testLoggingCommerceEventToUpload {
    // Ensure upgrade date is set by simulating an app upgrade BEFORE session begins
    MPApplication_PRIVATE *application = [[MPApplication_PRIVATE alloc] initWithStateMachine:(id<MPApplicationStateMachineProtocol>)MParticle.sharedInstance.stateMachine
                                                                               userDefaults:(id<MPApplicationMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults
                                                                                environment:[MPStateMachine_PRIVATE environment]
                                                                           deploymentTarget:__IPHONE_OS_VERSION_MIN_REQUIRED
                                                                                   buildSDK:__IPHONE_OS_VERSION_MAX_ALLOWED];
    application.storedVersion = @"1.0.0"; // Set a different version to trigger upgrade detection
    [MPApplication_PRIVATE updateLaunchCountsAndDatesWithUserDefaults:(id<MPApplicationMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults]; // This will set the upgrade date
    
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;

    MPCommerceEvent *commerceEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionClick];
    commerceEvent.customAttributes = @{@"key":@"value"};
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    [self.backendController logBaseEvent:commerceEvent
                       completionHandler:^(MPBaseEvent *event, MPExecStatus execStatus) {}];

    
    [MParticle sharedInstance].dataPlanId = @"test";
    [MParticle sharedInstance].dataPlanVersion = @(1);
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"Ramp upload test"];
    dispatch_async(messageQueue, ^{
        
        NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
        
        Boolean testCommerce = false;
        for (MPMessage *message in messages) {
            XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
            if ([message.messageType isEqualToString:kMPMessageTypeStringCommerceEvent]) {
                testCommerce = true;
            }
        }
        XCTAssertTrue(testCommerce, @"MPCommerceEvent messages are not being saved.");
        
        MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId] sessionId:[NSNumber numberWithLong:self->_session.sessionId] messages:messages sessionTimeout:100 uploadInterval:100 dataPlanId:@"test" dataPlanVersion:@(1) uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
        XCTAssertNotNil(uploadBuilder, @"Upload builder should not have been nil.");
        
        if (!uploadBuilder) {
            return;
        }
        
        [uploadBuilder withUserAttributes:[self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]] deletedUserAttributes:nil];
        [uploadBuilder withUserIdentities:[self.backendController userIdentitiesForUserId:[MPPersistenceUtilities mpId]]];
        [uploadBuilder build:^(MPUpload *upload) {
            [persistence saveUpload:upload optedOut:NO];
            
            NSArray *uploads = [persistence fetchUploads];
            XCTAssertGreaterThan(uploads.count, 0, @"Failed to retrieve messages to be uploaded.");
            
            for (upload in uploads) {
                XCTAssertNotNil(upload.uploadData, @"Upload Data should not have been nil.");
                NSDictionary *uploadJSON = [NSJSONSerialization JSONObjectWithData:upload.uploadData options:0 error:nil];
                NSLog(@"%@", uploadJSON);
                
                // Verify top-level structure
                XCTAssert([uploadJSON[kMPApplicationKey] isKindOfClass:[NSString class]], @"Application key should be a NSString.");
                XCTAssertEqualObjects(uploadJSON[kMPApplicationKey], @"unit_test_app_key", @"Application key should match expected value.");
                
                XCTAssert([uploadJSON[MPApplicationKeys.kMPApplicationInformationKey] isKindOfClass:[NSDictionary class]], @"Application Information should be a NSDictionary.");
                XCTAssert([uploadJSON[kMPTimestampKey] isKindOfClass:[NSNumber class]], @"Creation timestamp should be a NSNumber.");
                XCTAssert([uploadJSON[kMPContextKey] isKindOfClass:[NSDictionary class]], @"Context should be a NSDictionary.");
                XCTAssert([uploadJSON[kMPDeviceApplicationStampKey] isKindOfClass:[NSString class]], @"Device application stamp should be a NSString.");
                XCTAssert([uploadJSON[kMPDeviceInformationKey] isKindOfClass:[NSDictionary class]], @"Device information should be a NSDictionary.");
                XCTAssert([uploadJSON[kMPMessageTypeKey] isKindOfClass:[NSString class]], @"Data type should be a NSString.");
                XCTAssertEqualObjects(uploadJSON[kMPMessageTypeKey], @"h", @"Data type should be 'h' for upload.");
                XCTAssert([uploadJSON[kMPMessageIdKey] isKindOfClass:[NSString class]], @"Upload ID should be a NSString.");
                XCTAssert([uploadJSON[kMPLifeTimeValueKey] isKindOfClass:[NSNumber class]], @"Lifetime value should be a NSNumber.");
                XCTAssert([uploadJSON[kMPRemoteConfigMPIDKey] isKindOfClass:[NSNumber class]], @"mParticle ID should be a NSNumber.");
                XCTAssert([uploadJSON[kMPMessagesKey] isKindOfClass:[NSArray class]], @"Messages should be an NSArray.");
                XCTAssert([uploadJSON[kMPOptOutKey] isKindOfClass:[NSNumber class]], @"Opt out should be a NSNumber.");
                XCTAssert([uploadJSON[kMPmParticleSDKVersionKey] isKindOfClass:[NSString class]], @"SDK version should be a NSString.");
                XCTAssert([uploadJSON[kMPSessionTimeoutKey] isKindOfClass:[NSNumber class]], @"Session timeout length should be a NSNumber.");
                XCTAssert([uploadJSON[kMPUploadIntervalKey] isKindOfClass:[NSNumber class]], @"Upload interval should be a NSNumber.");
                
                // Verify application information structure
                NSDictionary *applicationInfo = uploadJSON[MPApplicationKeys.kMPApplicationInformationKey];
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppBuildNumberKey] integerValue] != 0, @"App build number should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppPackageNameKey] isKindOfClass:[NSString class]], @"App package name should be a NSString.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppArchitectureKey] isKindOfClass:[NSString class]], @"Architecture should be a NSString.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPApplicationVersionKey] isKindOfClass:[NSString class]], @"App version should be a NSString.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppBuildUUIDKey] isKindOfClass:[NSString class]], @"Build UUID should be a NSString.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppBuildSDKKey] integerValue] != 0, @"Build SDK should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppEnvironmentKey] isKindOfClass:[NSNumber class]], @"Environment should be a NSNumber.");
                XCTAssert([applicationInfo[kMPAppFirstSeenInstallationKey] isKindOfClass:[NSNumber class]], @"First install should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppInitialLaunchTimeKey] isKindOfClass:[NSNumber class]], @"Install creation timestamp should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppLastUseDateKey] isKindOfClass:[NSNumber class]], @"Last use date should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppPiratedKey] isKindOfClass:[NSNumber class]], @"Push integration result should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppSideloadKitsCountKey] isKindOfClass:[NSNumber class]], @"Sideloaded kits count should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppDeploymentTargetKey] integerValue] != 0, @"App DeploymentTarget should be a NSNumber.");
                XCTAssert([applicationInfo[MPApplicationKeys.kMPAppUpgradeDateKey] isKindOfClass:[NSNumber class]], @"Upgrade date should be a NSNumber.");
                
                // Verify context structure
                NSDictionary *context = uploadJSON[kMPContextKey];
                XCTAssert([context[kMPDataPlanKey] isKindOfClass:[NSDictionary class]], @"Data plan should be a NSDictionary.");
                NSDictionary *dataPlan = context[kMPDataPlanKey];
                XCTAssertEqualObjects(dataPlan[kMPDataPlanIdKey], @"test", @"Data plan ID should match expected value.");
                XCTAssertEqualObjects(dataPlan[kMPDataPlanVersionKey], @1, @"Data plan version should match expected value.");
                
                // Verify device information structure
                NSDictionary *deviceInfo = uploadJSON[kMPDeviceInformationKey];
                XCTAssert([deviceInfo[kMPDeviceArchitectureKey] isKindOfClass:[NSString class]], @"Device architecture should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceBrandKey] isKindOfClass:[NSString class]], @"Device build should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceBuildIdKey] isKindOfClass:[NSString class]], @"Device build ID should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceLocaleCountryKey] isKindOfClass:[NSString class]], @"Device locale country should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceLocaleLanguageKey] isKindOfClass:[NSString class]], @"Device locale language should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceManufacturerKey] isKindOfClass:[NSString class]], @"Device manufacturer should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceModelKey] isKindOfClass:[NSString class]], @"Device model should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceNameKey] isKindOfClass:[NSString class]], @"Device name should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceOSKey] isKindOfClass:[NSString class]], @"Device OS version should be a NSString.");
                XCTAssert([deviceInfo[kMPDevicePlatformKey] isKindOfClass:[NSString class]], @"Device platform should be a NSString.");
                XCTAssert([deviceInfo[kMPScreenHeightKey] integerValue] != 0, @"Device screen height should be a NSNumber.");
                XCTAssert([deviceInfo[kMPScreenWidthKey] integerValue] != 0, @"Device screen width should be a NSNumber.");
                XCTAssert([deviceInfo[kMPDeviceIsDaylightSavingTime] isKindOfClass:[NSNumber class]], @"Identity status should be a NSNumber.");
                XCTAssert([deviceInfo[kMPDeviceIsTabletKey] isKindOfClass:[NSNumber class]], @"Install type should be a NSNumber.");
                XCTAssert([deviceInfo[kMPDeviceJailbrokenKey] isKindOfClass:[NSDictionary class]], @"Jailbreak info should be a NSDictionary.");
                XCTAssert([deviceInfo[kMPDeviceLimitAdTrackingKey] isKindOfClass:[NSNumber class]], @"Latitude should be a NSNumber.");
                XCTAssert([deviceInfo[kMPDeviceProductKey] isKindOfClass:[NSString class]], @"Platform should be a NSString.");
                XCTAssert([deviceInfo[kMPTimezoneOffsetKey] isKindOfClass:[NSString class]], @"Timezone should be a NSString.");
                XCTAssert([deviceInfo[kMPTimezoneDescriptionKey] isKindOfClass:[NSString class]], @"Timezone name should be a NSString.");
                XCTAssert([deviceInfo[kMPDeviceAppVendorIdKey] isKindOfClass:[NSString class]], @"Vendor ID should be a NSString.");
                
                // Verify jailbreak info structure
                NSDictionary *jailbreakInfo = deviceInfo[kMPDeviceJailbrokenKey];
                XCTAssert([jailbreakInfo[kMPDeviceCydiaJailbrokenKey] isKindOfClass:[NSNumber class]], @"Cydia info should be a NSNumber.");
                
                // Verify messages array structure
                NSArray *messages = uploadJSON[kMPMessagesKey];
                XCTAssertGreaterThan(messages.count, 0, @"Messages array should not be empty.");
                
                // Find the commerce event message
                NSDictionary *commerceMessage = nil;
                for (NSDictionary *message in messages) {
                    if ([message[kMPMessageTypeKey] isEqualToString:kMPMessageTypeStringCommerceEvent]) {
                        commerceMessage = message;
                        break;
                    }
                }
                
                XCTAssertNotNil(commerceMessage, @"Commerce message should be present.");
                if (commerceMessage) {
                    XCTAssert([commerceMessage[kMPAttributesKey] isKindOfClass:[NSDictionary class]], @"Message attributes should be a NSDictionary.");
                    XCTAssert([commerceMessage[kMPTimestampKey] isKindOfClass:[NSNumber class]], @"Message creation timestamp should be a NSNumber.");
                    XCTAssertEqualObjects(commerceMessage[kMPMessageTypeKey], @"cm", @"Message data type should be 'cm' for commerce.");
                    XCTAssert([commerceMessage[kMPMessageIdKey] isKindOfClass:[NSString class]], @"Message ID should be a NSString.");
                    XCTAssert([commerceMessage[@"mt"] isKindOfClass:[NSNumber class]], @"Message type should be a NSNumber.");
                    XCTAssert([commerceMessage[@"pd"] isKindOfClass:[NSDictionary class]], @"Product data should be a NSDictionary.");
                    XCTAssert([commerceMessage[kMPSessionStartTimestamp] isKindOfClass:[NSNumber class]], @"Session creation timestamp should be a NSNumber.");
                    XCTAssert([commerceMessage[kMPSessionIdKey] isKindOfClass:[NSString class]], @"Session ID should be a NSString.");
                    
                    // Verify attributes
                    NSDictionary *attrs = commerceMessage[kMPAttributesKey];
                    XCTAssertEqualObjects(attrs[@"key"], @"value", @"Custom attribute should match expected value.");
                    
                    // Verify product data
                    NSDictionary *productData = commerceMessage[@"pd"];
                    XCTAssertEqualObjects(productData[@"an"], @"click", @"Action name should match expected value.");
                    XCTAssertEqualObjects(productData[@"tr"], @"0", @"Total amount should match expected value.");
                }
            }
        }];
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testLoggingBaseEvent {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPBaseEvent *event = [[MPBaseEvent alloc] initWithEventType:MPEventTypeOther];
    event.customAttributes = @{@"key":@"value"};
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    [self.backendController logBaseEvent:event
                       completionHandler:^(MPBaseEvent *event, MPExecStatus execStatus) {}];
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        XCTAssertTrue(![message.messageType isEqualToString:kMPMessageTypeStringUnknown], @"MPBaseEvent messages are being logged to server.");
    }
}

- (NSArray<NSString *> *)messageTypesSavedInSession:(MPSession *)session {
    NSDictionary *messagesDictionary = [[MParticle sharedInstance].persistenceStore fetchMessagesForUploading];
    NSDictionary *dataPlans = messagesDictionary[[MPPersistenceUtilities mpId]][@(session.sessionId)];
    NSMutableArray<NSString *> *types = [NSMutableArray array];
    for (NSDictionary *versions in dataPlans.allValues) {
        for (NSArray<MPMessage *> *messages in versions.allValues) {
            for (MPMessage *message in messages) {
                if (message.messageType) {
                    [types addObject:message.messageType];
                }
            }
        }
    }
    return types;
}

- (void)testLeaveBreadcrumbSavesABreadcrumbAndCountsIt {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    MPSession *session = self.backendController.session;
    uint32_t eventsBefore = session.eventCounter;
    MPEvent *event = [[MPEvent alloc] initWithName:@"Breadcrumb Test" type:MPEventTypeOther];

    __block MPExecStatus status = MPExecStatusFail;
    [self.backendController leaveBreadcrumb:event completionHandler:^(MPEvent *loggedEvent, MPExecStatus execStatus) {
        status = execStatus;
    }];

    XCTAssertEqual(status, MPExecStatusSuccess);
    XCTAssertEqual(event.messageType, MPMessageTypeBreadcrumb);
    XCTAssertEqual(session.eventCounter, eventsBefore + 1);
    XCTAssertTrue([[self messageTypesSavedInSession:session] containsObject:kMPMessageTypeStringBreadcrumb]);
}

- (NSArray<NSDictionary *> *)savedScreenMessagesInSession:(MPSession *)session {
    NSDictionary *messagesDictionary = [[MParticle sharedInstance].persistenceStore fetchMessagesForUploading];
    NSDictionary *dataPlans = messagesDictionary[[MPPersistenceUtilities mpId]][@(session.sessionId)];
    NSMutableArray<NSDictionary *> *screenMessages = [NSMutableArray array];
    for (NSDictionary *versions in dataPlans.allValues) {
        for (NSArray<MPMessage *> *messages in versions.allValues) {
            for (MPMessage *message in messages) {
                if ([message.messageType isEqualToString:kMPMessageTypeStringScreenView]) {
                    NSDictionary *dict = [message dictionaryRepresentation];
                    if (dict) {
                        [screenMessages addObject:dict];
                    }
                }
            }
        }
    }
    return screenMessages;
}

- (void)testLogScreenSavesANavigationScreenViewAndCountsIt {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    MPSession *session = self.backendController.session;
    uint32_t eventsBefore = session.eventCounter;
    MPEvent *event = [[MPEvent alloc] initWithName:@"Screen Test" type:MPEventTypeOther];

    __block MPExecStatus status = MPExecStatusFail;
    [self.backendController logScreen:event completionHandler:^(MPEvent *loggedEvent, MPExecStatus execStatus) {
        status = execStatus;
    }];

    XCTAssertEqual(status, MPExecStatusSuccess);
    XCTAssertEqual(event.type, MPEventTypeNavigation);
    XCTAssertEqual(session.eventCounter, eventsBefore + 1);
    XCTAssertTrue([[self messageTypesSavedInSession:session] containsObject:kMPMessageTypeStringScreenView]);
}

- (void)testLogScreenWithScreenViewIdPersistsRespectsCallerAndGatesOnRoktKit {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    MPSession *session = self.backendController.session;

    // 1. Kit absent in core tests: screen_view_id is not injected into the saved screen message.
    XCTAssertNil(NSClassFromString(@"MPKitRokt"));
    MPEvent *gatedEvent = [[MPEvent alloc] initWithName:@"Screen Gated" type:MPEventTypeNavigation];
    gatedEvent.customAttributes = @{@"step": @"gated"};
    [self.backendController logScreen:gatedEvent
                         screenViewId:@"sv-gated"
                    completionHandler:^(MPEvent *loggedEvent, MPExecStatus execStatus) {
        XCTAssertEqual(execStatus, MPExecStatusSuccess);
    }];

    NSArray<NSDictionary *> *messages = [self savedScreenMessagesInSession:session];
    NSDictionary *gatedMessage = nil;
    for (NSDictionary *msg in messages) {
        if ([msg[kMPEventNameKey] isEqualToString:@"Screen Gated"]) {
            gatedMessage = msg;
        }
    }
    XCTAssertNotNil(gatedMessage);
    XCTAssertNil(gatedMessage[kMPAttributesKey][@"screen_view_id"]);

    // 2. Kit present: screen_view_id reaches the saved screen message when absent from caller attributes.
    id mockBackend = OCMPartialMock(self.backendController);
    OCMStub([mockBackend isRoktKitPresent]).andReturn(YES);

    MPEvent *injectedEvent = [[MPEvent alloc] initWithName:@"Screen Injected" type:MPEventTypeNavigation];
    injectedEvent.customAttributes = @{@"step": @"injected"};
    [mockBackend logScreen:injectedEvent
              screenViewId:@"sv-injected"
         completionHandler:^(MPEvent *loggedEvent, MPExecStatus execStatus) {
        XCTAssertEqual(execStatus, MPExecStatusSuccess);
    }];

    // 3. Kit present with caller-supplied screen_view_id: caller value is preserved.
    MPEvent *callerEvent = [[MPEvent alloc] initWithName:@"Screen Caller" type:MPEventTypeNavigation];
    callerEvent.customAttributes = @{@"screen_view_id": @"sv-caller", @"step": @"caller"};
    [mockBackend logScreen:callerEvent
              screenViewId:@"sv-injected"
         completionHandler:^(MPEvent *loggedEvent, MPExecStatus execStatus) {
        XCTAssertEqual(execStatus, MPExecStatusSuccess);
    }];

    messages = [self savedScreenMessagesInSession:session];
    NSDictionary *injectedMessage = nil;
    NSDictionary *callerMessage = nil;
    for (NSDictionary *msg in messages) {
        if ([msg[kMPEventNameKey] isEqualToString:@"Screen Injected"]) {
            injectedMessage = msg;
        } else if ([msg[kMPEventNameKey] isEqualToString:@"Screen Caller"]) {
            callerMessage = msg;
        }
    }
    XCTAssertNotNil(injectedMessage);
    XCTAssertEqualObjects(injectedMessage[kMPAttributesKey][@"screen_view_id"], @"sv-injected");
    XCTAssertEqualObjects(injectedMessage[kMPAttributesKey][@"step"], @"injected");

    XCTAssertNotNil(callerMessage);
    XCTAssertEqualObjects(callerMessage[kMPAttributesKey][@"screen_view_id"], @"sv-caller");
    XCTAssertEqualObjects(callerMessage[kMPAttributesKey][@"step"], @"caller");

    [mockBackend stopMocking];
}

- (void)testRampUpload {
    [MParticle sharedInstance].dataPlanId = @"test";
    [MParticle sharedInstance].dataPlanVersion = @(1);
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"Ramp upload test"];
    dispatch_async(messageQueue, ^{
        MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
        
        MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                                 session:session
                                                                             messageInfo:@{@"MessageKey1":@"MessageValue1"} context:self.messageBuilderContext];
        MPMessage *message = [messageBuilder build];
        
        MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
        
        [persistence saveMessage:message];
        
        NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"test"];
        NSArray *persistedMessages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:1]];
        MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId] sessionId:[NSNumber numberWithLong:self->_session.sessionId] messages:persistedMessages sessionTimeout:100 uploadInterval:100 dataPlanId:@"test" dataPlanVersion:@(1) uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
        XCTAssertNotNil(uploadBuilder, @"Upload builder should not have been nil.");
        
        if (!uploadBuilder) {
            return;
        }
        
        [uploadBuilder withUserAttributes:[self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]] deletedUserAttributes:nil];
        [uploadBuilder withUserIdentities:[self.backendController userIdentitiesForUserId:[MPPersistenceUtilities mpId]]];
        [uploadBuilder build:^(MPUpload *upload) {
            [persistence saveUpload:upload optedOut:NO];
            
            NSArray *uploads = [persistence fetchUploads];
            XCTAssertGreaterThan(uploads.count, 0, @"Failed to retrieve messages to be uploaded.");
            
            MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
            id<MPUserDefaultsConnectorProtocol> connector = (id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init];
            [connector configureRampPercentage:@100];
            
            XCTAssertFalse(stateMachine.dataRamped, @"Data ramp is not respecting 100 percent upper limit.");
            
            for (MPUpload *upload in uploads) {
                [persistence deleteUpload:upload];
            }
            
            uploads = [persistence fetchUploads];
            XCTAssertNil(uploads, @"Not deleting ramped upload messages.");
        }];
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

// Regression: when message deletion does not durably remove the rows (the
// production failure mode), the same messages must not be re-batched into a
// second upload on a later cycle. Pre-fix this produced a duplicate batch
// (same source_message_id, new batch_id); the atomic save+delete prevents it.
- (void)testMessagesAreNotReBatchedIntoDuplicateUploadWhenDeleteFails {
    dispatch_sync(messageQueue, ^{
        NSNumber *mpid = [MPPersistenceUtilities mpId];
        MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;

        MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:mpid];
        [persistence saveSession:session];
        for (NSString *value in @[@"v1", @"v2"]) {
            MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                                     session:session
                                                                                 messageInfo:@{@"MessageKey1":value} context:self.messageBuilderContext];
            [persistence saveMessage:[messageBuilder build]];
        }

        // Simulate the source messages surviving deletion (silent SQLite failure
        // pre-fix / process kill in the non-transactional window).
        id persistenceMock = OCMPartialMock(persistence);
        OCMStub([persistenceMock deleteMessages:[OCMArg any]]);

        MPUploadSettings *uploadSettings = [MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions];
        [self.backendController prepareBatchesForUpload:uploadSettings];
        [self.backendController prepareBatchesForUpload:uploadSettings];

        NSArray<MPUpload *> *uploads = [persistence fetchUploads];
        XCTAssertEqual(uploads.count, 1, @"The same messages were uploaded in %lu batches - a duplicate.", (unsigned long)uploads.count);

        [persistenceMock stopMocking];
    });
}

- (void)testDidBecomeActiveWithAppLink {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    
    NSURL *url = [NSURL URLWithString:@"fb487730798014455://applinks?al_applink_data=%7B%22user_agent%22%3A%22Bolts%20iOS%201.0.0%22%2C%22target_url%22%3A%22http%3A%5C%2F%5C%2Fexample.com%5C%2Fapplinks%22%2C%22extras%22%3A%7B%22myapp_token%22%3A%22t0kEn%22%7D%7D"];
    NSString *sourceApplication = @"com.mParticle.UnitTest";
    NSDictionary *annotation = @{@"foo":@"bar"};
    
    MParticle* mparticle = MParticle.sharedInstance;
    MPLog* logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
    logger.customLogger = mparticle.customLogger;
    
    stateMachine.launchInfo = [[MPLaunchInfo alloc] initWithURL:url
                                              sourceApplication:sourceApplication
                                                     annotation:annotation
                                                         logger:logger];
    
    [self.backendController handleApplicationDidBecomeActive:nil];
    
    dispatch_sync([MParticle messageQueue], ^{
        NSDictionary *messagesDictionary = [[MParticle sharedInstance].persistenceStore fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        XCTAssertGreaterThan(messages.count, 0, @"Launch messages are not being persisted.");
        
        for (MPMessage *message in messages) {
            if ([message.messageType isEqualToString:@"ast"]) {
                NSString *messageString = [[NSString alloc] initWithData:message.messageData encoding:NSUTF8StringEncoding];
                NSRange testRange = [messageString rangeOfString:@"al_applink_data"];
                XCTAssertNotEqual(testRange.location, NSNotFound, @"AppLinks is not in the launch URL.");
                
                testRange = [messageString rangeOfString:@"\"src\":\"AppLink(com.mParticle.UnitTest)\""];
                XCTAssertNotEqual(testRange.location, NSNotFound, @"Source application is not present or formatted incorrectly.");
                
                testRange = [messageString rangeOfString:@"\"nsi\""];
                XCTAssertNotEqual(testRange.location, NSNotFound, @"'nsi' is not present.");
                
                testRange = [messageString rangeOfString:@"lpr"];
                XCTAssertNotEqual(testRange.location, NSNotFound);
            }
        }
    });
}

- (void)testSetIdentityToNil {
    [[self backendController] setUserIdentity:@"foo" identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        
    }];
    NSDictionary *identities = [MParticle sharedInstance].identity.currentUser.identities;
    XCTAssertEqualObjects(@"foo", [identities objectForKey:@(MPUserIdentityEmail)]);
    [[self backendController] setUserIdentity:nil identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        
    }];
    
    identities = [MParticle sharedInstance].identity.currentUser.identities;
    XCTAssertNil([identities objectForKey:@(MPUserIdentityEmail)]);
}

- (void)testSetIdentityToNSNull {
    [[self backendController] setUserIdentity:@"foo" identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        
    }];
    NSDictionary *identities = [MParticle sharedInstance].identity.currentUser.identities;
    XCTAssertEqualObjects(@"foo", [identities objectForKey:@(MPUserIdentityEmail)]);
    [[self backendController] setUserIdentity:(NSString *)[NSNull null] identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        
    }];
    
    identities = [MParticle sharedInstance].identity.currentUser.identities;
    XCTAssertNil([identities objectForKey:@(MPUserIdentityEmail)]);
}

- (void)testSetIdentityToANonStringIsRejected {
    [[self backendController] setUserIdentity:@"foo" identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {

    }];
    __block MPExecStatus status = MPExecStatusSuccess;
    [[self backendController] setUserIdentity:(NSString *)@7 identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        status = execStatus;
    }];

    XCTAssertEqual(MPExecStatusInvalidDataType, status);
    NSDictionary *identities = [MParticle sharedInstance].identity.currentUser.identities;
    XCTAssertEqualObjects(@"foo", [identities objectForKey:@(MPUserIdentityEmail)]);
}

- (void)testDoNotSetDuplicateIdentityCasing {
    __block MPExecStatus status = MPExecStatusFail;
    [[self backendController] setUserIdentity:@"foo" identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        
    }];
    [[self backendController] setUserIdentity:@"FOO" identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        status = execStatus;
    }];
    XCTAssertEqual(MPExecStatusSuccess, status);
}

- (void)testDoNotSetDuplicateIdentity {
    __block MPExecStatus status = MPExecStatusSuccess;
    [[self backendController] setUserIdentity:@"foo" identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        
    }];
    [[self backendController] setUserIdentity:@"foo" identityType:MPUserIdentityEmail
                                    timestamp:[NSDate date]
                            completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        status = execStatus;
    }];
    XCTAssertEqual(MPExecStatusFail, status);
}

- (void)testDidBecomeActive {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    
    NSURL *url = [NSURL URLWithString:@"particlebox://unit_test"];
    NSString *sourceApplication = @"com.mParticle.UnitTest";
    NSDictionary *annotation = @{@"key1":@1, @"key2":[NSDate date]};
    
    MParticle* mparticle = MParticle.sharedInstance;
    MPLog* logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
    logger.customLogger = mparticle.customLogger;
    
    stateMachine.launchInfo = [[MPLaunchInfo alloc] initWithURL:url
                                              sourceApplication:sourceApplication
                                                     annotation:annotation
                                                         logger:logger];
    
    [self.backendController handleApplicationDidBecomeActive:nil];
    
    dispatch_sync([MParticle messageQueue], ^{
        NSDictionary *messagesDictionary = [[MParticle sharedInstance].persistenceStore fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        XCTAssertGreaterThan(messages.count, 0, @"Launch messages are not being persisted.");
        
        for (MPMessage *message in messages) {
            if ([message.messageType isEqualToString:@"ast"]) {
                NSString *messageString = [[NSString alloc] initWithData:message.messageData encoding:NSUTF8StringEncoding];
                NSRange testRange = [messageString rangeOfString:@"particlebox"];
                XCTAssertNotEqual(testRange.location, NSNotFound, @"particlebox is not in the launch URL.");
                
                testRange = [messageString rangeOfString:@"\"src\":\"com.mParticle.UnitTest\""];
                XCTAssertNotEqual(testRange.location, NSNotFound, @"Source application is not present or formatted incorrectly.");
                
                testRange = [messageString rangeOfString:@"\"nsi\""];
                XCTAssertNotEqual(testRange.location, NSNotFound, @"'nsi' is not present.");
                
                testRange = [messageString rangeOfString:@"lpr"];
                XCTAssertNotEqual(testRange.location, NSNotFound);
                
                testRange = [messageString rangeOfString:@"key2"];
                XCTAssertNotEqual(testRange.location, NSNotFound);
            }
        }
    });
}

- (void)testPreviousForegroundTime {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    
    NSURL *url = [NSURL URLWithString:@"particlebox://unit_test"];
    NSString *sourceApplication = @"com.mParticle.UnitTest";
    NSDictionary *annotation = @{@"key1":@1, @"key2":[NSDate date]};
    
    MParticle* mparticle = MParticle.sharedInstance;
    MPLog* logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
    logger.customLogger = mparticle.customLogger;
    
    stateMachine.launchInfo = [[MPLaunchInfo alloc] initWithURL:url
                                              sourceApplication:sourceApplication
                                                     annotation:annotation
                                                         logger:logger];
    
    [self.backendController handleApplicationDidBecomeActive:nil];
    [self.backendController handleApplicationDidBecomeActive:nil];
    
    dispatch_sync([MParticle messageQueue], ^{
        NSDictionary *messagesDictionary = [[MParticle sharedInstance].persistenceStore fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        XCTAssertEqual(messages.count, 3, @"Launch messages are not being persisted.");
        
        // First event, should be a session start event
        MPMessage *ss = messages[0];
        XCTAssertEqualObjects(ss.messageType, @"ss");
        
        // First AST event, should not have the pft key set since we're just launching the app
        MPMessage *ast1 = messages[1];
        XCTAssertEqualObjects(ast1.messageType, @"ast");
        NSString *ast1String = [[NSString alloc] initWithData:ast1.messageData encoding:NSUTF8StringEncoding];
        NSRange ast1PftRange = [ast1String rangeOfString:@"\"pft\""];
        XCTAssertEqual(ast1PftRange.location, NSNotFound);
        
        // Second AST event, should have the pft key set since we're re-entering the foreground
        MPMessage *ast2 = messages[2];
        XCTAssertEqualObjects(ast2.messageType, @"ast");
        NSString *ast2String = [[NSString alloc] initWithData:ast2.messageData encoding:NSUTF8StringEncoding];
        NSRange ast2PftRange = [ast2String rangeOfString:@"\"pft\""];
        XCTAssertNotEqual(ast2PftRange.location, NSNotFound);
    });
}

- (void)testIsLaunchCheck {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    
    NSURL *url = [NSURL URLWithString:@"particlebox://unit_test"];
    NSString *sourceApplication = @"com.mParticle.UnitTest";
    NSDictionary *annotation = @{@"key1":@1, @"key2":[NSDate date]};
    
    MParticle* mparticle = MParticle.sharedInstance;
    MPLog* logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
    logger.customLogger = mparticle.customLogger;
    stateMachine.launchInfo = [[MPLaunchInfo alloc] initWithURL:url
                                              sourceApplication:sourceApplication
                                                     annotation:annotation
                                                         logger:logger];
    
    [self.backendController handleApplicationDidBecomeActive:nil];
    [self.backendController handleApplicationDidBecomeActive:nil];
    
    dispatch_sync([MParticle messageQueue], ^{
        NSDictionary *messagesDictionary = [[MParticle sharedInstance].persistenceStore fetchMessagesForUploading];
        NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        XCTAssertEqual(messages.count, 3, @"Launch messages are not being persisted.");
        
        // First event, should be a session start event
        MPMessage *ss = messages[0];
        XCTAssertEqualObjects(ss.messageType, @"ss");
        
        // First AST event, should have sf key set to true as this is the app launch
        MPMessage *ast1 = messages[1];
        XCTAssertEqualObjects(ast1.messageType, @"ast");
        NSString *ast1String = [[NSString alloc] initWithData:ast1.messageData encoding:NSUTF8StringEncoding];
        NSRange ast1SfTrueRange = [ast1String rangeOfString:@"\"sf\":true"];
        XCTAssertNotEqual(ast1SfTrueRange.location, NSNotFound);
        
        // Second AST event, should have the sf key set to false as this returning from the background
        MPMessage *ast2 = messages[2];
        XCTAssertEqualObjects(ast2.messageType, @"ast");
        NSString *ast2String = [[NSString alloc] initWithData:ast2.messageData encoding:NSUTF8StringEncoding];
        NSRange ast2SfFalseRange = [ast2String rangeOfString:@"\"sf\":false"];
        XCTAssertNotEqual(ast2SfFalseRange.location, NSNotFound);
    });
}

- (void)testSetStringAttribute {
    [self.backendController setUserAttribute:@"foo attribute 1" value:@"foo value 1" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    NSString *value = attributes[@"foo attribute 1"];
    XCTAssertEqualObjects(value, @"foo value 1");
}

- (void)testSetExistingStringAttribute {
    [self.backendController setUserAttribute:@"foo attribute 1" value:@"foo value 1" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    [self.backendController setUserAttribute:@"foo attribute 1" value:@"foo value 2" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    NSString *value = attributes[@"foo attribute 1"];
    XCTAssertEqualObjects(value, @"foo value 2");
}

- (void)testSetStringArrayAttribute {
    [self.backendController setUserAttribute:@"foo attribute 1" values:@[@"foo value 1", @"foo value 2"] timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    NSArray *array = attributes[@"foo attribute 1"];
    NSArray *result = @[@"foo value 1", @"foo value 2"];
    XCTAssertEqualObjects(array, result);

    // The NSArray<NSString *> generic is not enforced, so a non-string entry can arrive. It must
    // be reported as an invalid data type by the validator, not trip the Objective-C to Swift
    // bridge, and must leave the stored list untouched.
    __block MPExecStatus mixedStatus = MPExecStatusSuccess;
    NSArray *mixed = @[@"foo value 3", @7];
    [self.backendController setUserAttribute:@"foo attribute 1" values:mixed timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {
        mixedStatus = execStatus;
        XCTAssertEqualObjects(values, mixed);
    }];
    XCTAssertEqual(mixedStatus, MPExecStatusInvalidDataType);
    attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(attributes[@"foo attribute 1"], result);
}

- (void)testSetNumberAttribute {
    [self.backendController setUserAttribute:@"foo attribute 2" value:@12.34 timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    NSNumber *value = attributes[@"foo attribute 2"];
    XCTAssertEqualObjects(value, @12.34);
}

- (void)testSetTooLongAttribute {
    NSMutableString *longValue = [[NSMutableString alloc] initWithCapacity:(LIMIT_ATTR_VALUE_LENGTH + 1)];
    for (int i = 0; i < (LIMIT_ATTR_VALUE_LENGTH + 1); ++i) {
        [longValue appendString:@"T"];
    }
    [self.backendController setUserAttribute:@"foo attribute 2" value:longValue timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(attributes, @{});
}

- (void)testSetInvalidDateAttribute {
    NSDate *date = [NSDate date];
    [self.backendController setUserAttribute:@"foo attribute 2" value:date timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(attributes, @{});
}

- (void)testSetInvalidNullAttribute {
    NSNull *nullObject = [NSNull null];
    [self.backendController setUserAttribute:@"foo attribute 2" value:nullObject timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(attributes, @{});
}

- (void)testIncrementInvalidAttribute {
    [self.backendController setUserAttribute:@"foo attribute 2" value:@"foo value 2" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    [self.backendController incrementUserAttribute:@"foo attribute 2" byValue:@1];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    NSString *value = attributes[@"foo attribute 2"];
    XCTAssertEqualObjects(value, @"foo value 2");
}

- (void)testRemoveNumberAttribute {
    [self.backendController setUserAttribute:@"foo attribute 2" value:@12.34 timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    [self.backendController removeUserAttribute:@"foo attribute 2" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, id  _Nullable value, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(attributes, @{});
}

- (void)testRemoveStringAttribute {
    [self.backendController setUserAttribute:@"foo attribute 2" value:@"foo value 2" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {}];
    [self.backendController removeUserAttribute:@"foo attribute 2" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, id  _Nullable value, MPExecStatus execStatus) {}];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(attributes, @{});
}

- (void)testSetUserTagFromBackendController {
    XCTestExpectation *expectation = [self expectationWithDescription:@"completion handler"];
    
    [self.backendController setUserTag:@"foo tag 1" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, NSArray<NSString *> * _Nullable values, MPExecStatus execStatus) {
        XCTAssertEqual(execStatus, MPExecStatusSuccess);
        [expectation fulfill];
    }];
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
    NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqual(attributes.count, 1);
    NSString *value = attributes[@"foo tag 1"];
    XCTAssertEqualObjects(value, [NSNull null]);
}

- (void)testSetUserTagFromUser {
    [[MParticle sharedInstance].identity.currentUser setUserTag:@"foo tag 1"];
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    
    dispatch_async([MParticle messageQueue], ^{
        NSDictionary *attributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
        XCTAssertEqual(attributes.count, 1);
        NSString *value = attributes[@"foo tag 1"];
        XCTAssertEqualObjects(value, [NSNull null]);
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testSetUserAttributeKits {
    if (![MPKitContainer_PRIVATE registeredKits]) {
        MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"KitTest" className:@"MPKitTestClassNoStartImmediately"];
        [MPKitContainer_PRIVATE registerKit:kitRegister];
        
        kitRegister = [[MPKitRegister alloc] initWithName:@"KitSecondTest" className:@"MPKitSecondTestClass"];
        [MPKitContainer_PRIVATE registerKit:kitRegister];
        
        NSDictionary *configuration1 = @{
            @"id":@42,
            @"as":@{
                @"appId":@"MyAppId"
            }
        };
        
        NSDictionary *configuration2 = @{
            @"id":@314,
            @"as":@{
                @"appId":@"unique id"
            }
        };
        
        NSString *eTag = @"1.618-2.718-3.141-42";
        NSArray *kitConfigs = @[configuration1, configuration2];
        NSDictionary *configuration = @{kMPRemoteConfigKitsKey:kitConfigs,
                                        kMPRemoteConfigCustomModuleSettingsKey:[NSNull null],
                                        kMPRemoteConfigRampKey:@100,
                                        kMPRemoteConfigTriggerKey:[NSNull null],
                                        kMPRemoteConfigExceptionHandlingModeKey:kMPRemoteConfigExceptionHandlingModeForce,
                                        kMPRemoteConfigSessionTimeoutKey:@112};
        
        NSTimeInterval requestTimestamp = [[NSDate date] timeIntervalSince1970];
        [MPUserDefaultsConnector.userDefaults setConfiguration:configuration eTag:eTag requestTimestamp:requestTimestamp currentAge:0 maxAge:nil];
    }
    
    [self.backendController setUserAttribute:@"foo attribute 3" value:@"foo value 3" timestamp:[NSDate date] completionHandler:^(NSString * _Nonnull key, id  _Nullable value, MPExecStatus execStatus) {}];
    
    NSDictionary *userAttributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(userAttributes, @{@"foo attribute 3":@"foo value 3"});
}

- (void)testUserAttributeChanged {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    [persistence saveSession:self.backendController.session];
    
    [self.backendController setUserAttribute:@"TardisModel" value:@"Police Call Box" timestamp:[NSDate date] completionHandler:nil];
    
    NSDictionary *userAttributes = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]];
    XCTAssertEqualObjects(userAttributes[@"TardisModel"], @"Police Call Box");
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    
    XCTAssertNotNil(messages);
    XCTAssertEqual(messages.count, 1);
    
    MPMessage *message = [messages firstObject];
    XCTAssertNotNil(message);
    
    NSDictionary *messageDictionary = [message dictionaryRepresentation];
    XCTAssertEqualObjects(@"uac", messageDictionary[@"dt"]);
    XCTAssertEqualObjects(@"Police Call Box", messageDictionary[@"nv"]);
    XCTAssertEqualObjects(@"TardisModel", messageDictionary[@"n"]);
    XCTAssertEqualObjects(@NO, messageDictionary[@"d"]);
    
    [persistence deleteSession:self.backendController.session];
    
    messagesDictionary = [persistence fetchMessagesForUploading];
    sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    
    XCTAssertNil(messages);
    
    [self.backendController removeUserAttribute:@"TardisModel" timestamp:[NSDate date] completionHandler:nil];
    
    messagesDictionary = [persistence fetchMessagesForUploading];
    sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    
    message = [messages firstObject];
    messageDictionary = [message dictionaryRepresentation];
    XCTAssertEqualObjects(@"uac", messageDictionary[@"dt"]);
    XCTAssertEqualObjects([NSNull null], messageDictionary[@"nv"]);
    XCTAssertEqualObjects(@"Police Call Box", messageDictionary[@"ov"]);
    XCTAssertEqualObjects(@"TardisModel", messageDictionary[@"n"]);
    XCTAssertEqualObjects(@YES, messageDictionary[@"d"]);
}

- (void)testUserAttributeChangedFromIncrement {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    [persistence saveSession:self.backendController.session];
    
    NSString *userAttributeKey = @"Number of time travels";
    NSNumber *userAttributeValue = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]][userAttributeKey];
    XCTAssertNil(userAttributeValue);
    
    userAttributeValue = [self.backendController incrementUserAttribute:userAttributeKey byValue:@1];
    XCTAssertNotNil(userAttributeValue);
    XCTAssertEqualObjects(userAttributeValue, @1);
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    
    XCTAssertNotNil(messages);
    XCTAssertEqual(messages.count, 1);
    
    MPMessage *message = [messages firstObject];
    XCTAssertNotNil(message);
    
    NSDictionary *messageDictionary = [message dictionaryRepresentation];
    XCTAssertEqualObjects(@"uac", messageDictionary[@"dt"]);
    XCTAssertEqualObjects([NSNull null], messageDictionary[@"ov"]);
    XCTAssertEqualObjects(@"1", messageDictionary[@"nv"]);
    XCTAssertEqualObjects(@"Number of time travels", messageDictionary[@"n"]);
    XCTAssertEqualObjects(@NO, messageDictionary[@"d"]);
    
    [persistence deleteSession:self.backendController.session];
    
    messagesDictionary = [persistence fetchMessagesForUploading];
    sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    
    XCTAssertNil(messages);
    
    userAttributeValue = [self.backendController incrementUserAttribute:userAttributeKey byValue:@2];
    XCTAssertNotNil(userAttributeValue);
    XCTAssertEqualObjects(userAttributeValue, @3);
    
    messagesDictionary = [persistence fetchMessagesForUploading];
    sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    
    message = [messages firstObject];
    messageDictionary = [message dictionaryRepresentation];
    XCTAssertEqualObjects(@"uac", messageDictionary[@"dt"]);
    XCTAssertEqualObjects(@1, messageDictionary[@"ov"]);
    XCTAssertEqualObjects(@"3", messageDictionary[@"nv"]);
    XCTAssertEqualObjects(@"Number of time travels", messageDictionary[@"n"]);
    XCTAssertEqualObjects(@NO, messageDictionary[@"d"]);
}

- (void)testUserIdentityChanged {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    XCTestExpectation *expectation = [self expectationWithDescription:@"User identity changed"];
    __weak MPBackendControllerTests *weakSelf = self;
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    [persistence saveSession:weakSelf.session];
    
    [weakSelf.backendController setUserIdentity:@"The Most Interesting Man in the World" identityType:MPUserIdentityCustomerId timestamp:[NSDate date] completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
    }];
    
    __block NSPredicate *predicate = [NSPredicate predicateWithFormat:@"SELF[%@] == %@", @"n", @(MPUserIdentityCustomerId)];
    __block NSDictionary *userIdentity = [[[self.backendController userIdentitiesForUserId:[MPPersistenceUtilities mpId]] filteredArrayUsingPredicate:predicate] lastObject];
    XCTAssertNotNil(userIdentity);
    XCTAssertEqualObjects(userIdentity[@"i"], @"The Most Interesting Man in the World");
    XCTAssertEqualObjects(userIdentity[@"n"], @(MPUserIdentityCustomerId));
    
    __block NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    __block NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    __block NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
    __block NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    __block NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    
    XCTAssertNotNil(messages);
    XCTAssertEqual(messages.count, 1);
    
    __block MPMessage *message = [messages firstObject];
    XCTAssertNotNil(message);
    
    __block NSDictionary *messageDictionary = [message dictionaryRepresentation];
    XCTAssertEqualObjects(@"uic", messageDictionary[@"dt"]);
    XCTAssertNotNil(messageDictionary[@"ni"]);
    userIdentity = messageDictionary[@"ni"];
    XCTAssertEqualObjects(userIdentity[@"i"], @"The Most Interesting Man in the World");
    XCTAssertEqualObjects(userIdentity[@"n"], @(MPUserIdentityCustomerId));
    
    [persistence deleteSession:self.session];
    weakSelf.backendController.session = nil;
    
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
        self.session = self.backendController.session;
        
        messagesDictionary = [persistence fetchMessagesForUploading];
        sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        
        XCTAssertEqual(messages.count, 1);
    });
    
    [weakSelf.backendController setUserIdentity:nil identityType:MPUserIdentityCustomerId timestamp:[NSDate date] completionHandler:^(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus) {
        userIdentity = [[[weakSelf.backendController userIdentitiesForUserId:[MPPersistenceUtilities mpId]] filteredArrayUsingPredicate:predicate] lastObject];
        XCTAssertNil(userIdentity);
        
        messagesDictionary = [persistence fetchMessagesForUploading];
        sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
        dataPlanIdDictionary =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:self->_session.sessionId]];
        dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
        messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
        
        XCTAssertNotNil(messages);
        XCTAssertEqual(messages.count, 2);
        
        predicate = [NSPredicate predicateWithFormat:@"messageType == %@", @"uic"];
        message = [[messages filteredArrayUsingPredicate:predicate] firstObject];
        XCTAssertNotNil(message);
        
        messageDictionary = [message dictionaryRepresentation];
        XCTAssertEqualObjects(@"uic", messageDictionary[@"dt"]);
        XCTAssertNil(messageDictionary[@"ni"]);
        userIdentity = messageDictionary[@"oi"];
        XCTAssertEqualObjects(userIdentity[@"i"], @"The Most Interesting Man in the World");
        XCTAssertEqualObjects(userIdentity[@"n"], @(MPUserIdentityCustomerId));
        [expectation fulfill];
    }];
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testIncrementUserAttribute {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Increment user attribute"];
    dispatch_sync(messageQueue, ^{
        NSString *userAttributeKey = @"Number of time travels";
        NSNumber *userAttributeValue = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]][userAttributeKey];
        XCTAssertNil(userAttributeValue);
        
        userAttributeValue = [self.backendController incrementUserAttribute:userAttributeKey byValue:@1];
        XCTAssertNotNil(userAttributeValue);
        XCTAssertEqualObjects(userAttributeValue, @1);
        
        userAttributeValue = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]][userAttributeKey];
        XCTAssertNotNil(userAttributeValue);
        XCTAssertEqualObjects(userAttributeValue, @1);
        
        [self.backendController removeUserAttribute:userAttributeKey timestamp:[NSDate date] completionHandler:nil];
        userAttributeValue = [self.backendController userAttributesForUserId:[MPPersistenceUtilities mpId]][userAttributeKey];
        XCTAssertNil(userAttributeValue);
        [expectation fulfill];
    });
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)submitWithOptOut:(BOOL)submissionOptOut executeWithOptOut:(BOOL)executionOptOut work:(dispatch_block_t)work {
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    dispatch_queue_t queue = [MParticle messageQueue];
    dispatch_sync(queue, ^{});
    BOOL previousOptOut = stateMachine.optOut;
    @try {
        dispatch_suspend(queue);
        @try {
            // Only change the synchronous flag here, not the queued opt-out notification.
            stateMachine.optOut = submissionOptOut;
            work();
            stateMachine.optOut = executionOptOut;
        } @finally {
            dispatch_resume(queue);
        }
        dispatch_sync(queue, ^{});
    } @finally {
        stateMachine.optOut = previousOptOut;
    }
}

- (void)testPublicSessionAttributesSubmittedWhileOptedOutAreDroppedAfterOptIn {
    MParticle *instance = [MParticle sharedInstance];
    MPSession *session = [[MPSession alloc] init];
    session.attributesDictionary[@"existing-counter"] = @4;
    MPSession *previousSession = instance.stateMachine.currentSession;
    instance.stateMachine.currentSession = session;
    @try {
        [self submitWithOptOut:YES executeWithOptOut:NO work:^{
            [instance setSessionAttribute:@"new-attribute" value:@"test-value"];
            XCTAssertEqualObjects([instance incrementSessionAttribute:@"existing-counter" byValue:@3], @0);
            XCTAssertEqualObjects([instance incrementSessionAttribute:@"new-counter" byValue:@3], @0);
        }];
        XCTAssertNil(session.attributesDictionary[@"new-attribute"]);
        XCTAssertEqualObjects(session.attributesDictionary[@"existing-counter"], @4);
        XCTAssertNil(session.attributesDictionary[@"new-counter"]);
    } @finally {
        instance.stateMachine.currentSession = previousSession;
    }
}

- (void)testPublicSessionAttributeRejectedAtExecutionDoesNotLogItsContents {
    MParticle *instance = [MParticle sharedInstance];
    MPSession *session = [[MPSession alloc] init];
    MPSession *previousSession = instance.stateMachine.currentSession;
    MPILogLevel previousLogLevel = instance.logLevel;
    void (^previousLogger)(NSString *) = [instance.customLogger copy];
    NSString *key = @"test-attribute-key";
    NSString *value = @"test-attribute-value";
    __block BOOL loggedContents = NO;
    instance.stateMachine.currentSession = session;
    @try {
        instance.logLevel = MPILogLevelError;
        instance.customLogger = ^(NSString *message) {
            if ([message containsString:key] || [message containsString:value]) {
                loggedContents = YES;
            }
        };
        dispatch_block_t submit = ^{
            [instance setSessionAttribute:key value:value];
        };
        [self submitWithOptOut:NO executeWithOptOut:YES work:submit];
        XCTAssertNil(session.attributesDictionary[key]);

        instance.stateMachine.currentSession = nil;
        [self submitWithOptOut:NO executeWithOptOut:YES work:submit];
        XCTAssertFalse(loggedContents);
    } @finally {
        instance.customLogger = previousLogger;
        instance.logLevel = previousLogLevel;
        instance.stateMachine.currentSession = previousSession;
    }
}

- (void)testSessionAttributesAndIncrement {
    MPSession *session = [[MPSession alloc] init];
    [self.backendController setSessionAttribute:session key:@"foo-session-attribute-1" value:@"foo-session-value-1"];
    XCTAssertEqualObjects(session.attributesDictionary[@"foo-session-attribute-1"], @"foo-session-value-1");
    [self.backendController setSessionAttribute:session key:@"foo-session-attribute-1" value:@"foo-session-value-2"];
    XCTAssertEqualObjects(session.attributesDictionary[@"foo-session-attribute-1"], @"foo-session-value-2");
    [self.backendController setSessionAttribute:session key:@"foo-session-attribute-1" value:@2];
    XCTAssertEqualObjects(session.attributesDictionary[@"foo-session-attribute-1"], @2);
    [self.backendController incrementSessionAttribute:session key:@"foo-session-attribute-1" byValue:@3];
    XCTAssertEqualObjects(session.attributesDictionary[@"foo-session-attribute-1"], @5);
}

- (void)testSessionAttributeWithNonStringKeyIsRejected {
    MPSession *session = [[MPSession alloc] init];
    for (id key in @[@42, @YES, [NSNull null], @[], @{}]) {
        MPExecStatus status = [self.backendController setSessionAttribute:session key:(NSString *)key value:@"foo-session-value-1"];
        XCTAssertEqual(status, MPExecStatusInvalidDataType, @"a key of %@ should be rejected", [key class]);
    }
    XCTAssertEqual(session.attributesDictionary.count, (NSUInteger)0);
}

- (void)testIncrementSessionAttributeWithNonStringKeyStoresNothing {
    MPSession *session = [[MPSession alloc] init];
    for (id key in @[@42, [NSNull null]]) {
        NSNumber *result = [self.backendController incrementSessionAttribute:session key:(NSString *)key byValue:@3];
        XCTAssertNil(result, @"a key of %@ should not increment", [key class]);
    }
    XCTAssertEqual(session.attributesDictionary.count, (NSUInteger)0);
}

- (void)testMessageWithOptOut {
    [MPPersistenceUtilities setMpid:@2];
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    [MParticle sharedInstance].stateMachine.optOut = YES;
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:@{@"MessageKey1":@"MessageValue1"} context:self.messageBuilderContext];
    MPMessage *message = [messageBuilder build];
    [[MParticle sharedInstance].backendController saveMessage:message updateSession:NO];
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSArray<MPMessage *> *messages =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:session.sessionId]];
    
    XCTAssertEqual(messages.count, 0, @"No Messages should be saved.");
}

- (void)testMessageWithOptOutMessage {
    [MPPersistenceUtilities setMpid:@2];
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    [MParticle sharedInstance].stateMachine.optOut = YES;
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeOptOut session:session messageInfo:@{kMPOptOutStatus:(@"true")} context:self.messageBuilderContext];
    
    MPMessage *message = [messageBuilder build];
    [[MParticle sharedInstance].backendController saveMessage:message updateSession:NO];
    
    XCTAssertTrue(message.messageId > 0, @"Message id not greater than zero: %lld", message.messageId);
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSArray<MPMessage *> *messages =  [sessionsDictionary objectForKey:[NSNumber numberWithLong:session.sessionId]];
    
    XCTAssertEqual(messages.count, 1, @"The Opt Out Message wasn't saved.");
}

- (void)testPrepareBatchesSuppressesMessagesQueuedBeforeOptOut {
    [MPPersistenceUtilities setMpid:@2];
    [MParticle sharedInstance].stateMachine.optOut = NO;

    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970]
                                                      userId:[MPPersistenceUtilities mpId]];
    MPMessageBuilder *messageBuilder =
        [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                             session:session
                                         messageInfo:@{@"MessageKey1": @"MessageValue1"}
                                             context:self.messageBuilderContext];
    MPMessage *message = [messageBuilder build];
    [self.backendController saveMessage:message updateSession:NO];
    XCTAssertGreaterThan(message.messageId, 0);

    [MParticle sharedInstance].stateMachine.optOut = YES;
    MPUploadSettings *uploadSettings =
        [MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine
                                                 networkOptions:[MParticle sharedInstance].networkOptions];
    [self.backendController prepareBatchesForUpload:uploadSettings];

    XCTAssertEqual([persistence fetchUploads].count, 0);
    XCTAssertEqual([persistence fetchMessagesForUploading].count, 0);
}

- (void)testBatchAndMessageLimitsMessagesPerBatch {
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<10; i++) {
        MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                                 session:session
                                                                             messageInfo:@{@"MessageKey1":@"MessageValue1"} context:self.messageBuilderContext];
        MPMessage *message = [messageBuilder build];
        [unlimitedMessages addObject:message];
    }
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages maxBatchMessages:1 maxBatchBytes:NSIntegerMax maxMessageBytes:NSIntegerMax];
    XCTAssertEqual(batchArrays.count, 10);
    for (int i=0; i<batchArrays.count; i++) {
        NSArray *batchMessages = batchArrays[i];
        XCTAssertEqual(batchMessages.count, 1);
    }
}

- (void)testBatchAndMessageLimitsMultipleMessagesPerBatch {
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<10; i++) {
        MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                                 session:session
                                                                             messageInfo:@{@"MessageKey1":@"MessageValue1"} context:self.messageBuilderContext];
        MPMessage *message = [messageBuilder build];
        [unlimitedMessages addObject:message];
    }
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages maxBatchMessages:2 maxBatchBytes:NSIntegerMax maxMessageBytes:NSIntegerMax];
    XCTAssertEqual(batchArrays.count, 5);
    for (int i=0; i<batchArrays.count; i++) {
        NSArray *batchMessages = batchArrays[i];
        XCTAssertEqual(batchMessages.count, 2);
    }
}

- (void)testBatchAndMessageLimitsBytesPerBatch {
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:@{@"MessageKey1":@"MessageValue1"} context:self.messageBuilderContext];
    MPMessage *message = [messageBuilder build];
    
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<10; i++) {
        [unlimitedMessages addObject:message];
    }
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages maxBatchMessages:NSIntegerMax maxBatchBytes:message.messageData.length*3 maxMessageBytes:NSIntegerMax];
    XCTAssertEqual(batchArrays.count, 4);
    for (int i=0; i<batchArrays.count; i++) {
        NSArray *batchMessages = batchArrays[i];
        if (i+1<batchArrays.count) {
            XCTAssertEqual(batchMessages.count, 3);
        } else {
            XCTAssertEqual(batchMessages.count, 1);
        }
        
    }
}

- (void)testBatchAndMessageLimitsBytesPerMessage {
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    NSString *longString = @"a";
    while (longString.length < 1000) {
        longString = [NSString stringWithFormat:@"%@%@", longString, longString];
    }
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:@{@"MessageKey1":longString} context:self.messageBuilderContext];
    MPMessage *message = [messageBuilder build];
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<10; i++) {
        [unlimitedMessages addObject:message];
    }
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages maxBatchMessages:NSIntegerMax maxBatchBytes:NSIntegerMax maxMessageBytes:message.messageData.length-1];
    XCTAssertEqual(batchArrays.count, 0);
    
    batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages maxBatchMessages:NSIntegerMax maxBatchBytes:NSIntegerMax maxMessageBytes:message.messageData.length];
    XCTAssertEqual(batchArrays.count, 1);
    XCTAssertEqual(((NSArray *)batchArrays[0]).count, 10);
    
    
    batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages maxBatchMessages:NSIntegerMax maxBatchBytes:message.messageData.length maxMessageBytes:NSIntegerMax];
    XCTAssertEqual(batchArrays.count, 10);
    for (int i=0; i<10; i++) {
        XCTAssertEqual(((NSArray *)batchArrays[i]).count, 1);
    }
    
}

- (MPMessage *)messageWithType:(MPMessageType)type andLength:(NSInteger)length {
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    NSString *longString = @"a";
    while (longString.length < length) {
        longString = [NSString stringWithFormat:@"%@%@", longString, longString];
    }
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:type
                                                                             session:session
                                                                         messageInfo:@{@"MessageKey1":longString} context:self.messageBuilderContext];
    MPMessage *message = [messageBuilder build];
    NSInteger bytesToTruncate = message.messageData.length - length;
    NSInteger bytesLongString = longString.length - bytesToTruncate;
    longString = [longString substringToIndex:bytesLongString];
    
    // NOTE: Previously we used the MPMessageBuilder to build a new message after truncating longString to
    //       the correct length. However, the other data included in the message is not deterministic
    //       as it includes things like CPU and memory usage which fluctuate. This could cause cases
    //       where the final message was larger than expected if any of those other values became longer
    //       (e.g. 9% CPU usage went to 10% CPU usage, adding another byte to the JSON).
    //
    //       To keep things deterministic, we are now directly modifying the contents of the original message
    //       data instead, as that ensures that the final message data size is the size we intended.
    
    NSError *error = nil;
    NSMutableDictionary *dict = [[NSJSONSerialization JSONObjectWithData:message.messageData options:0 error:&error] mutableCopy];
    XCTAssertNil(error, "JSON deserialization failed, error: %@", error);
    XCTAssertNotNil(dict, "messageData dict must not be nil");
    
    dict[@"MessageKey1"] = longString;
    error = nil;
    message.messageData = [NSJSONSerialization dataWithJSONObject:dict options:0 error:&error];
    XCTAssertNil(error, "JSON serialization failed, error: %@", error);
    XCTAssertNotNil(message.messageData, "messageData must not be nil");
    return message;
}

- (void)testEventBatchAndMessageByteLimits {
    NSInteger maxMessageBytes = 100*1024;
    MPMessage *message = [self messageWithType:MPMessageTypeEvent andLength:maxMessageBytes];
    
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<9; i++) {
        [unlimitedMessages addObject:message];
    }
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages
                                                                     maxBatchMessages:NSIntegerMax
                                                                        maxBatchBytes:(200*1024)
                                                                      maxMessageBytes:(100*1024)];
    XCTAssertEqual(batchArrays.count, 5);
    for (int i=0; i<batchArrays.count; i++) {
        NSArray *batchMessages = batchArrays[i];
        if (i+1<batchArrays.count) {
            XCTAssertEqual(batchMessages.count, 2);
        } else {
            XCTAssertEqual(batchMessages.count, 1);
        }
    }
}

- (void)testCrashReportBatchAndMessageByteLimits {
    NSInteger maxMessageBytes = 1000*1024;
    MPMessage *message = [self messageWithType:MPMessageTypeCrashReport andLength:maxMessageBytes];
    
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<9; i++) {
        [unlimitedMessages addObject:message];
    }
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages
                                                                     maxBatchMessages:NSIntegerMax
                                                                        maxBatchBytes:(200*1024)
                                                                      maxMessageBytes:(100*1024)];
    XCTAssertEqual(batchArrays.count, 5);
    for (int i=0; i<batchArrays.count; i++) {
        NSArray *batchMessages = batchArrays[i];
        if (i+1<batchArrays.count) {
            XCTAssertEqual(batchMessages.count, 2);
        } else {
            XCTAssertEqual(batchMessages.count, 1);
        }
    }
}

- (void)testCrashReportExceedsBatchMessageByteLimits {
    NSInteger maxMessageBytes = 1000*1024 + 1;
    MPMessage *message = [self messageWithType:MPMessageTypeCrashReport andLength:maxMessageBytes];
    
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<10; i++) {
        [unlimitedMessages addObject:message];
    }
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages
                                                                     maxBatchMessages:NSIntegerMax
                                                                        maxBatchBytes:(200*1024)
                                                                      maxMessageBytes:(100*1024)];
    XCTAssertEqual(batchArrays.count, 0);
}

- (void)testMixedBatchAndMessageByteLimits {
    NSInteger maxEventMessageBytes = 100*1024;
    NSInteger maxCrashMessageBytes = 1000*1024;
    MPMessage *eventMessage = [self messageWithType:MPMessageTypeEvent andLength:maxEventMessageBytes];
    MPMessage *crashMessage = [self messageWithType:MPMessageTypeCrashReport andLength:maxCrashMessageBytes];
    
    NSMutableArray *unlimitedMessages = [NSMutableArray array];
    for (int i=0; i<3; i++) {
        [unlimitedMessages addObject:eventMessage];
        [unlimitedMessages addObject:crashMessage];
    }
    [unlimitedMessages addObject:eventMessage];
    
    NSArray *batchArrays = [self.backendController batchMessageArraysFromMessageArray:unlimitedMessages
                                                                     maxBatchMessages:NSIntegerMax
                                                                        maxBatchBytes:(2 * maxEventMessageBytes)
                                                                      maxMessageBytes:maxEventMessageBytes];
    XCTAssertEqual(batchArrays.count, 4);
    for (int i=0; i<batchArrays.count; i++) {
        NSArray *batchMessages = batchArrays[i];
        if (i+1<batchArrays.count) {
            XCTAssertEqual(batchMessages.count, 2);
        } else {
            XCTAssertEqual(batchMessages.count, 1);
        }
    }
}

- (void)testNoUploadOrRetryIfConfigFails {
    id network = OCMPartialMock(self.backendController.networkCommunication);
    [[network reject] upload:[OCMArg any] completionHandler:[OCMArg any]];
    [OCMStub([network requestConfig:nil withCompletionHandler:[OCMArg any]]) andDo:^(NSInvocation *invocation) {
        __unsafe_unretained void (^handler)(BOOL uploadBatch);
        [invocation getArgument:&handler atIndex:3];
        handler(NO);
    }];
    __block BOOL completed = NO;
    [self.backendController checkForKitsAndUploadWithCompletionHandler:^(BOOL didShortCircuit) {
        XCTAssertFalse(didShortCircuit);
        completed = YES;
    }];
    XCTAssertTrue(completed);
    [network verifyWithDelay:5.0];
    [network stopMocking];
}

- (void)testFetchAudiencesHandsTheNetworkResultToTheCompletionHandler {
    id network = OCMPartialMock(self.backendController.networkCommunication);
    NSArray *audiences = @[@"first"];
    [OCMStub([network requestAudiencesWithCompletionHandler:[OCMArg any]]) andDo:^(NSInvocation *invocation) {
        __unsafe_unretained void (^handler)(BOOL success, NSArray *currentAudiences, NSError *error);
        [invocation getArgument:&handler atIndex:2];
        handler(YES, audiences, nil);
    }];

    __block NSArray *received = nil;
    __block NSUInteger completions = 0;
    MPExecStatus status = [self.backendController fetchAudiencesWithCompletionHandler:^(NSArray *currentAudiences, NSError *error) {
        received = currentAudiences;
        XCTAssertNil(error);
        completions += 1;
    }];

    XCTAssertEqual(status, MPExecStatusSuccess);
    XCTAssertEqual(completions, 1);
    XCTAssertEqualObjects(received, audiences);
    [network stopMocking];
}

#if TARGET_OS_IOS == 1
- (void)testHandleDeviceTokenNotification {
    id mockBackendController = OCMPartialMock(self.backendController);
    
    NSData *testDeviceToken = [@"<000000000000000000000000000000>" dataUsingEncoding:NSUTF8StringEncoding];
    
    [[mockBackendController expect] saveMessage:[OCMArg checkWithBlock:^BOOL(id value) {
        XCTAssert([value isKindOfClass:[MPMessage class]]);
        MPMessage *returnedMessage = ((MPMessage *)value);
        NSDictionary *dic = [NSJSONSerialization JSONObjectWithData:returnedMessage.messageData options:0 error:nil];
        XCTAssertEqualObjects(dic[@"to"], [MPUserDefaults stringFromDeviceToken:testDeviceToken]);
        
        return YES;
    }] updateSession:YES];
    
    NSNotification *testNotification = [[NSNotification alloc] initWithName:@"tester" object:self userInfo:@{@"foo-notif-key-1":@"foo-notif-value-1", kMPRemoteNotificationDeviceTokenKey:testDeviceToken}];
    
    [mockBackendController handleDeviceTokenNotification:testNotification];
    
    [mockBackendController verifyWithDelay:5.0];
}
#endif

#pragma mark Error, Exception, and Crash Handling Tests

- (void)testPublicCrashSubmittedWhileOptedOutIsNotForwardedAfterOptIn {
    MParticle *instance = [MParticle sharedInstance];
    id backend = OCMPartialMock(self.backendController);
    __block BOOL forwarded = NO;
    OCMStub([backend logCrash:[OCMArg any] stackTrace:[OCMArg any] plCrashReport:[OCMArg any] completionHandler:[OCMArg any]]).andDo(^(NSInvocation *invocation) {
        forwarded = YES;
    });
    @try {
        [self submitWithOptOut:YES executeWithOptOut:NO work:^{
            [instance logCrash:@"test-crash" stackTrace:nil plCrashReport:@"test-report"];
        }];
        XCTAssertFalse(forwarded);
    } @finally {
        [backend stopMocking];
    }
}

- (void)testCrashDroppedWhileOptedOutReportsOptOut {
    __block BOOL completed = NO;
    [self submitWithOptOut:YES executeWithOptOut:YES work:^{
        [self.backendController logCrash:@"test-crash" stackTrace:nil plCrashReport:@"test-report"
                       completionHandler:^(NSString * _Nullable message, MPExecStatus status) {
            XCTAssertEqual(status, MPExecStatusOptOut);
            XCTAssertNil(message);
            completed = YES;
        }];
    }];
    XCTAssertTrue(completed);
}

- (void)testLogCrash {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    
    NSString *message = @"crash report";
    NSString *stackTrace = @"stack track from crash report";
    NSString *plCrashReport = @"plcrash report test string";
    NSData *data = [plCrashReport dataUsingEncoding:NSUTF8StringEncoding];
    NSString *plCrashReportBase64 = [data base64EncodedStringWithOptions:0];
    [self.backendController logCrash:message
                          stackTrace:stackTrace
                       plCrashReport:plCrashReport
                   completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {}];
    
    NSDictionary *messagesDictionary = [self.backendController.persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:@0]; // no crash session to recover so sessionId = 0
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean crashReport = false;
    NSDictionary *messageDictionary = nil;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCrashReport]) {
            crashReport = true;
            messageDictionary = [NSJSONSerialization JSONObjectWithData:message.messageData options:0 error:nil];
        }
    }
    XCTAssertTrue(crashReport, @"MPCrashReport messages are not being saved.");
    XCTAssertTrue([messageDictionary[kMPCrashingSeverity] isEqualToString:@"fatal"], @"Crashing severity is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPCrashWasHandled] isEqualToString:@"false"], @"Crash was handled is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPErrorMessage] isEqualToString:message], @"Error message is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPStackTrace] isEqualToString:stackTrace], @"Stack trace is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPPLCrashReport] isEqualToString:plCrashReportBase64], @"PLCrashReport is not being persisted correctly for crash report.");
}

- (void)testLogCrashNilMessage {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    
    NSString *message = nil;
    NSString *stackTrace = @"stack track from crash report";
    NSString *plCrashReport = @"plcrash report test string";
    NSData *data = [plCrashReport dataUsingEncoding:NSUTF8StringEncoding];
    NSString *plCrashReportBase64 = [data base64EncodedStringWithOptions:0];
    [self.backendController logCrash:message
                          stackTrace:stackTrace
                       plCrashReport:plCrashReport
                   completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {}];
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:@0]; // no crash session to recover so sessionId = 0
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean crashReport = false;
    NSDictionary *messageDictionary = nil;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCrashReport]) {
            crashReport = true;
            messageDictionary = [NSJSONSerialization JSONObjectWithData:message.messageData options:0 error:nil];
        }
    }
    XCTAssertTrue(crashReport, @"MPCrashReport messages are not being saved.");
    XCTAssertTrue([messageDictionary[kMPCrashingSeverity] isEqualToString:@"fatal"], @"Crashing severity is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPCrashWasHandled] isEqualToString:@"false"], @"Crash was handled is not being persisted correctly for crash report.");
    XCTAssertNil([messageDictionary objectForKey:kMPErrorMessage], @"Nil error message is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPStackTrace] isEqualToString:stackTrace], @"Stack trace is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPPLCrashReport] isEqualToString:plCrashReportBase64], @"PLCrashReport is not being persisted correctly for crash report.");
}

- (void)testLogCrashNilStackTrace {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    
    NSString *message = @"crash report";
    NSString *stackTrace = nil;
    NSString *plCrashReport = @"plcrash report test string";
    NSData *data = [plCrashReport dataUsingEncoding:NSUTF8StringEncoding];
    NSString *plCrashReportBase64 = [data base64EncodedStringWithOptions:0];
    [self.backendController logCrash:message
                          stackTrace:stackTrace
                       plCrashReport:plCrashReport
                   completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {}];
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:@0]; // no crash session to recover so sessionId = 0
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean crashReport = false;
    NSDictionary *messageDictionary = nil;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCrashReport]) {
            crashReport = true;
            messageDictionary = [NSJSONSerialization JSONObjectWithData:message.messageData options:0 error:nil];
        }
    }
    XCTAssertTrue(crashReport, @"MPCrashReport messages are not being saved.");
    XCTAssertTrue([messageDictionary[kMPCrashingSeverity] isEqualToString:@"fatal"], @"Crashing severity is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPCrashWasHandled] isEqualToString:@"false"], @"Crash was handled is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPErrorMessage] isEqualToString:message], @"Error message is not being persisted correctly for crash report.");
    XCTAssertNil([messageDictionary objectForKey:kMPStackTrace], @"Nil stack trace is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPPLCrashReport] isEqualToString:plCrashReportBase64], @"PLCrashReport is not being persisted correctly for crash report.");
}

- (void)testLogCrashNilPlCrashReport {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    NSString *message = @"crash report";
    NSString *stackTrace = @"stack track from crash report";
    NSString *plCrashReport = nil;
    [self.backendController logCrash:message
                          stackTrace:stackTrace
                       plCrashReport:plCrashReport
                   completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {}];
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:@0]; // no crash session to recover so sessionId = 0
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean crashReport = false;
    NSDictionary *messageDictionary = nil;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCrashReport]) {
            crashReport = true;
            messageDictionary = [NSJSONSerialization JSONObjectWithData:message.messageData options:0 error:nil];
        }
    }
    XCTAssertTrue(crashReport, @"MPCrashReport messages are not being saved.");
    XCTAssertTrue([messageDictionary[kMPCrashingSeverity] isEqualToString:@"fatal"], @"Crashing severity is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPCrashWasHandled] isEqualToString:@"false"], @"Crash was handled is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPErrorMessage] isEqualToString:message], @"Error message is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPStackTrace] isEqualToString:stackTrace], @"Stack trace is not being persisted correctly for crash report.");
    XCTAssertNil([messageDictionary objectForKey:kMPPLCrashReport], @"Nil PLCrashReport is not being persisted correctly for crash report.");
}

- (void)testLogCrashTruncatePlCrashReport {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    
    NSString *message = @"crash report";
    NSString *stackTrace = @"stack track from crash report";
    NSString *plCrashReport = @"a";
    while (plCrashReport.length < [MPPersistenceUtilities maxBytesPerEvent:kMPMessageTypeStringCrashReport]) {
        plCrashReport = [NSString stringWithFormat:@"%@%@", plCrashReport, plCrashReport];
    }
    
    [self.backendController logCrash:message
                          stackTrace:stackTrace
                       plCrashReport:plCrashReport
                   completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {}];
    
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:@0]; // no crash session to recover so sessionId = 0
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean crashReport = false;
    NSData *messageData = nil;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCrashReport]) {
            crashReport = true;
            messageData = message.messageData;
        }
    }
    XCTAssertTrue(crashReport, @"MPCrashReport messages are not being saved.");
    XCTAssertEqual(messageData.length, 1024000, @"Message data was not truncated to MAX_BYTES_PER_EVENT_CRASH");
}


- (void)testLogCrashTruncatePlCrashReportField {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    
    NSString *message = @"crash report";
    NSString *stackTrace = @"stack track from crash report";
    NSString *plCrashReport = @"plcrash report test string";
    MPStateMachine_PRIVATE *stateMachine = [self freshStateMachine];
    id mockStateMachine = OCMPartialMock(stateMachine);
    
    [[[mockStateMachine stub] andReturnValue:OCMOCK_VALUE(@7)] crashMaxPLReportLength];
    
    MParticle *instance = [MParticle sharedInstance];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockStateMachine] stateMachine];
    [[[mockInstance stub] andReturn:mockInstance] sharedInstance];
    
    NSString *expectedResult = @"plcrash";
    NSData *data = [NSData dataWithBytes:expectedResult.UTF8String length:expectedResult.length];
    NSString *plCrashReportBase64 = [data base64EncodedStringWithOptions:0];
    [self.backendController logCrash:message
                          stackTrace:stackTrace
                       plCrashReport:plCrashReport
                   completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {}];
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:@0]; // no crash session to recover so sessionId = 0
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean crashReport = false;
    NSDictionary *messageDictionary = nil;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCrashReport]) {
            crashReport = true;
            messageDictionary = [NSJSONSerialization JSONObjectWithData:message.messageData options:0 error:nil];
        }
    }
    XCTAssertTrue(crashReport, @"MPCrashReport messages are not being saved.");
    XCTAssertTrue([messageDictionary[kMPCrashingSeverity] isEqualToString:@"fatal"], @"Crashing severity is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPCrashWasHandled] isEqualToString:@"false"], @"Crash was handled is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPErrorMessage] isEqualToString:message], @"Error message is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPStackTrace] isEqualToString:stackTrace], @"Stack trace is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPPLCrashReport] isEqualToString:plCrashReportBase64], @"PLCrashReport is not being persisted correctly for crash report.");
}

- (void)testLogCrashTruncatePlCrashReportFieldNil {
    dispatch_sync([MParticle messageQueue], ^{
        [self.backendController beginSession];
    });
    self.session = self.backendController.session;
    
    NSString *message = @"crash report";
    NSString *stackTrace = @"stack track from crash report";
    NSString *plCrashReport = @"plcrash report test string";
    MPStateMachine_PRIVATE *stateMachine = [self freshStateMachine];
    id mockStateMachine = OCMPartialMock(stateMachine);
    
    [[[(id)mockStateMachine stub] andReturn:nil] crashMaxPLReportLength];
    
    MParticle *instance = [MParticle sharedInstance];
    id mockInstance = OCMPartialMock(instance);
    [[[mockInstance stub] andReturn:mockStateMachine] stateMachine];
    [[[mockInstance stub] andReturn:mockInstance] sharedInstance];
    
    NSData *data = [NSData dataWithBytes:plCrashReport.UTF8String length:plCrashReport.length];
    NSString *plCrashReportBase64 = [data base64EncodedStringWithOptions:0];
    [self.backendController logCrash:message
                          stackTrace:stackTrace
                       plCrashReport:plCrashReport
                   completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {}];
    
    MPPersistenceStorePRIVATE *persistence = [MParticle sharedInstance].persistenceStore;
    NSDictionary *messagesDictionary = [persistence fetchMessagesForUploading];
    NSMutableDictionary *sessionsDictionary = messagesDictionary[[MPPersistenceUtilities mpId]];
    NSMutableDictionary *dataPlanIdDictionary =  [sessionsDictionary objectForKey:@0]; // no crash session to recover so sessionId = 0
    NSMutableDictionary *dataPlanVersionDictionary =  [dataPlanIdDictionary objectForKey:@"0"];
    NSArray *messages =  [dataPlanVersionDictionary objectForKey:[NSNumber numberWithInt:0]];
    XCTAssertGreaterThan(messages.count, 0, @"Messages are not being persisted.");
    
    Boolean crashReport = false;
    NSDictionary *messageDictionary = nil;
    for (MPMessage *message in messages) {
        XCTAssertTrue(message.uploadStatus != MPUploadStatusUploaded, @"Messages are being prematurely being marked as uploaded.");
        if ([message.messageType isEqualToString:kMPMessageTypeStringCrashReport]) {
            crashReport = true;
            messageDictionary = [NSJSONSerialization JSONObjectWithData:message.messageData options:0 error:nil];
        }
    }
    XCTAssertTrue(crashReport, @"MPCrashReport messages are not being saved.");
    XCTAssertTrue([messageDictionary[kMPCrashingSeverity] isEqualToString:@"fatal"], @"Crashing severity is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPCrashWasHandled] isEqualToString:@"false"], @"Crash was handled is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPErrorMessage] isEqualToString:message], @"Error message is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPStackTrace] isEqualToString:stackTrace], @"Stack trace is not being persisted correctly for crash report.");
    XCTAssertTrue([messageDictionary[kMPPLCrashReport] isEqualToString:plCrashReportBase64], @"PLCrashReport is not being persisted correctly for crash report.");
}

- (void)testUserIdentitiesForUserIdNoInvalidIdTypes {
    NSDictionary *validUserId = @{
        @"n":@7,
        @"i":@"trex@shortarmsdinosaurs.com",
        @"dfs":MPCurrentEpochInMilliseconds,
        @"f":@NO
    };
    
    NSArray *userIdentities = @[validUserId];
    
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    [userDefaults setMPObject:userIdentities forKey:kMPUserIdentityArrayKey userId:currentUser.userId];
    
    NSArray *currentUserIdentities = [[[MParticle sharedInstance] backendController] userIdentitiesForUserId:currentUser.userId];
    XCTAssertEqual(currentUserIdentities.count, 1);
    XCTAssertEqualObjects(currentUserIdentities[0], validUserId);
}

- (void)testUserIdentitiesForUserIdOneInvalidIdType {
    NSDictionary *validUserId = @{
        @"n":@7,
        @"i":@"trex@shortarmsdinosaurs.com",
        @"dfs":MPCurrentEpochInMilliseconds,
        @"f":@NO
    };
    
    NSDictionary *invalidUserId = @{
        @"n":@22,
        @"i":@"C56A4180-65AA-42EC-A945-5FD21DEC0538"
    };
    
    NSArray *userIdentities = @[validUserId, invalidUserId];
    
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    [userDefaults setMPObject:userIdentities forKey:kMPUserIdentityArrayKey userId:currentUser.userId];
    
    NSArray *currentUserIdentities = [[[MParticle sharedInstance] backendController] userIdentitiesForUserId:currentUser.userId];
    XCTAssertEqual(currentUserIdentities.count, 1);
    XCTAssertEqualObjects(currentUserIdentities[0], validUserId);
}

- (void)testUserIdentitiesForUserIdMultipleInvalidIdTypes {
    NSDictionary *validUserId = @{
        @"n":@7,
        @"i":@"trex@shortarmsdinosaurs.com",
        @"dfs":MPCurrentEpochInMilliseconds,
        @"f":@NO
    };
    
    NSDictionary *invalidUserId = @{
        @"n":@22,
        @"i":@"C56A4180-65AA-42EC-A945-5FD21DEC0538"
    };
    
    NSDictionary *invalidUserId2 = @{
        @"n":@24,
        @"i":@"test token"
    };
    
    NSArray *userIdentities = @[validUserId, invalidUserId, invalidUserId2];
    
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    [userDefaults setMPObject:userIdentities forKey:kMPUserIdentityArrayKey userId:currentUser.userId];
    
    NSArray *currentUserIdentities = [[[MParticle sharedInstance] backendController] userIdentitiesForUserId:currentUser.userId];
    XCTAssertEqual(currentUserIdentities.count, 1);
    XCTAssertEqualObjects(currentUserIdentities[0], validUserId);
}

- (void)testPersistanceMaxAgeCleanup {
    NSTimeInterval maxAge = 24 * 60 * 60; // 24 hours
    
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [[MParticleOptions alloc] init];
    options.persistenceMaxAgeSeconds = @(maxAge); // 24 hours
    instance.options = options;
    
    id mockPersistenceController = OCMProtocolMock(@protocol(MPBackendPersistence));
    MPBackendController_PRIVATE *backendController =
        [[MPBackendController_PRIVATE alloc] initWithDelegate:nil
                                                 persistence:mockPersistenceController];
    
    NSTimeInterval currentTime = [[NSDate date] timeIntervalSince1970];
    [[mockPersistenceController expect] deleteRecordsOlderThan:(currentTime - maxAge)];
    
    instance.backendController = backendController;
    
    [instance.backendController cleanUp:currentTime];
    
    [mockPersistenceController verifyWithDelay:1.0];
}

- (void)testProcessDidFinishLaunchingWhenNilWebpageURL {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [[MParticleOptions alloc] init];
    instance.options = options;
    
    MPBackendController_PRIVATE *backendController = [[MPBackendController_PRIVATE alloc] init];
    instance.backendController = backendController;
    
    NSMutableDictionary *testUserInfo = [[NSMutableDictionary alloc] init];
    testUserInfo[@"example"] = @"test";
    NSUserActivity *userActivity = [[NSUserActivity alloc] initWithActivityType:@"test"];
    //leave webpageURL nil
    testUserInfo[UIApplicationLaunchOptionsUserActivityDictionaryKey] = @{@"UIApplicationLaunchOptionsUserActivityKey": userActivity};
    
    NSNotification *testNotification = [[NSNotification alloc] initWithName:@"testNotification" object:nil userInfo:testUserInfo.mutableCopy];
    
    [backendController processDidFinishLaunching:testNotification];
    
    XCTAssertNil(instance.stateMachine.launchInfo.sourceApplication);
    XCTAssertNil(instance.stateMachine.launchInfo.annotation);
    XCTAssertNil(instance.stateMachine.launchInfo.url);
}

- (void)testProcessDidFinishLaunchingWithWebpageURL  {
    MParticle *instance = [MParticle sharedInstance];
    MParticleOptions *options = [[MParticleOptions alloc] init];
    instance.options = options;
    
    MPBackendController_PRIVATE *backendController = [[MPBackendController_PRIVATE alloc] init];
    instance.backendController = backendController;
    
    NSMutableDictionary *testUserInfo = [[NSMutableDictionary alloc] init];
    testUserInfo[@"example"] = @"test";
    NSUserActivity *userActivity = [[NSUserActivity alloc] initWithActivityType:@"test"];
    NSURL *testURL = [NSURL URLWithString:@"http://www.example.com"];
    if (testURL) {
        userActivity.webpageURL = testURL;
    }
    testUserInfo[UIApplicationLaunchOptionsUserActivityDictionaryKey] = @{@"UIApplicationLaunchOptionsUserActivityKey": userActivity};

    NSNotification *testNotification = [[NSNotification alloc] initWithName:@"testNotification" object:nil userInfo:testUserInfo.mutableCopy];
    
    [backendController processDidFinishLaunching:testNotification];
    
    XCTAssertNil(instance.stateMachine.launchInfo.sourceApplication);
    XCTAssertNil(instance.stateMachine.launchInfo.annotation);
    XCTAssertEqual(instance.stateMachine.launchInfo.url, testURL);
}

- (void)testRetiredBackendControllerDoesNotPublishALaunchSessionOntoTheLiveStateMachine {
    MParticle *instance = [MParticle sharedInstance];
    MPBackendController_PRIVATE *retired = [[MPBackendController_PRIVATE alloc] initWithDelegate:(id<MPBackendControllerDelegate>)self];
    XCTAssertNotEqual(instance.backendController, retired, @"Test needs a controller the SDK is not using");

    instance.stateMachine.installationType = MPInstallationTypeKnownInstall;
    instance.stateMachine.automaticSessionTracking = YES;
    instance.stateMachine.currentSession = nil;

    [retired processDidFinishLaunching:nil];
    dispatch_sync([MParticle messageQueue], ^{});

    XCTAssertNotNil(retired.session, @"A retired controller still tracks the session it began");
    XCTAssertNil(instance.stateMachine.currentSession, @"A retired backend controller published its session onto the live state machine");
    XCTAssertNil(instance.currentSession, @"The SDK reported a session owned by a retired backend controller");
}

- (void)testRetiredBackendControllerDoesNotPublishAStartUpSessionOntoTheLiveStateMachine {
    MParticle *instance = [MParticle sharedInstance];
    MPBackendController_PRIVATE *retired = [[MPBackendController_PRIVATE alloc] initWithDelegate:(id<MPBackendControllerDelegate>)self];
    XCTAssertNotEqual(instance.backendController, retired, @"Test needs a controller the SDK is not using");
    instance.stateMachine.currentSession = nil;

    // The call -startWithKey:'s deferred body makes, so a fix covering only the launch path fails here.
    dispatch_sync([MParticle messageQueue], ^{
        [retired beginSessionWithIsManual:YES date:[NSDate date]];
    });

    XCTAssertNotNil(retired.session, @"A retired controller still tracks the session it began");
    XCTAssertNil(instance.stateMachine.currentSession, @"A retired backend controller published its session onto the live state machine");
}

#pragma mark - Background Time Check Loop Tests

- (void)testExpirationHandlerCancelsBackgroundTimeCheckLoop {
    // Verify that the expiration handler cancels the background check loop
    // so that backgroundTimeRemaining is not called after the OS begins suspension.
    
    // 1. Set up a mock UIApplication that tracks backgroundTimeRemaining calls
    __block NSInteger backgroundTimeRemainingCallCount = 0;
    __block void (^capturedExpirationHandler)(void) = nil;
    
    id mockApplication = OCMClassMock([UIApplication class]);
    OCMStub([mockApplication applicationState]).andReturn(UIApplicationStateBackground);
    OCMStub([mockApplication backgroundTimeRemaining]).andDo(^(NSInvocation *invocation) {
        backgroundTimeRemainingCallCount++;
        NSTimeInterval remaining = 25.0;
        [invocation setReturnValue:&remaining];
    });
    OCMStub([mockApplication beginBackgroundTaskWithExpirationHandler:([OCMArg checkWithBlock:^BOOL(id obj) {
        capturedExpirationHandler = [obj copy];
        return YES;
    }])]).andReturn((UIBackgroundTaskIdentifier)42);
    OCMStub([mockApplication endBackgroundTask:(UIBackgroundTaskIdentifier)42]);
    
    [MPApplication_PRIVATE setMockApplication:mockApplication];
    
    // 2. Start the background task on the main queue (captures the expiration handler)
    //    beginBackgroundTask dispatches to main, so we use an expectation to wait for it
    XCTestExpectation *taskStarted = [self expectationWithDescription:@"Background task started"];
    [self.backendController beginBackgroundTask];
    // Give the main queue time to process the dispatched block
    dispatch_async(dispatch_get_main_queue(), ^{
        [taskStarted fulfill];
    });
    [self waitForExpectations:@[taskStarted] timeout:2.0];
    
    XCTAssertNotNil(capturedExpirationHandler, @"Expiration handler should have been captured");
    
    // 3. Start the background time check loop on the message queue
    dispatch_async(messageQueue, ^{
        [self.backendController beginBackgroundTimeCheckLoop];
    });
    
    // Let the loop run a few iterations.
    // Use NSRunLoop instead of sleep so the main queue stays alive
    // (the loop calls dispatch_sync to the main queue to check app state)
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3.0]];
    NSInteger callsBeforeExpiration = backgroundTimeRemainingCallCount;
    XCTAssertGreaterThan(callsBeforeExpiration, 0, @"Loop should have called backgroundTimeRemaining at least once");
    
    // 4. Simulate the OS firing the expiration handler
    capturedExpirationHandler();
    // Let the main queue process the cancelBackgroundTimeCheckLoop and endBackgroundTask dispatches
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    
    // 5. Record calls right after expiration and wait to see if any new calls arrive
    NSInteger callsAtExpiration = backgroundTimeRemainingCallCount;
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3.0]];
    NSInteger callsAfterExpiration = backgroundTimeRemainingCallCount;
    
    // 6. Assert: no new backgroundTimeRemaining calls after expiration
    XCTAssertEqual(callsAfterExpiration, callsAtExpiration,
                   @"backgroundTimeRemaining should not be called after expiration handler fires. "
                   "Calls at expiration: %ld, calls after waiting: %ld",
                   (long)callsAtExpiration, (long)callsAfterExpiration);
    
    // 7. Verify the loop's operation queue is empty (loop exited)
    XCTAssertEqual(self.backendController.backgroundCheckQueue.operationCount, 0,
                   @"Background check queue should have no running operations after expiration");
    
    // Clean up
    [self.backendController cancelBackgroundTimeCheckLoop];
    [MPApplication_PRIVATE setMockApplication:nil];
}

- (void)testBackgroundTimeCheckLoopStoresTimeRemainingInLocalVariable {
    // Verify that backgroundTimeRemaining is called only once per loop iteration
    // (not twice as in the original code that called it again for logging).
    
    __block NSInteger backgroundTimeRemainingCallCount = 0;
    __block NSTimeInterval simulatedTime = 15.0;
    
    id mockApplication = OCMClassMock([UIApplication class]);
    
    // First call returns background, subsequent calls return foreground to exit loop after one iteration
    __block NSInteger stateCallCount = 0;
    OCMStub([mockApplication applicationState]).andDo(^(NSInvocation *invocation) {
        UIApplicationState state = (stateCallCount == 0)
            ? UIApplicationStateBackground
            : UIApplicationStateActive;
        stateCallCount++;
        [invocation setReturnValue:&state];
    });
    
    OCMStub([mockApplication backgroundTimeRemaining]).andDo(^(NSInvocation *invocation) {
        backgroundTimeRemainingCallCount++;
        [invocation setReturnValue:&simulatedTime];
    });
    OCMStub([mockApplication beginBackgroundTaskWithExpirationHandler:OCMOCK_ANY]).andReturn((UIBackgroundTaskIdentifier)42);
    OCMStub([mockApplication endBackgroundTask:(UIBackgroundTaskIdentifier)42]);
    
    [MPApplication_PRIVATE setMockApplication:mockApplication];
    
    dispatch_async(messageQueue, ^{
        [self.backendController beginBackgroundTimeCheckLoop];
    });
    
    // Wait for the loop to run one iteration and exit (it exits because applicationState returns active on second call)
    // Use NSRunLoop so the main queue stays alive for the loop's dispatch_sync calls
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3.0]];
    
    // Should be called exactly once per iteration (not twice like the old code)
    XCTAssertEqual(backgroundTimeRemainingCallCount, 1,
                   @"backgroundTimeRemaining should be called exactly once per loop iteration, got %ld",
                   (long)backgroundTimeRemainingCallCount);
    
    [self.backendController cancelBackgroundTimeCheckLoop];
    [MPApplication_PRIVATE setMockApplication:nil];
}

- (void)testForegroundHandlerStopsBackgroundTimeRemainingCalls {
    // Verify that when the app returns to foreground (simulated via
    // cancelBackgroundTimeCheckLoop + endBackgroundTask, the same
    // sequence as handleApplicationWillEnterForeground), the loop
    // stops calling backgroundTimeRemaining. This is the scenario
    // where the TOCTOU race was observed (2ms window in production).
    
    __block NSInteger backgroundTimeRemainingCallCount = 0;
    
    id mockApplication = OCMClassMock([UIApplication class]);
    OCMStub([mockApplication applicationState]).andReturn(UIApplicationStateBackground);
    OCMStub([mockApplication backgroundTimeRemaining]).andDo(^(NSInvocation *invocation) {
        backgroundTimeRemainingCallCount++;
        NSTimeInterval remaining = 25.0;
        [invocation setReturnValue:&remaining];
    });
    OCMStub([mockApplication beginBackgroundTaskWithExpirationHandler:OCMOCK_ANY]).andReturn((UIBackgroundTaskIdentifier)42);
    OCMStub([mockApplication endBackgroundTask:(UIBackgroundTaskIdentifier)42]);
    
    [MPApplication_PRIVATE setMockApplication:mockApplication];
    
    // Start the background task
    XCTestExpectation *taskStarted = [self expectationWithDescription:@"Background task started"];
    [self.backendController beginBackgroundTask];
    dispatch_async(dispatch_get_main_queue(), ^{
        [taskStarted fulfill];
    });
    [self waitForExpectations:@[taskStarted] timeout:2.0];
    
    // Start the background time check loop
    dispatch_async(messageQueue, ^{
        [self.backendController beginBackgroundTimeCheckLoop];
    });
    
    // Let the loop run a few iterations
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3.0]];
    NSInteger callsBeforeForeground = backgroundTimeRemainingCallCount;
    XCTAssertGreaterThan(callsBeforeForeground, 0, @"Loop should have called backgroundTimeRemaining at least once");
    
    // Simulate the foreground handler (same sequence as handleApplicationWillEnterForeground)
    [self.backendController cancelBackgroundTimeCheckLoop];
    [self.backendController endBackgroundTask];
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    
    // Record calls and wait to confirm no new calls arrive
    NSInteger callsAtForeground = backgroundTimeRemainingCallCount;
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3.0]];
    NSInteger callsAfterForeground = backgroundTimeRemainingCallCount;
    
    XCTAssertEqual(callsAfterForeground, callsAtForeground,
                   @"backgroundTimeRemaining should not be called after foreground handler. "
                   "Calls at foreground: %ld, calls after waiting: %ld",
                   (long)callsAtForeground, (long)callsAfterForeground);
    
    XCTAssertEqual(self.backendController.backgroundCheckQueue.operationCount, 0,
                   @"Background check queue should have no running operations after foreground");
    
    [self.backendController cancelBackgroundTimeCheckLoop];
    [MPApplication_PRIVATE setMockApplication:nil];
}

- (void)testBackgroundTimeRemainingIsAccessedOnMainThread {
    __block BOOL allAccessesOnMainThread = YES;

    id mockApplication = OCMClassMock([UIApplication class]);

    __block NSInteger stateCallCount = 0;
    OCMStub([mockApplication applicationState]).andDo(^(NSInvocation *invocation) {
        UIApplicationState state = (stateCallCount < 3)
            ? UIApplicationStateBackground
            : UIApplicationStateActive;
        stateCallCount++;
        [invocation setReturnValue:&state];
    });

    OCMStub([mockApplication backgroundTimeRemaining]).andDo(^(NSInvocation *invocation) {
        if (![NSThread isMainThread]) {
            allAccessesOnMainThread = NO;
        }
        NSTimeInterval remaining = 25.0;
        [invocation setReturnValue:&remaining];
    });
    OCMStub([mockApplication beginBackgroundTaskWithExpirationHandler:OCMOCK_ANY]).andReturn((UIBackgroundTaskIdentifier)42);
    OCMStub([mockApplication endBackgroundTask:(UIBackgroundTaskIdentifier)42]);

    [MPApplication_PRIVATE setMockApplication:mockApplication];

    dispatch_async(messageQueue, ^{
        [self.backendController beginBackgroundTimeCheckLoop];
    });

    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:5.0]];

    XCTAssertTrue(allAccessesOnMainThread,
                  @"backgroundTimeRemaining must be accessed on the main thread "
                  "to prevent XPC race conditions during app suspension");

    [self.backendController cancelBackgroundTimeCheckLoop];
    [MPApplication_PRIVATE setMockApplication:nil];
}

- (void)testEndSessionIfTimedOutDispatchesToMessageQueue {
    // Verify that endSessionIfTimedOut called from a non-message-queue thread
    // does not mutate session properties directly on that thread, but instead
    // dispatches the work to the message queue.
    
    // 1. Set up a session and make it eligible for timeout
    dispatch_sync(messageQueue, ^{
        [self.backendController beginSessionWithIsManual:NO date:[NSDate date]];
    });
    XCTAssertNotNil(self.backendController.session, @"Session should exist");
    
    NSTimeInterval pastTime = [[NSDate date] timeIntervalSince1970] - 200;
    dispatch_sync(messageQueue, ^{
        self.backendController.sessionTimeout = 30;
        self.backendController.timeOfLastEventInBackground = pastTime;
        self.backendController.timeAppWentToBackgroundInCurrentSession = pastTime;
    });
    
    // 2. Capture the session's endTime before the call
    __block NSTimeInterval endTimeBefore;
    dispatch_sync(messageQueue, ^{
        endTimeBefore = self.backendController.session.endTime;
    });
    
    // 3. Call endSessionIfTimedOut from a background thread (not the message queue)
    XCTestExpectation *bgCallDone = [self expectationWithDescription:@"Background call completed"];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [self.backendController endSessionIfTimedOut];
        [bgCallDone fulfill];
    });
    [self waitForExpectations:@[bgCallDone] timeout:2.0];
    
    // 4. Wait for the message queue to drain and process the dispatched block
    XCTestExpectation *mqDrained = [self expectationWithDescription:@"Message queue drained"];
    dispatch_async(messageQueue, ^{
        [mqDrained fulfill];
    });
    [self waitForExpectations:@[mqDrained] timeout:5.0];
    
    // 5. Verify the session was ended (set to nil by processOpenSessionsEndingCurrent:YES)
    __block MPSession *sessionAfter;
    dispatch_sync(messageQueue, ^{
        sessionAfter = self.backendController.session;
    });
    XCTAssertNil(sessionAfter, @"Session should be nil after endSessionIfTimedOut processes on the message queue");
}

- (void)testEndSessionIfTimedOutDoesNothingWhenAutomaticSessionTrackingDisabled {
    // Verify endSessionIfTimedOut is a no-op when automaticSessionTracking is disabled.
    
    dispatch_sync(messageQueue, ^{
        [self.backendController beginSessionWithIsManual:NO date:[NSDate date]];
    });
    XCTAssertNotNil(self.backendController.session, @"Session should exist");
    
    NSTimeInterval pastTime = [[NSDate date] timeIntervalSince1970] - 200;
    dispatch_sync(messageQueue, ^{
        self.backendController.sessionTimeout = 30;
        self.backendController.timeOfLastEventInBackground = pastTime;
        self.backendController.timeAppWentToBackgroundInCurrentSession = pastTime;
    });
    
    // Disable automatic session tracking without calling startWithOptions (which
    // would recreate backendController and add unrelated async work).
    [[MParticle sharedInstance] setValue:@NO forKey:@"automaticSessionTracking"];
    
    __block NSString *sessionUUIDBefore;
    __block NSTimeInterval endTimeBefore;
    __block NSTimeInterval lastEventBefore;
    dispatch_sync(messageQueue, ^{
        sessionUUIDBefore = self.backendController.session.uuid;
        endTimeBefore = self.backendController.session.endTime;
        lastEventBefore = self.backendController.timeOfLastEventInBackground;
    });
    
    XCTestExpectation *bgCallDone = [self expectationWithDescription:@"Background call completed"];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [self.backendController endSessionIfTimedOut];
        [bgCallDone fulfill];
    });
    [self waitForExpectations:@[bgCallDone] timeout:2.0];
    
    // Drain queue to ensure there is no delayed mutation.
    XCTestExpectation *mqDrained = [self expectationWithDescription:@"Message queue drained"];
    dispatch_async(messageQueue, ^{
        [mqDrained fulfill];
    });
    [self waitForExpectations:@[mqDrained] timeout:5.0];
    
    __block MPSession *sessionAfter;
    __block NSTimeInterval endTimeAfter;
    __block NSTimeInterval lastEventAfter;
    dispatch_sync(messageQueue, ^{
        sessionAfter = self.backendController.session;
        endTimeAfter = self.backendController.session.endTime;
        lastEventAfter = self.backendController.timeOfLastEventInBackground;
    });
    
    XCTAssertNotNil(sessionAfter, @"Session should not be ended when automaticSessionTracking is disabled");
    XCTAssertEqualObjects(sessionAfter.uuid, sessionUUIDBefore, @"Session identity should be unchanged");
    XCTAssertEqualWithAccuracy(endTimeAfter, endTimeBefore, DBL_EPSILON, @"Session endTime should be unchanged");
    XCTAssertEqualWithAccuracy(lastEventAfter, lastEventBefore, DBL_EPSILON, @"Background last-event time should be unchanged");
}

- (void)testConcurrentEndSessionIfTimedOutDoesNotCrash {
    // Verify that calling endSessionIfTimedOut simultaneously from a background
    // thread and the message queue does not crash.
    
    // 1. Set up a session eligible for timeout
    dispatch_sync(messageQueue, ^{
        [self.backendController beginSessionWithIsManual:NO date:[NSDate date]];
    });
    XCTAssertNotNil(self.backendController.session, @"Session should exist");
    
    NSTimeInterval pastTime = [[NSDate date] timeIntervalSince1970] - 200;
    dispatch_sync(messageQueue, ^{
        self.backendController.sessionTimeout = 30;
        self.backendController.timeOfLastEventInBackground = pastTime;
        self.backendController.timeAppWentToBackgroundInCurrentSession = pastTime;
    });
    
    // 2. Call from both a background thread and the message queue simultaneously
    XCTestExpectation *bgDone = [self expectationWithDescription:@"Background thread done"];
    XCTestExpectation *mqDone = [self expectationWithDescription:@"Message queue done"];
    
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        [self.backendController endSessionIfTimedOut];
        [bgDone fulfill];
    });
    
    dispatch_async(messageQueue, ^{
        [self.backendController endSessionIfTimedOut];
        [mqDone fulfill];
    });
    
    [self waitForExpectations:@[bgDone, mqDone] timeout:5.0];
    
    // 3. Wait for the message queue to fully drain
    XCTestExpectation *drained = [self expectationWithDescription:@"Queue drained"];
    dispatch_async(messageQueue, ^{
        [drained fulfill];
    });
    [self waitForExpectations:@[drained] timeout:5.0];
    
    // 4. Verify session ended exactly once (session is nil, no crash)
    __block MPSession *sessionAfter;
    dispatch_sync(messageQueue, ^{
        sessionAfter = self.backendController.session;
    });
    XCTAssertNil(sessionAfter, @"Session should be nil after concurrent endSessionIfTimedOut calls");
}

- (void)testLogScreenAndLogEventPersistWhileConfigRequestIsBlocked {
    [MPUserDefaultsConnector.userDefaults deleteConfiguration];
    MPBlockingConfigConnector *connector = [[MPBlockingConfigConnector alloc] init];
    connector.gate = dispatch_semaphore_create(0);
    connector.returned = dispatch_semaphore_create(0);
    MPBlockingConfigConnectorFactory *factory = [[MPBlockingConfigConnectorFactory alloc] init];
    factory.connector = connector;
    MPNetworkCommunication_PRIVATE.connectorFactory = factory;

    __block BOOL requestStarted = NO;
    dispatch_queue_t teardownQueue = messageQueue;
    [self addTeardownBlock:^{
        dispatch_semaphore_signal(connector.gate);
        if (requestStarted) {
            dispatch_semaphore_wait(connector.returned, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
            XCTestExpectation *drained = [[XCTestExpectation alloc] initWithDescription:@"message queue drained"];
            dispatch_async(teardownQueue, ^{
                [drained fulfill];
            });
            [XCTWaiter waitForExpectations:@[drained] timeout:2.0];
        }
        MPNetworkCommunication_PRIVATE.connectorFactory = nil;
        [MPUserDefaultsConnector.userDefaults deleteConfiguration];
    }];

    XCTestExpectation *configStarted = [self expectationWithDescription:@"config request started"];
    connector.onStarted = ^{
        [configStarted fulfill];
    };

    XCTestExpectation *configFinished = [self expectationWithDescription:@"config request finished"];
    __block BOOL configCompleted = NO;
    dispatch_async(messageQueue, ^{
        [self.backendController beginSession];
        self.session = self.backendController.session;
        [self.backendController.uploadCoordinator requestConfig:^(BOOL success) {
            configCompleted = YES;
            XCTAssertTrue(success);
            [configFinished fulfill];
        }];
    });
    [self waitForExpectations:@[configStarted] timeout:5.0];
    requestStarted = YES;

    // Queue a second config fetch while the first is blocked; it must coalesce rather than block.
    dispatch_async(messageQueue, ^{
        [self.backendController.uploadCoordinator requestConfig:nil];
    });

    [[MParticle sharedInstance] logScreen:@"Home" eventInfo:nil];
    MPEvent *event = [[MPEvent alloc] initWithName:@"Tap" type:MPEventTypeOther];
    [[MParticle sharedInstance] logEvent:event];

    __block NSArray<NSString *> *savedTypes = nil;
    __block BOOL completedWhileBlocked = NO;
    XCTestExpectation *queueProbed = [[XCTestExpectation alloc] initWithDescription:@"message queue remained responsive"];
    dispatch_async(messageQueue, ^{
        savedTypes = [self messageTypesSavedInSession:self.session];
        completedWhileBlocked = configCompleted;
        [queueProbed fulfill];
    });
    XCTWaiterResult probeResult = [XCTWaiter waitForExpectations:@[queueProbed] timeout:2.0];
    XCTAssertEqual(probeResult, XCTWaiterResultCompleted);

    XCTAssertFalse(completedWhileBlocked);
    XCTAssertTrue([savedTypes containsObject:kMPMessageTypeStringScreenView]);
    XCTAssertTrue([savedTypes containsObject:kMPMessageTypeStringEvent]);
    @synchronized (connector) {
        XCTAssertEqual(connector.getRequestCount, 1);
    }

    dispatch_semaphore_signal(connector.gate);
    [self waitForExpectations:@[configFinished] timeout:5.0];
    XCTAssertNotNil([MPUserDefaultsConnector.userDefaults getConfiguration]);
}

- (void)testDeferredKitConfigurationSetAfterStartupIdentifyFailureStillConfiguresKits {
    MParticle *instance = [MParticle sharedInstance];
    id<MPUserDefaultsConnectorProtocol> connector =
        (id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init];
    MPKitContainer_PRIVATE *kitContainer = instance.kitContainer_PRIVATE;
    id previousKitContainer = [instance valueForKey:@"kitContainer"];
    [instance setValue:kitContainer forKey:@"kitContainer"];
    id mockKitContainer = OCMPartialMock(kitContainer);
    XCTestExpectation *configured = [self expectationWithDescription:@"deferred kits configured"];
    __block NSArray<NSDictionary *> *receivedConfigs = nil;
    OCMStub([mockKitContainer configureKits:OCMOCK_ANY preparedConfigurations:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained NSArray<NSDictionary *> *configs = nil;
        [invocation getArgument:&configs atIndex:2];
        receivedConfigs = [configs copy];
        [configured fulfill];
    });
    [self addTeardownBlock:^{
        [mockKitContainer stopMocking];
        [instance setValue:previousKitContainer forKey:@"kitContainer"];
        [instance setValue:nil forKey:@"deferredKitConfiguration_PRIVATE"];
        [instance setValue:@NO forKey:@"startupIdentifyCompleted"];
    }];

    [instance setValue:nil forKey:@"deferredKitConfiguration_PRIVATE"];
    MParticleOptions *options = [MParticleOptions optionsWithKey:@"k" secret:@"s"];
    NSError *identifyError = [NSError errorWithDomain:@"MPBackendControllerTests" code:-1009 userInfo:nil];
    SEL callbackSelector = NSSelectorFromString(@"identifyNoDispatchCallback:error:options:");
    NSMethodSignature *signature = [instance methodSignatureForSelector:callbackSelector];
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.target = instance;
    invocation.selector = callbackSelector;
    id nilResult = nil;
    [invocation setArgument:&nilResult atIndex:2];
    [invocation setArgument:&identifyError atIndex:3];
    [invocation setArgument:&options atIndex:4];
    [invocation invoke];

    NSArray<NSDictionary *> *deferredKits = @[@{@"id": @42, @"as": @{}}];
    [connector setDeferredKitConfiguration:deferredKits];

    [self waitForExpectations:@[configured] timeout:5.0];
    XCTAssertEqualObjects(receivedConfigs, deferredKits);
    XCTAssertNil([instance valueForKey:@"deferredKitConfiguration_PRIVATE"]);
}

@end
