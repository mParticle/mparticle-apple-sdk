#import "MPUserDefaultsConnector.h"
#import "MPAutoScreenTracker.h"
#import "MPBackendController.h"
#import "MPILogger.h"
#import "mParticle.h"
#import "../Kits/MPKitContainer+MParticlePrivate.h"
#import "MPPersistenceUtilities.h"
#import "MPIConstants.h"
#import "MPConsentState.h"
#import "../Kits/MPDataPlanFilter.h"
#import "UploadSettingsUtils.h"
#import "MPForwardRecord.h"
#import "MPKitExecStatus.h"
#if TARGET_OS_IOS == 1
    #import <AdServices/AAAttribution.h>
    #import <UserNotifications/UserNotifications.h>
#endif

@import mParticle_Apple_SDK_Swift;

@interface MParticle ()

@property (nonatomic, strong) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
@property (nonatomic, strong, nonnull) MPBackendController_PRIVATE *backendController;
@property (nonatomic, strong, readonly) MPPersistenceAdapter *persistenceAdapter;
@property (nonatomic, readwrite) MPDataPlanOptions *dataPlanOptions;
@property (nonatomic, readwrite) MPDataPlanFilter *dataPlanFilter;
@property (nonatomic, strong) MParticleOptions *options;
@property (nonatomic, strong, nullable) NSString *dataPlanId;
@property (nonatomic, strong, nullable) NSNumber *dataPlanVersion;
@property (nonatomic, strong, nullable) NSArray<NSDictionary *> *deferredKitConfiguration_PRIVATE;
@property (atomic) BOOL startupIdentifyCompleted;
@property (nonatomic, strong) MParticleWebViewPRIVATE *webView;
@property (nonatomic, strong) MPPersistenceStorePRIVATE *persistenceStore;
@property (nonatomic, strong, nonnull) id<MPNotificationControllerProtocol> notificationController;
+ (dispatch_queue_t)messageQueue;
+ (void)executeOnMessage:(void(^)(void))block;
+ (void)executeOnMain:(void(^)(void))block;
+ (void)executeOnMainSync:(void(^)(void))block;
- (MPLog *)getLogger;
- (void)logKitBatch:(NSString *)batch;
- (void)initializePersistence;
- (void)processDeferredKitConfigurationIfNeeded;

@end

// How long an upload waits for kits, and for the web view's user agent, before going ahead.
static const NSTimeInterval kMPMaximumKitWaitTimeSeconds = 5.0;
static const NSTimeInterval kMPMaximumAgentWaitTimeSeconds = 5.0;

// Re-declared from the deleted MPStateMachine.m: -setIdentity:identityType: is private to
// MParticleUser and only reachable through a class extension.
@interface MParticleUser ()
- (void)setIdentity:(nullable NSString *)identityString identityType:(MPIdentity)identityType;
@end

// Implemented in MPIdentityApi.m.
@interface MPIdentityHTTPErrorResponse ()
- (instancetype)initWithJsonObject:(nullable NSDictionary *)dictionary httpCode:(NSInteger)httpCode;
- (instancetype)initWithCode:(MPIdentityErrorResponseCode)code message:(NSString *)message error:(NSError *)error;
@end

@interface MPForwardRecord ()
@property (nonatomic, strong, readonly) MPForwardRecordPRIVATE *implementation;
- (nonnull instancetype)initWithMessageType:(MPMessageType)messageType execStatus:(nonnull MPKitExecStatus *)execStatus;
@end

@interface MPUserDefaultsConnector()<MPUserDefaultsConnectorProtocol, MPBackendHost, MPNetworkHost, MPAppNotificationHost>

@end

@interface MPConsentState ()
@property (nonatomic, strong) MPConsentStatePRIVATE *implementation;
@end

static MPConsentState *MPConsentStateFromString(NSString *string) {
    MPConsentStatePRIVATE *implementation = [MPConsentSerializationPRIVATE consentStateFromString:string logger:[MParticle.sharedInstance getLogger]];
    if (!implementation) {
        return nil;
    }

    MPConsentState *state = [[MPConsentState alloc] init];
    state.implementation = implementation;
    return state;
}

@implementation MPPersistenceUtilities

+ (NSNumber *)mpId {
    return MPUserDefaults.storedMpId;
}

+ (void)setMpid:(NSNumber *)mpId {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    userDefaults[@"mpid"] = mpId;
    [userDefaults synchronize];
}

+ (MPConsentState *)consentStateForMpid:(NSNumber *)mpid {
    NSString *string = [MPUserDefaultsConnector.userDefaults mpObjectForKey:kMPConsentStateKey userId:mpid];
    return string ? MPConsentStateFromString(string) : nil;
}

