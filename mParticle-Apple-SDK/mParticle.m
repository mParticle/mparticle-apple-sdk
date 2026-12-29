#import "mParticle.h"
#import "MPBackendController.h"
#import "MPILogger.h"
#import "MParticleUserNotification.h"
#import "MPForwardRecord.h"
#import "MPIConstants.h"
#import "MPKitFilter.h"
#import "MPNetworkPerformance.h"
#import "MPIdentityApi.h"
#import "MPDataPlanFilter.h"
#import "Kits/MPKitContainer+MParticlePrivate.h"
#import "MParticleSession+MParticlePrivate.h"
#import "MParticleOptions+MParticlePrivate.h"
#import "SettingsProvider.h"
#import "Executor.h"
#import "MPConvertJS.h"
#import "MPAutoScreenTracker.h"
#import "MPUserDefaultsConnector.h"
#import "MPPersistenceUtilities.h"
#import "MPRokt+MParticlePrivate.h"
#import "Persistence/MPPersistenceUploadSettingsCodec.h"

@import mParticle_Apple_SDK_Swift;

static MParticle *_sharedInstance = nil;
static dispatch_once_t predicate;

static MPWrapperSdk _wrapperSdk = MPWrapperSdkNone;
static NSString *_wrapperSdkVersion = nil;

static NSString *const kMParticleFirstRun = @"firstrun";
static NSString *const kMPMethodName = @"$MethodName";
static NSString *const kMPStateKey = @"state";

@interface MPIdentityApi ()
- (void)identifyNoDispatch:(MPIdentityApiRequest *)identifyRequest completion:(nullable MPIdentityApiResultCallback)completion;
@end

@interface MPKitContainer_PRIVATE ()
- (BOOL)kitsInitialized;
@end

@interface MPStateMachine_PRIVATE (MPEarlyPlacementBridge)
- (BOOL)mp_hasActivePlacementWindow;
- (BOOL)mp_shouldDeferEarlyPlacements;
@end

static BOOL MPBridgeHasValidCallerScreenViewId(NSString * _Nullable callerScreenViewId) {
    if (callerScreenViewId == nil || callerScreenViewId.length > 4096) {
        return NO;
    }
    return [callerScreenViewId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length > 0;
}

static BOOL MPBridgeShouldDeferForAutoLogPageView(id<MPStateMachineProtocol> stateMachine) {
    if (stateMachine == nil) {
        return NO;
    }
    if ([(id)stateMachine respondsToSelector:@selector(mp_shouldDeferEarlyPlacements)]) {
        return [(MPStateMachine_PRIVATE *)stateMachine mp_shouldDeferEarlyPlacements];
    }
    return stateMachine.enableAutoLogPageView;
}

@interface MPForwardRecord ()
@property (nonatomic, strong, readonly) MPForwardRecordPRIVATE *implementation;
@end

@interface MPPersistenceUploadSettingsProvider : NSObject <MPUploadSettingsProviding>
- (instancetype)initWithStateMachine:(id<MPStateMachineProtocol>)stateMachine
                      networkOptions:(nullable MPNetworkOptions *)networkOptions;
@property (nonatomic, strong) id<MPStateMachineProtocol> stateMachine;
@property (nonatomic, strong, nullable) MPNetworkOptions *networkOptions;
@end

@implementation MPPersistenceUploadSettingsProvider

- (instancetype)initWithStateMachine:(id<MPStateMachineProtocol>)stateMachine
                      networkOptions:(MPNetworkOptions *)networkOptions {
    self = [super init];
    if (self) {
        _stateMachine = stateMachine;
        _networkOptions = networkOptions;
    }
    return self;
}

- (NSObject *)currentUploadSettings {
    return [MPUploadSettings currentUploadSettingsWithStateMachine:self.stateMachine
                                                    networkOptions:self.networkOptions];
}

@end

@interface MParticle() <MPBackendControllerDelegate
#if TARGET_OS_IOS == 1
, WKScriptMessageHandler
#endif
> {
    BOOL sdkInitialized;
    NSObject *_persistenceLock;
}

@property (nonatomic, strong) MPPersistenceStorePRIVATE *persistenceStore;
@property (nonatomic, strong) MPPersistenceAdapter *persistenceAdapter;
@property (nonatomic, strong) MPDataPlanFilter *dataPlanFilter;
@property (nonatomic, strong) id<MPStateMachineProtocol> stateMachine;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
@property (nonatomic, strong) id kitContainer;
@property (nonatomic, strong) id<MPAppNotificationHandlerProtocol, OpenURLHandlerProtocol> appNotificationHandler;
@property (nonatomic, strong) SceneDelegateHandler *sceneDelegateHandler;
@property (nonatomic, strong, nonnull) id<MPBackendControllerProtocol> backendController;
@property (nonatomic, strong, nonnull) MParticleOptions *options;
@property (nonatomic, strong, nullable) MPKitActivity *kitActivity;
@property (nonatomic, strong, nullable) NSArray<NSDictionary *> *deferredKitConfiguration_PRIVATE;
@property (atomic) BOOL startupIdentifyCompleted;
@property (nonatomic) BOOL initialized;
@property (nonatomic, strong, nonnull) NSMutableArray *kitsInitializedBlocks;
@property (nonatomic, readwrite, nullable) MPNetworkOptions *networkOptions;
@property (nonatomic, strong) MParticleWebViewPRIVATE *webView;
@property (nonatomic, strong) NSMapTable<id, NSArray<NSString *> *> *webviewBridgeHostsByWebView;
@property (nonatomic, strong, nullable) NSString *dataPlanId;
@property (nonatomic, strong, nullable) NSNumber *dataPlanVersion;
@property (nonatomic, readwrite) MPDataPlanOptions *dataPlanOptions;
@property (nonatomic, readwrite) NSArray<NSNumber *> *disabledKits;

@property (nonatomic, strong) id<SettingsProviderProtocol> settingsProvider;
@property (nonatomic, strong, nonnull) id<MPNotificationControllerProtocol> notificationController;
@property (nonatomic, strong, nonnull) id<AppEnvironmentProviderProtocol> appEnvironmentProvider;
@property (atomic) BOOL isRetiring;
@end

@implementation MPDataPlanOptions
@end

static id<MPExtensionKitProtocol> MPActiveKitRegister(NSNumber *integrationId) {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@", integrationId];
    return [[[[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistry] filteredArrayUsingPredicate:predicate] firstObject];
}

#pragma mark - MParticle
@implementation MParticle

@synthesize identity = _identity;
@synthesize rokt = _rokt;
@synthesize optOut = _optOut;
@synthesize stateMachine = _stateMachine;
@synthesize kitContainer_PRIVATE = _kitContainer_PRIVATE;
@synthesize kitContainer = _kitContainer;
@synthesize appNotificationHandler = _appNotificationHandler;
@synthesize settingsProvider = _settingsProvider;
static id<ExecutorProtocol> executor;
MPLog* logger;
@synthesize sceneDelegateHandler = _sceneDelegateHandler;

- (MPLog*)getLogger {
    return logger;
}

+ (dispatch_queue_t)messageQueue {
    return executor.messageQueue;
}

+ (BOOL)isMessageQueue {
    return executor.isMessageQueue;
}

+ (void)executeOnMessage:(void(^)(void))block {
    [executor executeOnMessage: block];
}

+ (void)executeOnMessageSync:(void(^)(void))block {
    [executor executeOnMessageSync: block];
}

+ (void)executeOnMain:(void(^)(void))block {
    [executor executeOnMain: block];
}

+ (void)executeOnMainSync:(void(^)(void))block {
    [executor executeOnMainSync: block];
}

- (instancetype)init {
    self = [super init];
    if (!self) {
        return nil;
    }

    executor = (id<ExecutorProtocol>)[[MPExecutorPRIVATE alloc] init];
    _persistenceLock = [[NSObject alloc] init];
    sdkInitialized = NO;
    _initialized = NO;
    _identity = [[MPIdentityApi alloc] init];
    _settingsProvider = (id<SettingsProviderProtocol>)[[MPSettingsProviderPRIVATE alloc] initWithBundle:NSBundle.mainBundle
                                                                                          resourceName:kMPConfigPlist];
    _kitActivity = [[MPKitActivity alloc] initWithIsKitActive:^BOOL(NSNumber *integrationId) {
        return MPActiveKitRegister(integrationId) != nil;
    } kitInstance:^id(NSNumber *integrationId) {
        id<MPKitProtocol> wrapperInstance = MPActiveKitRegister(integrationId).wrapperInstance;
        return [wrapperInstance respondsToSelector:@selector(providerKitInstance)] ? [wrapperInstance providerKitInstance] : nil;
    }];
    _kitsInitializedBlocks = [NSMutableArray array];
    _collectUserAgent = YES;
    _collectSearchAdsAttribution = NO;
    _trackNotifications = YES;
    _automaticSessionTracking = YES;
    _appNotificationHandler = [[MPAppNotificationHandler alloc] initWithHost:(id<MPAppNotificationHost>)[[MPUserDefaultsConnector alloc] init]];
    _stateMachine = [[MPStateMachine_PRIVATE alloc] initWithUserDefaults:MPUserDefaultsConnector.userDefaults
                                                               connector:(id<MPUserDefaultsConnectorProtocol>)[[MPUserDefaultsConnector alloc] init]
                                                            messageQueue:executor.messageQueue
                                                              sdkVersion:kMParticleSDKVersion
                                                        deploymentTarget:__IPHONE_OS_VERSION_MIN_REQUIRED
                                                                buildSDK:__IPHONE_OS_VERSION_MAX_ALLOWED];
    _appEnvironmentProvider = [[AppEnvironmentProvider alloc] init];
    _notificationController = [[MPNotificationController_PRIVATE alloc] initWithUserDefaults:^{
        return MPUserDefaultsConnector.userDefaults;
    } messageQueue:^{
        return [MParticle messageQueue];
    } modifyDeviceID:^(NSString *deviceIdType, NSString *value, NSString *oldValue) {
        MPBackendController_PRIVATE *backendController = (MPBackendController_PRIVATE *)[MParticle sharedInstance].backendController;
        [backendController.networkCommunication modifyDeviceID:deviceIdType value:value oldValue:oldValue];
    }];
    logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue: _stateMachine.logLevel]];
    _sceneDelegateHandler = [[SceneDelegateHandler alloc] initWithAppNotificationHandler:_appNotificationHandler];
    _sceneDelegateHandler.logger = logger;

    _webView = [[MParticleWebViewPRIVATE alloc] initWithMessageQueue:executor.messageQueue logger:logger sdkVersion:kMParticleSDKVersion];
    return self;
}

- (void)initializePersistence {
    @synchronized (_persistenceLock) {
        if (_persistenceStore || _persistenceAdapter) {
            return;
        }
        MPPersistenceFileSystemPRIVATE *fileSystem =
            [[MPPersistenceFileSystemPRIVATE alloc] initWithLogger:logger];
        [fileSystem migrateLegacyDatabaseDirectoryIfNeeded];
        [fileSystem removeLegacySessionNumberFileIfNeeded];
        MPPersistenceUploadSettingsCodec *codec = [[MPPersistenceUploadSettingsCodec alloc] init];
        MPDatabaseMigratorPRIVATE *migrator =
            [[MPDatabaseMigratorPRIVATE alloc] initWithDatabaseVersions:MPPersistenceSchemaPRIVATE.databaseVersions
                                                             fileSystem:fileSystem
                                                                 logger:logger
                                                 uploadSettingsProvider:[[MPPersistenceUploadSettingsProvider alloc] initWithStateMachine:_stateMachine
                                                                                                                       networkOptions:_networkOptions]
                                                   uploadSettingsCodec:codec];
        NSNumber *version = migrator.versionNeedingMigration;
        BOOL needsDeferredMigration = NO;
        if (version != nil) {
            needsDeferredMigration = ![migrator migrateFromVersion:version];
        }
        _persistenceStore = [[MPPersistenceStorePRIVATE alloc] initWithFileSystem:fileSystem
                                                                           logger:logger
                                                              uploadSettingsCodec:codec
                                                                         migrator:needsDeferredMigration ? migrator : nil];
        _persistenceAdapter = [[MPPersistenceAdapter alloc] initWithStore:_persistenceStore];
    }
}

- (MPPersistenceStorePRIVATE *)persistenceStore {
    [self initializePersistence];
    return _persistenceStore;
}

- (MPPersistenceAdapter *)persistenceAdapter {
    [self initializePersistence];
    return _persistenceAdapter;
}

- (void)setExecutor: (id<ExecutorProtocol>)newExecutor {
    executor = newExecutor;
}

- (void)setKitContainer_PRIVATE:(MPKitContainer_PRIVATE*) kitContainer_PRIVATE {
    _kitContainer_PRIVATE = kitContainer_PRIVATE;
    _kitContainer = kitContainer_PRIVATE;
}

#pragma mark MPBackendControllerDelegate methods
- (void)sessionDidBegin:(MPSession *)session {
    MParticleSession *mparticleSession = [[MParticleSession alloc] initWithUUID:session.uuid];
    [executor executeOnMain: ^{
        [self.kitContainer forwardSDKCall:@selector(beginSession)
                                    event:nil
                               parameters:nil
                              messageType:MPMessageTypeSessionStart
                                 userInfo:nil
        ];
        [self postSessionNotification:mParticleSessionDidBeginNotification forSession:mparticleSession];
    }];
}