+ (void)setConsentState:(MPConsentState *)state forMpid:(NSNumber *)mpid {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    if (!state) {
        [userDefaults removeMPObjectForKey:kMPConsentStateKey userId:mpid];
    } else {
        NSString *string = [MPConsentSerializationPRIVATE stringFromConsentState:state.implementation logger:[MParticle.sharedInstance getLogger]];
        if (!string) {
            return;
        }
        [userDefaults setMPObject:string forKey:kMPConsentStateKey userId:mpid];
    }
    [userDefaults synchronize];
}

+ (MPConsentState *)deviceConsentState {
    NSString *string = [MPUserDefaultsConnector.userDefaults mpObjectForKey:kMPConsentDeviceStateKey userId:@0];
    return string ? MPConsentStateFromString(string) : nil;
}

+ (void)setDeviceConsentState:(MPConsentState *)state {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    if (!state) {
        [userDefaults removeMPObjectForKey:kMPConsentDeviceStateKey userId:@0];
    } else {
        NSString *string = [MPConsentSerializationPRIVATE stringFromConsentState:state.implementation logger:[MParticle.sharedInstance getLogger]];
        if (!string) {
            return;
        }
        [userDefaults setMPObject:string forKey:kMPConsentDeviceStateKey userId:@0];
    }
    [userDefaults synchronize];
}

+ (MPConsentState *)effectiveConsentStateForMpid:(NSNumber *)mpid {
    return self.deviceConsentState
        ?: (mpid != nil ? [self consentStateForMpid:mpid] : nil);
}

+ (NSInteger)maxBytesPerEvent:(NSString *)messageType {
    return [MPPersistenceSchemaPRIVATE maxBytesPerEventForMessageType:messageType];
}

+ (NSInteger)maxBytesPerBatch:(NSString *)messageType {
    return [MPPersistenceSchemaPRIVATE maxBytesPerBatchForMessageType:messageType];
}

@end

@implementation MPUserDefaultsConnector

// Implement MPUserDefaultsConnectorProtocol on the ObjC side to bridge MParticle's
// internals to Swift. Importing the ObjC module from Swift would create a dependency
// cycle. See docs/swift-migration/CONVERSION-RECIPE.md for the boundary constraints.

- (MPStateMachine_PRIVATE*)stateMachine {
    return MParticle.sharedInstance.stateMachine;
}

- (MPIdentityApi*)identity {
    return MParticle.sharedInstance.identity;
}

+ (MPUserDefaults*)userDefaults {
    MPUserDefaultsConnector* connector = [[MPUserDefaultsConnector alloc] init];
    return [MPUserDefaults standardUserDefaultsWithConnector:connector];
}

- (MPLog*)logger {
    MParticle* mparticle = MParticle.sharedInstance;
    MPLog* logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
    logger.customLogger = mparticle.customLogger;
    return logger;
}

#pragma mark MPBackendHost

- (NSString *)dataPlanId {
    return MParticle.sharedInstance.dataPlanId;
}

- (NSNumber *)dataPlanVersion {
    return MParticle.sharedInstance.dataPlanVersion;
}

- (MPLog *)sdkLogger {
    return [MParticle.sharedInstance getLogger];
}

- (NSNumber *)lifetimeValueForMpid:(NSNumber *)mpid {
    return [MPUserDefaultsConnector.userDefaults mpObjectForKey:kMPLifeTimeValueKey userId:mpid] ?: @0;
}

- (MPApplication_PRIVATE *)applicationWithStateMachine:(MPStateMachine_PRIVATE *)stateMachine {
    return [[MPApplication_PRIVATE alloc]
        initWithStateMachine:(id<MPApplicationStateMachineProtocol>)stateMachine
        userDefaults:(id<MPApplicationMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults
        environment:[MPStateMachine_PRIVATE environment]
        deploymentTarget:__IPHONE_OS_VERSION_MIN_REQUIRED
        buildSDK:__IPHONE_OS_VERSION_MAX_ALLOWED];
}

- (NSDictionary *)applicationInfoWithStateMachine:(MPStateMachine_PRIVATE *)stateMachine {
    return [[self applicationWithStateMachine:stateMachine] dictionaryRepresentation];
}

- (NSDictionary *)deviceInfoForMpid:(NSNumber *)mpid {
    MParticle *mparticle = MParticle.sharedInstance;
    MPDevice *device = [[MPDevice alloc]
        initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)mparticle.stateMachine
        userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults
        identity:(id<MPIdentityApiMPDeviceProtocol>)mparticle.identity
        logger:[mparticle getLogger]];
    return [device dictionaryRepresentationWithMpid:mpid];
}

- (NSString *)advertiserIDForMpid:(NSNumber *)mpid {
    return [MParticle.sharedInstance.identity getUser:mpid].identities[@(MPIdentityIOSAdvertiserId)];
}

- (NSDictionary *)consentForMpid:(NSNumber *)mpid {
    MPConsentState *consent = [MPPersistenceUtilities effectiveConsentStateForMpid:mpid];
    return consent ? [MPConsentSerializationPRIVATE serverDictionaryFromConsentState:consent.implementation] : nil;
}

- (id)transformBatch:(NSDictionary *)batch {
    MParticle *mparticle = MParticle.sharedInstance;
    return mparticle.options.onCreateBatch ? mparticle.options.onCreateBatch(batch) : batch;
}

- (NSString *)sdkVersion {
    return kMParticleSDKVersion;
}

- (BOOL)automaticSessionTracking {
    return MParticle.sharedInstance.automaticSessionTracking;
}

- (MPBackendSessionStartContext *)sessionStartContextForBackend:(id)backend {
    MParticle *mparticle = MParticle.sharedInstance;
    __weak id weakBackend = backend;
    return [[MPBackendSessionStartContext alloc]
        initWithAutomaticSessionTracking:^{ return mparticle.automaticSessionTracking; }
        stateMachine:^{ return mparticle.stateMachine; }
        isCurrentBackend:^{ return (BOOL)(mparticle.backendController == weakBackend); }];
}

- (dispatch_queue_t)messageQueue {
    return [MParticle messageQueue];
}

- (void)executeOnMessage:(dispatch_block_t)block {
    [MParticle executeOnMessage:block];
}

- (void)executeOnMain:(dispatch_block_t)block {
    [MParticle executeOnMain:block];
}

- (NSNumber *)persistenceMaxAge {
    return MParticle.sharedInstance.persistenceMaxAgeSeconds;
}

- (void)clearExpiredIdentityCache {
    MPIdentityCaching *cache = [[MPIdentityCaching alloc] initWithUserDefaults:MPUserDefaultsConnector.userDefaults
                                                                         logger:[MParticle.sharedInstance getLogger]];
    [cache clearExpiredCache];
}

- (MPUserDefaults *)userDefaults {
    return MPUserDefaultsConnector.userDefaults;
}

- (BOOL)optOut {
    return MParticle.sharedInstance.stateMachine.optOut;
}

- (NSNumber *)crashMaxPLReportLength {
    return MParticle.sharedInstance.stateMachine.crashMaxPLReportLength;
}

- (NSString *)nullUserAttributeValue {
    return kMPNullUserAttributeString;
}

- (BOOL)shouldDelayUploadForKits {
    return [MParticle.sharedInstance.kitContainer_PRIVATE shouldDelayUpload:kMPMaximumKitWaitTimeSeconds];
}

- (BOOL)shouldDelayUploadForWebView {
    return [MParticle.sharedInstance.webView shouldDelayUpload:kMPMaximumAgentWaitTimeSeconds];
}

- (NSObject *)currentUploadSettings {
    return [MPUploadSettings currentUploadSettingsWithStateMachine:MParticle.sharedInstance.stateMachine
                                                   networkOptions:MParticle.sharedInstance.networkOptions];
}

- (MPUploadBatchLimits *)uploadBatchLimits {
    return [[MPUploadBatchLimits alloc] initWithMaxMessages:MAX_EVENTS_PER_BATCH
                                              maxBatchBytes:MAX_BYTES_PER_BATCH
                                            maxMessageBytes:MAX_BYTES_PER_EVENT
                                            crashBatchBytes:MAX_BYTES_PER_BATCH_CRASH
                                          crashMessageBytes:MAX_BYTES_PER_EVENT_CRASH];
}

- (BOOL)isDevelopmentEnvironment {
    return [MPStateMachine_PRIVATE environment] == MPEnvironmentDevelopment;
}

- (NSInteger)attributeKeyLengthLimit {
    return LIMIT_ATTR_KEY_LENGTH;
}

- (NSInteger)attributeValueLengthLimit {
    return LIMIT_ATTR_VALUE_LENGTH;
}

- (NSString *)attributionToken {
#if TARGET_OS_IOS == 1
    NSError *error = nil;
    return [AAAttribution attributionTokenWithError:&error];
#else
    return nil;
#endif
}

- (BOOL)shouldBeginSession {
    return MParticle.sharedInstance.shouldBeginSession;
}

- (BOOL)collectSearchAdsAttribution {
#if TARGET_OS_IOS == 1
    return MParticle.sharedInstance.collectSearchAdsAttribution;
#else
    return NO;
#endif
}

- (void)initializeKits {
    [MParticle.sharedInstance.kitContainer_PRIVATE initializeKits];
}

- (id<MPBackendPersistence>)openPersistence {
    MParticle *mparticle = MParticle.sharedInstance;
    [mparticle initializePersistence];
    return mparticle.persistenceStore;
}

- (NSObject *)lastUploadSettings {
    return [UploadSettingsUtils lastUploadSettingsWithUserDefaults:MPUserDefaultsConnector.userDefaults];
}

- (NSString *)apiKeyOfUploadSettings:(NSObject *)settings {
    return [settings isKindOfClass:[MPUploadSettings class]] ? ((MPUploadSettings *)settings).apiKey : nil;
}