- (void)sessionDidEnd:(MPSession *)session {
    MParticleSession *mparticleSession = [[MParticleSession alloc] initWithUUID:session.uuid];
    [executor executeOnMain: ^{
        [self.kitContainer forwardSDKCall:@selector(endSession)
                                    event:nil
                               parameters:nil
                              messageType:MPMessageTypeSessionEnd
                                 userInfo:nil
        ];
        [self postSessionNotification:mParticleSessionDidEndNotification forSession:mparticleSession];
    }];
}

- (void)postSessionNotification:(NSString *)name forSession:(MParticleSession *)session {
    NSMutableDictionary *userInfo = [NSMutableDictionary dictionary];
    userInfo[mParticleSessionId] = session.sessionID;
    userInfo[mParticleSessionUUID] = session.UUID;
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:self userInfo:userInfo];
}

#pragma mark MPBackendControllerDelegate methods
- (void)forwardLogInstall {
    [executor executeOnMain: ^{
        [self.kitContainer forwardSDKCall:_cmd
                                    event:nil
                               parameters:nil
                              messageType:MPMessageTypeUnknown
                                 userInfo:nil
        ];
    }];
}

- (void)forwardLogUpdate {
    [executor executeOnMain: ^{
        [self.kitContainer forwardSDKCall:_cmd
                                    event:nil
                               parameters:nil
                              messageType:MPMessageTypeUnknown
                                 userInfo:nil
        ];
    }];
}

#pragma mark - Public accessors and methods
- (MPIdentityApi *)identity {
    @synchronized(self) {
        if (_identity) {
            return _identity;
        }
        
        _identity = [[MPIdentityApi alloc] init];
        return _identity;
    }
}

- (MPRokt *)rokt {
    @synchronized(self) {
        if (_rokt) {
            return _rokt;
        }
        
        _rokt = [[MPRokt alloc] init];
        return _rokt;
    }
}

- (MPEnvironment)environment {
    return [MPStateMachine_PRIVATE environment];
}

- (MPILogLevel)logLevel {
    return self.stateMachine.logLevel;
}

- (void)setCustomLogger:(void (^)(NSString * _Nonnull))customLogger {
    [self.rokt logRoktApiDiagnostic:@"SET_CUSTOM_LOGGER"];
    _customLogger = customLogger;
    logger.customLogger = customLogger;
}

- (void)setLogLevel:(MPILogLevel)logLevel {
    [self.rokt logRoktApiDiagnostic:@"SET_LOG_LEVEL"];
    logger.logLevel = [MPLog fromRawValue: logLevel];
    self.stateMachine.logLevel = logLevel;
}

- (BOOL)optOut {
    return self.stateMachine.optOut;
}

- (void)setOptOutCompletion:(MPExecStatus)execStatus optOut:(BOOL)optOut {
    if (execStatus == MPExecStatusSuccess) {
        NSString* message = [NSString stringWithFormat:@"Set Opt Out: %d", optOut];
        [logger debug:message];
    } else {
        NSString* message = [NSString stringWithFormat:@"Set Opt Out Failed: %lu", (unsigned long)execStatus];
        [logger debug:message];
    }
}

- (void)setOptOut:(BOOL)optOut {
    [self.rokt logRoktApiDiagnostic:@"SET_OPT_OUT"];
    if (self.stateMachine.optOut == optOut) {
        return;
    }
    
    _optOut = optOut;
    self.stateMachine.optOut = optOut;
    [[MPAutoScreenTracker shared] notifyAutoScreenActiveStateDidChange];

    if (!optOut && self.kitContainer_PRIVATE.originalConfig != nil) {
        // A configuration that arrives while opted out removes the kits. Start them again, and hold calls until then.
        self.kitContainer_PRIVATE.kitsInitialized = NO;
        [self.kitContainer_PRIVATE reconfigureKits];
    }
    
    // Forwarding calls to kits
    MPForwardQueueParameters *optOutParameters = [[MPForwardQueueParameters alloc] init];
    [optOutParameters addParameter:@(optOut)];
    
    [self.kitContainer forwardSDKCall:@selector(setOptOut:)
                                event:nil
                           parameters:optOutParameters
                          messageType:MPMessageTypeOptOut
                             userInfo:@{kMPStateKey:@(optOut)}
    ];
    
    __weak typeof(self) weakSelf = self;
    [self.backendController setOptOut:optOut
                    completionHandler:^(BOOL optOut, MPExecStatus execStatus) {
                        [weakSelf setOptOutCompletion:execStatus optOut:optOut];
                    }];
}

- (MPConsentState *)deviceConsentState {
    return [MPPersistenceUtilities deviceConsentState];
}

- (void)setDeviceConsentState:(MPConsentState *)deviceConsentState {
    [self.rokt logRoktApiDiagnostic:@"SET_DEVICE_CONSENT_STATE"];
    [MPPersistenceUtilities setDeviceConsentState:deviceConsentState];

    [self.kitContainer_PRIVATE reconfigureKits];

    MPConsentState *effectiveConsentState = [MPPersistenceUtilities effectiveConsentStateForMpid:self.identity.currentUser.userId];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.kitContainer_PRIVATE forwardSDKCall:@selector(setConsentState:) consentState:effectiveConsentState kitHandler:^(id<MPKitProtocol>  _Nonnull kit, MPConsentState * _Nullable filteredConsentState, MPKitConfiguration * _Nonnull kitConfiguration) {
            MPKitExecStatus *status = [kit setConsentState:filteredConsentState];
            if (!status.success) {
                MPILogError(@"Failed to set consent state for kit=%@", status.integrationId);
            }
        }];
    });
}

- (NSTimeInterval)sessionTimeout {
    return self.backendController.sessionTimeout;
}

- (NSString *)uniqueIdentifier {
    return self.stateMachine.consumerInfo.uniqueIdentifier;
}

- (void)setUploadInterval:(NSTimeInterval)uploadInterval {
    [self.rokt logRoktApiDiagnostic:@"SET_UPLOAD_INTERVAL"];
    if (uploadInterval >= 1.0 && uploadInterval != self.backendController.uploadInterval) {
        [self upload];
        self.backendController.uploadInterval = uploadInterval;
    }
}

- (NSTimeInterval)uploadInterval {
    return self.backendController.uploadInterval;
}

- (NSDictionary<NSString *, id> *)userAttributesForUserId:(NSNumber *)userId {
    NSDictionary *userAttributes = [[self.backendController userAttributesForUserId:userId] copy];
    return userAttributes;
}

- (NSString *)version {
    return [kMParticleSDKVersion copy];
}

- (NSNumber *)configMaxAgeSeconds {
    return self.options.configMaxAgeSeconds;
}

- (NSNumber *)persistenceMaxAgeSeconds {
    return self.options.persistenceMaxAgeSeconds;
}

- (BOOL)compressConfigurationStorage {
    return self.options.compressConfigurationStorage;
}

#pragma mark Initialization
+ (instancetype)sharedInstance {
    dispatch_once(&predicate, ^{
        _sharedInstance = [[MParticle alloc] init];
    });
    
    return _sharedInstance;
}

+ (void)setSharedInstance:(MParticle *)instance {
    predicate = 0; // resets the once_token so dispatch_once will run again
    _sharedInstance = instance;
}

- (void)processDeferredKitConfigurationIfNeeded {
    NSArray<NSDictionary *> *deferredKitConfiguration = self.deferredKitConfiguration_PRIVATE;
    
    if (deferredKitConfiguration != nil && [deferredKitConfiguration isKindOfClass:[NSArray class]]) {
        MPILogDebug(@"Processing deferred kit configuration with %lu kit(s)", (unsigned long)deferredKitConfiguration.count);
        NSArray *preparedConfigurations = nil;
        if (![NSThread isMainThread] &&
            [self.kitContainer respondsToSelector:@selector(prepareKitConfigurations:)]) {
            preparedConfigurations = [self.kitContainer prepareKitConfigurations:deferredKitConfiguration];
        }
        [executor executeOnMain: ^{
            if ([self.kitContainer respondsToSelector:@selector(configureKits:preparedConfigurations:)]) {
                [self.kitContainer configureKits:deferredKitConfiguration
                          preparedConfigurations:preparedConfigurations];
            } else {
                [self.kitContainer configureKits:deferredKitConfiguration];
            }
            if (self.deferredKitConfiguration_PRIVATE == deferredKitConfiguration) {
                self.deferredKitConfiguration_PRIVATE = nil;
            }
        }];
    } else {
        MPILogDebug(@"No deferred kit configuration to process");
    }
}

- (void)identifyNoDispatchCallback:(MPIdentityApiResult * _Nullable)apiResult
                             error:(NSError * _Nullable)error
                           options:(MParticleOptions * _Nonnull)options {
    if (error) {
        NSString* message = [NSString stringWithFormat: @"Identify request failed with error: %@", error];
        [logger error:message];
    }

    self.startupIdentifyCompleted = YES;
    [self processDeferredKitConfigurationIfNeeded];
    
    if (options.onIdentifyComplete) {
        MPILogDebug(@"Invoking onIdentifyComplete callback - result: %@, error: %@",
                    apiResult ? @"present" : @"nil", error ? error.localizedDescription : @"none");
        [executor executeOnMain: ^{
            options.onIdentifyComplete(apiResult, error);
        }];
    }
}

- (void)configureWithOptions:(MParticleOptions * _Nonnull)options {
    NSMutableDictionary* settings = self.settingsProvider.configSettings;
    MPILogDebug(@"configureWithOptions - settings present: %@", settings ? @"YES" : @"NO");
    if (settings) {
        if (settings[kMPConfigSessionTimeout] && !options.isSessionTimeoutSet) {
            self.backendController.sessionTimeout = [settings[kMPConfigSessionTimeout] doubleValue];
        }
        
        if (settings[kMPConfigUploadInterval] && !options.isUploadIntervalSet) {
            self.backendController.uploadInterval = [settings[kMPConfigUploadInterval] doubleValue];
        }
        
        if (settings[kMPConfigCustomUserAgent] && !options.customUserAgent) {
            self->_customUserAgent = settings[kMPConfigCustomUserAgent];
        }
        
        if (settings[kMPConfigCollectUserAgent] && !options.isCollectUserAgentSet) {
            self->_collectUserAgent = [settings[kMPConfigCollectUserAgent] boolValue];
        }
        
        if (settings[kMPConfigTrackNotifications] && !options.isTrackNotificationsSet) {
            self->_trackNotifications = [settings[kMPConfigTrackNotifications] boolValue];
        }
    }
}

- (void)startWithKeyCallback:(BOOL)firstRun
                     options:(MParticleOptions * _Nonnull)options
                userDefaults:(id<MPUserDefaultsProtocol>)userDefaults {
    MPILogDebug(@"SDK startWithKeyCallback - firstRun: %@", firstRun ? @"YES" : @"NO");

    MPIdentityApiRequest *identifyRequest = nil;
    if (options.identifyRequest) {
        identifyRequest = options.identifyRequest;
    } else {
        MParticleUser *user = [MParticle sharedInstance].identity.currentUser;
        identifyRequest = [MPIdentityApiRequest requestWithUser:user];
    }
    
    [self.identity identifyNoDispatch:identifyRequest completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        [self identifyNoDispatchCallback:apiResult error:error options:options];
    }];
    
    if (firstRun) {
        [userDefaults setMPObject:@NO forKey:kMParticleFirstRun userId:[MPPersistenceUtilities mpId]];
        [userDefaults synchronize];
    }
    
    self->_optOut = self.stateMachine.optOut;
    
    MPILogDebug(@"Applying SDK configuration from options");
    [self configureWithOptions:options];
    
    self.initialized = YES;
    MPILogDebug(@"SDK initialization complete - initialized: YES");
    self.settingsProvider.configSettings = nil;
    [executor executeOnMain: ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:mParticleDidFinishInitializing
                                                            object:self
                                                          userInfo:nil];
    }];
}

- (void)startWithOptions:(MParticleOptions *)options {
    if (sdkInitialized) {
        return;
    }
    sdkInitialized = YES;
    
    MPILogDebug(@"SDK initialization starting - environment: %ld, logLevel: %lu",
                (long)options.environment, (unsigned long)options.logLevel);
    [self.webView startWithCustomUserAgent:options.customUserAgent shouldCollect:options.collectUserAgent defaultUserAgentOverride:options.defaultAgent];

    if (options.networkOptions) {
        self.networkOptions = options.networkOptions;
        MPILogDebug(@"Network options configured - pinningDisabled: %@, pinningDisabledInDevelopment: %@, configHost: %@",
                    options.networkOptions.pinningDisabled ? @"YES" : @"NO",
                    options.networkOptions.pinningDisabledInDevelopment ? @"YES" : @"NO",
                    options.networkOptions.configHost ?: @"default");
    }
    
    NSString *apiKey = options.apiKey;
    NSString *secret = options.apiSecret;

    NSAssert(apiKey && secret, @"mParticle SDK must be started with an apiKey and secret.");
    NSAssert([apiKey isKindOfClass:[NSString class]] && [secret isKindOfClass:[NSString class]], @"mParticle SDK apiKey and secret must be of type string.");
    NSAssert(apiKey.length > 0 && secret.length > 0, @"mParticle SDK apiKey and secret cannot be an empty string.");
    NSAssert((NSNull *)apiKey != [NSNull null] && (NSNull *)secret != [NSNull null], @"mParticle SDK apiKey and secret cannot be null.");
    
    self.options = options;
    self.stateMachine.apiKey = apiKey;
    self.stateMachine.secret = secret;
    _backendController = [[MPBackendController_PRIVATE alloc] initWithDelegate:self
                                                                   persistence:self.persistenceStore];
    
    self.dataPlanId = options.dataPlanId;
    if (self.dataPlanId != nil) {
        self.dataPlanVersion = options.dataPlanVersion;
    }
    
    self.dataPlanOptions = options.dataPlanOptions;
    if (self.dataPlanOptions != nil) {
        self.dataPlanFilter = [[MPDataPlanFilter alloc] initWithDataPlanOptions:self.dataPlanOptions];
    }
    
    MPInstallationType installationType = options.installType;
    MPEnvironment environment = options.environment;
    BOOL startKitsAsync = options.startKitsAsync;
    
    __weak MParticle *weakSelf = self;
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    BOOL firstRun = [userDefaults mpObjectForKey:kMParticleFirstRun userId:[MPPersistenceUtilities mpId]] == nil;
    if (firstRun) {
        NSDate *firstSeen = [NSDate date];
        NSNumber *firstSeenMs = @([firstSeen timeIntervalSince1970] * 1000.0);
        [userDefaults setMPObject:firstSeenMs forKey:kMPFirstSeenUser userId:[MPPersistenceUtilities mpId]];
    }
    
    _automaticSessionTracking = self.options.automaticSessionTracking;
    _shouldBeginSession = self.options.shouldBeginSession;
    _customUserAgent = self.options.customUserAgent;
    _collectUserAgent = self.options.collectUserAgent;
    _collectSearchAdsAttribution = self.options.collectSearchAdsAttribution;
    _trackNotifications = self.options.trackNotifications;
    self.backendController.uploadInterval = options.uploadInterval;
    self.backendController.sessionTimeout = options.sessionTimeout;
    self.logLevel = options.logLevel;
    self.customLogger = options.customLogger;
    
    MPConsentState *consentState = self.options.consentState;

    // When deviceConsentState was explicitly set (including nil to clear), apply through the shared setter
    // so it persists device-wide and supersedes user/MPID-level consent.
    if (self.options.isDeviceConsentStateSet) {
        self.deviceConsentState = self.options.deviceConsentState;
    }

    [userDefaults setSharedGroupIdentifier:self.options.sharedGroupID];

    if (environment == MPEnvironmentDevelopment) {
        [logger warning:@"SDK has been initialized in Development mode."];
    } else if (environment == MPEnvironmentProduction) {
        [logger warning:@"SDK has been initialized in Production Mode."];
    }
    
    [MPStateMachine_PRIVATE setEnvironment:environment];
    self.stateMachine.automaticSessionTracking = options.automaticSessionTracking;
    // Ahead of the backend controller starting below, because that restores the persisted
    // configuration, and a restored custom module array has to be held to the same bound as a
    // freshly fetched one.
    self.stateMachine.collectCustomModulePreferences = options.collectCustomModulePreferences;
    self.stateMachine.customModulePreferenceKeys = options.customModulePreferenceKeys;
    if (options.attStatus != nil) {
        [self setATTStatus:(MPATTAuthorizationStatus)options.attStatus.integerValue withATTStatusTimestampMillis:options.attStatusTimestampMillis];
    }
    
    if ([MPUserDefaults isOlderThanConfigMaxAgeSeconds]) {
        [MPUserDefaults deleteConfig];
    }
    
    _kitContainer_PRIVATE = [[MPKitContainer_PRIVATE alloc] init];
    _kitContainer_PRIVATE.sideloadedKits = options.sideloadedKits ?: [NSArray array];
    _kitContainer_PRIVATE.disabledKits = options.disabledKits;
    _kitContainer = _kitContainer_PRIVATE;
    
    NSUInteger sideLoadedKitsCount = _kitContainer_PRIVATE.sideloadedKits.count;
    MPILogDebug(@"Kit container created - sideloadedKits: %lu, disabledKits: %lu",
                (unsigned long)sideLoadedKitsCount, (unsigned long)options.disabledKits.count);
    [userDefaults setSideloadedKitsCount:sideLoadedKitsCount];

    [self.backendController startWithKey:apiKey
                                  secret:secret
                          networkOptions:options.networkOptions
                                firstRun:firstRun
                        installationType:installationType
                          startKitsAsync:startKitsAsync
                            consentState:consentState
                       completionHandler:^{
                           [weakSelf startWithKeyCallback:firstRun options:options userDefaults:userDefaults];
                       }];
}

- (MParticleSession *)currentSession {
    MParticleSession *session = self.backendController.tempSession;
    if (session != nil) {
        return session;
    }
    
    MPSession *sessionInternal = self.stateMachine.currentSession;
    
    if (sessionInternal) {
        session = [[MParticleSession alloc] initWithUUID:sessionInternal.uuid];
        session.startTime = MPMilliseconds(sessionInternal.startTime);
    }
    
    return session;
}

- (void)resetForSwitchingWorkspaces:(void (^)(void))completion {
    self.isRetiring = YES;
    [[MPUserDefaults cached] advanceConfigurationGeneration];
    [self.stateMachine clearScreenViewIds];
    [[MPAutoScreenTracker shared] resetWorkspaceState];
    [executor executeOnMessage:^{
        // Remove any kits that can't be reconfigured
        [self.kitContainer removeKitsFromRegistryInvalidForWorkspaceSwitch];
        
        // Clean up kits
        [self.kitContainer flushSerializedKits];
        [self.kitContainer removeAllSideloadedKits];
        
        // Clean up persistence
        [MPUserDefaultsConnector.userDefaults resetDefaults];
        [self.persistenceAdapter resetDatabaseForWorkspaceSwitching];
        
        // Clean up mParticle instance
        //
        // flushSerializedKits/removeAllSideloadedKits defer each kit's actual stop() and
        // teardown to the main queue rather than running it under kitsSemaphore (see
        // MPKitContainer.m), so by the time this point is reached those calls have only been
        // *scheduled*, not completed. completion() below starts the next workspace, which can
        // configure and start a kit with the same integration ID before the old instance has
        // actually stopped - for a kit whose stop() has process-wide effects (for example one
        // that shuts down a shared SDK singleton), that can tear down the integration that was
        // just started. Waiting on notifyWhenKitTeardownComplete: here blocks starting the new
        // workspace until every kit scheduled for teardown by this reset has actually finished.
        [MPKitContainer_PRIVATE notifyWhenKitTeardownComplete:dispatch_get_main_queue() block:^{
            [[MPAutoScreenTracker shared] resetWorkspaceState];
            [MParticle setSharedInstance:nil];
            if (completion) {
                completion();
            }
        }];
    }];
}

- (void)switchWorkspaceWithOptions:(MParticleOptions *)options {
    [[MPUserDefaults cached] advanceConfigurationGeneration];
    [self.rokt logRoktApiDiagnostic:@"SWITCH_WORKSPACE"];
    void (^finishReset)(void) = ^void(void) {
        // Reset SDK (config, database--except uploads, user defaults, kits, etc)
        [self resetForSwitchingWorkspaces:^{
            // Start the SDK using the new options
            // NOTE: Explicitely calling sharedInstance here to generate a new one
            // as reset nil's out the old one and self may be deallocated
            [[MParticle sharedInstance] startWithOptions:options];
        }];
    };
    
    if (sdkInitialized) {
        // End session if we use automatic session tracking
        if (self.currentSession && self.automaticSessionTracking) {
            [self.backendController endSession];
        }
        
        // Batch any remaining messages into upload records
        [executor executeOnMessage:^{
            [self.backendController prepareBatchesForUpload:[MPUploadSettings currentUploadSettingsWithStateMachine:self.stateMachine networkOptions:self.networkOptions]];
            finishReset();
        }];
    } else {
        finishReset();
    }
}

#pragma mark Application notifications
#if TARGET_OS_IOS == 1
- (NSData *)pushNotificationToken {
    if (![self.appEnvironmentProvider isAppExtension]) {
        return [self.notificationController deviceToken];
    } else {
        return nil;
    }
}

- (void)setPushNotificationToken:(NSData *)pushNotificationToken {
    [self.rokt logRoktApiDiagnostic:@"SET_PUSH_NOTIFICATION_TOKEN"];
    if (![self.appEnvironmentProvider isAppExtension]) {
        [self.notificationController setDeviceToken:pushNotificationToken];
    }
}

- (void)didReceiveRemoteNotification:(NSDictionary *)userInfo {
    [self.rokt logRoktApiDiagnostic:@"DID_RECEIVE_REMOTE_NOTIFICATION"];
    if (![self.appEnvironmentProvider isAppExtension]) {
        [self.appNotificationHandler didReceiveRemoteNotification:userInfo];
    }
}

- (void)didFailToRegisterForRemoteNotificationsWithError:(NSError *)error {
    [self.rokt logRoktApiDiagnostic:@"PUSH_REGISTRATION_FAILED"];
    if (![self.appEnvironmentProvider isAppExtension]) {
        [self.appNotificationHandler didFailToRegisterForRemoteNotificationsWithError:error];
    }
}

- (void)didRegisterForRemoteNotificationsWithDeviceToken:(NSData *)deviceToken {
    [self.rokt logRoktApiDiagnostic:@"DID_REGISTER_FOR_REMOTE_NOTIFICATIONS"];
    if (![self.appEnvironmentProvider isAppExtension]) {
        [self.appNotificationHandler didRegisterForRemoteNotificationsWithDeviceToken:deviceToken];
    }
}

- (void)handleActionWithIdentifier:(NSString *)identifier forRemoteNotification:(NSDictionary *)userInfo {
    [self.rokt logRoktApiDiagnostic:@"HANDLE_ACTION_FOR_REMOTE_NOTIFICATION"];
    if (![self.appEnvironmentProvider isAppExtension]) {
        [self.appNotificationHandler handleActionWithIdentifier:identifier forRemoteNotification:userInfo];
    }
}

- (void)handleActionWithIdentifier:(nullable NSString *)identifier forRemoteNotification:(nullable NSDictionary *)userInfo withResponseInfo:(nonnull NSDictionary *)responseInfo {
    [self.rokt logRoktApiDiagnostic:@"HANDLE_ACTION_FOR_REMOTE_NOTIFICATION"];
    if (![self.appEnvironmentProvider isAppExtension]) {
        [self.appNotificationHandler handleActionWithIdentifier:identifier forRemoteNotification:userInfo withResponseInfo:responseInfo];
    }
}

- (void)handleURLContext:(UIOpenURLContext *)urlContext API_AVAILABLE(ios(13.0)) {
    [self.rokt logRoktApiDiagnostic:@"HANDLE_URL_CONTEXT"];
    [self.sceneDelegateHandler handleURLContext:urlContext];
}
#endif

- (void)handleUserActivity:(NSUserActivity *)userActivity {
    [self.rokt logRoktApiDiagnostic:@"HANDLE_USER_ACTIVITY"];
    [self.sceneDelegateHandler handleUserActivity:userActivity];
}

- (void)reset:(void (^)(void))completion {
    self.isRetiring = YES;
    [[MPUserDefaults cached] advanceConfigurationGeneration];
    [self.rokt logRoktApiDiagnostic:@"RESET"];
    [[MPAutoScreenTracker shared] resetWorkspaceState];
    [executor executeOnMessage:^{
        [self.kitContainer flushSerializedKits];
        [self.kitContainer removeAllSideloadedKits];
        [MPUserDefaultsConnector.userDefaults resetDefaults];
        [self.persistenceAdapter resetDatabase];
        // See the matching comment in resetForSwitchingWorkspaces: - flushSerializedKits/
        // removeAllSideloadedKits only schedule each kit's stop() and teardown on the main
        // queue rather than completing it here, so waiting on notifyWhenKitTeardownComplete:
        // ensures that work has actually finished before completion() (which per this
        // method's documented contract is where a caller restarts the SDK) can start new kits.
        [MPKitContainer_PRIVATE notifyWhenKitTeardownComplete:dispatch_get_main_queue() block:^{
            [[MPAutoScreenTracker shared] resetWorkspaceState];
            predicate = 0;
            _sharedInstance = nil;
            if (completion) {
                completion();
            }
        }];
    }];
}

- (void)reset {
    self.isRetiring = YES;
    [[MPUserDefaults cached] advanceConfigurationGeneration];
    [self.rokt logRoktApiDiagnostic:@"RESET"];
    [[MPAutoScreenTracker shared] resetWorkspaceState];
    [executor executeOnMessageSync:^{
        [MPUserDefaultsConnector.userDefaults resetDefaults];
        [[MParticle sharedInstance].persistenceAdapter resetDatabase];
        [[MPAutoScreenTracker shared] resetWorkspaceState];
        [MParticle setSharedInstance:nil];
    }];
}

#pragma mark Basic tracking
- (nullable NSSet *)activeTimedEvents {
    [self.rokt logRoktApiDiagnostic:@"GET_ACTIVE_TIMED_EVENTS"];
    return self.backendController.eventSet;
}

- (void)beginTimedEventCompletionHandler:(MPEvent *)event execStatus:(MPExecStatus)execStatus {
    if (execStatus == MPExecStatusSuccess) {
        NSString *message = [NSString stringWithFormat:@"Began timed event: %@", event];
        [logger debug:message];
        
        MPDataPlanFilter *filter = self.dataPlanFilter;
        BOOL dataPlanFiltered = (filter != nil);
        MPEvent *kitEvent = dataPlanFiltered ? [filter transformEventForEvent:event] : event;
        if (kitEvent) {
            // Forwarding calls to kits
            [executor executeOnMain: ^{
                MPEvent *eventToForward = kitEvent;
                if (!dataPlanFiltered && self.dataPlanFilter != nil) {
                    eventToForward = [self.dataPlanFilter transformEventForEvent:kitEvent];
                    if (!eventToForward) {
                        NSString *message = [NSString stringWithFormat:@"Blocked timed event begin from kits: %@", kitEvent];
                        [logger debug:message];
                        return;
                    }
                }
                [self.kitContainer forwardSDKCall:@selector(beginTimedEvent:)
                                            event:eventToForward
                                       parameters:nil
                                      messageType:MPMessageTypeEvent
                                         userInfo:nil
                ];
            }];
        } else {
            NSString *message = [NSString stringWithFormat:@"Blocked timed event begin from kits: %@", event];
            [logger debug:message];
        }
    }
}