- (void)storeUploadSettingsWithApiKey:(NSString *)apiKey secret:(NSString *)secret networkOptions:(NSObject *)networkOptions {
    // The start-up coordinator passes on what -startWithKey: was given: an MPNetworkOptions or nil.
    MPUploadSettings *settings = [[MPUploadSettings alloc] initWithApiKey:apiKey secret:secret networkOptions:(MPNetworkOptions *)networkOptions];
    [UploadSettingsUtils setLastUploadSettings:settings userDefaults:MPUserDefaultsConnector.userDefaults];
}

- (void)deleteCachedConfiguration {
    [MPUserDefaults deleteConfig];
}

- (void)restoreCachedConfiguration {
    (void)[MPUserDefaults restore];
}

- (id<MPBackendUploadNetworking>)makeNetworkCommunication {
    return [[MPNetworkCommunication_PRIVATE alloc] initWithHost:self];
}

- (void)updateStoredVersionAndBuildNumbers {
    [MPApplication_PRIVATE updateStoredVersionAndBuildNumbersWithUserDefaults:(id<MPApplicationMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults];
}

#pragma mark MPNetworkHost

- (MPEndpointRouting *)networkRoutingWithAttAuthorized:(BOOL)attAuthorized {
    MParticle *mParticle = MParticle.sharedInstance;
    MPNetworkOptions *networkOptions = mParticle.networkOptions;

    return [[MPEndpointRouting alloc] initWithApiKey:mParticle.stateMachine.apiKey
                                   customBaseURLHost:[MPEndpointHostResolver customBaseURLHostWithURL:networkOptions.customBaseURL]
                                    hasCustomBaseURL:networkOptions.customBaseURL != nil
                                          configHost:networkOptions.configHost
                                          eventsHost:networkOptions.eventsHost
                                  eventsTrackingHost:networkOptions.eventsTrackingHost
                                        identityHost:networkOptions.identityHost
                                identityTrackingHost:networkOptions.identityTrackingHost
                                           aliasHost:networkOptions.aliasHost
                                   aliasTrackingHost:networkOptions.aliasTrackingHost
                         overridesConfigSubdirectory:networkOptions.overridesConfigSubdirectory
                         overridesEventsSubdirectory:networkOptions.overridesEventsSubdirectory
                       overridesIdentitySubdirectory:networkOptions.overridesIdentitySubdirectory
                          overridesAliasSubdirectory:networkOptions.overridesAliasSubdirectory
                                          eventsOnly:networkOptions.eventsOnly
                                       attAuthorized:attAuthorized];
}

// The settings' hosts have already been resolved against customBaseURL when the settings were
// built, so only the CDN routing flag still comes from MPNetworkOptions.
- (MPEndpointRouting *)routingForUploadSettings:(NSObject *)settings attAuthorized:(BOOL)attAuthorized {
    MPUploadSettings *uploadSettings = (MPUploadSettings *)settings;
    MPNetworkOptions *networkOptions = MParticle.sharedInstance.networkOptions;

    return [[MPEndpointRouting alloc] initWithApiKey:uploadSettings.apiKey
                                   customBaseURLHost:[MPEndpointHostResolver customBaseURLHostWithURL:networkOptions.customBaseURL]
                                    hasCustomBaseURL:networkOptions.customBaseURL != nil
                                          configHost:nil
                                          eventsHost:uploadSettings.eventsHost
                                  eventsTrackingHost:uploadSettings.eventsTrackingHost
                                        identityHost:nil
                                identityTrackingHost:nil
                                           aliasHost:uploadSettings.aliasHost
                                   aliasTrackingHost:uploadSettings.aliasTrackingHost
                         overridesConfigSubdirectory:NO
                         overridesEventsSubdirectory:uploadSettings.overridesEventsSubdirectory
                       overridesIdentitySubdirectory:NO
                          overridesAliasSubdirectory:uploadSettings.overridesAliasSubdirectory
                                          eventsOnly:uploadSettings.eventsOnly
                                       attAuthorized:attAuthorized];
}

- (NSString *)secretOfUploadSettings:(NSObject *)settings {
    return [settings isKindOfClass:[MPUploadSettings class]] ? ((MPUploadSettings *)settings).secret : nil;
}

- (NSString *)applicationVersion {
    return [self applicationWithStateMachine:MParticle.sharedInstance.stateMachine].version;
}

- (NSUInteger)logLevel {
    return (NSUInteger)MParticle.sharedInstance.logLevel;
}

- (NSString *)userAgent {
    return MParticle.sharedInstance.webView.userAgent;
}

- (NSString *)originalDefaultUserAgent {
    return MParticle.sharedInstance.webView.originalDefaultUserAgent;
}

- (NSArray<NSNumber *> *)supportedKits {
    return MParticle.sharedInstance.kitContainer_PRIVATE.supportedKits;
}

- (NSArray<NSNumber *> *)configuredKits {
    return MParticle.sharedInstance.kitContainer_PRIVATE.configuredKitsRegistry;
}

- (NSArray<NSData *> *)customCertificates {
    return MParticle.sharedInstance.networkOptions.certificates ?: @[];
}

- (BOOL)pinningDisabled {
    return MParticle.sharedInstance.networkOptions.pinningDisabled;
}

- (BOOL)pinningDisabledInDevelopment {
    return MParticle.sharedInstance.networkOptions.pinningDisabledInDevelopment;
}

- (void)executeOnMainSync:(dispatch_block_t)block {
    [MParticle executeOnMainSync:block];
}

- (void)deleteUpload:(MPUpload *)upload {
    [MParticle.sharedInstance.persistenceAdapter deleteUpload:upload];
}

- (void)logKitBatch:(NSString *)uploadString {
    [MParticle.sharedInstance logKitBatch:uploadString];
}

// Called synchronously from the Swift upload path, whose frames cannot catch an Objective-C
// exception raised further down. Without a boundary here a defect in merging one response's
// consumer information terminates the host app.
- (void)mergeConsumerInfoFromResponse:(NSDictionary *)configuration {
    @try {
        if (MPIsNull(configuration) || MPIsNull(configuration[kMPMessageTypeKey])) {
            return;
        }

        MPPersistenceAdapter *persistence = [MParticle sharedInstance].persistenceAdapter;

        // Consumer Information
        MPConsumerInfo *consumerInfo = [MParticle sharedInstance].stateMachine.consumerInfo;
        // MPConsumerInfo cannot reach the SDK instance's persistence adapter, so the cookies it merges
        // the response onto are fetched here and passed in.
        [consumerInfo updateWithConfiguration:configuration[kMPRemoteConfigConsumerInfoKey]
                             existingCookies:[persistence fetchCookiesForUserId:[MPPersistenceUtilities mpId]]];
        [persistence updateConsumerInfo:consumerInfo];
        MPConsumerInfo *persistenceInfo = [persistence fetchConsumerInfoForUserId:[MPPersistenceUtilities mpId]];
        if (persistenceInfo.cookies != nil) {
            [MParticle sharedInstance].stateMachine.consumerInfo.cookies = persistenceInfo.cookies;
        }
    } @catch (NSException *e) {
        MPILogError(@"Failed to merge the consumer information from an upload response: %@", e);
    }
}

static NSError *MPIdentityErrorWithResponse(MPIdentityHTTPErrorResponse *errorResponse) {
    return [NSError errorWithDomain:mParticleIdentityErrorDomain
                               code:errorResponse.code
                           userInfo:@{mParticleIdentityErrorKey: errorResponse}];
}

- (NSError *)identityErrorWithCode:(NSInteger)code message:(NSString *)message underlyingError:(NSError *)underlyingError {
    return MPIdentityErrorWithResponse([[MPIdentityHTTPErrorResponse alloc] initWithCode:(MPIdentityErrorResponseCode)code
                                                                                 message:message
                                                                                   error:underlyingError]);
}

- (NSError *)identityErrorWithHTTPCode:(NSInteger)httpCode {
    return MPIdentityErrorWithResponse([[MPIdentityHTTPErrorResponse alloc] initWithJsonObject:nil httpCode:httpCode]);
}

- (NSDictionary *)currentUserIdentities {
    return MParticle.sharedInstance.identity.currentUser.identities;
}

- (NSString *)vendorId {
    MParticle *mparticle = MParticle.sharedInstance;
    MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)mparticle.stateMachine
                                                 userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults
                                                     identity:(id<MPIdentityApiMPDeviceProtocol>)mparticle.identity
                                                       logger:self.logger];
    return device.vendorId;
}