- (void)beginTimedEvent:(MPEvent *)event {
    [self.rokt logRoktApiDiagnostic:@"BEGIN_TIMED_EVENT"];
    [self.backendController beginTimedEvent:event
                          completionHandler:^(MPEvent *event, MPExecStatus execStatus) {
                              [self beginTimedEventCompletionHandler:event execStatus:execStatus];
                          }];
}

- (void)logEventCallback:(MPEvent *)event execStatus:(MPExecStatus)execStatus {
    if (execStatus == MPExecStatusSuccess) {
        MPDataPlanFilter *filter = self.dataPlanFilter;
        BOOL dataPlanFiltered = (filter != nil);
        MPEvent *kitEvent = dataPlanFiltered ? [filter transformEventForEvent:event] : event;
        if (kitEvent) {
            [executor executeOnMain: ^{
                MPEvent *eventToForward = kitEvent;
                if (!dataPlanFiltered && self.dataPlanFilter != nil) {
                    eventToForward = [self.dataPlanFilter transformEventForEvent:kitEvent];
                    if (!eventToForward) {
                        NSString *message = [NSString stringWithFormat:@"Blocked timed event end from kits: %@", kitEvent];
                        [logger debug:message];
                        return;
                    }
                }
                // Forwarding calls to kits
                [self.kitContainer forwardSDKCall:@selector(endTimedEvent:)
                                            event:eventToForward
                                       parameters:nil
                                      messageType:MPMessageTypeEvent
                                         userInfo:nil
                ];
                
                [self.kitContainer forwardSDKCall:@selector(logEvent:)
                                            event:eventToForward
                                       parameters:nil
                                      messageType:MPMessageTypeEvent
                                         userInfo:nil
                ];
            }];
        } else {
            NSString *message = [NSString stringWithFormat:@"Blocked timed event end from kits: %@", event];
            [logger debug:message];
        }
    }
}

- (void)endTimedEvent:(MPEvent *)event {
    [self.rokt logRoktApiDiagnostic:@"END_TIMED_EVENT"];
    [event endTiming];
    [executor executeOnMessage: ^{
        [self.backendController logEvent:event
                       completionHandler:^(MPEvent *event, MPExecStatus execStatus) {
                            [self logEventCallback:event execStatus:execStatus];
                       }];
    }];
}

- (MPEvent *)eventWithName:(NSString *)eventName {
    [self.rokt logRoktApiDiagnostic:@"GET_TIMED_EVENT"];
    return [self.backendController eventWithName:eventName];
}

- (void)logEvent:(MPBaseEvent *)event {
    [self.rokt logRoktApiDiagnostic:@"LOG_EVENT"];
    if ([event isKindOfClass:[MPEvent class]]) {
        [self logCustomEvent:(MPEvent *)event];
    } else if ([event isKindOfClass:[MPCommerceEvent class]]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [self logCommerceEventWithoutDiagnostic:(MPCommerceEvent *)event];
#pragma clang diagnostic pop
    } else {
        [executor executeOnMessage: ^{
            [self.backendController logBaseEvent:event
                               completionHandler:^(MPBaseEvent *event, MPExecStatus execStatus) {
                               }];
            MPDataPlanFilter *filter = self.dataPlanFilter;
            BOOL dataPlanFiltered = (filter != nil);
            MPBaseEvent *kitEvent = dataPlanFiltered ? [filter transformEventForBaseEvent:event] : event;
            if (kitEvent) {
                // Forwarding calls to kits
                [executor executeOnMain: ^{
                    MPBaseEvent *eventToForward = kitEvent;
                    if (!dataPlanFiltered && self.dataPlanFilter != nil) {
                        eventToForward = [self.dataPlanFilter transformEventForBaseEvent:kitEvent];
                        if (!eventToForward) {
                            NSString *message = [NSString stringWithFormat:@"Blocked base event from kits: %@", kitEvent];
                            [logger debug:message];
                            return;
                        }
                    }
                    [self.kitContainer forwardSDKCall:@selector(logBaseEvent:)
                                                event:eventToForward
                                           parameters:nil
                                          messageType:eventToForward.messageType
                                             userInfo:nil
                    ];
                }];
            } else {
                NSString *message = [NSString stringWithFormat:@"Blocked base event from kits: %@", event];
                [logger debug:message];
            }
        }];
    }
}

- (void)logCustomEvent:(MPEvent *)event {
    if (event == nil) {
        [logger error:@"Cannot log nil event!"];
        return;
    }
    
    [event endTiming];
    
    [executor executeOnMessage: ^{
        [self.backendController logEvent:event
                       completionHandler:^(MPEvent *event, MPExecStatus execStatus) {
                       }];
        MPDataPlanFilter *filter = self.dataPlanFilter;
        BOOL dataPlanFiltered = (filter != nil);
        MPEvent *kitEvent = dataPlanFiltered ? [filter transformEventForEvent:event] : event;
        if (kitEvent) {
            // Forwarding calls to kits
            [executor executeOnMain: ^{
                MPEvent *eventToForward = kitEvent;
                if (!dataPlanFiltered && self.dataPlanFilter != nil) {
                    eventToForward = [self.dataPlanFilter transformEventForEvent:kitEvent];
                    if (!eventToForward) {
                        NSString *message = [NSString stringWithFormat:@"Blocked custom event from kits: %@", kitEvent];
                        [logger debug:message];
                        return;
                    }
                }
                [self.kitContainer forwardSDKCall:@selector(logEvent:)
                                            event:eventToForward
                                       parameters:nil
                                      messageType:MPMessageTypeEvent
                                         userInfo:nil
                ];
            }];
        } else {
            NSString *message = [NSString stringWithFormat:@"Blocked custom event from kits: %@", event];
            [logger debug:message];
        }
        
    }];
}

- (void)logKitBatch:(NSString *)batch {
    if (batch == nil) {
        [logger error:@"Cannot log nil batch!"];
        return;
    }
    
    [executor executeOnMessage: ^{
        dispatch_block_t block = ^{
            if (batch) {
                if ([self.kitContainer hasKitBatchingKits]) {
                    // dataUsingEncoding: returns nil for invalid Unicode; NSJSONSerialization raises on nil data.
                    NSData *finalData = [batch dataUsingEncoding:NSUTF8StringEncoding];
                    NSDictionary *kitBatch = finalData ? [NSJSONSerialization JSONObjectWithData:finalData options:0 error:nil] : nil;
                    
                    // Forwarding calls to kits
                    [executor executeOnMain: ^{
                        [self.kitContainer forwardSDKCall:@selector(logBatch:)
                                                    batch:kitBatch
                                               kitHandler:^(id<MPKitProtocol>  _Nonnull kit, NSDictionary * _Nonnull kitBatch, MPKitConfiguration * _Nonnull kitConfiguration) {
                            NSArray<MPForwardRecord *> *forwardRecords = [kit logBatch:kitBatch];
                            if ([forwardRecords isKindOfClass:[NSArray class]]) {
                                for (MPForwardRecord *forwardRecord in forwardRecords) {
                                    [executor executeOnMessage: ^{
                                        [self.persistenceAdapter saveForwardRecord:forwardRecord.implementation];
                                    }];
                                }
                            }
                        }];
                    }];
                }
            }
        };
        
        BOOL kitsInitialized = [(MPKitContainer_PRIVATE *)self.kitContainer kitsInitialized];
        if (kitsInitialized) {
            block();
        } else {
            dispatch_block_t deferredBlock = ^{
                dispatch_block_t blockCopy = [block copy];
                [executor executeOnMessage:blockCopy];
            };
            [self.kitsInitializedBlocks addObject:[deferredBlock copy]];
        }
    }];
}

- (void)logEvent:(NSString *)eventName eventType:(MPEventType)eventType eventInfo:(NSDictionary<NSString *, id> *)eventInfo {
    MPEvent *event = [self.backendController eventWithName:eventName];
    if (event) {
        event.type = eventType;
    } else {
        event = [[MPEvent alloc] initWithName:eventName type:eventType];
    }
    
    event.customAttributes = eventInfo;
    [self logEvent:event];
}

typedef NS_ENUM(NSInteger, MPScreenLoggingOrigin) {
    MPScreenLoggingOriginNativeManual = 0,
    MPScreenLoggingOriginAutomatic = 1,
    MPScreenLoggingOriginBridge = 2,
    MPScreenLoggingOriginWrapper = 3,
    MPScreenLoggingOriginSwiftUIClaim = 4
};

- (void)logScreenCallback:(MPEvent *)event execStatus:(MPExecStatus)execStatus {
    [self logScreenCallback:event execStatus:execStatus origin:MPScreenLoggingOriginNativeManual];
}

- (void)logScreenCallback:(MPEvent *)event execStatus:(MPExecStatus)execStatus origin:(MPScreenLoggingOrigin)origin {
    if (execStatus == MPExecStatusSuccess) {
        BOOL isWrapperOrigin = (origin == MPScreenLoggingOriginWrapper);
        NSString *message = isWrapperOrigin
            ? [NSString stringWithFormat:@"Logged wrapper screen event (status: %lu, attrCount: %lu)",
               (unsigned long)execStatus, (unsigned long)event.customAttributes.count]
            : [NSString stringWithFormat:@"Logged screen event: %@", event];
        [logger debug:message];

        MPDataPlanFilter *filter = self.dataPlanFilter;
        BOOL dataPlanFiltered = (filter != nil);
        MPEvent *kitEvent = dataPlanFiltered ? [filter transformEventForScreenEvent:event] : event;
        if (kitEvent) {
            [executor executeOnMain: ^{
                MPEvent *eventToForward = kitEvent;
                if (!dataPlanFiltered && self.dataPlanFilter != nil) {
                    eventToForward = [self.dataPlanFilter transformEventForScreenEvent:kitEvent];
                    if (!eventToForward) {
                        NSString *blockedMessage = isWrapperOrigin
                            ? [NSString stringWithFormat:@"Blocked wrapper screen event from kits (status: %lu, attrCount: %lu)",
                               (unsigned long)execStatus, (unsigned long)kitEvent.customAttributes.count]
                            : [NSString stringWithFormat:@"Blocked screen event from kits: %@", kitEvent];
                        [logger debug:blockedMessage];
                        return;
                    }
                }
                // Forwarding calls to kits
                [self.kitContainer forwardSDKCall:@selector(logScreen:)
                                            event:eventToForward
                                       parameters:nil
                                      messageType:MPMessageTypeScreenView
                                         userInfo:nil
                ];
            }];
        } else {
            NSString *blockedMessage = isWrapperOrigin
                ? [NSString stringWithFormat:@"Blocked wrapper screen event from kits (status: %lu, attrCount: %lu)",
                   (unsigned long)execStatus, (unsigned long)event.customAttributes.count]
                : [NSString stringWithFormat:@"Blocked screen event from kits: %@", event];
            [logger debug:blockedMessage];
        }
    }
}

- (nullable NSString *)mp_currentScopedPlacementScreenViewId {
    return [self.stateMachine currentScopedPlacementScreenViewId];
}

- (nullable NSString *)mp_resolvePlacementScreenViewIdWithCallerId:(nullable NSString *)callerId {
    return [self.stateMachine resolvePlacementScreenViewIdWithCallerId:callerId];
}

- (BOOL)mp_shouldDeferEarlyPlacementWithCallerId:(nullable NSString *)callerId {
    id<MPStateMachineProtocol> stateMachine = self.stateMachine;
    return (!MPBridgeHasValidCallerScreenViewId(callerId) &&
            stateMachine != nil &&
            MPBridgeShouldDeferForAutoLogPageView(stateMachine) &&
            !stateMachine.optOut &&
            [NSThread isMainThread] &&
            ![MPStateMachine_PRIVATE isAppExtension] &&
            [(id)stateMachine respondsToSelector:@selector(mp_hasActivePlacementWindow)] &&
            [(MPStateMachine_PRIVATE *)stateMachine mp_hasActivePlacementWindow]);
}

- (void)mp_resolveEarlyPlacementScreenViewIdWithCallerId:(nullable NSString *)callerId
                                              completion:(void (^)(NSString * _Nullable screenViewId, BOOL cancelled))completion {
    if (!completion) {
        return;
    }
    id<MPStateMachineProtocol> stateMachine = self.stateMachine;
    if (![self mp_shouldDeferEarlyPlacementWithCallerId:callerId]) {
        completion([self mp_resolvePlacementScreenViewIdWithCallerId:callerId], NO);
        return;
    }

    uint64_t capturedGeneration = [stateMachine screenViewIdGeneration];

    [MPAutoScreenTracker installAppearanceHooksIfNeeded];

    NSTimeInterval overrideTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride;
    NSTimeInterval timeout = overrideTimeout >= 0.0 ? overrideTimeout : kMPEarlyPlacementAppearTimeout;
    CFTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + timeout;
    __weak MParticle *weakSelf = self;

    [MPAutoScreenTracker resolveEarlyPlacementScreenViewIdWithStateMachine:stateMachine
                                                        capturedGeneration:capturedGeneration
                                                                  deadline:deadline
                                                                completion:^(NSString * _Nullable resolvedId) {
        MParticle *strongSelf = weakSelf;
        id<MPStateMachineProtocol> liveStateMachine = strongSelf.stateMachine;
        BOOL valid = (liveStateMachine == stateMachine &&
                      [liveStateMachine screenViewIdGeneration] == capturedGeneration &&
                      !liveStateMachine.optOut);
        completion(valid ? resolvedId : nil, !valid);
    }];
}