#if TARGET_OS_IOS == 1
- (NSData *)deviceToken {
    return [MParticle.sharedInstance.notificationController deviceToken];
}
#endif

// The connector keeps no state of its own, so the host serves as the one a config response is
// applied through.
- (id<MPUserDefaultsConnectorProtocol>)userDefaultsConnector {
    return self;
}

#pragma mark MPAppNotificationHost

- (void)setLaunchInfo:(MPLaunchInfo *)launchInfo {
    MParticle.sharedInstance.stateMachine.launchInfo = launchInfo;
}

- (void)forwardSDKCall:(SEL)selector
            parameters:(MPForwardQueueParameters *)parameters
           messageType:(MPMessageTypeSwift)messageType
              userInfo:(NSDictionary *)userInfo {
    [MParticle.sharedInstance.kitContainer_PRIVATE forwardSDKCall:selector
                                                            event:nil
                                                       parameters:parameters
                                                      messageType:(MPMessageType)messageType
                                                         userInfo:userInfo];
}

- (BOOL)registeredKitRespondsToSelector:(SEL)selector {
    for (id<MPExtensionKitProtocol> kitRegister in [MPKitContainer_PRIVATE registeredKits]) {
        if ([kitRegister.wrapperInstance respondsToSelector:selector]) {
            return YES;
        }
    }
    return NO;
}