- (void)logScreenEvent:(MPEvent *)event {
    [self mp_logScreenEvent:event origin:MPScreenLoggingOriginNativeManual controller:nil scene:nil completion:nil];
}

- (void)mp_logAutomaticScreen:(NSString *)screenName
                   attributes:(nullable NSDictionary<NSString *, id> *)attributes
                   completion:(nullable void (^)(BOOL))completion {
    [self mp_logAutomaticScreen:screenName attributes:attributes controller:nil scene:nil completion:completion];
}

- (void)mp_logAutomaticScreen:(NSString *)screenName
                   attributes:(nullable NSDictionary<NSString *, id> *)attributes
                   controller:(nullable UIViewController *)controller
                        scene:(nullable UIWindowScene *)scene
                   completion:(nullable void (^)(BOOL))completion {
    if (screenName.length == 0) {
        if (completion) {
            completion(NO);
        }
        return;
    }
    MPEvent *event = [[MPEvent alloc] initWithName:screenName type:MPEventTypeNavigation];
    NSMutableDictionary<NSString *, id> *merged = attributes ? [attributes mutableCopy] : [NSMutableDictionary dictionary];
    merged[@"is_auto_page_view"] = @"true";
    event.customAttributes = [merged copy];
    event.shouldUploadEvent = YES;
    [self mp_logScreenEvent:event
                     origin:MPScreenLoggingOriginAutomatic
                 controller:controller
                      scene:scene
                 completion:completion];
}

- (nullable NSString *)mp_logSwiftUIClaimScreen:(NSString *)screenName
                                     attributes:(nullable NSDictionary<NSString *, id> *)attributes
                                     controller:(nullable UIViewController *)controller
                                          scene:(nullable UIWindowScene *)scene
                                     completion:(nullable void (^)(BOOL))completion {
    if (screenName.length == 0) {
        if (completion) {
            completion(NO);
        }
        return nil;
    }
    MPEvent *event = [[MPEvent alloc] initWithName:screenName type:MPEventTypeNavigation];
    event.customAttributes = attributes.count > 0 ? [attributes copy] : nil;
    event.shouldUploadEvent = YES;
    return [self mp_logScreenEvent:event
                            origin:MPScreenLoggingOriginSwiftUIClaim
                        controller:controller
                             scene:scene
                        completion:completion];
}

- (nullable NSString *)mp_logWrapperScreen:(NSString *)screenName
                                attributes:(nullable NSDictionary<NSString *, id> *)attributes
                                controller:(nullable UIViewController *)controller
                                     scene:(nullable UIWindowScene *)scene
                                completion:(nullable void (^)(BOOL))completion {
    if (self.isRetiring || screenName.length == 0) {
        if (completion) {
            completion(NO);
        }
        return nil;
    }
    MPEvent *event = [[MPEvent alloc] initWithName:screenName type:MPEventTypeNavigation];
    NSDictionary<NSString *, id> *sanitized = [MPAutoScreenTracker sanitizedWrapperAttributes:attributes];
    NSMutableDictionary<NSString *, id> *merged = sanitized ? [sanitized mutableCopy] : [NSMutableDictionary dictionary];
    merged[@"is_auto_page_view"] = @"true";
    event.customAttributes = [merged copy];
    if (![event.customAttributes[@"is_auto_page_view"] isEqual:@"true"]) {
        event.customAttributes = @{ @"is_auto_page_view": @"true" };
    }
    event.shouldUploadEvent = YES;
    return [self mp_logScreenEvent:event
                            origin:MPScreenLoggingOriginWrapper
                        controller:controller
                             scene:scene
                        completion:completion];
}

- (void)mp_reportWrapperRoute:(nullable NSString *)screenName
                     routeKey:(nullable NSString *)routeKey
                   attributes:(nullable NSDictionary<NSString *, id> *)attributes
               hostController:(UIViewController *)hostController {
    if (![NSThread isMainThread]) {
        MPILogDebug(@"Ignoring wrapper route report: must be called on the main thread.");
        return;
    }
    if (self.isRetiring) {
        return;
    }
    MPStateMachine_PRIVATE *reportingStateMachine = (MPStateMachine_PRIVATE *)self.stateMachine;
    if (reportingStateMachine == nil) {
        return;
    }
    UIWindowScene *scene = [hostController isKindOfClass:[UIViewController class]]
        ? hostController.viewIfLoaded.window.windowScene
        : nil;
    [[MPAutoScreenTracker shared] reportWrapperRouteWithName:screenName
                                                    routeKey:routeKey
                                                  attributes:attributes
                                                  controller:hostController
                                                       scene:scene
                                                stateMachine:reportingStateMachine];
}

- (BOOL)mp_isAutoScreenTrackingActive {
    return [[MPAutoScreenTracker shared] isAutoScreenTrackingActive];
}

- (nullable id)mp_addAutoScreenEnabledObserver:(void (^)(BOOL active))observer {
    return [[MPAutoScreenTracker shared] addAutoScreenEnabledObserver:observer];
}

- (void)mp_removeAutoScreenEnabledObserver:(nullable id)token {
    [[MPAutoScreenTracker shared] removeAutoScreenEnabledObserver:token];
}

static id MPSwiftUIAttr(NSDictionary *attrs, NSString *key, Class cls) {
    id val = attrs[key];
    return [val isKindOfClass:cls] ? val : nil;
}

- (void)mp_claimSwiftUIScreen:(NSString *)screenName attributes:(nullable NSDictionary<NSString *, id> *)attributes {
    static NSString *const kKeys[6] = {
        @"__mp_swiftui_controller", @"__mp_swiftui_scene", @"__mp_swiftui_no_track",
        @"__mp_swiftui_release_claim", @"__mp_swiftui_claim_name", @"__mp_swiftui_claim_id"
    };
    UIViewController *controller = MPSwiftUIAttr(attributes, kKeys[0], [UIViewController class]);
    UIWindowScene *scene = MPSwiftUIAttr(attributes, kKeys[1], [UIWindowScene class]);
    NSString *claimId = MPSwiftUIAttr(attributes, kKeys[5], [NSString class]);
    if (screenName.length == 0) {
        NSNumber *opening = MPSwiftUIAttr(attributes, @"__mp_swiftui_opening", [NSNumber class]);
        if (opening != nil) {
            // 0: stopped opening, 1: built, 2: appeared.
            if (opening.integerValue > 0 && claimId != nil) {
                [MPAutoScreenTracker swiftUIScreenIsOpening:claimId appeared:opening.integerValue > 1];
            } else {
                [MPAutoScreenTracker swiftUIScreenStoppedOpening:claimId];
            }
            return;
        }
        NSNumber *noTrack = MPSwiftUIAttr(attributes, kKeys[2], [NSNumber class]);
        if (noTrack != nil) {
            if (controller != nil) {
                [[MPAutoScreenTracker shared] setNoTrack:noTrack.boolValue forController:controller];
            }
            return;
        }
        NSNumber *release = MPSwiftUIAttr(attributes, kKeys[3], [NSNumber class]);
        if (release.boolValue && controller != nil) {
            NSString *releaseName = MPSwiftUIAttr(attributes, kKeys[4], [NSString class]);
            [[MPAutoScreenTracker shared] releaseSwiftUIScreenClaimWithName:releaseName
                                                                    claimId:claimId
                                                              forController:controller
                                                                      scene:scene];
        }
        return;
    }
    if (self.stateMachine.optOut) {
        [MPAutoScreenTracker swiftUIScreenStoppedOpening:claimId];
        return;
    }
    NSDictionary<NSString *, id> *cleanAttributes = nil;
    if (attributes.count > 0) {
        NSMutableDictionary<NSString *, id> *filtered = [attributes mutableCopy];
        for (NSUInteger i = 0; i < 6; i++) {
            [filtered removeObjectForKey:kKeys[i]];
        }
        cleanAttributes = filtered.count > 0 ? [filtered copy] : nil;
    }
    uint64_t claimToken = [[MPAutoScreenTracker shared] claimSwiftUIScreenWithName:screenName
                                                                           claimId:claimId
                                                                        attributes:cleanAttributes
                                                                        controller:controller
                                                                             scene:scene];
    NSString *screenViewId = [self mp_logSwiftUIClaimScreen:screenName
                                                 attributes:cleanAttributes
                                                 controller:controller
                                                      scene:scene
                                                 completion:^(BOOL succeeded) {
        if (succeeded) {
            [[MPAutoScreenTracker shared] commitSwiftUIScreenClaimWithToken:claimToken controller:nil scene:nil];
        } else {
            [[MPAutoScreenTracker shared] rollbackSwiftUIScreenClaimWithToken:claimToken controller:nil scene:nil];
        }
    }];
    [MPAutoScreenTracker swiftUIScreenWasClaimed:claimId controller:controller screenViewId:screenViewId];
}

- (nullable NSString *)mp_logScreenEvent:(MPEvent *)event
                                  origin:(MPScreenLoggingOrigin)origin
                              controller:(nullable UIViewController *)controller
                                   scene:(nullable UIWindowScene *)scene
                              completion:(nullable void (^)(BOOL))completion {
    [self.rokt logRoktApiDiagnostic:@"LOG_SCREEN"];
    if (event != nil && origin == MPScreenLoggingOriginNativeManual && !self.stateMachine.optOut) {
        [self.stateMachine recordNativeManualScreenLogging];
        [[MPAutoScreenTracker shared] notifyAutoScreenActiveStateDidChange];
    }
    if (event != nil) {
        event.messageType = MPMessageTypeScreenView;
        [event endTiming];
        if (event.type != MPEventTypeNavigation) {
            event.type = MPEventTypeNavigation;
        }
    }
    MPEvent *eventSnapshot = [event copy];
    if (eventSnapshot != nil) {
        eventSnapshot.shouldBeginSession = event.shouldBeginSession;
    }
    NSString *capturedScreenViewId = nil;
    if (eventSnapshot.shouldUploadEvent && !self.stateMachine.optOut) {
        id rawCallerId = eventSnapshot.customAttributes[@"screen_view_id"];
        NSString *callerId = [rawCallerId isKindOfClass:[NSString class]] ? [(NSString *)rawCallerId copy] : nil;
        if (controller != nil) {
            capturedScreenViewId = [self.stateMachine mintOrAdoptScreenViewIdWithCallerId:callerId
                                                                               controller:controller
                                                                                    scene:scene];
        } else {
            capturedScreenViewId = [self.stateMachine mintOrAdoptScreenViewIdWithCallerId:callerId];
        }
    } else if (eventSnapshot != nil && !eventSnapshot.shouldUploadEvent) {
        [self.stateMachine clearScreenViewIdForNonUploadedScreen];
    }
    [executor executeOnMessage: ^{
        [self.backendController logScreen:eventSnapshot
                             screenViewId:capturedScreenViewId
                        completionHandler:^(MPEvent *loggedEvent, MPExecStatus execStatus) {
                            if (event != nil && [self.backendController.eventSet containsObject:event]) {
                                [self.backendController.eventSet removeObject:event];
                            }
                            [self logScreenCallback:loggedEvent execStatus:execStatus origin:origin];
                            if (completion) {
                                completion(execStatus == MPExecStatusSuccess);
                            }
                        }];
    }];
    return capturedScreenViewId;
}

- (void)logScreen:(NSString *)screenName eventInfo:(NSDictionary<NSString *, id> *)eventInfo {
    [self logScreen:screenName eventInfo:eventInfo shouldUploadEvent:YES];
}

- (void)logScreen:(NSString *)screenName eventInfo:(NSDictionary<NSString *, id> *)eventInfo shouldUploadEvent:(BOOL)shouldUploadEvent {
    if (screenName.length == 0) {
        [logger error:@"Screen name is required."];
        return;
    }
    
    MPEvent *event = [self.backendController eventWithName:screenName];
    if (!event) {
        event = [[MPEvent alloc] initWithName:screenName type:MPEventTypeNavigation];
    }
    
    event.customAttributes = eventInfo;
    event.shouldUploadEvent = shouldUploadEvent;
    
    [self logScreenEvent:event];
}

- (void)setATTStatus:(MPATTAuthorizationStatus)status withATTStatusTimestampMillis:(NSNumber *)attStatusTimestampMillis {
    [self.rokt logRoktApiDiagnostic:@"SET_ATT_STATUS"];
    NSNumber *currentStatus = self.stateMachine.attAuthorizationStatus;
    if (currentStatus == nil || currentStatus.integerValue != status) {
        self.stateMachine.attAuthorizationStatus = @(status);
        if (attStatusTimestampMillis != nil) {
            self.stateMachine.attAuthorizationTimestamp = attStatusTimestampMillis;
        }
    }
    
    // Forward to kits
    [executor executeOnMain: ^{
        NSNumber *parameter0 = @(status);
        NSObject *parameter1 = attStatusTimestampMillis ?: [NSNull null];
        MPForwardQueueParameters *parameters = [[MPForwardQueueParameters alloc] initWithParameters:@[parameter0, parameter1]];
        [self.kitContainer forwardSDKCall:@selector(setATTStatus:withATTStatusTimestampMillis:)
                                    event:nil
                               parameters:parameters
                              messageType:MPMessageTypeUnknown
                                 userInfo:nil
        ];
    }];
}

#pragma mark Attribution
- (nullable NSDictionary<NSNumber *, MPAttributionResult *> *)attributionInfo {
    [self.rokt logRoktApiDiagnostic:@"GET_ATTRIBUTION_INFO"];
    return [[(MPKitContainer_PRIVATE *)self.kitContainer attributionInfo] copy];
}