#if TARGET_OS_IOS == 1
- (BOOL)trackNotifications {
    return MParticle.sharedInstance.trackNotifications;
}

- (id<MPNotificationControllerProtocol>)notificationController {
    return MParticle.sharedInstance.notificationController;
}

- (void)logNotificationReceivedWithUserInfo:(NSDictionary *)userInfo {
    [MParticle.sharedInstance logNotificationReceivedWithUserInfo:userInfo];
}

- (void)logNotificationOpenedWithUserInfo:(NSDictionary *)userInfo andActionIdentifier:(NSString *)actionIdentifier {
    [MParticle.sharedInstance logNotificationOpenedWithUserInfo:userInfo andActionIdentifier:actionIdentifier];
}

- (void)forwardUserNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification {
    SEL userNotificationCenterWillPresentNotification = @selector(userNotificationCenter:willPresentNotification:);
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistry];

    for (id<MPExtensionKitProtocol> kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:userNotificationCenterWillPresentNotification]) {
            MPKitExecStatus *execStatus = nil;
            @try {
                execStatus = [kitRegister.wrapperInstance userNotificationCenter:center willPresentNotification:notification];
            } @catch (NSException *e) {
                MPILogError(@"Kit handler threw an exception: %@ (kit: %@)", e, kitRegister.name);
            }

            if (execStatus.success) {
                MPForwardRecord *forwardRecord = [[MPForwardRecord alloc] initWithMessageType:MPMessageTypePushNotification execStatus:execStatus];

                dispatch_async([MParticle messageQueue], ^{
                    [[MParticle sharedInstance].persistenceAdapter saveForwardRecord:forwardRecord.implementation];
                });

                MPILogDebug(@"Forwarded user notifications call to kit: %@", kitRegister.name);
            }
        }
    }
}

- (void)forwardUserNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)response {
    SEL userNotificationCenterDidReceiveNotificationResponse = @selector(userNotificationCenter:didReceiveNotificationResponse:);
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistry];

    for (id<MPExtensionKitProtocol> kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:userNotificationCenterDidReceiveNotificationResponse]) {
            MPKitExecStatus *execStatus = nil;
            @try {
                execStatus = [kitRegister.wrapperInstance userNotificationCenter:center didReceiveNotificationResponse:response];
            } @catch (NSException *e) {
                MPILogError(@"Kit handler threw an exception: %@ (kit: %@)", e, kitRegister.name);
            }

            if (execStatus.success) {
                MPForwardRecord *forwardRecord = [[MPForwardRecord alloc] initWithMessageType:MPMessageTypePushNotificationInteraction execStatus:execStatus];

                dispatch_async([MParticle messageQueue], ^{
                    [[MParticle sharedInstance].persistenceAdapter saveForwardRecord:forwardRecord.implementation];
                });

                MPILogDebug(@"Forwarded user notifications response call to kit: %@", kitRegister.name);
            }
        }
    }
}
#endif

// Each section is applied synchronously from MPResponseConfig, whose Swift frames cannot catch an
// Objective-C exception raised further down. Without a boundary here a parse defect in one section
// terminates the host app and stops the remaining sections from being applied.
- (void)applyConfigurationSection:(NSString *)section usingBlock:(void (^)(void))block {
    @try {
        block();
    } @catch (NSException *e) {
        MPILogError(@"Failed to apply the %@ configuration section: %@", section, e);
    }
}

// NSString and NSNumber both answer boolValue, so only the container and null shapes have to be
// rejected here.
- (BOOL)blockFlagFromSettings:(NSDictionary *)dataBlockSettings key:(NSString *)key {
    id flag = dataBlockSettings[key];
    return (MPIsNumber(flag) || MPIsString(flag)) ? [flag boolValue] : NO;
}

- (NSArray *)prepareKitConfigurations:(NSArray<NSDictionary *> *)kitConfigurations {
    @try {
        return [MParticle.sharedInstance.kitContainer_PRIVATE prepareKitConfigurations:kitConfigurations];
    } @catch (NSException *exception) {
        MPILogError(@"Failed to prepare remote configuration section 'kits': %@", exception.reason);
        return nil;
    }
}

- (void)configureKits:(NSArray<NSDictionary *> *)kitConfigurations {
    [self applyConfigurationSection:@"kits" usingBlock:^{
        [MParticle.sharedInstance.kitContainer_PRIVATE configureKits:kitConfigurations];
    }];
}

- (void)configureKits:(NSArray<NSDictionary *> *)kitConfigurations
preparedConfigurations:(NSArray *)preparedConfigurations {
    [self applyConfigurationSection:@"kits" usingBlock:^{
        [MParticle.sharedInstance.kitContainer_PRIVATE configureKits:kitConfigurations
                                              preparedConfigurations:preparedConfigurations];
    }];
}