#pragma mark Error, Exception, and Crash Handling
- (void)leaveBreadcrumb:(NSString *)breadcrumbName {
    [self leaveBreadcrumb:breadcrumbName eventInfo:nil];
}

- (void)leaveBreadcrumbCallback:(MPEvent *)event execStatus:(MPExecStatus)execStatus {
    if (execStatus == MPExecStatusSuccess) {
        NSString *message = [NSString stringWithFormat:@"Left breadcrumb: %@", event];
        [logger debug:message];

        MPDataPlanFilter *filter = self.dataPlanFilter;
        BOOL dataPlanFiltered = (filter != nil);
        MPEvent *kitEvent = dataPlanFiltered ? [filter transformEventForEvent:event] : event;
        if (kitEvent) {
            [executor executeOnMain: ^{
                MPEvent *eventToForward = kitEvent;
                if (!dataPlanFiltered && self.dataPlanFilter != nil) {
                    eventToForward = [self.dataPlanFilter transformEventForEvent:kitEvent];
                    if (!eventToForward) {
                        NSString *message = [NSString stringWithFormat:@"Blocked breadcrumb event from kits: %@", kitEvent];
                        [logger debug:message];
                        return;
                    }
                }
                // Forwarding calls to kits
                [self.kitContainer forwardSDKCall:@selector(leaveBreadcrumb:)
                                            event:eventToForward
                                       parameters:nil
                                      messageType:MPMessageTypeBreadcrumb
                                         userInfo:nil
                ];
            }];
        } else {
            NSString *message = [NSString stringWithFormat:@"Blocked breadcrumb event from kits: %@", event];
            [logger debug:message];
        }
    }
}

- (void)leaveBreadcrumb:(NSString *)breadcrumbName eventInfo:(NSDictionary<NSString *, id> *)eventInfo {
    [self.rokt logRoktApiDiagnostic:@"LEAVE_BREADCRUMB"];
    if (!breadcrumbName) {
        [logger error:@"Breadcrumb name is required."];
        return;
    }
    
    MPEvent *event = [self.backendController eventWithName:breadcrumbName];
    if (!event) {
        event = [[MPEvent alloc] initWithName:breadcrumbName type:MPEventTypeOther];
    }
    
    event.customAttributes = eventInfo;
    
    if (!event.timestamp) {
        event.timestamp = [NSDate date];
    }
    
    [executor executeOnMessage: ^{
        [self.backendController leaveBreadcrumb:event
                              completionHandler:^(MPEvent *event, MPExecStatus execStatus) {
                                [self leaveBreadcrumbCallback:event execStatus:execStatus];
                              }];
    }];
}

- (void)logError:(NSString *)message {
    [self logError:message eventInfo:nil];
}

- (void)logErrorCallback:(NSDictionary<NSString *,id> * _Nullable)eventInfo execStatus:(MPExecStatus)execStatus message:(NSString *)message {
    if (execStatus == MPExecStatusSuccess) {
        NSString *debugMessage = [NSString stringWithFormat:@"Logged error with message: %@", message];
        [logger debug:debugMessage];
        
        // Forwarding calls to kits
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:message];
        [queueParameters addParameter:eventInfo];
        
        [self.kitContainer forwardSDKCall:@selector(logError:eventInfo:)
                                    event:nil
                               parameters:queueParameters
                              messageType:MPMessageTypeUnknown
                                 userInfo:nil
        ];
    }
}

- (void)logError:(NSString *)message eventInfo:(NSDictionary<NSString *, id> *)eventInfo {
    [self.rokt logRoktApiDiagnostic:@"LOG_ERROR"];
    if ([message isEqual: @""]) {
        NSString *message = [NSString stringWithFormat:@"'message' is required for %@", NSStringFromSelector(_cmd)];
        [logger error:message];
        return;
    }
    
    [executor executeOnMessage: ^{
        [self.backendController logError:message
                               exception:nil
                          topmostContext:nil
                               eventInfo:eventInfo
                       completionHandler:^(NSString *message, MPExecStatus execStatus) {
                            [self logErrorCallback:eventInfo execStatus:execStatus message:message];
                       }];
    }];
}

- (void)logException:(NSException *)exception {
    [self logException:exception topmostContext:nil];
}

- (void)logExceptionCallback:(NSException * _Nonnull)exception execStatus:(MPExecStatus)execStatus message:(NSString *)message topmostContext:(id _Nullable)topmostContext {
    if (execStatus == MPExecStatusSuccess) {
        NSString *debugMessage = [NSString stringWithFormat:@"Logged exception name: %@, reason: %@, topmost context: %@", message, exception.reason, topmostContext];
        [logger debug:debugMessage];
        
        // Forwarding calls to kits
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:exception];
        
        [self.kitContainer forwardSDKCall:@selector(logException:)
                                    event:nil
                               parameters:queueParameters
                              messageType:MPMessageTypeUnknown
                                 userInfo:nil
        ];
    }
}

- (void)logException:(NSException *)exception topmostContext:(id)topmostContext {
    [self.rokt logRoktApiDiagnostic:@"LOG_EXCEPTION"];
    [executor executeOnMessage: ^{
        [self.backendController logError:nil
                               exception:exception
                          topmostContext:topmostContext
                               eventInfo:nil
                       completionHandler:^(NSString *message, MPExecStatus execStatus) {
                            [self logExceptionCallback:exception execStatus:execStatus message:message topmostContext:topmostContext];
                       }];
    }];
}

- (void)logCrashCallback:(MPExecStatus)execStatus message:(NSString * _Nullable)message {
    if (execStatus == MPExecStatusSuccess) {
        NSString *debugMessage = [NSString stringWithFormat:@"Logged crash with message: %@", message];
        [logger debug:debugMessage];
    }
}

- (void)logCrash:(nullable NSString *)message
      stackTrace:(nullable NSString *)stackTrace
   plCrashReport:(NSString *)plCrashReport
{
    [self.rokt logRoktApiDiagnostic:@"LOG_CRASH"];
    if (self.optOut) {
        return;
    }
    if (!plCrashReport) {
        NSString *message = [NSString stringWithFormat:@"'plCrashReport' is required for %@", NSStringFromSelector(_cmd)];
        [logger error:message];
        return;
    }
    
    [executor executeOnMessage: ^{
        [self.backendController logCrash:message
                              stackTrace:stackTrace
                           plCrashReport:plCrashReport
                       completionHandler:^(NSString * _Nullable message, MPExecStatus execStatus) {
            [self logCrashCallback:execStatus message:message];
        }];
    }];
}

#pragma mark eCommerce transactions
- (void)logCommerceEventCallback:(MPCommerceEvent *)commerceEvent execStatus:(MPExecStatus)execStatus {
    if (execStatus == MPExecStatusSuccess) {
    } else {
        NSString *message = [NSString stringWithFormat:@"Failed to log commerce event: %@", commerceEvent];
        [logger debug:message];
    }
}

- (void)logCommerceEvent:(MPCommerceEvent *)commerceEvent {
    [self.rokt logRoktApiDiagnostic:@"LOG_COMMERCE_EVENT"];
    [self logCommerceEventWithoutDiagnostic:commerceEvent];
}

- (void)logCommerceEventWithoutDiagnostic:(MPCommerceEvent *)commerceEvent {
    if (!commerceEvent.timestamp) {
        commerceEvent.timestamp = [NSDate date];
    }
    
    [executor executeOnMessage: ^{
        [self.backendController logCommerceEvent:commerceEvent
                               completionHandler:^(MPCommerceEvent *commerceEvent, MPExecStatus execStatus) {
            [self logCommerceEventCallback:commerceEvent execStatus:execStatus];
        }];
        
        MPCommerceEvent *kitEvent = self.dataPlanFilter != nil ? [self.dataPlanFilter transformEventForCommerceEvent:commerceEvent] : commerceEvent;
        if (kitEvent) {
            // Forwarding calls to kits
            [self.kitContainer forwardCommerceEventCall:kitEvent];
        } else {
            NSString *message = [NSString stringWithFormat:@"Blocked commerce event from kits: %@", commerceEvent];
            [logger debug:message];
        }
    }];
}

- (void)logLTVIncrease:(double)increaseAmount eventName:(NSString *)eventName {
    [self logLTVIncrease:increaseAmount eventName:eventName eventInfo:nil];
}

- (void)logLTVIncreaseCallback:(MPEvent *)event increaseAmount:(double)increaseAmount execStatus:(MPExecStatus)execStatus {
    if (execStatus == MPExecStatusSuccess) {
        MPDataPlanFilter *filter = self.dataPlanFilter;
        BOOL dataPlanFiltered = (filter != nil);
        MPEvent *kitEvent = dataPlanFiltered ? [filter transformEventForEvent:event] : event;
        if (kitEvent) {
            [executor executeOnMain: ^{
                MPEvent *eventToForward = kitEvent;
                if (!dataPlanFiltered && self.dataPlanFilter != nil) {
                    eventToForward = [self.dataPlanFilter transformEventForEvent:kitEvent];
                    if (!eventToForward) {
                        NSString *message = [NSString stringWithFormat:@"Blocked LTV increase event from kits: %@", kitEvent];
                        [logger debug:message];
                        return;
                    }
                }
                // Forwarding calls to kits
                MPForwardQueueParameters *parameters = [[MPForwardQueueParameters alloc] init];
                [parameters addParameter:@(increaseAmount)];
                [self.kitContainer forwardSDKCall:@selector(logLTVIncrease:event:)
                                                                     event:eventToForward
                                                                parameters:parameters
                                                               messageType:MPMessageTypeUnknown
                                                                  userInfo:nil
                ];
            }];
        } else {
            NSString* message = [NSString stringWithFormat:@"Blocked LTV increase event from kits: %@", event];
            [logger debug:message];
        }
    }
}

- (void)logLTVIncrease:(double)increaseAmount eventName:(NSString *)eventName eventInfo:(NSDictionary<NSString *, id> *)eventInfo {
    [self.rokt logRoktApiDiagnostic:@"LOG_LTV_INCREASE"];
    NSMutableDictionary *eventDictionary = [@{@"$Amount":@(increaseAmount),
                                              kMPMethodName:@"LogLTVIncrease"}
                                            mutableCopy];
    
    if (eventInfo) {
        [eventDictionary addEntriesFromDictionary:eventInfo];
    }
    
    MPEvent *event = [[MPEvent alloc] initWithName:eventName type:MPEventTypeTransaction];
    event.customAttributes = eventDictionary;
    
    [self.backendController logEvent:event
                   completionHandler:^(MPEvent *event, MPExecStatus execStatus) {
        [self logLTVIncreaseCallback:event increaseAmount:increaseAmount execStatus:execStatus];
    }];
}

#pragma mark Extensions
+ (BOOL)registerExtension:(nonnull id<MPExtensionProtocol>)extension {
    NSAssert(extension != nil, @"Required parameter. It cannot be nil.");
    BOOL registrationSuccessful = NO;
    
    if ([extension conformsToProtocol:@protocol(MPExtensionKitProtocol)]) {
        registrationSuccessful = [MPKitContainer_PRIVATE registerKit:(id<MPExtensionKitProtocol>)extension];
    }
    
    return registrationSuccessful;
}

#pragma mark Integration attributes
- (nonnull MPKitExecStatus *)setIntegrationAttributes:(nonnull NSDictionary<NSString *, NSString *> *)attributes forKit:(nonnull NSNumber *)integrationId {
    [self.rokt logRoktApiDiagnostic:@"SET_INTEGRATION_ATTRIBUTES"];
    __block MPKitReturnCode returnCode = MPKitReturnCodeSuccess;

    MPIntegrationAttributes *integrationAttributes = [[MPIntegrationAttributes alloc] initWithIntegrationId:integrationId attributes:attributes];
    
    if (integrationAttributes) {
        [executor executeOnMessage: ^{
        [[MParticle sharedInstance].persistenceAdapter saveIntegrationAttributes:integrationAttributes];
        }];
        
    } else {
        returnCode = MPKitReturnCodeRequirementsNotMet;
    }
    
    return [[MPKitExecStatus alloc] initWithSDKCode:integrationId returnCode:returnCode forwardCount:0];
}

- (nonnull MPKitExecStatus *)clearIntegrationAttributesForKit:(nonnull NSNumber *)integrationId {
    [self.rokt logRoktApiDiagnostic:@"CLEAR_INTEGRATION_ATTRIBUTES"];
    [executor executeOnMessage: ^{
        [[MParticle sharedInstance].persistenceAdapter deleteIntegrationAttributesForIntegrationId:integrationId];
    }];

    return [[MPKitExecStatus alloc] initWithSDKCode:integrationId returnCode:MPKitReturnCodeSuccess forwardCount:0];
}

- (nullable NSDictionary *)integrationAttributesForKit:(nonnull NSNumber *)integrationId {
    [self.rokt logRoktApiDiagnostic:@"GET_INTEGRATION_ATTRIBUTES"];
    return [[MParticle sharedInstance].persistenceAdapter fetchIntegrationAttributesForId:integrationId];
}

#pragma mark Kits

- (void)onKitsInitialized:(void(^)(void))block {
    [self.rokt logRoktApiDiagnostic:@"ON_KITS_INITIALIZED"];
    BOOL kitsInitialized = [(MPKitContainer_PRIVATE *)self.kitContainer kitsInitialized];
    if (kitsInitialized) {
        block();
    } else {
        [self.kitsInitializedBlocks addObject:[block copy]];
    }
}

- (void)executeKitsInitializedBlocks {
    [self.kitsInitializedBlocks enumerateObjectsUsingBlock:^(void (^block)(void), NSUInteger idx, BOOL * _Nonnull stop) {
        block();
    }];
    [self.kitsInitializedBlocks removeAllObjects];
}