- (NSArray<NSDictionary *> *)deferredKitConfiguration {
    return MParticle.sharedInstance.deferredKitConfiguration_PRIVATE;
}

- (void)setDeferredKitConfiguration:(NSArray<NSDictionary *> *)deferredKitConfiguration {
    MParticle.sharedInstance.deferredKitConfiguration_PRIVATE = deferredKitConfiguration;
    if (deferredKitConfiguration != nil && MParticle.sharedInstance.startupIdentifyCompleted) {
        [MParticle.sharedInstance processDeferredKitConfigurationIfNeeded];
    }
}

- (void)initialConfigRequestDidFinish {
    [MParticle.sharedInstance.kitContainer_PRIVATE replayQueuedItemsIfNeeded];
}

- (void)configureCustomModules:(nullable NSArray<NSDictionary *> *)customModuleSettings {
    [self applyConfigurationSection:@"custom modules" usingBlock:^{
        [MParticle.sharedInstance.stateMachine configureCustomModules:customModuleSettings];
    }];
}

// The ramp decision itself is Swift (+dataRampedApplyingRampPercentage:deviceIdentifier:). What
// stays here is building the MPDevice that supplies the identifier, which needs the identity API.
- (void)configureRampPercentage:(nullable NSNumber *)rampPercentage {
    [self applyConfigurationSection:@"ramp percentage" usingBlock:^{
        NSString *deviceIdentifier = nil;
        if (!MPIsNull(rampPercentage) && rampPercentage.integerValue != 0) {
            MPDevice *device = [[MPDevice alloc] initWithStateMachine:(id<MPStateMachineMPDeviceProtocol>)self.stateMachine
                                                         userDefaults:(id<MPIdentityApiMPUserDefaultsProtocol>)MPUserDefaultsConnector.userDefaults
                                                             identity:(id<MPIdentityApiMPDeviceProtocol>)self.identity
                                                               logger:self.logger];
            deviceIdentifier = device.deviceIdentifier;
        }

        self.stateMachine.dataRamped = [MPStateMachine_PRIVATE dataRampedApplyingRampPercentage:rampPercentage
                                                                              deviceIdentifier:deviceIdentifier];
    }];
}

- (void)configureTriggers:(nullable NSDictionary *)triggerDictionary {
    [self applyConfigurationSection:@"triggers" usingBlock:^{
        (void)[MParticle.sharedInstance.stateMachine applyTriggers:triggerDictionary];
    }];
}

- (void)configureAliasMaxWindow:(nullable NSNumber *)aliasMaxWindow {
    [self applyConfigurationSection:@"alias max window" usingBlock:^{
        [MParticle.sharedInstance.stateMachine configureAliasMaxWindow:aliasMaxWindow];
    }];
}

// MPDataPlanOptions and MPDataPlanFilter are both permanently Objective-C, so the data-blocking
// decision cannot follow the rest of the state machine into Swift. It lives here, in the boundary
// glue, next to its only caller.
- (void)configureDataBlocking:(nullable NSDictionary *)blockSettings {
    [self applyConfigurationSection:@"data blocking" usingBlock:^{
        NSDictionary *settings = MPIsNull(blockSettings) ? @{} : blockSettings;

        // These come straight off the configuration response, so the shape is not ours to trust:
        // MPIsNull only rejects nil and NSNull, and keyed subscripting a non-dictionary raises
        // -[__NSCFConstantString objectForKeyedSubscript:] / -[NSConstantArray objectForKeyedSubscript:].
        NSDictionary *dataPlanSettings = settings[kMPRemoteConfigDataPlanning];
        if (![dataPlanSettings isKindOfClass:[NSDictionary class]]) {
            if (MParticle.sharedInstance.dataPlanOptions == nil) {
                MParticle.sharedInstance.dataPlanFilter = nil;
            }
            return;
        }

        NSDictionary *dataBlockSettings = dataPlanSettings[kMPRemoteConfigDataPlanningBlock];
        if (![dataBlockSettings isKindOfClass:[NSDictionary class]]) {
            dataBlockSettings = @{};
        }

        id dataPlan = dataPlanSettings[kMPRemoteConfigDataPlanningDataPlanVersionValue];

        MPDataPlanOptions *dataPlanOptions = [[MPDataPlanOptions alloc] init];
        dataPlanOptions.blockEvents = [self blockFlagFromSettings:dataBlockSettings key:kMPRemoteConfigDataPlanningBlockUnplannedEvents];
        dataPlanOptions.blockEventAttributes = [self blockFlagFromSettings:dataBlockSettings key:kMPRemoteConfigDataPlanningBlockUnplannedEventAttributes];
        dataPlanOptions.blockUserAttributes = [self blockFlagFromSettings:dataBlockSettings key:kMPRemoteConfigDataPlanningBlockUnplannedUserAttributes];
        dataPlanOptions.blockUserIdentities = [self blockFlagFromSettings:dataBlockSettings key:kMPRemoteConfigDataPlanningBlockUnplannedIdentities];
        dataPlanOptions.dataPlan = MPIsDictionary(dataPlan) ? dataPlan : nil;

        if (MParticle.sharedInstance.dataPlanOptions == nil) {
            MParticle.sharedInstance.dataPlanFilter = [[MPDataPlanFilter alloc] initWithDataPlanOptions:dataPlanOptions];
        }
    }];
}