- (BOOL)isKitActive:(nonnull NSNumber *)kitCode {
    [self.rokt logRoktApiDiagnostic:@"IS_KIT_ACTIVE"];
    return [self.kitActivity isKitActive:kitCode];
}

- (nullable id const)kitInstance:(nonnull NSNumber *)kitCode {
    [self.rokt logRoktApiDiagnostic:@"GET_KIT_INSTANCE"];
    return [self.kitActivity kitInstance:kitCode];
}

- (void)kitInstance:(NSNumber *)kitCode completionHandler:(void (^)(id _Nullable kitInstance))completionHandler {
    [self.rokt logRoktApiDiagnostic:@"GET_KIT_INSTANCE_ASYNC"];
    BOOL isValidKitCode = [kitCode isKindOfClass:[NSNumber class]];
    BOOL isValidCompletionHandler = completionHandler != nil;
    NSAssert(isValidKitCode, @"The value in kitCode is not valid. See MPKitInstance.");
    NSAssert(isValidCompletionHandler, @"The parameter completionHandler is required.");
    
    if (!isValidKitCode || !isValidCompletionHandler) {
        return;
    }
    
    [self.kitActivity kitInstance:kitCode withHandler:completionHandler];
}

- (void)logNetworkPerformanceCallback:(MPExecStatus)execStatus {
    if (execStatus == MPExecStatusSuccess) {
        [logger debug:@"Logged network performance measurement"];
    }
}

- (void)logNetworkPerformance:(NSString *)urlString httpMethod:(NSString *)httpMethod startTime:(NSTimeInterval)startTime duration:(NSTimeInterval)duration bytesSent:(NSUInteger)bytesSent bytesReceived:(NSUInteger)bytesReceived {
    [self.rokt logRoktApiDiagnostic:@"LOG_NETWORK_PERFORMANCE"];
    NSURL *url = [NSURL URLWithString:urlString];
    NSURLRequest *urlRequest = [NSURLRequest requestWithURL:url];
    MPNetworkPerformance *networkPerformance = [[MPNetworkPerformance alloc] initWithURLRequest:urlRequest networkMeasurementMode:MPNetworkMeasurementModePreserveQuery];
    networkPerformance.httpMethod = httpMethod;
    networkPerformance.startTime = startTime;
    networkPerformance.elapsedTime = duration;
    networkPerformance.bytesOut = bytesSent;
    networkPerformance.bytesIn = bytesReceived;
    
    [executor executeOnMessage: ^{
        [self.backendController logNetworkPerformanceMeasurement:networkPerformance
                                               completionHandler:^(MPNetworkPerformance *networkPerformance, MPExecStatus execStatus) {
                                                    [self logNetworkPerformanceCallback:execStatus];
                                               }];
        
    }];
}

#pragma mark Session management
- (NSNumber *)incrementSessionAttribute:(NSString *)key byValue:(NSNumber *)value {
    [self.rokt logRoktApiDiagnostic:@"INCREMENT_SESSION_ATTRIBUTE"];
    if (self.optOut) {
        return @0;
    }
    [executor executeOnMessage: ^{
        if (self.optOut) {
            return;
        }
        NSNumber *newValue = [self.backendController incrementSessionAttribute:[MParticle sharedInstance].stateMachine.currentSession key:key byValue:value];
        NSString *message = [NSString stringWithFormat:@"Session attribute %@ incremented by %@. New value: %@", key, value, newValue];
        [logger debug:message];
    }];
    
    return @0;
}

- (void)setSessionAttribute:(NSString *)key value:(id)value {
    [self.rokt logRoktApiDiagnostic:@"SET_SESSION_ATTRIBUTE"];
    if (self.optOut) {
        return;
    }
    [executor executeOnMessage: ^{
        MPExecStatus execStatus = [self.backendController setSessionAttribute:[MParticle sharedInstance].stateMachine.currentSession key:key value:value];
        if (execStatus == MPExecStatusSuccess) {
            NSString *message = [NSString stringWithFormat:@"Set session attribute - %@:%@", key, value];
            [logger debug:message];
        } else if (execStatus != MPExecStatusOptOut) {
            NSString *message = [NSString stringWithFormat:@"Could not set session attribute - %@:%@\n Reason: %@", key, value, [MPExecStatusFormatter descriptionForExecStatus:execStatus]];
            [logger error:message];
        }
    }];
}

- (void)beginSession {
    [self.rokt logRoktApiDiagnostic:@"BEGIN_SESSION"];
    if (self.backendController.tempSession != nil || self.backendController.session != nil) {
        return;
    }
    [self.backendController createTempSession];
    NSDate *date = [NSDate date];
    [executor executeOnMessage: ^{
        [self.backendController beginSessionWithIsManual:YES date:date];
    }];
}

- (void)endSession {
    [self.rokt logRoktApiDiagnostic:@"END_SESSION"];
    [executor executeOnMessage: ^{
        if (self.backendController.session == nil) {
            return;
        }
        [self.backendController endSessionWithIsManual:YES];
    }];
}

- (void)upload {
    [self.rokt logRoktApiDiagnostic:@"UPLOAD"];
    __weak MParticle *weakSelf = self;
    
    [executor executeOnMessage: ^{
        __strong MParticle *strongSelf = weakSelf;
        
        MPExecStatus execStatus = [strongSelf.backendController waitForKitsAndUploadWithCompletionHandler:nil];
        
        if (execStatus == MPExecStatusSuccess) {
            [logger debug:@"Forcing Upload"];
        } else {
            NSString *message = [NSString stringWithFormat:@"Could not upload data: %@", [MPExecStatusFormatter descriptionForExecStatus:execStatus]];
            [logger error:message];
        }
    }];
}

#pragma mark Surveys
- (NSString *)surveyURL:(MPSurveyProvider)surveyProvider {
    [self.rokt logRoktApiDiagnostic:@"GET_SURVEY_URL"];
    NSMutableDictionary *userAttributes = nil;
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    NSDictionary *savedUserAttributes = userDefaults[kMPUserAttributeKey];
    if (savedUserAttributes) {
        userAttributes = [[NSMutableDictionary alloc] initWithCapacity:savedUserAttributes.count];
        NSEnumerator *attributeEnumerator = [savedUserAttributes keyEnumerator];
        NSString *key;
        id value;
        Class NSStringClass = [NSString class];
        
        while ((key = [attributeEnumerator nextObject])) {
            value = savedUserAttributes[key];
            
            if ([value isKindOfClass:NSStringClass]) {
                if (![savedUserAttributes[key] isEqualToString:kMPNullUserAttributeString]) {
                    userAttributes[key] = value;
                }
            } else {
                userAttributes[key] = value;
            }
        }
    }
    
    __block NSString *surveyURL = nil;
    [executor executeOnMain: ^{
        [self.kitContainer forwardSDKCall:@selector(surveyURLWithUserAttributes:)
                           userAttributes:userAttributes
                               kitHandler:^(id<MPKitProtocol> kit, NSDictionary *forwardAttributes, MPKitConfiguration *kitConfig) {
                FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:[[[MParticle sharedInstance] identity] currentUser] kitConfiguration:kitConfig];
                surveyURL = [kit surveyURLWithUserAttributes:filteredUser.userAttributes];
            }
        ];
    }];
    
    return surveyURL;
}

#pragma mark User Notifications
#if TARGET_OS_IOS == 1 && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_10_0
- (void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification {
    [self.rokt logRoktApiDiagnostic:@"WILL_PRESENT_NOTIFICATION"];
    if (!notification.request.content.userInfo) {
        return;
    }
    [self.appNotificationHandler userNotificationCenter:center willPresentNotification:notification];
}

- (void)userNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)response {
    [self.rokt logRoktApiDiagnostic:@"DID_RECEIVE_NOTIFICATION_RESPONSE"];
    if (!response.notification.request.content.userInfo) {
        return;
    }
    [self.appNotificationHandler userNotificationCenter:center didReceiveNotificationResponse:response];
}
#endif

#pragma mark Web Views
- (BOOL)isValidBridgeName:(NSString *)bridgeName {
    if (bridgeName == nil || ![bridgeName isKindOfClass:[NSString class]] || bridgeName.length == 0) {
        return NO;
    }
    
    NSCharacterSet *alphanumericSet = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890"];
    NSString *result = [bridgeName stringByTrimmingCharactersInSet:alphanumericSet];
    if (![result isEqualToString:@""]) {
        return NO;
    }
    
    return YES;
}

- (NSString *)webviewBridgeValueWithCustomerBridgeName:(NSString *)customerBridgeName {
    if ([self isValidBridgeName:customerBridgeName]) {
        return customerBridgeName;
    }
    
    NSString *kWorkspaceTokenKey = @"wst";
    NSString *serverProvidedValue = [MPUserDefaultsConnector.userDefaults getConfiguration][kWorkspaceTokenKey];
    if ([self isValidBridgeName:serverProvidedValue]) {
        return serverProvidedValue;
    }
    
    return nil;
}

- (NSString *)bridgeVersion {
    NSString *kBridgeVersion = @"2";
    return kBridgeVersion;
}

// The web views passed to initializeWKWebView, each with its own host list (empty for none). The keys are
// weak, so the bridge never keeps a web view alive.
- (NSMapTable<id, NSArray<NSString *> *> *)webviewBridgeHostsByWebView {
    if (_webviewBridgeHostsByWebView == nil) {
        _webviewBridgeHostsByWebView = [NSMapTable weakToStrongObjectsMapTable];
    }
    return _webviewBridgeHostsByWebView;
}

// Every frame in the web view can reach the script message handler, not only the page the app loaded,
// so an embedded third-party frame could drive identity, opt-out and attributes through the bridge.
// A web view's list names the hosts the app trusts, each with its subdomains, and applies to every
// frame, the main frame included. With no list only the main frame may use the bridge: a frame inside
// the page is refused whatever its origin. A page the main frame is sent to, including by a frame
// inside the page after a tap, is still the main frame, so only a list closes that.
- (BOOL)webviewBridgeAllowsHost:(NSString *)host isMainFrame:(BOOL)isMainFrame allowedHosts:(NSArray<NSString *> *)allowedHosts {
    if (allowedHosts.count == 0) {
        return isMainFrame;
    }
    if (![host isKindOfClass:[NSString class]] || host.length == 0) {
        return NO;
    }
    NSString *candidate = host.lowercaseString;
    for (NSString *allowedHost in allowedHosts) {
        if ([candidate isEqualToString:allowedHost] || [candidate hasSuffix:[@"." stringByAppendingString:allowedHost]]) {
            return YES;
        }
    }
    return NO;
}

#if TARGET_OS_IOS == 1
- (void)initializeWKWebView:(WKWebView *)webView bridgeName:(NSString *)bridgeName {
    [self initializeWKWebView:webView bridgeName:bridgeName allowedHosts:nil];
}

- (void)initializeWKWebView:(WKWebView *)webView bridgeName:(NSString *)bridgeName allowedHosts:(NSArray<NSString *> *)allowedHosts {
    [self.rokt logRoktApiDiagnostic:@"REGISTER_WEBVIEW"];
    if (webView == nil) {
        [logger error:@"Unable to initialize webview because the web view is nil"];
        return;
    }
    NSString *bridgeValue = [self webviewBridgeValueWithCustomerBridgeName:bridgeName];
    if (bridgeValue == nil) {
        [logger error:@"Unable to initialize webview due to missing or invalid bridgeName"];
        return;
    }
    NSMutableArray<NSString *> *hosts = [NSMutableArray array];
    for (id host in allowedHosts) {
        if ([host isKindOfClass:[NSString class]] && [host length] > 0) {
            [hosts addObject:[host lowercaseString]];
        }
    }
    // Each web view keeps its own list, so a later call for another web view leaves this one's rule as it is.
    [self.webviewBridgeHostsByWebView setObject:[hosts copy] forKey:webView];
    NSString *bridgeVersion = [self bridgeVersion];
    NSString *handlerName = [NSString stringWithFormat:@"mParticle_%@_v%@", bridgeValue, bridgeVersion];
    WKUserContentController *contentController = webView.configuration.userContentController;
    // Web views built from one configuration share its content controller, which takes one handler per
    // name and raises on a second. A controller that already carries the handler is left as it is:
    // replacing the handler while WebKit creates a popup cuts off the opener's messages.
    @try {
        [contentController addScriptMessageHandler:self name:handlerName];
    } @catch (NSException *exception) {
        if (![exception.name isEqualToString:NSInvalidArgumentException]) {
            @throw;
        }
    }
}

// Updates isIOS flag in JS API to true via webview.
- (void)initializeWKWebView:(WKWebView *)webView {
    [self initializeWKWebView:webView bridgeName:nil];
}