// The consumer info and advertiser-id seams: both need Objective-C contract types the Swift state
// machine cannot import, so it calls back through this protocol.
- (MPConsumerInfo *)fetchOrCreateConsumerInfo {
    MPPersistenceAdapter *persistence = MParticle.sharedInstance.persistenceAdapter;
    MPConsumerInfo *consumerInfo = [persistence fetchConsumerInfoForUserId:[MPPersistenceUtilities mpId]];

    if (!consumerInfo) {
        consumerInfo = [[MPConsumerInfo alloc] init];
        [persistence saveConsumerInfo:consumerInfo];
    }

    return consumerInfo;
}

- (void)clearAdvertiserIdForAllUsers {
    NSArray<MParticleUser *> *users = MParticle.sharedInstance.identity.getAllUsers;
    for (MParticleUser *user in users) {
        [user setIdentity:nil identityType:MPIdentityIOSAdvertiserId];
    }
}

- (NSNumber* __nullable)userId {
    return MParticle.sharedInstance.identity.currentUser.userId;
}

- (void)setAllowASR:(BOOL)allowASR {
    MParticle.sharedInstance.stateMachine.allowASR = allowASR;
}

- (void)setEnableAudienceAPI:(BOOL)enableAudienceAPI {
    MParticle.sharedInstance.stateMachine.enableAudienceAPI = enableAudienceAPI;
}

- (BOOL)handleAutoScreenEvent:(NSInteger)event object:(nullable id)object {
    if (event == 5 || event == 6) {
        MParticle.sharedInstance.stateMachine.enableAutoLogPageView = (event == 6);
        return NO;
    }
    if (event == 4) {
        return [object isKindOfClass:[UIViewController class]] &&
               [MPAutoScreenTracker isControllerSkippedForScreenId:(UIViewController *)object];
    }
    MPAutoScreenTracker *tracker = [MPAutoScreenTracker shared];
    if ((event == 0 || event == 1) && [object isKindOfClass:[MPStateMachine_PRIVATE class]]) {
        [tracker attachStateMachine:(MPStateMachine_PRIVATE *)object];
    }
    if (event == 0 || event == 1) {
        [tracker setEnabled:(event == 1) installSwizzles:YES];
    } else if (event == 2) {
        [tracker resetSessionState];
    } else if (event == 3) {
        [tracker reEvaluateVisibleScreenIfEnabled];
    } else if (event == 7) {
        [tracker resetAllState];
    } else if (event == 8) {
        [tracker notifyAutoScreenActiveStateDidChange];
    }
    return NO;
}

- (void)setExceptionHandlingMode:(nullable NSString*)exceptionHandlingMode {
    MParticle.sharedInstance.stateMachine.exceptionHandlingMode = exceptionHandlingMode;
}

- (void)setSessionTimeout: (NSTimeInterval)sessionTimeout {
    MParticle.sharedInstance.backendController.sessionTimeout = sessionTimeout;
}

- (void)setPushNotificationMode:(nonnull NSString*)pushNotificationMode {
    MParticle.sharedInstance.stateMachine.pushNotificationMode = pushNotificationMode;
}

- (void)setCrashMaxPLReportLength:(nonnull NSNumber*)crashMaxPLReportLength {
    MParticle.sharedInstance.stateMachine.crashMaxPLReportLength = crashMaxPLReportLength;
}

- (BOOL)isAppExtension {
    return [MPStateMachine_PRIVATE isAppExtension];
}

- (void)registerForRemoteNotifications {
    UIApplication* app = [MPApplication_PRIVATE sharedUIApplication];
    [app registerForRemoteNotifications];
}

- (void)unregisterForRemoteNotifications {
    UIApplication* app = [MPApplication_PRIVATE sharedUIApplication];
    [app unregisterForRemoteNotifications];
}

- (BOOL)canCreateConfiguration {
    return MParticle.sharedInstance.stateMachine != nil && MParticle.sharedInstance.backendController != nil;
}

- (nonnull NSNumber*)mpId {
    return [MPPersistenceUtilities mpId];
}

- (nullable NSNumber*)configMaxAgeSeconds {
    return MParticle.sharedInstance.configMaxAgeSeconds;
}

- (BOOL)compressConfigurationStorage {
    return MParticle.sharedInstance.compressConfigurationStorage;
}

@end