// Process web log event that is raised in iOS hybrid apps that are using WKWebView
- (void)userContentController:(nonnull WKUserContentController *)userContentController didReceiveScriptMessage:(nonnull WKScriptMessage *)message {
    // A web view built from a bridged web view's configuration, such as a popup a frame opens, shares its
    // content controller and so reaches this handler. Only a web view passed to initializeWKWebView may
    // use the bridge.
    WKWebView *webView = message.webView;
    NSArray<NSString *> *allowedHosts = webView != nil ? [self.webviewBridgeHostsByWebView objectForKey:webView] : nil;
    if (allowedHosts == nil) {
        [logger error:@"Ignoring webview bridge message from a web view that was not passed to initializeWKWebView. Pass every web view that should use the bridge, including one that shares a bridged web view's configuration."];
        return;
    }
    WKFrameInfo *frameInfo = message.frameInfo;
    NSString *host = frameInfo.securityOrigin.host;
    if (![self webviewBridgeAllowsHost:host isMainFrame:frameInfo.isMainFrame allowedHosts:allowedHosts]) {
        NSString *errorMessage = allowedHosts.count > 0
            ? [NSString stringWithFormat:@"Ignoring webview bridge message from a frame outside the allowed hosts: %@. The list applies to the main frame too, so it must name the main frame's host.", host]
            : [NSString stringWithFormat:@"Ignoring webview bridge message from a frame other than the main frame: %@. Pass allowedHosts to initializeWKWebView:bridgeName:allowedHosts: to admit frames from hosts the app trusts. The list applies to the main frame too, so it must name the main frame's host.", host];
        [logger error:errorMessage];
        return;
    }

    NSString *body = message.body;
    if (body == nil || ![body isKindOfClass:[NSString class]]) {
        [logger error:@"Unexpected non-string body received from webview bridge"];
        return;
    }
    
    @try {
        NSData *bodyData = [body dataUsingEncoding:NSUTF8StringEncoding];
        if (bodyData == nil) {
            [logger error:@"Unable to create data from webview bridge body string"];
            return;
        }
        
        NSError *error = nil;
        NSDictionary *bodyDictionary = [NSJSONSerialization JSONObjectWithData:bodyData options:kNilOptions error:&error];
        if (error != nil || bodyDictionary == nil || ![bodyDictionary isKindOfClass:[NSDictionary class]]) {
            NSString *message = [NSString stringWithFormat:@"Unable to create dictionary from webview data. error=%@", error];
            [logger error:message];
            return;
        }
        
        NSString *kPathKey = @"path";
        NSString *path = bodyDictionary[kPathKey];
        if (path == nil || ![path isKindOfClass:[NSString class]]) {
            [logger error:@"Unable to retrieve path from webview dictionary"];
            return;
        }
        
        NSString *kValueKey = @"value";
        NSDictionary *value = bodyDictionary[kValueKey];
        if (value == nil || ![value isKindOfClass:[NSDictionary class]]) {
            [logger error:@"Unable to retrieve value from webview dictionary"];
            return;
        }
        
        [self handleWebviewCommand:path dictionary:value];
    } @catch (NSException *e) {
        NSString *message = [NSString stringWithFormat:@"Exception processing WKWebView event: %@", e.reason];
        [logger error:message];
    }
}

// The bridge's dictionary is the page's JSON, so "key" can arrive as a number, a boolean or a container
// where the identity and session APIs declare a string. Such a key raised on the message queue, outside
// the bridge's own exception guard, and the session path hands it to Swift as a String, where another
// type is a crash rather than an exception. A key of another type is logged and the command dropped.
- (nullable NSString *)webviewAttributeKeyFromDictionary:(NSDictionary *)dictionary {
    id key = dictionary[@"key"];
    if (key == nil || (NSNull *)key == [NSNull null]) {
        return nil;
    }
    if (![key isKindOfClass:[NSString class]]) {
        NSString *message = [NSString stringWithFormat:@"Ignoring webview attribute key: expected a string, got %@", [key class]];
        [logger error:message];
        return nil;
    }
    return key;
}

- (void)handleWebviewCommand:(NSString *)command dictionary:(NSDictionary *)dictionary {
    if (!command || ![command isKindOfClass:[NSString class]] || (dictionary && ![dictionary isKindOfClass:[NSDictionary class]])) {
        [logger error:@"Unexpected data received from embedded webview"];
        return;
    }
    
    if ([command hasPrefix:kMParticleWebViewPathLogEvent]) {
        NSNumber *eventDataType = dictionary[@"EventDataType"];
        if (eventDataType == nil || ![eventDataType isKindOfClass:[NSNumber class]]) {
            [logger error:@"Unexpected event data type received from embedded webview"];
            return;
        }
        MPJavascriptMessageType messageType = (MPJavascriptMessageType)[eventDataType integerValue];
        switch (messageType) {
            case MPJavascriptMessageTypePageEvent: {
                if ((NSNull *)dictionary[@"EventName"] != [NSNull null] && [dictionary[@"EventCategory"] isKindOfClass:[NSNumber class]]) {
                    MPEvent *event = [[MPEvent alloc] initWithName:dictionary[@"EventName"] type:(MPEventType)[dictionary[@"EventCategory"] integerValue]];
                    if ((NSNull *)dictionary[@"EventAttributes"] != [NSNull null]) {
                        event.customAttributes = dictionary[@"EventAttributes"];
                    }
                    if ((NSNull *)dictionary[@"CustomFlags"] != [NSNull null]) {
                        NSDictionary *customFlags = dictionary[@"CustomFlags"] ;
                        for (NSString *key in customFlags.allKeys) {
                            NSString *value = customFlags[key];
                            if ([value isKindOfClass:[NSArray class]]) {
                                [event addCustomFlags:(NSArray *)value withKey:key];
                            } else {
                                [event addCustomFlag:value withKey:key];
                            }
                        }
                    }
                    [self logEvent:event];
                }
            }
                break;
                
            case MPJavascriptMessageTypePageView: {
                if ((NSNull *)dictionary[@"EventName"] != [NSNull null]) {
                    MPEvent *event = [[MPEvent alloc] initWithName:dictionary[@"EventName"] type:MPEventTypeNavigation];
                    if ((NSNull *)dictionary[@"EventAttributes"] != [NSNull null]) {
                        event.customAttributes = dictionary[@"EventAttributes"];
                    }
                    if ((NSNull *)dictionary[@"CustomFlags"] != [NSNull null]) {
                        NSDictionary *customFlags = dictionary[@"CustomFlags"] ;
                        for (NSString *key in customFlags.allKeys) {
                            NSString *value = customFlags[key];
                            if ([value isKindOfClass:[NSArray class]]) {
                                [event addCustomFlags:(NSArray *)value withKey:key];
                            } else {
                                [event addCustomFlag:value withKey:key];
                            }
                        }
                    }
                    [self mp_logScreenEvent:event origin:MPScreenLoggingOriginBridge controller:nil scene:nil completion:nil];
                }
            }
                break;
                
            case MPJavascriptMessageTypeCommerce: {
                MPCommerceEvent *event = [MPConvertJS_PRIVATE commerceEvent:dictionary];
                if (event != nil) {
                    [self logEvent:event];
                }
            }
                break;
                
            case MPJavascriptMessageTypeOptOut:
                if ([dictionary[@"OptOut"] isKindOfClass:[NSNumber class]]) {
                    [self setOptOut:[dictionary[@"OptOut"] boolValue]];
                }
                break;
                
            case MPJavascriptMessageTypeSessionStart:
            case MPJavascriptMessageTypeSessionEnd:
            default:
                break;
        }
    } else if ([command hasPrefix:kMParticleWebViewPathIdentify]) {
        MPIdentityApiRequest *request = [MPConvertJS_PRIVATE identityApiRequest:dictionary];
        
        if (!request) {
            NSString *message = [NSString stringWithFormat:@"Unable to create identify request from webview JS dictionary: %@", dictionary];
            [logger error:message];
            return;
        }
        
        [[MParticle sharedInstance].identity identify:request completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
            
        }];
        
        
    } else if ([command hasPrefix:kMParticleWebViewPathLogin]) {
        MPIdentityApiRequest *request = [MPConvertJS_PRIVATE identityApiRequest:dictionary];
        
        if (!request) {
            NSString *message = [NSString stringWithFormat:@"Unable to create login request from webview JS dictionary: %@", dictionary];
            [logger error:message];
            return;
        }
        
        [[MParticle sharedInstance].identity login:request completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
            
        }];
    } else if ([command hasPrefix:kMParticleWebViewPathLogout]) {
        MPIdentityApiRequest *request = [MPConvertJS_PRIVATE identityApiRequest:dictionary];
        
        if (!request) {
            NSString *message = [NSString stringWithFormat:@"Unable to create logout request from webview JS dictionary: %@", dictionary];
            [logger error:message];
            return;
        }
        
        [[MParticle sharedInstance].identity logout:request completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
            
        }];
    } else if ([command hasPrefix:kMParticleWebViewPathModify]) {
        MPIdentityApiRequest *request = [MPConvertJS_PRIVATE identityApiRequest:dictionary];
        
        if (!request) {
            NSString *message = [NSString stringWithFormat:@"Unable to create modify request from webview JS dictionary: %@", dictionary];
            [logger error:message];
            return;
        }
        
        [[MParticle sharedInstance].identity modify:request completion:^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
            
        }];
    } else if ([command hasPrefix:kMParticleWebViewPathSetUserTag]) {
        NSString *key = [self webviewAttributeKeyFromDictionary:dictionary];
        if (key) {
            [self.identity.currentUser setUserTag:key];
        }
    } else if ([command hasPrefix:kMParticleWebViewPathRemoveUserTag]) {
        NSString *key = [self webviewAttributeKeyFromDictionary:dictionary];
        if (key) {
            [self.identity.currentUser removeUserAttribute:key];
        }
    } else if ([command hasPrefix:kMParticleWebViewPathSetUserAttribute]) {
        NSString *key = [self webviewAttributeKeyFromDictionary:dictionary];
        if (!key) {
            [logger error:@"Unexpected user attribute data received from webview"];
            return;
        }
        if (!dictionary[@"value"]) {
            [self.identity.currentUser setUserTag:key];
        } else if ((NSNull *)dictionary[@"value"] != [NSNull null]) {
            [self.identity.currentUser setUserAttribute:key value:dictionary[@"value"]];
        }
    } else if ([command hasPrefix:kMParticleWebViewPathRemoveUserAttribute]) {
        NSString *key = [self webviewAttributeKeyFromDictionary:dictionary];
        if (key) {
            [self.identity.currentUser removeUserAttribute:key];
        }
    } else if ([command hasPrefix:kMParticleWebViewPathSetSessionAttribute]) {
        NSString *key = [self webviewAttributeKeyFromDictionary:dictionary];
        if (!key) {
            [logger error:@"Unexpected session attribute data received from webview"];
            return;
        }
        if ((NSNull *)dictionary[@"value"] != [NSNull null]) {
            [self setSessionAttribute:key value:dictionary[@"value"]];
        }
    }
}

#pragma mark - Manual Notification logging
/**
 Logs a Notification event for a notification that has been reviewed but not acted upon. This is a convenience method for manually logging Notification events; Set trackNotifications to false on MParticleOptions to disable automatic tracking of Notifications and only set Notification manually:
 */
- (void)logNotificationReceivedWithUserInfo:(nonnull NSDictionary *)userInfo {
    [self.rokt logRoktApiDiagnostic:@"LOG_NOTIFICATION"];
    if (userInfo == nil) {
        return;
    }
    [self logNotificationWithUserInfo:userInfo behavior:MPUserNotificationBehaviorReceived andActionIdentifier:nil];
}

/**
 Logs a Notification event for a notification that has been reviewed and acted upon. This is a convenience method for manually logging Notification events; Set trackNotifications to false on MParticleOptions to disable automatic tracking of Notifications and only set Notification manually:
 */
- (void)logNotificationOpenedWithUserInfo:(nonnull NSDictionary *)userInfo andActionIdentifier:(nullable NSString *)actionIdentifier {
    [self.rokt logRoktApiDiagnostic:@"LOG_NOTIFICATION_OPENED"];
    if (userInfo == nil) {
        return;
    }
    [self logNotificationWithUserInfo:userInfo behavior:MPUserNotificationBehaviorRead | MPUserNotificationBehaviorDirectOpen andActionIdentifier:actionIdentifier];
}

/**
 Logs a Notification event. This is a convenience method for manually logging Notification events; Set trackNotifications to false on MParticleOptions to disable automatic tracking of Notifications and only submit Notification events manually:
 */
- (void)logNotificationWithUserInfo:(nonnull NSDictionary *)userInfo behavior:(MPUserNotificationBehavior)behavior andActionIdentifier:(nullable NSString *)actionIdentifier {
    UIApplicationState state = [MPApplication_PRIVATE sharedUIApplication].applicationState;
    
    NSString *stateString = state == UIApplicationStateActive ? kMPPushNotificationStateForeground : kMPPushNotificationStateBackground;
    
    MParticleUserNotification *userNotification = [[MParticleUserNotification alloc] initWithDictionary:userInfo
                                                                                                  state:stateString
                                                                                               behavior:behavior
                                                                                                   mode:MPUserNotificationModeRemote];
    userNotification.actionIdentifier = actionIdentifier;
    
    [self.backendController logUserNotification:userNotification];
}
#endif

#pragma mark - Wrapper SDK Information

/**
 Internal use only. Used by our wrapper SDKs to identify themselves during initialization.
 */
+ (void)_setWrapperSdk_internal:(MPWrapperSdk)wrapperSdk version:(nonnull NSString *)wrapperSdkVersion {
    static dispatch_once_t predicate;
    dispatch_once(&predicate, ^{
        _wrapperSdk = wrapperSdk;
        _wrapperSdkVersion = wrapperSdkVersion;
    });
    
    [executor executeOnMain: ^{
        // Forwarding call to kits
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:@(wrapperSdk)];
        [queueParameters addParameter:wrapperSdkVersion];
        
        SEL roktSelector = @selector(setWrapperSdk:version:);
        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:roktSelector
                                                                  event:nil
                                                             parameters:queueParameters
                                                            messageType:MPMessageTypeUnknown
                                                               userInfo:nil
        ];
    }];
}

+ (MPWrapperSdk)_wrapperSdk_internal {
    return _wrapperSdk;
}

+ (nullable NSString *)_wrapperSdkVersion_internal {
    return _wrapperSdkVersion;
}

@end
