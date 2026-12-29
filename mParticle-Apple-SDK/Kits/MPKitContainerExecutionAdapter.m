#import "MPKitAPI.h"
#import "MPForwardRecord.h"
#import "MPKitContainer+MParticlePrivate.h"
#import "MPKitExecStatus.h"
#import "MPEnums.h"
#import <UIKit/UIKit.h>
#import "MPPersistenceUtilities.h"
#import "MPILogger.h"
#import "MPKitFilter.h"
#import "MPEvent.h"
#import "MPCommerceEvent.h"
#import "MPCommerceEvent+Dictionary.h"
#import "MPPromotion.h"
#import "MPPromotion+Dictionary.h"
#import "MPProduct.h"
#import "MPProduct+Dictionary.h"
#import "NSDictionary+MPCaseInsensitive.h"
#import "MPTransactionAttributes.h"
#import "MPTransactionAttributes+Dictionary.h"
#import "mParticle.h"
#import "MPAutoScreenTracker.h"
#import "MPIConstants.h"
#import "MPDataPlanFilter.h"
#import "MPCCPAConsent.h"
#import "MPGDPRConsent.h"
#import "MPUserDefaultsConnector.h"

@import mParticle_Apple_SDK_Swift;

#define DEFAULT_ALLOCATION_FOR_KITS 2

@interface MPCommerceEvent (MPWithheldFields)
- (void)mp_setCurrencyWithheld:(BOOL)withheld;
@end

static NSString *const kitFileExtension = @"eks";
static NSString *const MPKitPreparedRowUnprepared = @"MPKitPreparedRowUnprepared";

/// Reads a numeric field out of a server-supplied configuration. NSNumber and NSString both answer
/// integerValue and remote configuration uses either interchangeably; nothing else does, so any
/// other type would raise here rather than return.
static NSInteger MPConfigurationIntegerValue(id value) {
    if ([value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[NSString class]]) {
        return [value integerValue];
    }
    return 0;
}

@interface MParticle ()
@property (nonatomic, strong, readonly) MPPersistenceAdapter *persistenceAdapter;
@property (nonatomic, strong, readonly) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
+ (dispatch_queue_t)messageQueue;
@property (nonatomic, strong, nonnull) MParticleOptions *options;
@property (nonatomic, strong) MPDataPlanFilter *dataPlanFilter;
- (void)executeKitsInitializedBlocks;
- (MPLog *)getLogger;
@end

@interface MPKitContainerExecutionAdapter : NSObject
@property (nonatomic, copy) void (^attributionCompletionHandler)(MPAttributionResult *, NSError *);
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, MPAttributionResult *> *attributionInfo;
@property (nonatomic, strong) NSArray<NSDictionary *> *originalConfig;
@property (nonatomic, strong) NSArray<MPSideloadedKit *> *sideloadedKits;
@property (nonatomic, strong) NSArray<NSNumber *> *disabledKits;
@property (nonatomic) BOOL kitsInitialized;
- (void)flushSerializedKits;
- (void)removeAllSideloadedKits;
- (void)removeKitsFromRegistryInvalidForWorkspaceSwitch;
- (NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistry;
- (NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistryWithoutWaiting;
- (BOOL)hasUnreplayedForwards;
- (NSArray<NSNumber *> *)configuredKitsRegistry;
- (NSArray *)prepareKitConfigurations:(NSArray<NSDictionary *> *)kitsConfiguration;
- (void)configureKits:(NSArray<NSDictionary *> *)kitsConfiguration;
- (void)configureKits:(NSArray<NSDictionary *> *)kitsConfiguration
preparedConfigurations:(NSArray *)preparedConfigurations;
- (NSArray<NSNumber *> *)supportedKits;
- (void)initializeKits;
- (void)forwardCommerceEventCall:(MPCommerceEvent *)commerceEvent;
- (void)forwardSDKCall:(SEL)selector event:(MPBaseEvent *)event parameters:(MPForwardQueueParameters *)parameters messageType:(MPMessageType)messageType userInfo:(NSDictionary *)userInfo;
- (void)forwardSDKCall:(SEL)selector userAttributeKey:(NSString *)key value:(id)value kitHandler:(void (^)(id<MPKitProtocol>, MPKitConfiguration *))kitHandler;
- (void)forwardSDKCall:(SEL)selector userAttributes:(NSDictionary *)userAttributes kitHandler:(void (^)(id<MPKitProtocol>, NSDictionary *, MPKitConfiguration *))kitHandler;
- (void)forwardSDKCall:(SEL)selector userIdentity:(NSString *)identityString identityType:(MPUserIdentity)identityType kitHandler:(void (^)(id<MPKitProtocol>, MPKitConfiguration *))kitHandler;
- (void)forwardSDKCall:(SEL)selector consentState:(MPConsentState *)state kitHandler:(void (^)(id<MPKitProtocol>, MPConsentState *, MPKitConfiguration *))kitHandler;
- (void)forwardSDKCall:(SEL)selector batch:(NSDictionary *)batch kitHandler:(void (^)(id<MPKitProtocol>, NSDictionary *, MPKitConfiguration *))kitHandler;
- (void)forwardIdentitySDKCall:(SEL)selector kitHandler:(void (^)(id<MPKitProtocol>, MPKitConfiguration *))kitHandler;
- (NSDictionary<NSString *, NSString *> *)integrationAttributesForKit:(NSNumber *)integrationId;
- (BOOL)shouldDelayUpload:(NSTimeInterval)maxWaitTime;
- (BOOL)hasKitBatchingKits;
- (NSDictionary *)launchConfigurationForKitCode:(NSNumber *)kitCode;
- (void)reconfigureKits;
- (void)startKitsHeldBackForAnonymousUser;
- (void)replayQueuedItemsIfNeeded;
- (id)transformValue:(id)originalValue dataType:(MPDataType)dataType;
- (MPKitFilter *)filterConsentState:(MPConsentState *)state configuration:(MPKitConfiguration *)configuration;
@end

#pragma mark - Swift container Objective-C execution boundary

@implementation MPKitContainer_PRIVATE (MParticlePrivate)

- (MPKitContainerExecutionAdapter *)mp_executionAdapter {
    return (MPKitContainerExecutionAdapter *)self.executionAdapter;
}

// The coercion itself lives in MPKitValueTransformer now. This stays so the container keeps the
// one entry point callers and tests already knew it by.
- (id)transformValue:(id)originalValue dataType:(MPDataType)dataType {
    return [self.mp_executionAdapter transformValue:originalValue dataType:dataType];
}

- (MPConsentState *)filteredConsentState:(MPConsentState *)state configuration:(MPKitConfiguration *)configuration {
    MPKitFilter *filter = [self.mp_executionAdapter filterConsentState:state configuration:configuration];
    return filter.shouldFilter ? nil : filter.forwardConsentState;
}

- (void (^)(MPAttributionResult *, NSError *))attributionCompletionHandler {
    return self.mp_executionAdapter.attributionCompletionHandler;
}

- (void)setAttributionCompletionHandler:(void (^)(MPAttributionResult *, NSError *))attributionCompletionHandler {
    self.mp_executionAdapter.attributionCompletionHandler = attributionCompletionHandler;
}

- (NSMutableDictionary<NSNumber *, MPAttributionResult *> *)attributionInfo {
    return self.mp_executionAdapter.attributionInfo;
}

- (void)setAttributionInfo:(NSMutableDictionary<NSNumber *, MPAttributionResult *> *)attributionInfo {
    self.mp_executionAdapter.attributionInfo = attributionInfo;
}

- (NSArray<NSDictionary *> *)originalConfig {
    return self.mp_executionAdapter.originalConfig;
}

- (void)setOriginalConfig:(NSArray<NSDictionary *> *)originalConfig {
    self.mp_executionAdapter.originalConfig = originalConfig;
}

- (NSArray<MPSideloadedKit *> *)sideloadedKits {
    return self.mp_executionAdapter.sideloadedKits;
}

- (void)setSideloadedKits:(NSArray<MPSideloadedKit *> *)sideloadedKits {
    self.mp_executionAdapter.sideloadedKits = sideloadedKits;
}

- (NSArray<NSNumber *> *)disabledKits {
    return self.mp_executionAdapter.disabledKits;
}

- (void)setDisabledKits:(NSArray<NSNumber *> *)disabledKits {
    self.mp_executionAdapter.disabledKits = disabledKits;
}

- (BOOL)kitsInitialized {
    return self.mp_executionAdapter.kitsInitialized;
}

- (void)setKitsInitialized:(BOOL)kitsInitialized {
    self.mp_executionAdapter.kitsInitialized = kitsInitialized;
}

- (void)flushSerializedKits {
    [self.mp_executionAdapter flushSerializedKits];
}

- (void)removeAllSideloadedKits {
    [self.mp_executionAdapter removeAllSideloadedKits];
}

- (void)removeKitsFromRegistryInvalidForWorkspaceSwitch {
    [self.mp_executionAdapter removeKitsFromRegistryInvalidForWorkspaceSwitch];
}

- (NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistry {
    return [self.mp_executionAdapter activeKitsRegistry];
}

- (NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistryWithoutWaiting {
    return [self.mp_executionAdapter activeKitsRegistryWithoutWaiting];
}

- (BOOL)hasUnreplayedForwards {
    return [self.mp_executionAdapter hasUnreplayedForwards];
}

- (NSArray<NSNumber *> *)configuredKitsRegistry {
    return [self.mp_executionAdapter configuredKitsRegistry];
}

- (NSArray *)prepareKitConfigurations:(NSArray<NSDictionary *> *)kitsConfiguration {
    return [self.mp_executionAdapter prepareKitConfigurations:kitsConfiguration];
}

- (void)configureKits:(NSArray<NSDictionary *> *)kitsConfiguration {
    [self.mp_executionAdapter configureKits:kitsConfiguration];
}

- (void)configureKits:(NSArray<NSDictionary *> *)kitsConfiguration
preparedConfigurations:(NSArray *)preparedConfigurations {
    [self.mp_executionAdapter configureKits:kitsConfiguration preparedConfigurations:preparedConfigurations];
}

- (NSArray<NSNumber *> *)supportedKits {
    return [self.mp_executionAdapter supportedKits];
}

- (void)initializeKits {
    [self.mp_executionAdapter initializeKits];
}

- (void)forwardCommerceEventCall:(MPCommerceEvent *)commerceEvent {
    [self.mp_executionAdapter forwardCommerceEventCall:commerceEvent];
}

- (void)forwardSDKCall:(SEL)selector
                 event:(MPBaseEvent *)event
            parameters:(MPForwardQueueParameters *)parameters
           messageType:(MPMessageType)messageType
              userInfo:(NSDictionary *)userInfo {
    [self.mp_executionAdapter forwardSDKCall:selector
                                       event:event
                                  parameters:parameters
                                 messageType:messageType
                                    userInfo:userInfo];
}

- (void)forwardSDKCall:(SEL)selector
      userAttributeKey:(NSString *)key
                 value:(id)value
            kitHandler:(void (^)(id<MPKitProtocol>, MPKitConfiguration *))kitHandler {
    [self.mp_executionAdapter forwardSDKCall:selector userAttributeKey:key value:value kitHandler:kitHandler];
}

- (void)forwardSDKCall:(SEL)selector
        userAttributes:(NSDictionary *)userAttributes
            kitHandler:(void (^)(id<MPKitProtocol>, NSDictionary *, MPKitConfiguration *))kitHandler {
    [self.mp_executionAdapter forwardSDKCall:selector userAttributes:userAttributes kitHandler:kitHandler];
}

- (void)forwardSDKCall:(SEL)selector
          userIdentity:(NSString *)identityString
          identityType:(MPUserIdentity)identityType
            kitHandler:(void (^)(id<MPKitProtocol>, MPKitConfiguration *))kitHandler {
    [self.mp_executionAdapter forwardSDKCall:selector
                                userIdentity:identityString
                                identityType:identityType
                                  kitHandler:kitHandler];
}

- (void)forwardSDKCall:(SEL)selector
          consentState:(MPConsentState *)state
            kitHandler:(void (^)(id<MPKitProtocol>, MPConsentState *, MPKitConfiguration *))kitHandler {
    [self.mp_executionAdapter forwardSDKCall:selector consentState:state kitHandler:kitHandler];
}

- (void)forwardSDKCall:(SEL)selector
                 batch:(NSDictionary *)batch
            kitHandler:(void (^)(id<MPKitProtocol>, NSDictionary *, MPKitConfiguration *))kitHandler {
    [self.mp_executionAdapter forwardSDKCall:selector batch:batch kitHandler:kitHandler];
}

- (void)forwardIdentitySDKCall:(SEL)selector
                    kitHandler:(void (^)(id<MPKitProtocol>, MPKitConfiguration *))kitHandler {
    [self.mp_executionAdapter forwardIdentitySDKCall:selector kitHandler:kitHandler];
}

- (NSDictionary<NSString *, NSString *> *)integrationAttributesForKit:(NSNumber *)integrationId {
    return [self.mp_executionAdapter integrationAttributesForKit:integrationId];
}

- (BOOL)shouldDelayUpload:(NSTimeInterval)maxWaitTime {
    return [self.mp_executionAdapter shouldDelayUpload:maxWaitTime];
}

- (BOOL)hasKitBatchingKits {
    return [self.mp_executionAdapter hasKitBatchingKits];
}

- (NSDictionary *)launchConfigurationForKitCode:(NSNumber *)kitCode {
    return [self.mp_executionAdapter launchConfigurationForKitCode:kitCode];
}

- (void)reconfigureKits {
    [self.mp_executionAdapter reconfigureKits];
}

- (void)startKitsHeldBackForAnonymousUser {
    [self.mp_executionAdapter startKitsHeldBackForAnonymousUser];
}

- (void)replayQueuedItemsIfNeeded {
    [self.mp_executionAdapter replayQueuedItemsIfNeeded];
}

@end

@interface MPKitAPI ()
- (id)initWithKitCode:(NSNumber *)integrationId;
@end

@interface MPForwardRecord ()
@property (nonatomic, strong, readonly) MPForwardRecordPRIVATE *implementation;
- (nonnull instancetype)initWithMessageType:(MPMessageType)messageType execStatus:(nonnull MPKitExecStatus *)execStatus stateFlag:(BOOL)stateFlag;
- (nonnull instancetype)initWithMessageType:(MPMessageType)messageType execStatus:(nonnull MPKitExecStatus *)execStatus kitFilter:(nullable MPKitFilter *)kitFilter originalEvent:(nullable MPBaseEvent *)originalEvent;
- (nullable NSData *)dataRepresentation;
- (nonnull instancetype)initWithMessageType:(MPMessageType)messageType execStatus:(nonnull MPKitExecStatus *)execStatus;
@end

@interface MPKitRegister ()
- (nullable instancetype)initWithInstance:(nonnull NSObject<MPKitProtocol> *)instance kitCode:(nonnull NSNumber *)kitCode;
@end

static const NSInteger sideloadedKitCodeStartValue = 1000000000;

// A sideloaded kit is registered and configured locally, and its code comes from the range above,
// so a server entry carrying such a code, live or cached, would replace the developer's filters and
// set the server's settings on the kit. Both configuration loops ignore such an entry.
static BOOL MPKitIsSideloadedKitCode(NSNumber *code) {
    return [code isKindOfClass:[NSNumber class]] && code.integerValue >= sideloadedKitCodeStartValue;
}

// started is read while kitsSemaphore is held, so a kit that raises from it must not unwind past the
// signal. A kit that cannot answer is treated as not started.
static BOOL MPKitIsStarted(id<MPKitProtocol> kit) {
    BOOL started = NO;
    @try {
        started = [kit started];
    } @catch (NSException *exception) {
        MPILogError(@"Exception thrown while checking whether kit (%@) started: %@", kit, exception);
    }
    return started;
}

@interface MPIdentityApi ()
- (uint64_t)mp_nonZeroUserSwitchGeneration;
@end

@interface MPKitContainerExecutionAdapter () {
    dispatch_semaphore_t kitsSemaphore;
    // brackets is guarded by its own semaphore rather than kitsSemaphore, because
    // updateBracketsWithConfiguration:integrationId: is called from inside configureKits:'s
    // kitsSemaphore-locked region - dispatch_semaphore is not reentrant, so reusing kitsSemaphore
    // here would deadlock there.
    dispatch_semaphore_t bracketsSemaphore;
    NSMutableDictionary<NSNumber *, MPBracket *> *brackets;
    NSInteger sideloadedKitCodeNextValue;
    // Calls queued before kits initialized, counted until replayQueuedItems has handed each one on.
    // Guarded by forwardCountSemaphore, since callers read it from any thread.
    dispatch_semaphore_t forwardCountSemaphore;
    NSInteger unreplayedForwardCount;
    BOOL replayPending;
    NSHashTable<MPForwardQueueItem *> *unfilteredForwardItems;
    NSMapTable<MPForwardQueueItem *, MPForwardQueueParameters *> *queuedForwardParameters;
}

- (nullable NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistryWhenLocked;
@property (nonatomic, strong) NSMutableArray<MPForwardQueueItem *> *forwardQueue;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, MPKitConfiguration *> *kitConfigurations;
@property (nonatomic, strong) NSDate *initializedTime;
@property (nonatomic, strong) MPIHasher *hasher;
@property (nonatomic, strong) MPKitValueTransformer *valueTransformer;
@property (nonatomic, strong) MPKitFilterEngine *filterEngine;
@property (nonatomic, strong) MPKitProjectionEngine *projectionEngine;
@property (nonatomic, strong) MPKitSelectorInvoker *selectorInvoker;
@end


@implementation MPKitContainerExecutionAdapter

+ (void)load {
    // Keep the adapter reachable when the SDK is linked statically and discovers it by name.
}

@synthesize kitsInitialized = _kitsInitialized;

- (instancetype)init {
    self = [super init];
    if (self) {
        _kitsInitialized = NO;
        _attributionInfo = [NSMutableDictionary dictionary];
        NSMutableDictionary *linkInfo = _attributionInfo;
        _initializedTime = [NSDate date];
        kitsSemaphore = dispatch_semaphore_create(1);
        bracketsSemaphore = dispatch_semaphore_create(1);
        forwardCountSemaphore = dispatch_semaphore_create(1);
        brackets = [[NSMutableDictionary alloc] init];
        sideloadedKitCodeNextValue = sideloadedKitCodeStartValue;
        MParticle* mparticle = MParticle.sharedInstance;
        MPLog* logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
        logger.customLogger = mparticle.customLogger;
        _hasher = [[MPIHasher alloc] initWithLogger:logger];
        _valueTransformer = [[MPKitValueTransformer alloc] initWithLogger:logger];
        _filterEngine = [[MPKitFilterEngine alloc] initWithHasher:_hasher];
        _projectionEngine = [[MPKitProjectionEngine alloc] initWithHasher:_hasher valueTransformer:_valueTransformer];
        _selectorInvoker = [[MPKitSelectorInvoker alloc] initWithLogger:logger];
        _attributionCompletionHandler = [^void(MPAttributionResult *_Nullable attributionResult, NSError * _Nullable error) {
            if (attributionResult && attributionResult.kitCode) {
                linkInfo[attributionResult.kitCode] = attributionResult;
            }
            if ([MParticle sharedInstance].options.onAttributionComplete) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [MParticle sharedInstance].options.onAttributionComplete(attributionResult, error);
                });
                
            }
        } copy];
        
        NSNotificationCenter *notificationCenter = [NSNotificationCenter defaultCenter];
        [notificationCenter addObserver:self
                               selector:@selector(handleApplicationDidBecomeActive:)
                                   name:UIApplicationDidBecomeActiveNotification
                                 object:nil];
        
        [notificationCenter addObserver:self
                               selector:@selector(handleApplicationDidFinishLaunching:)
                                   name:UIApplicationDidFinishLaunchingNotification
                                 object:nil];
        [notificationCenter addObserver:self
                               selector:@selector(handleKitDidBecomeActive:)
                                   name:mParticleKitDidBecomeActiveNotification
                                 object:nil];
    }
    
    return self;
}

#pragma mark Consent replay

// A kit that is configured or activated after a consent state was recorded never sees that state,
// because the forward happened before the kit existed. Replaying it on activation is what keeps a
// user's opt-in or opt-out from being silently dropped.
- (void)scheduleConsentReplayForKit:(id<MPExtensionKitProtocol>)kitRegister {
    id<MPKitProtocol> wrapper = kitRegister.wrapperInstance;
    if (!wrapper) {
        return;
    }
    NSNumber *userId = [[MParticle sharedInstance].identity.currentUser.userId copy];
    // Callbacks may reenter the container, so always leave kitsSemaphore first.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self replayConsentForKit:kitRegister wrapper:wrapper userId:userId];
    });
}

- (void)replayConsentForKit:(id<MPExtensionKitProtocol>)kitRegister wrapper:(id<MPKitProtocol>)wrapper userId:(NSNumber *)userId {
    if (self != [MParticle sharedInstance].kitContainer_PRIVATE.executionAdapter ||
        wrapper != kitRegister.wrapperInstance ||
        ![userId isEqual:[MParticle sharedInstance].identity.currentUser.userId] ||
        ![wrapper respondsToSelector:@selector(supportsConsentStateReplay)] ||
        ![wrapper supportsConsentStateReplay] ||
        ![wrapper respondsToSelector:@selector(setConsentState:)]) {
        return;
    }
    // Configuration can hold the semaphore while a kit waits for the main queue.
    // Yield instead of blocking that queue, preserving the original replay target.
    if (dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW) != 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            [self replayConsentForKit:kitRegister wrapper:wrapper userId:userId];
        });
        return;
    }
    BOOL eligible = wrapper == kitRegister.wrapperInstance &&
        [userId isEqual:[MParticle sharedInstance].identity.currentUser.userId] &&
        [[MPKitContainer_PRIVATE registeredKits] containsObject:kitRegister] &&
        [self isActiveAndNotDisabled:kitRegister];
    MPConsentState *state = eligible ? [MPPersistenceUtilities effectiveConsentStateForMpid:userId] : nil;
    MPKitFilter *filter = state ? [self filter:kitRegister forConsentState:state] : nil;
    dispatch_semaphore_signal(kitsSemaphore);
    if (!filter || filter.shouldFilter) {
        return;
    }
    @try {
        MPKitExecStatus *status = [wrapper setConsentState:filter.forwardConsentState];
        if (!status.success) {
            MPILogError(@"Failed to replay consent state for kit=%@", kitRegister.code);
        }
    } @catch (NSException *exception) {
        MPILogError(@"Kit consent handler threw an exception: %@", exception);
    }
}

- (void)handleKitDidBecomeActive:(NSNotification *)notification {
    NSNumber *kitCode = notification.userInfo[mParticleKitInstanceKey];
    // Some kits post synchronously while configureKits holds kitsSemaphore.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self != [MParticle sharedInstance].kitContainer_PRIVATE.executionAdapter) {
            return;
        }
        if (dispatch_semaphore_wait(self->kitsSemaphore, DISPATCH_TIME_NOW) != 0) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                [self handleKitDidBecomeActive:notification];
            });
            return;
        }
        id<MPExtensionKitProtocol> activatedKit = nil;
        for (id<MPExtensionKitProtocol> kitRegister in [MPKitContainer_PRIVATE registeredKits]) {
            if ([kitRegister.code isEqual:kitCode]) {
                activatedKit = kitRegister;
                break;
            }
        }
        dispatch_semaphore_signal(self->kitsSemaphore);
        if (activatedKit) {
            [self scheduleConsentReplayForKit:activatedKit];
        }
    });
}

#pragma mark Notification handlers
- (void)handleApplicationDidBecomeActive:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
        SEL didBecomeActiveSelector = @selector(didBecomeActive);
        
        for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
            if ([kitRegister.wrapperInstance respondsToSelector:didBecomeActiveSelector]) {
                [kitRegister.wrapperInstance didBecomeActive];
            }
        }
    });
}

- (void)handleApplicationDidFinishLaunching:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
        stateMachine.launchOptions = [notification userInfo];
        [self startKitsAtApplicationLaunch];
    });
}

// initializeKits writes kitConfigurations on the message queue, so the kits held back from an anonymous
// user are read under kitsSemaphore, which those writes take too. configureKits: can hold the semaphore
// while a kit waits for the main queue, so yield instead of blocking it. The kits start after the
// semaphore is released, because a kit's start may call back into the container.
- (void)startKitsAtApplicationLaunch {
    if (dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW) != 0) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            [self startKitsAtApplicationLaunch];
        });
        return;
    }
    NSMutableSet<NSNumber *> *heldBackKitCodes = [[NSMutableSet alloc] init];
    NSArray<id<MPExtensionKitProtocol>> *registeredKits = [[MPKitContainer_PRIVATE registeredKits] allObjects];
    for (id<MPExtensionKitProtocol>kitRegister in registeredKits) {
        if (kitRegister.code && [self isExcludedAsAnonymousUser:self.kitConfigurations[kitRegister.code]]) {
            [heldBackKitCodes addObject:kitRegister.code];
        }
    }
    dispatch_semaphore_signal(kitsSemaphore);

    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    SEL launchOptionsSelector = @selector(setLaunchOptions:);
    SEL startSelector = @selector(start);
    for (id<MPExtensionKitProtocol>kitRegister in registeredKits) {
        id<MPKitProtocol> kitInstance = kitRegister.wrapperInstance;
        
        if (kitInstance && ![kitInstance started] && ![heldBackKitCodes containsObject:kitRegister.code]) {
            if ([kitInstance respondsToSelector:launchOptionsSelector]) {
                [kitInstance setLaunchOptions:stateMachine.launchOptions];
            }
            
            if ([kitInstance respondsToSelector:startSelector]) {
                @try {
                    [kitInstance start];
                    [self scheduleConsentReplayForKit:kitRegister];
                }
                @catch (NSException *exception) {
                    MPILogError(@"Exception thrown while starting kit (%@): %@", kitInstance, exception);
                }
            }
        }
    }
}

#pragma mark Private accessors
- (NSMutableArray<MPForwardQueueItem *> *)forwardQueue {
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    if (!_forwardQueue) {
        _forwardQueue = [[NSMutableArray alloc] initWithCapacity:DEFAULT_ALLOCATION_FOR_KITS];
    }
    NSMutableArray<MPForwardQueueItem *> *queue = _forwardQueue;
    dispatch_semaphore_signal(forwardCountSemaphore);
    return queue;
}

- (BOOL)kitsInitialized {
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    BOOL initialized = _kitsInitialized;
    dispatch_semaphore_signal(forwardCountSemaphore);
    return initialized;
}

- (void)setKitsInitialized:(BOOL)kitsInitialized {
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    _kitsInitialized = kitsInitialized;
    replayPending = kitsInitialized && (_forwardQueue.count > 0);
    dispatch_semaphore_signal(forwardCountSemaphore);
    MPILogDebug(@"kitsInitialized set to: %@", kitsInitialized ? @"YES" : @"NO");
    
    if (kitsInitialized) {
        // Dispatch to main queue to ensure thread safety with forwardQueue access.
        dispatch_async(dispatch_get_main_queue(), ^{
            [self replayQueuedItems];
        });
        [[MParticle sharedInstance] executeKitsInitializedBlocks];
    }
}

#pragma mark Private methods

- (id)transformValue:(id)originalValue dataType:(MPDataType)dataType {
    return [self.valueTransformer transformValue:originalValue dataType:(NSInteger)dataType];
}

- (NSDictionary *)launchConfigurationForKitCode:(NSNumber *)kitCode {
    dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
    NSArray<NSDictionary *> *kitConfigurations = [self.originalConfig copy];
    dispatch_semaphore_signal(kitsSemaphore);

    for (NSDictionary *kitConfiguration in kitConfigurations) {
        if ([kitConfiguration[@"id"] integerValue] == kitCode.integerValue) {
            return [kitConfiguration copy];
        }
    }
    return nil;
}

// A kit can reach this from its own launch inside configureKits:, which holds kitsSemaphore on the
// main thread, for example by setting consent state. Read originalConfig once that call has returned.
- (void)reconfigureKits {
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_semaphore_wait(self->kitsSemaphore, DISPATCH_TIME_FOREVER);
        NSArray<NSDictionary *> *kitConfigurations = [self.originalConfig copy];
        dispatch_semaphore_signal(self->kitsSemaphore);

        if (kitConfigurations) {
            [self configureKits:kitConfigurations];
        }
    });
}

// A login that keeps the same user id runs no change of user, so the kits held back while the user was
// anonymous are started here by configuring the kits again. Only a held-back kit calls for that, so a
// returning user's running kits are not configured again, and their identities sent again, at each login.
- (void)startKitsHeldBackForAnonymousUser {
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_semaphore_wait(self->kitsSemaphore, DISPATCH_TIME_FOREVER);
        BOOL kitHeldBack = NO;
        for (id<MPExtensionKitProtocol> kitRegister in [MPKitContainer_PRIVATE registeredKits]) {
            MPKitConfiguration *kitConfiguration = kitRegister.code != nil ? self.kitConfigurations[kitRegister.code] : nil;
            if (!kitConfiguration.excludeAnonymousUsers || MPKitIsStarted(kitRegister.wrapperInstance)) {
                continue;
            }
            if ([self isExcludedAsAnonymousUser:kitConfiguration] ||
                [self isKitDisabled:kitRegister.code] ||
                [self isDisabledByBracketConfiguration:kitConfiguration.bracketConfiguration] ||
                (kitRegister.wrapperInstance == nil && kitConfiguration.configuration.count == 0)) {
                continue;
            }
            kitHeldBack = YES;
            break;
        }
        NSArray<NSDictionary *> *kitConfigurations = kitHeldBack ? [self.originalConfig copy] : nil;
        dispatch_semaphore_signal(self->kitsSemaphore);

        if (kitConfigurations) {
            [self configureKits:kitConfigurations];
        }
    });
}

- (MPBracket *)bracketForKit:(NSNumber *)integrationId {
    NSAssert(integrationId != nil, @"Required parameter. It cannot be nil.");

    dispatch_semaphore_wait(bracketsSemaphore, DISPATCH_TIME_FOREVER);
    MPBracket *bracket = brackets[integrationId];
    dispatch_semaphore_signal(bracketsSemaphore);
    return bracket;
}

- (void)flushSerializedKits {
    // wrapperInstance is nonatomic, so detaching it here - under kitsSemaphore - is what
    // synchronizes with isActiveAndNotDisabled:, which reads it under the same lock from
    // activeKitsRegistryWhenLocked on other threads. The rest of the teardown (stop, file
    // cleanup, notification) touches no container state, so it runs unlocked on the main
    // queue below - holding kitsSemaphore across that would let a slow stop() or a slow disk
    // stall every other thread waiting on the lock.
    dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
    NSArray<id<MPExtensionKitProtocol>> *kitsSnapshot = [[MPKitContainer_PRIVATE registeredKits] allObjects];
    NSMutableArray<id> *detachedWrapperInstances = [[NSMutableArray alloc] initWithCapacity:kitsSnapshot.count];
    for (id<MPExtensionKitProtocol> kitRegister in kitsSnapshot) {
        [detachedWrapperInstances addObject:(id)kitRegister.wrapperInstance ?: [NSNull null]];
        kitRegister.wrapperInstance = nil;
    }
    dispatch_semaphore_signal(kitsSemaphore);

    // Entered synchronously, before this method returns - not inside the dispatched block
    // below. notifyWhenKitTeardownComplete:block: (mParticle.m) can be called immediately
    // after this method returns; entering the group inside the async block would leave a
    // window where it still reads as empty because the enter itself hasn't executed yet.
    [MPKitContainer_PRIVATE enterKitTeardownGroup];
    dispatch_async(dispatch_get_main_queue(), ^{
        [kitsSnapshot enumerateObjectsUsingBlock:^(id<MPExtensionKitProtocol> kitRegister, NSUInteger idx, BOOL *stop) {
            id wrapperInstance = detachedWrapperInstances[idx];
            if (wrapperInstance != (id)[NSNull null]) {
                [self teardownDetachedWrapperInstance:wrapperInstance forIntegrationId:kitRegister.code];
            }
        }];
        [MPKitContainer_PRIVATE leaveKitTeardownGroup];
    });
}

// Resolves the register from the registry, so callers must already hold kitsSemaphore.
// Callers that already have the register (see flushSerializedKits) should use
// freeKitRegister:integrationId: instead of reading the registry again.
- (void)freeKit:(NSNumber *)integrationId {
    NSAssert(integrationId != nil, @"Required parameter. It cannot be nil.");

    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@", integrationId];
    id<MPExtensionKitProtocol>kitRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] anyObject];

    [self freeKitRegister:kitRegister integrationId:integrationId];
}

// Callers of freeKit:/freeKitRegister: (via configureKits:) already hold kitsSemaphore for the
// whole call, so detaching wrapperInstance here needs no separate lock - it is already
// serialized against every other access. The detach must stay inline (it synchronizes with
// isActiveAndNotDisabled: on other threads), but the teardown below is deferred past the lock
// for the same reason flushSerializedKits defers it: stop(), disk I/O and posting
// mParticleKitDidBecomeInactiveNotification all run arbitrary/observer code on the calling
// thread, and doing that while still holding kitsSemaphore would stall every other thread
// waiting on the lock, or deadlock outright if an observer calls back into a kitsSemaphore-
// guarded method.
- (void)freeKitRegister:(id<MPExtensionKitProtocol>)kitRegister integrationId:(NSNumber *)integrationId {
    NSAssert(integrationId != nil, @"Required parameter. It cannot be nil.");

    if (kitRegister.wrapperInstance) {
        id<MPKitProtocol> wrapperInstance = kitRegister.wrapperInstance;
        kitRegister.wrapperInstance = nil;

        // Entered synchronously here, before dispatch_async - see flushSerializedKits above
        // for why entering inside the dispatched block itself would be too late.
        [MPKitContainer_PRIVATE enterKitTeardownGroup];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self teardownDetachedWrapperInstance:wrapperInstance forIntegrationId:integrationId];
            [MPKitContainer_PRIVATE leaveKitTeardownGroup];
        });
    }
}

// Stops wrapperInstance and cleans up its on-disk state and notification. wrapperInstance must
// already be detached from its kitRegister (kitRegister.wrapperInstance set to nil) before
// calling this. This method itself touches no container state, so it does not take
// kitsSemaphore - but every caller defers it off of that lock regardless (see
// flushSerializedKits and freeKitRegister:integrationId:), since the work here runs arbitrary
// kit and observer code that must not run while the lock is held.
- (void)teardownDetachedWrapperInstance:(id<MPKitProtocol>)wrapperInstance forIntegrationId:(NSNumber *)integrationId {
    if ([wrapperInstance respondsToSelector:@selector(stop)]) {
        [wrapperInstance stop];
    }

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *stateMachineDirectoryPath = STATE_MACHINE_DIRECTORY_PATH;
    NSString *kitPath = [stateMachineDirectoryPath stringByAppendingPathComponent:[NSString stringWithFormat:@"EmbeddedKit%@.%@", integrationId, kitFileExtension]];

    if ([fileManager fileExistsAtPath:kitPath]) {
        [fileManager removeItemAtPath:kitPath error:nil];
    }

    NSDictionary *userInfo = @{mParticleKitInstanceKey:integrationId};

    [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeInactiveNotification
                                                        object:nil
                                                      userInfo:userInfo];
}

- (void)registerSideloadedKits {
    for (MPSideloadedKit *sideloadedKit in self.sideloadedKits) {
        // Get kit code from sideloaded kits range and increment it for the next kit
        NSNumber *kitCode = @(sideloadedKitCodeNextValue);
        sideloadedKitCodeNextValue++;
        if ([sideloadedKit.kitInstance respondsToSelector:@selector(sideloadedKitCode)]) {
            sideloadedKit.kitInstance.sideloadedKitCode = kitCode;
        } else {
            NSString *message = @"Sideloaded kits must implement the sideloadedKitCode property or they will not receive callbacks";
            NSAssert(NO, message);
            MPILogError(@"%@", message);
        }
        
        // Call through to the main registration method so any listeners will receive a callback
        MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithInstance:sideloadedKit.kitInstance kitCode:kitCode];
        [MParticle registerExtension:kitRegister];
        
        // Create default kit configuration
        NSDictionary *remoteConfigDict = [sideloadedKit getKitFilters];
        NSMutableDictionary *configDict = [@{@"id": kitCode, @"as": @{}, kMPRemoteConfigKitHashesKey: remoteConfigDict} mutableCopy];
        // The parser reads the conditional-forwarding filter from the configuration's own "avf" key,
        // where the server sends it, never from inside the filters dictionary the builder returns.
        NSDictionary *attributeValueFilter = remoteConfigDict[@"avf"];
        if ([attributeValueFilter isKindOfClass:[NSDictionary class]] && attributeValueFilter.count > 0) {
            configDict[@"avf"] = [attributeValueFilter copy];
        }
        MPKitConfiguration *kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:[configDict copy] logger:[self sdkLogger]];
        // Written on the message queue while the main queue can read it, so under kitsSemaphore.
        dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
        self.kitConfigurations[kitConfiguration.integrationId] = kitConfiguration;
        dispatch_semaphore_signal(kitsSemaphore);
        
        // Finish registering kit and call its callbacks
        [self startKitRegister:kitRegister configuration:kitConfiguration];
    }
}

- (void)initializeKits {
    if (self.kitsInitialized) {
        MPILogDebug(@"initializeKits - already initialized, skipping");
        return;
    }
    
    [self registerSideloadedKits];
    
    NSArray<NSNumber *> *supportedKits = [self supportedKits];
    BOOL anyKitsIncluded = supportedKits != nil && supportedKits.count > 0;
    
    MPILogDebug(@"initializeKits - supportedKits: %lu", (unsigned long)(supportedKits ? supportedKits.count : 0));
    
    if (!anyKitsIncluded) {
        MPILogDebug(@"initializeKits - no kits included, marking as initialized");
        self.kitsInitialized = YES;
        return;
    }
    
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    
    NSArray *directoryContents = [userDefaults getKitConfigurations];
    
    MPILogDebug(@"initializeKits - cached kit configurations: %lu", (unsigned long)directoryContents.count);
    
    for (id kitConfigurationDictionary in directoryContents) {
        // This runs on the message queue at every start, before any config refresh can replace the
        // cache, so one unusable entry must not take the process down with it.
        MPKitConfiguration *kitConfiguration = nil;
        @try {
            kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:kitConfigurationDictionary logger:[self sdkLogger]];
        } @catch (NSException *exception) {
            MPILogError(@"initializeKits - could not parse a cached kit configuration: %@", exception.reason);
        }

        // A rejected entry leaves integrationId nil, which cannot key kitConfigurations.
        if (kitConfiguration.integrationId == nil) {
            MPILogError(@"initializeKits - skipping an unusable cached kit configuration");
            continue;
        }

        // A cached server entry under a sideloaded kit's code would replace the local configuration
        // registerSideloadedKits stored above at the next launch, which the guard in configureKits:
        // prevents on the live path; it is ignored the same way here.
        if (MPKitIsSideloadedKitCode(kitConfiguration.integrationId)) {
            MPILogError(@"initializeKits - ignoring a cached server configuration for sideloaded kit code %@: sideloaded kits are configured locally", kitConfiguration.integrationId);
            continue;
        }

        BOOL shouldStartKit = ![self.filterEngine isKitDisabledWithIsDisabledKit:[_disabledKits containsObject:kitConfiguration.integrationId]
                                                                consentFilter:nil
                                                                      consent:nil];
        if (shouldStartKit) {
            // Written on the message queue while the main queue reads it at launch, so under
            // kitsSemaphore; the kit starts after the semaphore is released.
            dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
            self.kitConfigurations[kitConfiguration.integrationId] = kitConfiguration;
            dispatch_semaphore_signal(kitsSemaphore);
            [self startKit:kitConfiguration.integrationId configuration:kitConfiguration];
        }
    }
    if (self.kitConfigurations.count > 0) {
        MPILogDebug(@"initializeKits - loaded %lu kit(s) from cache", (unsigned long)self.kitConfigurations.count);
        self.kitsInitialized = YES;
    }
    
    if (self.sideloadedKits.count > 0) {
        self.kitsInitialized = YES;
    }
    
    if (!self.kitsInitialized) {
        MPILogWarning(@"initializeKits - kits registered (%lu) but no cached configurations found, waiting for server config",
                      (unsigned long)supportedKits.count);
    }
    if ([MParticle sharedInstance].stateMachine.logLevel >= MPILogLevelVerbose) {
        if (anyKitsIncluded) {
            NSMutableString *listOfKits = [[NSMutableString alloc] initWithString:@"Included kits: {"];
            for (NSNumber *supportedKit in supportedKits) {
                [listOfKits appendFormat:@"%@, ", [self nameForKitCode:supportedKit]];
            }
            
            [listOfKits deleteCharactersInRange:NSMakeRange(listOfKits.length - 2, 2)];
            [listOfKits appendString:@"}"];
            
            MPILogVerbose(@"%@", listOfKits);
        }
    }
}

- (nullable NSString *)nameForKitCode:(nonnull NSNumber *)integrationId {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@", integrationId];
    id<MPExtensionKitProtocol>kitRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] anyObject];
    return kitRegister.name;
}

- (BOOL)shouldQueueForInitialConfig {
    // Read the in-flight flag before dataPlanFilter so a config completion cannot clear the flag
    // after we read a nil filter and slip an unfiltered event past replay.
    BOOL initialConfigInFlight = [MPUserDefaults cached].isInitialConfigRequestInFlight;
    return initialConfigInFlight
        && MParticle.sharedInstance.dataPlanFilter == nil
        && MParticle.sharedInstance.dataPlanOptions == nil;
}

- (void)replayQueuedItemsIfNeeded {
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    BOOL shouldReplay = _kitsInitialized && (replayPending || _forwardQueue.count > 0);
    dispatch_semaphore_signal(forwardCountSemaphore);
    if (shouldReplay) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self replayQueuedItems];
        });
    }
}

- (void)replayQueuedItems {
    if ([self shouldQueueForInitialConfig]) {
        return;
    }
    NSArray<MPForwardQueueItem *> *forwardQueueCopy = nil;
    NSHashTable<MPForwardQueueItem *> *unfilteredCopy = nil;
    NSMapTable<MPForwardQueueItem *, MPForwardQueueParameters *> *parametersCopy = nil;
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    if (_forwardQueue.count > 0) {
        forwardQueueCopy = [_forwardQueue copy];
        [_forwardQueue removeAllObjects];
    }
    if (unfilteredForwardItems.count > 0) {
        unfilteredCopy = [unfilteredForwardItems copy];
        [unfilteredForwardItems removeAllObjects];
    }
    if (queuedForwardParameters.count > 0) {
        parametersCopy = [queuedForwardParameters copy];
        [queuedForwardParameters removeAllObjects];
    }
    replayPending = NO;
    dispatch_semaphore_signal(forwardCountSemaphore);

    if (forwardQueueCopy.count == 0) {
        MPILogDebug(@"replayQueuedItems - no items to replay");
        return;
    }

    MPILogDebug(@"replayQueuedItems - replaying %lu queued item(s)", (unsigned long)forwardQueueCopy.count);
    
    for (MPForwardQueueItem *forwardQueueItem in forwardQueueCopy) {
        switch (forwardQueueItem.queueItemType) {
            case MPQueueItemTypeEvent: {
                BOOL needsFilter = [unfilteredCopy containsObject:forwardQueueItem];
                MPForwardQueueParameters *parameters = [parametersCopy objectForKey:forwardQueueItem];
                dispatch_async(dispatch_get_main_queue(), ^{
                    MPBaseEvent *event = (MPBaseEvent *)forwardQueueItem.event;
                    MPDataPlanFilter *dataPlanFilter = needsFilter ? MParticle.sharedInstance.dataPlanFilter : nil;
                    if (dataPlanFilter != nil && event != nil) {
                        if (forwardQueueItem.messageType == MPMessageTypeScreenView && [event isKindOfClass:[MPEvent class]]) {
                            event = [dataPlanFilter transformEventForScreenEvent:(MPEvent *)event];
                        } else if ([event isKindOfClass:[MPEvent class]]) {
                            event = [dataPlanFilter transformEventForEvent:(MPEvent *)event];
                        } else {
                            event = [dataPlanFilter transformEventForBaseEvent:event];
                        }
                        if (!event) {
                            MPILogDebug(@"Blocked replayed event from kits by data plan filter: %@", forwardQueueItem.event);
                            [self markForwardReplayed];
                            return;
                        }
                    }
                    [self forwardSDKCall:forwardQueueItem.selector event:event parameters:parameters messageType:forwardQueueItem.messageType userInfo:nil];
                    [self markForwardReplayed];
                });
                break;
            }
                
            case MPQueueItemTypeEcommerce: {
                BOOL needsFilter = [unfilteredCopy containsObject:forwardQueueItem];
                dispatch_async(dispatch_get_main_queue(), ^{
                    MPCommerceEvent *commerceEvent = (MPCommerceEvent *)forwardQueueItem.commerceEvent;
                    if (!commerceEvent) {
                        [self markForwardReplayed];
                        return;
                    }
                    MPDataPlanFilter *dataPlanFilter = needsFilter ? MParticle.sharedInstance.dataPlanFilter : nil;
                    if (dataPlanFilter != nil) {
                        commerceEvent = [dataPlanFilter transformEventForCommerceEvent:commerceEvent];
                        if (!commerceEvent) {
                            MPILogDebug(@"Blocked replayed commerce event from kits by data plan filter: %@", forwardQueueItem.commerceEvent);
                            [self markForwardReplayed];
                            return;
                        }
                    }
                    [self forwardCommerceEventCall:commerceEvent];
                    [self markForwardReplayed];
                });
                break;
            }
                
            case MPQueueItemTypeGeneralPurpose: {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (forwardQueueItem.messageType == MPMessageTypeOptOut &&
                        [forwardQueueItem.queueParameters isKindOfClass:[MPForwardQueueParameters class]]) {
                        MPForwardQueueParameters *queueParameters = (MPForwardQueueParameters *)forwardQueueItem.queueParameters;
                        id queuedOptOut = queueParameters.count > 0 ? queueParameters[0] : nil;
                        if ([queuedOptOut isKindOfClass:[NSNumber class]] &&
                            ![queuedOptOut boolValue] &&
                            [MParticle sharedInstance].stateMachine.optOut) {
                            [self markForwardReplayed];
                            return;
                        }
                    }
                    [self forwardSDKCall:forwardQueueItem.selector event:nil parameters:forwardQueueItem.queueParameters messageType:forwardQueueItem.messageType userInfo:nil];
                    [self markForwardReplayed];
                });
                break;
            }
        }
    }
}

- (BOOL)enqueueForwardItemIfUninitialized:(MPForwardQueueItem *)forwardQueueItem {
    return [self enqueueForwardItemIfUninitialized:forwardQueueItem parameters:nil];
}

- (BOOL)enqueueForwardItemIfUninitialized:(MPForwardQueueItem *)forwardQueueItem
                               parameters:(nullable MPForwardQueueParameters *)parameters {
    BOOL queueForInitialConfig = [self shouldQueueForInitialConfig];
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    if (_kitsInitialized && !replayPending && !queueForInitialConfig) {
        dispatch_semaphore_signal(forwardCountSemaphore);
        return NO;
    }
    if (!_forwardQueue) {
        _forwardQueue = [[NSMutableArray alloc] initWithCapacity:DEFAULT_ALLOCATION_FOR_KITS];
    }
    [_forwardQueue addObject:forwardQueueItem];
    if (parameters != nil && forwardQueueItem.queueItemType == MPQueueItemTypeEvent) {
        if (!queuedForwardParameters) {
            queuedForwardParameters = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality
                                                            valueOptions:NSPointerFunctionsStrongMemory];
        }
        [queuedForwardParameters setObject:parameters forKey:forwardQueueItem];
    }
    if (MParticle.sharedInstance.dataPlanFilter == nil) {
        if (!unfilteredForwardItems) {
            unfilteredForwardItems = [NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality];
        }
        [unfilteredForwardItems addObject:forwardQueueItem];
    }
    if (_kitsInitialized && queueForInitialConfig) {
        replayPending = YES;
    }
    unreplayedForwardCount++;
    dispatch_semaphore_signal(forwardCountSemaphore);
    return YES;
}

- (void)markForwardReplayed {
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    unreplayedForwardCount = MAX(0, unreplayedForwardCount - 1);
    dispatch_semaphore_signal(forwardCountSemaphore);
}

// True from the moment a call is queued for kits until its replay has handed it on, which covers
// the wait for replayQueuedItems to run after kitsInitialized is set.
- (BOOL)hasUnreplayedForwards {
    dispatch_semaphore_wait(forwardCountSemaphore, DISPATCH_TIME_FOREVER);
    BOOL result = unreplayedForwardCount > 0;
    dispatch_semaphore_signal(forwardCountSemaphore);
    return result;
}

// The SDK's shared logger, which follows the app's log level and custom logger. A test that stands
// a mock in for the SDK instance gets no logger from it, so one is built from the same two settings.
- (MPLog *)sdkLogger {
    MParticle *mparticle = [MParticle sharedInstance];
    MPLog *logger = [mparticle getLogger];
    if (!logger) {
        logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
        logger.customLogger = mparticle.customLogger;
    }
    return logger;
}

- (MPKitFilterConfigurationSnapshot *)filterSnapshotForConfiguration:(MPKitConfiguration *)configuration {
    return [[MPKitFilterConfigurationSnapshot alloc]
        initWithFilters:configuration.filters
        attributeValueFilteringIsActive:configuration.attributeValueFilteringIsActive
        attributeValueFilteringHashedAttribute:configuration.attributeValueFilteringHashedAttribute
        attributeValueFilteringHashedValue:configuration.attributeValueFilteringHashedValue
        attributeValueFilteringShouldIncludeMatches:configuration.attributeValueFilteringShouldIncludeMatches];
}

- (MPKitConsentSnapshot *)consentSnapshotForState:(MPConsentState *)state {
    if (!state) {
        return nil;
    }

    NSMutableDictionary<NSString *, NSNumber *> *gdprConsents;
    if (state.gdprConsentState) {
        gdprConsents = [[NSMutableDictionary alloc] initWithCapacity:state.gdprConsentState.count];
        [state.gdprConsentState enumerateKeysAndObjectsUsingBlock:^(NSString *purpose, MPGDPRConsent *consent, BOOL *stop) {
            gdprConsents[purpose] = @(consent.consented);
        }];
    }

    NSNumber *ccpaConsent = state.ccpaConsentState ? @(state.ccpaConsentState.consented) : nil;
    return [[MPKitConsentSnapshot alloc] initWithGdprConsents:gdprConsents ccpaConsent:ccpaConsent];
}

- (MPKitConsentFilterSnapshot *)consentFilterSnapshotForFilter:(MPConsentKitFilter *)filter {
    if (!filter) {
        return nil;
    }

    NSMutableArray<NSNumber *> *hashes = [[NSMutableArray alloc] initWithCapacity:filter.filterItems.count];
    NSMutableArray<NSNumber *> *consentedValues = [[NSMutableArray alloc] initWithCapacity:filter.filterItems.count];
    for (MPConsentKitFilterItem *item in filter.filterItems) {
        [hashes addObject:@(item.javascriptHash)];
        [consentedValues addObject:@(item.consented)];
    }

    return [[MPKitConsentFilterSnapshot alloc] initWithJavascriptHashes:hashes
                                                       consentedValues:consentedValues
                                                  shouldIncludeOnMatch:filter.shouldIncludeOnMatch];
}

- (BOOL)isDisabledByBracketConfiguration:(NSDictionary *)bracketConfiguration {
    int64_t mpId = [[MPPersistenceUtilities mpId] longLongValue];
    int16_t low = (int16_t)MPConfigurationIntegerValue(bracketConfiguration[@"lo"]);
    int16_t high = (int16_t)MPConfigurationIntegerValue(bracketConfiguration[@"hi"]);
    return [self.filterEngine isDisabledByBracketWithMpId:mpId
                                                      low:low
                                                     high:high
                                               hasBracket:bracketConfiguration != nil];
}

- (BOOL)isDisabledByConsentKitFilter:(MPConsentKitFilter *)kitFilter {
    MPConsentState *state = [MPPersistenceUtilities
        effectiveConsentStateForMpid:[MParticle sharedInstance].identity.currentUser.userId];
    return [self.filterEngine isDisabledByConsentFilter:[self consentFilterSnapshotForFilter:kitFilter]
                                                consent:[self consentSnapshotForState:state]];
}

- (BOOL)isKitDisabled:(NSNumber *)kitCode {
    MPConsentState *state = [MPPersistenceUtilities
        effectiveConsentStateForMpid:[MParticle sharedInstance].identity.currentUser.userId];
    return [self.filterEngine isKitDisabledWithIsDisabledKit:[_disabledKits containsObject:kitCode]
                                               consentFilter:[self consentFilterSnapshotForFilter:self.kitConfigurations[kitCode].consentKitFilter]
                                                     consent:[self consentSnapshotForState:state]];
}

// The same rule isActiveAndNotDisabled: applies when forwarding: a kit that excludes anonymous users
// is not created or started while the current user is not logged in. The identity API reconfigures
// kits when the user or the login state changes, so the kit starts once the user logs in.
- (BOOL)isExcludedAsAnonymousUser:(MPKitConfiguration *)kitConfiguration {
    return kitConfiguration.excludeAnonymousUsers && ![MParticle sharedInstance].identity.currentUser.isLoggedIn;
}

- (id<MPKitProtocol>)startKit:(NSNumber *)integrationId configuration:(MPKitConfiguration *)kitConfiguration {
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"code == %@", integrationId];
    id<MPExtensionKitProtocol>kitRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] anyObject];
    
    if (!kitRegister) {
        MPILogWarning(@"startKit - kit register not found for integrationId: %@", integrationId);
        return nil;
    }
    
    if (kitRegister.wrapperInstance) {
        return kitRegister.wrapperInstance;
    }
    
    [self startKitRegister:kitRegister configuration:kitConfiguration];
    
    return kitRegister.wrapperInstance;
}

- (void)startKitRegister:(nonnull id<MPExtensionKitProtocol>)kitRegister configuration:(nonnull MPKitConfiguration *)kitConfiguration {
    MPILogDebug(@"startKitRegister - kit: %@ (code: %@)", kitRegister.name, kitRegister.code);
    
    BOOL disabled = [self isDisabledByBracketConfiguration:kitConfiguration.bracketConfiguration];
    if (disabled) {
        MPILogDebug(@"startKitRegister - kit %@ disabled by bracket configuration", kitRegister.code);
        return;
    }
    
    disabled = [self isKitDisabled:kitRegister.code];
    if (disabled) {
        MPILogDebug(@"startKitRegister - kit %@ disabled by disabledKits list", kitRegister.code);
        kitRegister.wrapperInstance = nil;
        return;
    }

    if ([self isExcludedAsAnonymousUser:kitConfiguration]) {
        MPILogDebug(@"startKitRegister - kit %@ excludes anonymous users and the current user is not logged in", kitRegister.code);
        return;
    }
    
    NSDictionary * configuration = kitConfiguration.configuration;
    if (configuration.count > 0) {
        if (!kitRegister.wrapperInstance) {
            kitRegister.wrapperInstance = [[NSClassFromString(kitRegister.className) alloc] init];
            if (!kitRegister.wrapperInstance) {
                MPILogWarning(@"startKitRegister - failed to create instance for kit %@ (class: %@)", kitRegister.code, kitRegister.className);
            }
        }
        
        MPKitAPI *kitApi = [[MPKitAPI alloc] initWithKitCode:kitRegister.code];
        if ([kitRegister.wrapperInstance respondsToSelector:@selector(setKitApi:)]) {
            [kitRegister.wrapperInstance setKitApi:kitApi];
        }
        
        if ([kitRegister.wrapperInstance respondsToSelector:@selector(didFinishLaunchingWithConfiguration:)]) {
            MPILogDebug(@"startKitRegister - launching kit %@ with configuration", kitRegister.code);
            if ([NSThread isMainThread]) {
                [self launchKitRegister:kitRegister withConfiguration:configuration];
            } else {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self launchKitRegister:kitRegister withConfiguration:configuration];
                });
            }
        }
    }
}

// A kit that throws while reading its server configuration must not take the host app down with it,
// and must not stop the remaining kits from launching.
- (void)launchKitRegister:(id<MPExtensionKitProtocol>)kitRegister withConfiguration:(NSDictionary *)configuration {
    @try {
        [kitRegister.wrapperInstance didFinishLaunchingWithConfiguration:configuration];
        [self scheduleConsentReplayForKit:kitRegister];
    } @catch (NSException *e) {
        MPILogError(@"Kit %@ threw an exception while launching with its configuration: %@", kitRegister.code, e);
    }
}

- (void)updateBracketsWithConfiguration:(NSDictionary *)configuration integrationId:(NSNumber *)integrationId {
    NSAssert(integrationId != nil, @"Required parameter. It cannot be nil.");

    dispatch_semaphore_wait(bracketsSemaphore, DISPATCH_TIME_FOREVER);

    if (!configuration) {
        [brackets removeObjectForKey:integrationId];
        dispatch_semaphore_signal(bracketsSemaphore);
        return;
    }
    long mpId = [[MPPersistenceUtilities mpId] longValue];
    short low = (short)MPConfigurationIntegerValue(configuration[@"lo"]);
    short high = (short)MPConfigurationIntegerValue(configuration[@"hi"]);

    MPBracket *bracket = brackets[integrationId];
    if (bracket) {
        bracket.mpId = mpId;
        bracket.low = low;
        bracket.high = high;
    } else {
        brackets[integrationId] = [[MPBracket alloc] initWithMpId:mpId low:low high:high];
    }

    dispatch_semaphore_signal(bracketsSemaphore);
}

#pragma mark Public accessors
- (NSMutableDictionary<NSNumber *, MPKitConfiguration *> *)kitConfigurations {
    if (_kitConfigurations) {
        return _kitConfigurations;
    }
    
    _kitConfigurations = [[NSMutableDictionary alloc] initWithCapacity:DEFAULT_ALLOCATION_FOR_KITS];
    
    return _kitConfigurations;
}

#pragma mark Filtering methods
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forCommerceEvent:(MPCommerceEvent *const)commerceEvent {
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    __block MPKitFilter *kitFilter = [[MPKitFilter alloc] initWithCommerceEvent:commerceEvent shouldFilter:NO];
    MPKitFilterConfigurationSnapshot *configurationSnapshot = [self filterSnapshotForConfiguration:kitConfiguration];
    if (!configurationSnapshot) {
        return kitFilter;
    }

    MPCommerceEventKind commerceEventKind = [commerceEvent kind];
    MPKitCommerceFilterDecision *decision = [self.filterEngine
        filterCommerceEventWithType:(NSUInteger)commerceEvent.type
        kind:(NSInteger)commerceEventKind
        customAttributes:commerceEvent.customAttributes
        beautifiedAttributes:commerceEvent.beautifiedAttributes
        transactionAttributes:commerceEvent.transactionAttributes.beautifiedDictionaryRepresentation
        configuration:configurationSnapshot];
    if (decision.shouldFilter) {
        return [[MPKitFilter alloc] initWithCommerceEvent:commerceEvent shouldFilter:YES];
    }

    __block MPCommerceEvent *forwardCommerceEvent = [commerceEvent copy];
    switch (decision.entityAction) {
        case MPKitCommerceEntityActionRemoveProductsAndImpressions:
            [forwardCommerceEvent setProducts:nil];
            [forwardCommerceEvent setImpressions:nil];
            return [[MPKitFilter alloc] initWithCommerceEvent:forwardCommerceEvent shouldFilter:NO];

        case MPKitCommerceEntityActionRemovePromotions:
            [forwardCommerceEvent.promotionContainer setPromotions:nil];
            return [[MPKitFilter alloc] initWithCommerceEvent:forwardCommerceEvent shouldFilter:NO];

        case MPKitCommerceEntityActionReturnOriginalEvent:
            return [[MPKitFilter alloc] initWithCommerceEvent:commerceEvent shouldFilter:NO];

        case MPKitCommerceEntityActionContinueFiltering:
            break;
    }

    NSDictionary *appFamilyFilter = decision.appFamilyFilter;
    if (appFamilyFilter.count > 0) {
        switch (commerceEventKind) {
            case MPCommerceEventKindProduct: {
                NSMutableArray *products = [[NSMutableArray alloc] init];
                [commerceEvent.products enumerateObjectsUsingBlock:^(MPProduct *product, NSUInteger idx, BOOL *stop) {
                    MPProduct *filteredProduct = [product copyMatchingHashedProperties:appFamilyFilter];
                    if (filteredProduct) {
                        [products addObject:filteredProduct];
                    }
                }];
                if (products.count > 0) {
                    [forwardCommerceEvent setProducts:products];
                }
                break;
            }

            case MPCommerceEventKindImpression:
                forwardCommerceEvent.impressions = [commerceEvent copyImpressionsMatchingHashedProperties:appFamilyFilter];
                break;

            case MPCommerceEventKindPromotion:
                forwardCommerceEvent.promotionContainer = [commerceEvent.promotionContainer copyMatchingHashedProperties:appFamilyFilter];
                break;

            default:
                break;
        }
    }

    if (decision.hasAttributeFilters) {
        [forwardCommerceEvent setBeautifiedAttributes:[decision.filteredBeautifiedAttributes mutableCopy]];
        [forwardCommerceEvent setCustomAttributes:decision.filteredCustomAttributes];

        // Kits also read these event-level fields through typed accessors, which do not read the
        // beautified attributes, so a blocked one is withheld from the forwarded event as well.
        NSDictionary *allowedAttributes = decision.filteredBeautifiedAttributes;
        if (decision.currencyIsBlocked) {
            forwardCommerceEvent.currency = nil;
            [forwardCommerceEvent mp_setCurrencyWithheld:YES];
        }
        if (!allowedAttributes[kMPExpCECheckoutOptions]) {
            forwardCommerceEvent.checkoutOptions = nil;
        }
        if (!allowedAttributes[kMPExpCEProductListName]) {
            forwardCommerceEvent.productListName = nil;
        }
        if (!allowedAttributes[kMPExpCEProductListSource]) {
            forwardCommerceEvent.productListSource = nil;
        }

        MPTransactionAttributes *source = forwardCommerceEvent.transactionAttributes;
        MPTransactionAttributes *filtered = [[MPTransactionAttributes alloc] init];
        NSSet<NSString *> *allowedKeys = decision.allowedTransactionAttributeKeys;
        if ([allowedKeys containsObject:kMPExpTAAffiliation]) {
            filtered.affiliation = source.affiliation;
        }
        if ([allowedKeys containsObject:kMPExpTAShipping]) {
            filtered.shipping = source.shipping;
        }
        if ([allowedKeys containsObject:kMPExpTATax]) {
            filtered.tax = source.tax;
        }
        if ([allowedKeys containsObject:kMPExpTARevenue]) {
            filtered.revenue = source.revenue;
        }
        if ([allowedKeys containsObject:kMPExpTATransactionId]) {
            filtered.transactionId = source.transactionId;
        }
        if ([allowedKeys containsObject:kMPExpTACouponCode]) {
            filtered.couponCode = source.couponCode;
        }
        forwardCommerceEvent.transactionAttributes = filtered;
    }

    [self project:kitRegister commerceEvent:forwardCommerceEvent completionHandler:^(NSArray<MPCommerceEvent *> *projectedCommerceEvents,
                                                                                     NSArray<MPEvent *> *projectedEvents,
                                                                                     NSArray<MPKitProjectionSnapshot *> *appliedProjections) {
        NSArray<MPKitProjectionSnapshot *> *appliedProjectionsArray = appliedProjections.count ? appliedProjections : nil;

        if (projectedEvents.count != 0) {
            for (MPEvent *projectedEvent in projectedEvents) {
                kitFilter = [[MPKitFilter alloc] initWithEvent:projectedEvent shouldFilter:NO appliedProjections:appliedProjectionsArray eventCopy:nil commerceEventCopy:commerceEvent];
                [self attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:@selector(logEvent:) parameters:nil messageType:MPMessageTypeEvent userInfo:[[NSDictionary alloc] init]];
            }
        }

        if (projectedCommerceEvents.count != 0) {
            for (MPCommerceEvent *projectedCommerceEvent in projectedCommerceEvents) {
                kitFilter = [[MPKitFilter alloc] initWithCommerceEvent:projectedCommerceEvent shouldFilter:NO appliedProjections:appliedProjectionsArray];
                [self attemptToLogCommerceEventToKit:kitRegister kitFilter:kitFilter];
            }
        }

    }];

    return kitFilter;
}

- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forEvent:(MPEvent *const)event selector:(SEL)selector {
    return [self filter:kitRegister forEvent:event selector:selector parameters:nil];
}

- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister
                forEvent:(MPEvent *const)event
                selector:(SEL)selector
              parameters:(MPForwardQueueParameters *)parameters {
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    __block MPKitFilter *kitFilter = [[MPKitFilter alloc] initWithEvent:event shouldFilter:NO];
    NSString *selectorString = NSStringFromSelector(selector);
    MPKitFilterConfigurationSnapshot *configurationSnapshot = [self filterSnapshotForConfiguration:kitConfiguration];
    if (!configurationSnapshot) {
        return kitFilter;
    }

    MPKitEventSnapshot *eventSnapshot = [[MPKitEventSnapshot alloc]
        initWithType:(NSUInteger)event.type
        name:event.name
        attributes:event.customAttributes
        selectorName:selectorString];
    MPKitEventFilterDecision *decision = [self.filterEngine filterEvent:eventSnapshot
                                                          configuration:configurationSnapshot];
    if (decision.shouldFilter) {
        return [[MPKitFilter alloc] initWithFilter:YES];
    }

    MPEvent *forwardEvent = [event copy];
    forwardEvent.customAttributes = decision.filteredAttributes;
    MPMessageType messageTypeCode = [MPEnum messageTypeFromNSString:decision.messageType];
    if (messageTypeCode != MPMessageTypeEvent && messageTypeCode != MPMessageTypeScreenView && messageTypeCode != MPMessageTypeMedia) {
        messageTypeCode = MPMessageTypeUnknown;
    }
    
    [self project:kitRegister event:forwardEvent messageType:messageTypeCode completionHandler:^(NSArray<MPEvent *> *projectedEvents, NSArray<MPKitProjectionSnapshot *> *appliedProjections) {
        NSArray<MPKitProjectionSnapshot *> *appliedProjectionsArray = appliedProjections.count > 0 ? appliedProjections : nil;
        
        for (MPEvent *projectedEvent in projectedEvents) {
            kitFilter = [[MPKitFilter alloc] initWithEvent:projectedEvent shouldFilter:NO appliedProjections:appliedProjectionsArray eventCopy:event commerceEventCopy:nil];
            SEL mutableSelector = selector;
            if (selector == @selector(logScreen:)) {
                for (NSUInteger i = 0; i < appliedProjectionsArray.count; i++) {
                    MPKitProjectionSnapshot *appliedProjection = appliedProjectionsArray[i];
                    if (appliedProjection.outboundMessageType == MPMessageTypeEvent) {
                        mutableSelector = @selector(logBaseEvent:);
                        break;
                    }
                }
            }
            [self attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:mutableSelector parameters:parameters messageType:messageTypeCode userInfo:[[NSDictionary alloc] init]];
        }
    }];
    
    return kitFilter;
}

- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forBaseEvent:(MPBaseEvent *const)event forSelector:(SEL)selector {
    MPKitFilter *kitFilter;
    if (event != nil) {
        kitFilter = [[MPKitFilter alloc] initWithEvent:event shouldFilter:NO];
    } else {
        kitFilter = [[MPKitFilter alloc] initWithFilter:NO];
    }
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    MPKitFilterConfigurationSnapshot *configurationSnapshot = [self filterSnapshotForConfiguration:kitConfiguration];
    if (configurationSnapshot &&
        [self.filterEngine shouldFilterBaseEventWithSelectorName:NSStringFromSelector(selector)
                                                  configuration:configurationSnapshot]) {
        return [[MPKitFilter alloc] initWithFilter:YES];
    }
    
    return kitFilter;
}

- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forUserAttributes:(NSDictionary *)userAttributes {
    if (!userAttributes) {
        return nil;
    }
    
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    NSDictionary *decisionAttributes = [self.filterEngine
        filterUserAttributes:userAttributes
        configuration:[self filterSnapshotForConfiguration:kitConfiguration]];
    if (decisionAttributes.count == 0) {
        return nil;
    }

    NSMutableDictionary *forwardAttributes = [[NSMutableDictionary alloc] initWithCapacity:decisionAttributes.count];
    [decisionAttributes enumerateKeysAndObjectsUsingBlock:^(NSString *key, id value, BOOL *stop) {
        forwardAttributes[key] = [value copy];
    }];
    return [[MPKitFilter alloc] initWithFilter:YES filteredAttributes:forwardAttributes];
}

- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forUserAttributeKey:(NSString *)key value:(id)value {
    if (!key) {
        return nil;
    }
    
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    BOOL shouldFilter = [self.filterEngine
        shouldFilterUserAttributeWithKey:key
        configuration:[self filterSnapshotForConfiguration:kitConfiguration]];
    return shouldFilter ? [[MPKitFilter alloc] initWithFilter:YES] : nil;
}

- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forUserIdentityKey:(NSString *)key identityType:(MPUserIdentity)identityType {
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    BOOL shouldFilter = [self.filterEngine
        shouldFilterUserIdentityWithType:(NSUInteger)identityType
        configuration:[self filterSnapshotForConfiguration:kitConfiguration]];
    return shouldFilter ? [[MPKitFilter alloc] initWithFilter:YES] : nil;
}

// CCPA and GDPR are filtered independently and both can survive, so the result is one combined
// state rather than a choice between the two regulations. A kit with no configuration at all is
// filtered outright: forwarding unfiltered consent to it would disclose more than the dashboard
// ever allowed.
- (MPKitFilter *)filter:(id<MPExtensionKitProtocol>)kitRegister forConsentState:(MPConsentState *)state {
    return [self filterConsentState:state configuration:self.kitConfigurations[kitRegister.code]];
}

- (MPKitFilter *)filterConsentState:(MPConsentState *)state configuration:(MPKitConfiguration *)configuration {
    if (!state) {
        return nil;
    }

    if (!configuration) {
        return [[MPKitFilter alloc] initWithFilter:YES];
    }

    MPConsentState *filteredState = [[MPConsentState alloc] init];
    BOOL hadConsent = state.ccpaConsentState != nil || state.gdprConsentState.count > 0;

    if (state.ccpaConsentState) {
        NSString *hash = [self.hasher hashConsentPurpose:kMPConsentCCPARegulationType purpose:kMPConsentCCPAPurposeName];
        if (![configuration.consentRegulationFilters[hash] isEqual:@0]) {
            [filteredState setCCPAConsentState:state.ccpaConsentState];
        }
    }

    NSString *gdprHash = [self.hasher hashConsentPurpose:kMPConsentGDPRRegulationType purpose:@""];
    if (![configuration.consentRegulationFilters[gdprHash] isEqual:@0]) {
        for (NSString *purpose in state.gdprConsentState) {
            NSString *hash = [self.hasher hashConsentPurpose:kMPConsentGDPRRegulationType purpose:purpose];
            if (![configuration.consentPurposeFilters[hash] isEqual:@0]) {
                [filteredState addGDPRConsentState:state.gdprConsentState[purpose] purpose:purpose];
            }
        }
    }

    BOOL hasConsent = filteredState.ccpaConsentState != nil || filteredState.gdprConsentState.count > 0;
    return [[MPKitFilter alloc] initWithConsentState:filteredState shouldFilter:hadConsent && !hasConsent];
}

#pragma mark Projection methods

- (MPKitCommerceEntityProjectionSource *)projectionSourceForProduct:(MPProduct *)product {
    return [[MPKitCommerceEntityProjectionSource alloc]
        initWithFields:[[product beautifiedAttributes] transformValuesToString]
            attributes:[[product userDefinedAttributes] transformValuesToString]];
}

- (MPKitCommerceEntityProjectionSource *)projectionSourceForPromotion:(MPPromotion *)promotion {
    return [[MPKitCommerceEntityProjectionSource alloc]
        initWithFields:[[promotion beautifiedAttributes] transformValuesToString]
            attributes:nil];
}

- (MPKitCommerceProjectionSource *)projectionSourceForCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSMutableArray<MPKitCommerceEntityProjectionSource *> *products = [NSMutableArray array];
    for (MPProduct *product in commerceEvent.products) {
        [products addObject:[self projectionSourceForProduct:product]];
    }

    NSMutableArray<MPKitCommerceEntityProjectionSource *> *impressions = [NSMutableArray array];
    [commerceEvent.impressions enumerateKeysAndObjectsUsingBlock:^(NSString *listName, NSSet<MPProduct *> *productImpressions, BOOL *stop) {
        for (MPProduct *product in productImpressions) {
            [impressions addObject:[self projectionSourceForProduct:product]];
        }
    }];

    NSMutableArray<MPKitCommerceEntityProjectionSource *> *promotions = [NSMutableArray array];
    for (MPPromotion *promotion in commerceEvent.promotionContainer.promotions) {
        [promotions addObject:[self projectionSourceForPromotion:promotion]];
    }

    return [[MPKitCommerceProjectionSource alloc]
        initWithType:commerceEvent.type
                kind:commerceEvent.kind
         eventFields:[[commerceEvent beautifiedAttributes] transformValuesToString]
     eventAttributes:[[commerceEvent customAttributes] transformValuesToString]
originalCustomAttributes:commerceEvent.customAttributes
            products:products
         impressions:impressions
          promotions:promotions];
}

- (NSDictionary<NSNumber *, MPKitProjectionSnapshot *> *)projectionsByIdForConfiguration:(MPKitConfiguration *)configuration {
    NSMutableDictionary<NSNumber *, MPKitProjectionSnapshot *> *projectionsById = [NSMutableDictionary dictionary];
    for (MPKitProjectionSnapshot *projection in configuration.projections) {
        projectionsById[@(projection.projectionId)] = projection;
    }
    for (id projection in configuration.defaultProjections) {
        if (!MPIsNull(projection)) {
            MPKitProjectionSnapshot *eventProjection = projection;
            projectionsById[@(eventProjection.projectionId)] = eventProjection;
        }
    }
    return projectionsById;
}

- (void)project:(id<MPExtensionKitProtocol>)kitRegister
      commerceEvent:(MPCommerceEvent *const)commerceEvent
  completionHandler:(void (^)(NSArray<MPCommerceEvent *> *projectedCommerceEvents,
                              NSArray<MPEvent *> *projectedEvents,
                              NSArray<MPKitProjectionSnapshot *> *appliedProjections))completionHandler {
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    
    if (!kitConfiguration.configuredMessageTypeProjections ||
        !(kitConfiguration.configuredMessageTypeProjections.count > MPMessageTypeCommerceEvent) ||
        ![kitConfiguration.configuredMessageTypeProjections[MPMessageTypeCommerceEvent] boolValue])
    {
        NSMutableArray<MPCommerceEvent *> *projectedCommerceEvents = [NSMutableArray array];
        NSMutableArray<MPEvent *> *projectedEvents = [NSMutableArray array];
        NSMutableArray<MPKitProjectionSnapshot *> *appliedProjections = [NSMutableArray array];
        
        [projectedCommerceEvents addObject:commerceEvent];
        
        completionHandler(projectedCommerceEvents, projectedEvents, appliedProjections);
        
        return;
    }

    NSMutableArray<MPCommerceEvent *> *projectedCommerceEvents = [NSMutableArray array];
    NSMutableArray<MPEvent *> *projectedEvents = [NSMutableArray array];
    NSMutableArray<MPKitProjectionSnapshot *> *appliedProjections = [NSMutableArray array];

    dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);

    // A raise anywhere between the wait and the signal would leak the lock and deadlock every
    // later kit call, so the projection runs inside a boundary that always signals. The
    // completion handler stays outside it, because kits reenter the container from there.
    @try {
        NSArray<MPKitProjectionOutput *> *outputs = [self.projectionEngine
            projectCommerceEvent:[self projectionSourceForCommerceEvent:commerceEvent]
            projections:kitConfiguration.projections ?: @[]];
        NSDictionary<NSNumber *, MPKitProjectionSnapshot *> *projectionsById =
            [self projectionsByIdForConfiguration:kitConfiguration];

        for (MPKitProjectionOutput *output in outputs) {
            switch (output.kind) {
                case MPKitProjectionOutputKindOriginalCommerceEvent:
                    [projectedCommerceEvents addObject:commerceEvent];
                    break;

                case MPKitProjectionOutputKindProjectedCommerceEvent: {
                    MPCommerceEvent *projectedCommerceEvent = [commerceEvent copy];
                    if (output.attributes) {
                        projectedCommerceEvent.customAttributes = output.attributes;
                    }
                    [projectedCommerceEvents addObject:projectedCommerceEvent];
                }
                    break;

                case MPKitProjectionOutputKindProjectedEvent: {
                    MPEvent *projectedEvent = [[MPEvent alloc] initWithName:output.projectedName type:MPEventTypeTransaction];
                    projectedEvent.customAttributes = output.attributes;
                    [projectedEvents addObject:projectedEvent];
                }
                    break;

                case MPKitProjectionOutputKindOriginalEvent:
                    break;
            }

            if (output.projectionId != nil) {
                MPKitProjectionSnapshot *appliedProjection = projectionsById[output.projectionId];
                if (appliedProjection) {
                    [appliedProjections addObject:appliedProjection];
                }
            }
        }
    } @catch (NSException *exception) {
        MPILogError(@"Exception projecting a commerce event for kit %@: %@", kitRegister.code, exception);
        [projectedCommerceEvents removeAllObjects];
        [projectedEvents removeAllObjects];
        [appliedProjections removeAllObjects];
    } @finally {
        dispatch_semaphore_signal(kitsSemaphore);
    }

    completionHandler(projectedCommerceEvents, projectedEvents, appliedProjections);
}

- (void)project:(id<MPExtensionKitProtocol>)kitRegister
          event:(MPEvent *const)event
    messageType:(MPMessageType)messageType
completionHandler:(void (^)(NSArray<MPEvent *> *projectedEvents,
                            NSArray<MPKitProjectionSnapshot *> *appliedProjections))completionHandler {
    MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
    
    if (!kitConfiguration.configuredMessageTypeProjections ||
        !(kitConfiguration.configuredMessageTypeProjections.count > messageType) ||
        ![kitConfiguration.configuredMessageTypeProjections[messageType] boolValue])
    {
        NSMutableArray<MPEvent *> *projectedEvents = [NSMutableArray array];
        NSMutableArray<MPKitProjectionSnapshot *> *appliedProjections = [NSMutableArray array];
        if (event) {
            [projectedEvents addObject:event];
        }
        
        completionHandler(projectedEvents, appliedProjections);
        
        return;
    }

    NSMutableArray<MPEvent *> *projectedEvents = [NSMutableArray array];
    NSMutableArray<MPKitProjectionSnapshot *> *appliedProjections = [NSMutableArray array];

    dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);

    // Projecting reads server-supplied projection rules against caller-supplied attributes. A
    // raise here used to escape while holding kitsSemaphore, which deadlocked every later kit
    // call rather than dropping one event. The completion handler runs after the signal because
    // kits reenter the container from it.
    @try {
        MPKitEventProjectionSource *source = [[MPKitEventProjectionSource alloc]
            initWithType:event.type
                    name:event.name
              attributes:event.customAttributes
           attributeKeys:event.customAttributes.allKeys ?: @[]
      matchingAttributes:[event.customAttributes transformValuesToString]
             messageType:messageType];
        id defaultProjection = kitConfiguration.defaultProjections[messageType];
        MPKitProjectionSnapshot *defaultSnapshot = MPIsNull(defaultProjection) ? nil : defaultProjection;
        NSArray<MPKitProjectionOutput *> *outputs = [self.projectionEngine
            projectEvent:source
            projections:kitConfiguration.projections ?: @[]
            defaultProjection:defaultSnapshot];
        NSDictionary<NSNumber *, MPKitProjectionSnapshot *> *projectionsById =
            [self projectionsByIdForConfiguration:kitConfiguration];

        for (MPKitProjectionOutput *output in outputs) {
            if (output.kind == MPKitProjectionOutputKindOriginalEvent) {
                [projectedEvents addObject:event];
                continue;
            }

            MPEvent *projectedEvent = [event copy];
            projectedEvent.name = output.projectedName;
            projectedEvent.customAttributes = output.attributes;
            [projectedEvents addObject:projectedEvent];

            MPKitProjectionSnapshot *appliedProjection = projectionsById[output.projectionId];
            if (appliedProjection) {
                [appliedProjections addObject:appliedProjection];
            }
        }
    } @catch (NSException *exception) {
        MPILogError(@"Exception projecting an event for kit %@: %@", kitRegister.code, exception);
        [projectedEvents removeAllObjects];
        [appliedProjections removeAllObjects];
    } @finally {
        dispatch_semaphore_signal(kitsSemaphore);
    }

    completionHandler(projectedEvents, appliedProjections);
}

- (nullable NSArray<NSNumber *> *)configuredKitsRegistry {
    BOOL anyKitsIncluded = self.supportedKits.count > 0;
    BOOL anyKitsConfigured = self.kitConfigurations.count > 0;
    if (!anyKitsIncluded || !anyKitsConfigured) {
        return nil;
    }
    NSMutableArray<NSNumber *> *configuredKits = [[NSMutableArray alloc] initWithCapacity:self.kitConfigurations.count];
    for (NSNumber *kitId in self.kitConfigurations.allKeys) {
        if ([self.supportedKits containsObject:kitId]) {
            [configuredKits addObject:kitId];
        }
    }
    return configuredKits;
}

#pragma mark Public methods

- (void)removeAllSideloadedKits {
    // Remove all sideloaded kits as new instances will be provided in the new MParticleOptions
    //
    // Identify sideloaded registers by their code, not by asking wrapperInstance whether it
    // responds to sideloadedKitCode. Both call sites (resetForSwitchingWorkspaces:, reset: in
    // mParticle.m) call flushSerializedKits immediately before this, and flushSerializedKits
    // detaches wrapperInstance to nil synchronously (to close a race with activeKitsRegistry -
    // see flushSerializedKits above) before this ever runs. [nil respondsToSelector:] is NO, so
    // that check stopped matching anything once wrapperInstance was already nil, and sideloaded
    // kits from the previous workspace were never removed. initWithInstance:kitCode: assigns
    // every sideloaded kit a code >= sideloadedKitCodeStartValue, and that assignment survives
    // the detach.
    NSSet *kits = [MPKitContainer_PRIVATE registeredKits];
    for (id<MPExtensionKitProtocol>kitRegister in kits) {
        if (kitRegister.code.integerValue >= sideloadedKitCodeStartValue) {
            [MPKitContainer_PRIVATE removeRegisteredKit:kitRegister];
        }
    }
}

- (void)removeKitsFromRegistryInvalidForWorkspaceSwitch {
    // Remove kits from registry that can't be freed so they won't receive new events
    // Leave any kit that was never used yet (i.e. was not used in the previous workspace)
    NSSet *kits = [MPKitContainer_PRIVATE registeredKits];
    for (id<MPExtensionKitProtocol>kitRegister in kits) {
        if (![kitRegister.wrapperInstance respondsToSelector:@selector(stop)] &&
            [self.kitConfigurations.allKeys containsObject:[kitRegister.wrapperInstance.class kitCode]]) {
            [MPKitContainer_PRIVATE removeRegisteredKit:kitRegister];
        }
    }
}

- (nullable NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistry {
    dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
    NSArray<id<MPExtensionKitProtocol>> *result = [self activeKitsRegistryWhenLocked];
    dispatch_semaphore_signal(kitsSemaphore);
    return result;
}

// configureKits: launches kits synchronously on the main thread while holding kitsSemaphore, and a
// kit can call back into the SDK from that launch. dispatch_semaphore is not reentrant, so a caller
// that can skip its work must not wait here.
- (nullable NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistryWithoutWaiting {
    if (dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_NOW) != 0) {
        return nil;
    }
    NSArray<id<MPExtensionKitProtocol>> *result = [self activeKitsRegistryWhenLocked];
    dispatch_semaphore_signal(kitsSemaphore);
    return result;
}

- (nullable NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistryWhenLocked {
    NSSet *kitsRegistryCopy = [MPKitContainer_PRIVATE registeredKits];
    if (kitsRegistryCopy.count == 0) {
        return nil;
    }

    NSMutableArray<id<MPExtensionKitProtocol>> *activeKits = [[NSMutableArray alloc] initWithCapacity:kitsRegistryCopy.count];

    for (id<MPExtensionKitProtocol> kitRegister in kitsRegistryCopy) {
        if ([self isActiveAndNotDisabled:kitRegister]) {
            [activeKits addObject:kitRegister];
        }
    }

    return activeKits.count > 0 ? activeKits : nil;
}

- (BOOL)isActiveAndNotDisabled:(id<MPExtensionKitProtocol>)kitRegister {
    return [self kitRegister:kitRegister passesGatesWhenActive:MPKitIsStarted(kitRegister.wrapperInstance)];
}

// The gates isActiveAndNotDisabled: applies before a kit receives anything: the bracket, the consent
// filter, the anonymous-user exclusion (eau) and disabledKits. active stands in for whether the kit
// reports itself started, so configureKits: can ask the same gates of a kit it has just launched.
- (BOOL)kitRegister:(id<MPExtensionKitProtocol>)kitRegister passesGatesWhenActive:(BOOL)active {
    MPBracket *bracket = [self bracketForKit:kitRegister.code];
    MParticleUser *currentUser = [MParticle sharedInstance].identity.currentUser;
    MPKitConfiguration *configuration = self.kitConfigurations[kitRegister.code];
    MPConsentState *state = [MPPersistenceUtilities effectiveConsentStateForMpid:currentUser.userId];

    return [self.filterEngine isKitActiveWithActive:active
                                              mpId:bracket.mpId
                                         bracketLow:bracket.low
                                        bracketHigh:bracket.high
                                         hasBracket:bracket != nil
                                       consentFilter:[self consentFilterSnapshotForFilter:configuration.consentKitFilter]
                                             consent:[self consentSnapshotForState:state]
                              excludesAnonymousUsers:configuration.excludeAnonymousUsers
                                         isLoggedIn:currentUser.isLoggedIn
                                      isDisabledKit:[_disabledKits containsObject:kitRegister.code]];
}

- (NSArray *)prepareKitConfigurations:(NSArray<NSDictionary *> *)kitConfigurations {
    if ([MParticle sharedInstance].stateMachine.optOut) {
        return nil;
    }

    if (MPIsNull(kitConfigurations) || kitConfigurations.count == 0) {
        return @[];
    }

    NSSet *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    if (registeredKits.count == 0) {
        return nil;
    }

    NSMutableSet<NSNumber *> *supportedKitSet = [[NSMutableSet alloc] initWithCapacity:registeredKits.count];
    for (id<MPExtensionKitProtocol> kitRegister in registeredKits) {
        if (kitRegister.code != nil) {
            [supportedKitSet addObject:kitRegister.code];
        }
    }
    if (supportedKitSet.count == 0) {
        return nil;
    }

    NSMutableArray *prepared = [[NSMutableArray alloc] initWithCapacity:kitConfigurations.count];
    for (id element in kitConfigurations) {
        if (![element isKindOfClass:[NSDictionary class]]) {
            [prepared addObject:MPKitPreparedRowUnprepared];
            continue;
        }
        NSDictionary *kitConfigurationDictionary = (NSDictionary *)element;
        NSNumber *integrationId = kitConfigurationDictionary[@"id"];
        if (![integrationId isKindOfClass:[NSNumber class]] ||
            MPKitIsSideloadedKitCode(integrationId) ||
            ![supportedKitSet containsObject:integrationId]) {
            [prepared addObject:MPKitPreparedRowUnprepared];
            continue;
        }

        MPKitConfiguration *parsed = nil;
        @try {
            parsed = [[MPKitConfiguration alloc] initWithDictionary:kitConfigurationDictionary
                                                             logger:[self sdkLogger]];
        } @catch (NSException *exception) {
            MPILogError(@"prepareKitConfigurations - could not parse the configuration for kit %@: %@",
                        integrationId,
                        exception.reason);
        }
        [prepared addObject:parsed ?: [NSNull null]];
    }

    return [prepared copy];
}

- (void)configureKits:(NSArray<NSDictionary *> *)kitConfigurations {
    [self configureKits:kitConfigurations preparedConfigurations:nil];
}

- (void)configureKits:(NSArray<NSDictionary *> *)kitConfigurations
preparedConfigurations:(NSArray *)preparedConfigurations {
    MPStateMachine_PRIVATE *stateMachine = [MParticle sharedInstance].stateMachine;
    
    // An applied server response with no kit section clears server-managed kits, just like an empty list.
    if (MPIsNull(kitConfigurations)) {
        kitConfigurations = @[];
    }
    MPILogDebug(@"configureKits - received %lu kit configuration(s) from server", (unsigned long)kitConfigurations.count);
    
    if (stateMachine.optOut) {
        // Opt-out alone is temporary: keep the latest configuration, so opting in can start the kits again.
        NSPredicate *isDictionary = [NSPredicate predicateWithBlock:^BOOL(id row, NSDictionary *bindings) {
            return [row isKindOfClass:[NSDictionary class]];
        }];
        dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
        self.originalConfig = [kitConfigurations filteredArrayUsingPredicate:isDictionary];
        dispatch_semaphore_signal(kitsSemaphore);
        MPILogDebug(@"configureKits - opted out, flushing kits");
        [self flushSerializedKits];
        self.kitsInitialized = YES;
        
        return;
    }
    
    dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
    
    // Reached from the server response, from replayed originalConfig and from a deferred
    // configuration, so the element type is not guaranteed by the caller. originalConfig is
    // declared as an array of dictionaries and every consumer subscripts its elements by key, so
    // anything else is dropped once here rather than guarded at each read.
    BOOL hasAlignedPrepared = (preparedConfigurations != nil && preparedConfigurations.count == kitConfigurations.count);
    NSMutableArray<NSDictionary *> *usableConfigurations = [[NSMutableArray alloc] initWithCapacity:kitConfigurations.count];
    NSMutableArray *usablePrepared = hasAlignedPrepared ? [[NSMutableArray alloc] initWithCapacity:kitConfigurations.count] : nil;
    for (NSUInteger i = 0; i < kitConfigurations.count; i++) {
        id element = kitConfigurations[i];
        if ([element isKindOfClass:[NSDictionary class]]) {
            [usableConfigurations addObject:element];
            if (usablePrepared != nil) {
                [usablePrepared addObject:preparedConfigurations[i]];
            }
        }
    }
    if (usableConfigurations.count != kitConfigurations.count) {
        MPILogError(@"configureKits - skipping %lu kit configuration(s) that are not objects",
                    (unsigned long)(kitConfigurations.count - usableConfigurations.count));
    }

    self.originalConfig = [usableConfigurations copy];
    
    NSPredicate *predicate;
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    NSDictionary *userAttributes = userDefaults[kMPUserAttributeKey];
    NSArray *userIdentities = userDefaults[kMPUserIdentityArrayKey];
    NSArray<NSNumber *> *supportedKits = [self supportedKits];
    id<MPExtensionKitProtocol>kitRegister;
    id<MPKitProtocol> kitInstance;
    Class NSStringClass = [NSString class];
    Class NSNumberClass = [NSNumber class];
    Class NSArrayClass = [NSArray class];
    
    // Tear down server-managed kits that the server no longer names, even if a gate currently
    // keeps them out of the active list. Sideloaded kits are configured locally.
    NSMutableArray<NSNumber *> *deactivateKits = [NSMutableArray array];
    for (kitRegister in [MPKitContainer_PRIVATE registeredKits]) {
        if (kitRegister.wrapperInstance != nil &&
            !MPKitIsSideloadedKitCode(kitRegister.code) &&
            ![deactivateKits containsObject:kitRegister.code]) {
            [deactivateKits addObject:kitRegister.code];
        }
    }
    
    // Configure kits according to server instructions
    for (NSUInteger rowIndex = 0; rowIndex < usableConfigurations.count; rowIndex++) {
        NSDictionary *kitConfigurationDictionary = usableConfigurations[rowIndex];
        MPKitConfiguration *kitConfiguration = nil;
        
        NSNumber *integrationId = kitConfigurationDictionary[@"id"];

        if (MPKitIsSideloadedKitCode(integrationId)) {
            MPILogError(@"configureKits - ignoring a server configuration for sideloaded kit code %@: sideloaded kits are configured locally", integrationId);
            continue;
        }

        // Remove mentioned server-managed kits from the teardown list before parsing their entries.
        // An unusable replacement must not stop a kit the server still names. Use isEqual: rather
        // than isEqualToNumber: because a malformed entry can carry a nonnumeric id. An exception
        // here would leave kitsSemaphore held.
        if (deactivateKits.count != 0) {
            for (NSUInteger i = 0; i < deactivateKits.count; i++) {
                if ([deactivateKits[i] isEqual:integrationId]) {
                    [deactivateKits removeObjectAtIndex:i];
                    break;
                }
            }
        }

        predicate = [NSPredicate predicateWithFormat:@"SELF == %@", integrationId];
        BOOL isKitSupported = [supportedKits filteredArrayUsingPredicate:predicate].count > 0;
        
        if (isKitSupported) {
            predicate = [NSPredicate predicateWithFormat:@"code == %@", integrationId];
            kitRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] anyObject];
            kitInstance = kitRegister.wrapperInstance;
            id preparedEntry = usablePrepared != nil ? usablePrepared[rowIndex] : nil;
            if ([preparedEntry isKindOfClass:[MPKitConfiguration class]]) {
                kitConfiguration = (MPKitConfiguration *)preparedEntry;
            } else if (preparedEntry == [NSNull null]) {
                kitConfiguration = nil;
            } else {
                @try {
                    kitConfiguration = [[MPKitConfiguration alloc] initWithDictionary:kitConfigurationDictionary logger:[self sdkLogger]];
                } @catch (NSException *exception) {
                    MPILogError(@"configureKits - could not parse the configuration for kit %@: %@", integrationId, exception.reason);
                    continue;
                }
            }

            // The parser rejects an entry by returning nil rather than raising, so this needs the
            // same guard as initializeKits. Storing nil under a live key removes the configuration
            // this entry was meant to replace, and everything below would then configure the kit
            // from nothing.
            if (kitConfiguration == nil) {
                MPILogError(@"configureKits - skipping an unusable configuration for kit %@", integrationId);
                continue;
            }

            self.kitConfigurations[integrationId] = kitConfiguration;
            
            MPILogDebug(@"configureKits - configuring kit %@ (existing instance: %@)", integrationId, kitInstance ? @"YES" : @"NO");
            
            BOOL disabled = [self isKitDisabled:kitRegister.code];

            if (kitInstance) {
                if (disabled) {
                    kitRegister.wrapperInstance = nil;
                } else {
                    [self updateBracketsWithConfiguration:kitConfiguration.bracketConfiguration integrationId:integrationId];
                    
                    NSDictionary *configuration = kitConfiguration.configuration;
                    // Kit callbacks in this loop run while kitsSemaphore is held, so a raise must not
                    // unwind past the signal at the end of this method.
                    if ([kitInstance respondsToSelector:@selector(setConfiguration:)]) {
                        @try {
                            [kitInstance setConfiguration:configuration];
                        } @catch (NSException *exception) {
                            MPILogError(@"Exception thrown while configuring kit (%@): %@", kitInstance, exception);
                        }
                    }
                }
                
            } else {
                MPILogDebug(@"configureKits - starting new kit instance for kit %@", integrationId);
                @try {
                    [self startKitRegister:kitRegister configuration:kitConfiguration];
                } @catch (NSException *exception) {
                    MPILogError(@"Exception thrown while creating kit %@: %@", integrationId, exception);
                }
                kitInstance = kitRegister.wrapperInstance;
                
                if (kitInstance) {
                    [self updateBracketsWithConfiguration:kitConfiguration.bracketConfiguration integrationId:integrationId];
                }
                
                [self updateBracketsWithConfiguration:kitConfiguration.bracketConfiguration integrationId:integrationId];
            }
            
            if (kitInstance) {
                if (!MPKitIsStarted(kitInstance) && !disabled && ![self isExcludedAsAnonymousUser:kitConfiguration]) {
                    if ([kitInstance respondsToSelector:@selector(setLaunchOptions:)]) {
                        @try {
                            [kitInstance setLaunchOptions:stateMachine.launchOptions];
                        } @catch (NSException *exception) {
                            MPILogError(@"Exception thrown while setting launch options on kit (%@): %@", kitInstance, exception);
                        }
                    }
                    
                    if ([kitInstance respondsToSelector:@selector(start)]) {
                        @try {
                            [kitInstance start];
                        }
                        @catch (NSException *exception) {
                            MPILogError(@"Exception thrown while starting kit (%@): %@", kitInstance, exception);
                        }
                    }
                }
                
                // The stored attributes and identities go only to a kit that every later forward could
                // reach: the bracket, consent filter, anonymous-user exclusion and disabledKits gates
                // apply here as they do in activeKitsRegistry. A kit detached above in this pass has no
                // wrapperInstance and gets nothing. The attribute marker below is written only when
                // the attributes are sent, so they follow at the first pass that passes the gates.
                BOOL syncAllowed = kitRegister.wrapperInstance != nil &&
                    [self kitRegister:kitRegister passesGatesWhenActive:YES];

                NSArray *alreadySynchedUserAttributes = userDefaults[kMPSynchedUserAttributesKey];
                if (syncAllowed && userAttributes && ![alreadySynchedUserAttributes containsObject:integrationId]) {
                    NSMutableArray *synchedUserAttributes = [[NSMutableArray alloc] initWithCapacity:alreadySynchedUserAttributes.count + 1];
                    [synchedUserAttributes addObjectsFromArray:alreadySynchedUserAttributes];
                    [synchedUserAttributes addObject:integrationId];
                    userDefaults[kMPSynchedUserAttributesKey] = synchedUserAttributes;
                    
                    NSEnumerator *attributeEnumerator = [userAttributes keyEnumerator];
                    NSString *key;
                    id value;
                    while ((key = [attributeEnumerator nextObject])) {
                        if (![MParticle.sharedInstance.dataPlanFilter isBlockedUserAttributeKey:key]) {
                            value = userAttributes[key];
                            MPKitFilter *kitFilter = [self filter:kitRegister forUserAttributeKey:key value:value];
                            if (!kitFilter.shouldFilter) {
                                FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:[[[MParticle sharedInstance] identity] currentUser] kitConfiguration:self.kitConfigurations[kitRegister.code]];
                                @try {
                                    if ([kitInstance respondsToSelector:@selector(onSetUserAttribute:)] && filteredUser != nil) {
                                        [kitInstance onSetUserAttribute:filteredUser];
                                    } else if ([kitInstance respondsToSelector:@selector(setUserAttribute:value:)] && [value isKindOfClass:NSStringClass]) {
                                        [kitInstance setUserAttribute:key value:value];
                                    } else if ([kitInstance respondsToSelector:@selector(setUserAttribute:value:)] && [value isKindOfClass:NSNumberClass]) {
                                        value = [value stringValue];
                                        [kitInstance setUserAttribute:key value:value];
                                    } else if ([kitInstance respondsToSelector:@selector(setUserAttribute:values:)] && [value isKindOfClass:NSArrayClass]) {
                                        [kitInstance setUserAttribute:key values:value];
                                    }
                                } @catch (NSException *exception) {
                                    MPILogError(@"Exception thrown while forwarding a user attribute to kit (%@): %@", kitInstance, exception);
                                }
                            }
                        }
                    }
                }
                
                if (syncAllowed && userIdentities && [kitInstance respondsToSelector:@selector(setUserIdentity:identityType:)]) {
                    for (NSDictionary *userIdentity in userIdentities) {
                        // The array is read back from storage; a malformed entry must not raise here.
                        if (![userIdentity isKindOfClass:[NSDictionary class]]) {
                            continue;
                        }
                        MPUserIdentity identityType = (MPUserIdentity)[userIdentity[kMPUserIdentityTypeKey] intValue];
                        // The stored array holds the device identities beside the user identities, and no
                        // other path hands a device identity to a kit: setIdentitySync gates on this same
                        // check and the filtered user drops the device types.
                        if (![MPIdentityUserStoragePRIVATE isUserIdentity:(NSInteger)identityType]) {
                            continue;
                        }
                        if (![MParticle.sharedInstance.dataPlanFilter isBlockedUserIdentityType:(MPIdentity)identityType]) {
                            NSString *identityString = userIdentity[kMPUserIdentityIdKey];

                            // The kit's own identity filter applies here as it does to every later identity
                            // change, and as the user attribute loop above applies the attribute filter.
                            MPKitFilter *kitFilter = [self filter:kitRegister forUserIdentityKey:identityString identityType:identityType];
                            if (!kitFilter.shouldFilter) {
                                @try {
                                    [kitInstance setUserIdentity:identityString identityType:identityType];
                                } @catch (NSException *exception) {
                                    MPILogError(@"Exception thrown while forwarding a user identity to kit (%@): %@", kitInstance, exception);
                                }
                            }
                        }
                    }
                }
                [self scheduleConsentReplayForKit:kitRegister];
            }
        } else {
            MPILogWarning(@"SDK is trying to configure a kit (code = %@). However, it is not currently registered with the core SDK.", integrationId);
        }
    }
    
    // Remove currently configured kits that were not in the instructions from the server
    if (deactivateKits.count != 0) {
        for (NSNumber *ek in deactivateKits) {
            predicate = [NSPredicate predicateWithFormat:@"code == %@", ek];
            kitRegister = [[[MPKitContainer_PRIVATE registeredKits] filteredSetUsingPredicate:predicate] anyObject];
            [self freeKit:kitRegister.code];
        }
    }
    
    MPILogDebug(@"configureKits complete - marking kitsInitialized = YES, configured %lu kit(s)", (unsigned long)self.kitConfigurations.count);
    dispatch_semaphore_signal(kitsSemaphore);

    // Setting the flag runs the app's onKitsInitialized: blocks, which may call kitInstance: or
    // isKitActive: and so wait on kitsSemaphore.
    self.kitsInitialized = YES;
}

- (nullable NSArray<NSNumber *> *)supportedKits {
    NSSet *registeredKits = [MPKitContainer_PRIVATE registeredKits];
    if (registeredKits.count == 0) {
        return nil;
    }
    
    NSMutableArray<NSNumber *> *supportedKits = [[NSMutableArray alloc] initWithCapacity:registeredKits.count];
    for (id<MPExtensionKitProtocol>kitRegister in registeredKits) {
        [supportedKits addObject:kitRegister.code];
    }
    
    return supportedKits;
}

#pragma mark Forward methods
- (void)forwardCommerceEventCall:(MPCommerceEvent *)commerceEvent {
    if (!self.kitsInitialized || [self shouldQueueForInitialConfig]) {
        MPForwardQueueItem *forwardQueueItem = [[MPForwardQueueItem alloc] initWithCommerceEvent:commerceEvent];
        if (!forwardQueueItem) {
            return;
        }

        if ([self enqueueForwardItemIfUninitialized:forwardQueueItem]) {
            MPILogWarning(@"Kits not initialized - queueing commerce event");
            return;
        }
    }
    
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        [self filter:kitRegister forCommerceEvent:commerceEvent];
    }
}

- (void)attemptToLogCommerceEventToKit:(id<MPExtensionKitProtocol>)kitRegister kitFilter:(MPKitFilter *)kitFilter {
    __block NSNumber *lastKit = nil;
    
    if (kitFilter.shouldFilter && !kitFilter.filteredAttributes) {
        MPILogDebug(@"Kit filtered out event: %@", kitFilter.forwardCommerceEvent);
        return;
    }
    
    if (kitFilter.forwardCommerceEvent || kitFilter.forwardEvent) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MPKitExecStatus *execStatus = nil;
            
            id<MPKitProtocol> kit = kitRegister.wrapperInstance;
            SEL logBaseEventSelector = @selector(logBaseEvent:);
            SEL logCommerceEventSelector = @selector(logCommerceEvent:);
            SEL logEventSelector = @selector(logEvent:);
            
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            @try {
                if (kitFilter.forwardCommerceEvent) {
                    if ([kit respondsToSelector:logBaseEventSelector]) {
                        execStatus = [kit logBaseEvent:kitFilter.forwardCommerceEvent];
                    } else if ([kit respondsToSelector:logCommerceEventSelector]) {
                        execStatus = [kit logCommerceEvent:kitFilter.forwardCommerceEvent];
                    } else if ([kit respondsToSelector:logEventSelector]) {
                        NSArray *expandedInstructions = [kitFilter.forwardCommerceEvent expandedInstructions];
                        
                        for (MPCommerceEventInstruction *commerceEventInstruction in expandedInstructions) {
                            [kit logEvent:commerceEventInstruction.event];
                        }
                        
                        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:[[kit class] kitCode] returnCode:MPKitReturnCodeSuccess];
                    }
                }
                
                if (kitFilter.forwardEvent) {
                    if ([kit respondsToSelector:logEventSelector] && [kitFilter.forwardEvent isKindOfClass:[MPEvent class]]) {
                        execStatus = [kit logEvent:(MPEvent *)(kitFilter.forwardEvent)];
                    } else if ([kit respondsToSelector:@selector(logBaseEvent:)]) {
                        execStatus = [kit logBaseEvent:kitFilter.forwardEvent];
                    }
                }
            } @catch (NSException *e) {
                MPILogError(@"Kit handler threw an exception: %@", e);
            }
#pragma clang diagnostic pop
            
            if (execStatus.success) {
                MPILogDebug(@"Successfully forwarded commerce event to kit: %@ (code: %@)", kitRegister.name, kitRegister.code);
            } else {
                MPILogError(@"Failed to forward commerce event to kit: %@ (code: %@)", kitRegister.name, kitRegister.code);
            }
            
            NSNumber *currentKit = kitRegister.code;
            if (execStatus.success && ![lastKit isEqualToNumber:currentKit]) {
                lastKit = currentKit;
                
                [self forwardCommerceEventRecord:kitFilter execStatus:execStatus commerceEvent:kitFilter.originalCommerceEvent];
                MPILogDebug(@"Forwarded logCommerceEvent call to kit: %@", kitRegister.name);
            }
        });
    }
}

- (void)forwardSDKCall:(SEL)selector event:(MPBaseEvent *)event parameters:(MPForwardQueueParameters *)parameters messageType:(MPMessageType)messageType userInfo:(NSDictionary *)userInfo {
    if (!self.kitsInitialized || [self shouldQueueForInitialConfig]) {
        if (!self.kitsInitialized && messageType == MPMessageTypePushRegistration) {
            return;
        }
        
        MPForwardQueueItem *forwardQueueItem = nil;
        if (event) {
            forwardQueueItem = [[MPForwardQueueItem alloc] initWithSelector:selector event:event messageType:messageType];
        } else if (selector != @selector(logEvent:)) {
            forwardQueueItem = [[MPForwardQueueItem alloc] initWithSelector:selector parameters:parameters messageType:messageType];
        }
        
        if (!forwardQueueItem) {
            return;
        }

        if ([self enqueueForwardItemIfUninitialized:forwardQueueItem parameters:parameters]) {
            if (event) {
                MPILogVerbose(@"Kits not initialized - queueing event message: %@", event);
            } else {
                MPILogVerbose(@"Kits not initialized - queueing message with selector: %@", NSStringFromSelector(selector));
            }
            return;
        }
    }
    
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    MPILogDebug(@"forwardSDKCall - selector: %@, activeKits: %lu", NSStringFromSelector(selector), (unsigned long)activeKitsRegistry.count);
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        if (event && [event isMemberOfClass:[MPEvent class]]) {
            [self filter:kitRegister forEvent:(MPEvent *)event selector:selector parameters:parameters];
        } else {
            MPKitFilter *kitFilter = [self filter:kitRegister forBaseEvent:event forSelector:selector];
            [self attemptToLogEventToKit:kitRegister kitFilter:kitFilter selector:selector parameters:parameters messageType:messageType userInfo:userInfo];
        }
    }
}

- (void)attemptToLogEventToKit:(id<MPExtensionKitProtocol>)kitRegister kitFilter:(MPKitFilter *)kitFilter selector:(SEL)selector parameters:(nullable MPForwardQueueParameters *)parameters messageType:(MPMessageType)messageType userInfo:(NSDictionary *)userInfo {
    if (kitFilter.shouldFilter && !kitFilter.filteredAttributes) {
        MPILogDebug(@"Kit filtered out event: %@", kitFilter.forwardEvent.description);
        return;
    }
    
    __block NSNumber *lastKit = nil;
    
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([kitFilter.forwardEvent isKindOfClass:[MPEvent class]] && ((MPEvent *)kitFilter.forwardEvent).name != nil) {
            MPILogDebug(@"Forwarding %@ call to kit: %@", ((MPEvent *)kitFilter.forwardEvent).name, kitRegister.name);
        } else if (NSStringFromSelector(selector) != nil) {
            MPILogDebug(@"Forwarding %@ call to kit: %@", NSStringFromSelector(selector), kitRegister.name);
        }
        
        MPKitExecStatus *execStatus = nil;
        
        @try {
            id<MPKitProtocol> kit = kitRegister.wrapperInstance;
            SEL effectiveSelector = selector;

            if ([kit respondsToSelector:@selector(logBaseEvent:)] &&
                (selector == @selector(logEvent:) || selector == @selector(logBaseEvent:))) {
                effectiveSelector = @selector(logBaseEvent:);
            }

            id filteredUser = nil;
            if (effectiveSelector == @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:) ||
                effectiveSelector == @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:)) {
                if (kitFilter.shouldFilter) {
                    MPILogDebug(@"%@ filtered out for kit: %@ - shouldFilter: YES",
                                NSStringFromSelector(effectiveSelector), kitRegister.name);
                    return;
                }

                MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
                MPILogVerbose(@"%@ - kit: %@, currentUser: %@", NSStringFromSelector(effectiveSelector),
                              kitRegister.name, currentUser ? currentUser.userId : @"nil");
                filteredUser = [[FilteredMParticleUser alloc]
                    initWithMParticleUser:currentUser
                         kitConfiguration:self.kitConfigurations[kitRegister.code]];
            }

            if ((effectiveSelector == @selector(logEvent:) || effectiveSelector == @selector(logScreen:)) &&
                ![kitFilter.forwardEvent isKindOfClass:[MPEvent class]]) {
                return;
            }
            if (effectiveSelector == @selector(logBaseEvent:) && !kitFilter.forwardEvent) {
                return;
            }

            __block MPKitInvocationResult *result = nil;
            BOOL isPlacementSelector =
                (effectiveSelector == @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:) ||
                 effectiveSelector == @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:));
            NSString *scopedScreenViewId = parameters.scopedScreenViewId;
            NSString *wrapperRouteKey = MPForwardQueueParametersGetWrapperRouteKey(parameters);
            id<MPStateMachineProtocol> stateMachine = (isPlacementSelector || scopedScreenViewId != nil || wrapperRouteKey.length > 0)
                ? [MParticle sharedInstance].stateMachine
                : nil;
            BOOL scopedChecksValid = (stateMachine != nil && !stateMachine.optOut);
            if (scopedChecksValid &&
                parameters.scopedScreenViewIdGeneration != nil &&
                [stateMachine respondsToSelector:@selector(screenViewIdGeneration)] &&
                [stateMachine screenViewIdGeneration] != parameters.scopedScreenViewIdGeneration.unsignedLongLongValue) {
                scopedChecksValid = NO;
            }
            if (scopedChecksValid) {
                if (parameters.scopedScreenViewIdUserId != nil &&
                    parameters.scopedScreenViewIdUserId.longLongValue != 0) {
                    NSNumber *liveUserId = [[[MParticle sharedInstance] identity] currentUser].userId;
                    if (liveUserId != nil && ![parameters.scopedScreenViewIdUserId isEqual:liveUserId]) {
                        scopedChecksValid = NO;
                    }
                } else {
                    NSNumber *capturedSwitchGeneration = MPForwardQueueParametersGetScopedUserSwitchGeneration(parameters);
                    if (capturedSwitchGeneration != nil) {
                        MPIdentityApi *identity = [[MParticle sharedInstance] identity];
                        uint64_t liveSwitchGeneration = [identity respondsToSelector:@selector(mp_nonZeroUserSwitchGeneration)]
                            ? [identity mp_nonZeroUserSwitchGeneration]
                            : 0;
                        if (liveSwitchGeneration != capturedSwitchGeneration.unsignedLongLongValue) {
                            scopedChecksValid = NO;
                        }
                    } else if (parameters.scopedScreenViewIdUserId != nil) {
                        NSNumber *liveUserId = [[[MParticle sharedInstance] identity] currentUser].userId;
                        if (liveUserId != nil && ![parameters.scopedScreenViewIdUserId isEqual:liveUserId]) {
                            scopedChecksValid = NO;
                        }
                    }
                }
            }
            if (!scopedChecksValid) {
                scopedScreenViewId = nil;
            } else if (wrapperRouteKey.length > 0) {
                MPWrapperRouteScreenViewIdStatus routeStatus = MPWrapperRouteScreenViewIdStatusFallbackAllowed;
                NSString *routeScreenViewId = [[MPAutoScreenTracker shared] screenViewIdForWrapperRouteKey:wrapperRouteKey
                                                                                              stateMachine:(MPStateMachine_PRIVATE *)stateMachine
                                                                                                    status:&routeStatus];
                if (routeStatus == MPWrapperRouteScreenViewIdStatusResolved && routeScreenViewId.length > 0) {
                    scopedScreenViewId = routeScreenViewId;
                } else if (routeStatus == MPWrapperRouteScreenViewIdStatusUnknownRouteKey ||
                           routeStatus == MPWrapperRouteScreenViewIdStatusOptedOut) {
                    scopedScreenViewId = nil;
                }
            }
            if (isPlacementSelector && [kit respondsToSelector:effectiveSelector] && !MPForwardQueueParametersConsumeColdStartWait(parameters)) {
                return;
            }
            if (stateMachine != nil &&
                [stateMachine respondsToSelector:@selector(withScopedPlacementScreenViewId:perform:)]) {
                [stateMachine withScopedPlacementScreenViewId:scopedScreenViewId perform:^{
                    result = [self.selectorInvoker invoke:(id<MPKitDispatchTarget>)kit
                                             selectorName:NSStringFromSelector(effectiveSelector)
                                                    event:kitFilter.forwardEvent
                                             filteredUser:filteredUser
                                               parameters:parameters];
                }];
            } else {
                result = [self.selectorInvoker invoke:(id<MPKitDispatchTarget>)kit
                                         selectorName:NSStringFromSelector(effectiveSelector)
                                                event:kitFilter.forwardEvent
                                         filteredUser:filteredUser
                                           parameters:parameters];
            }

            switch (result.outcome) {
                case MPKitInvocationOutcomeReturnedStatus:
                    if ([result.returnedObject isKindOfClass:[MPKitExecStatus class]]) {
                        execStatus = (MPKitExecStatus *)result.returnedObject;
                    } else {
                        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:kitRegister.code
                                                                  returnCode:MPKitReturnCodeFail];
                    }
                    break;
                case MPKitInvocationOutcomeCompletedWithoutStatus:
                    execStatus = [[MPKitExecStatus alloc] initWithSDKCode:kitRegister.code
                                                              returnCode:MPKitReturnCodeSuccess];
                    break;
                case MPKitInvocationOutcomeNotImplemented:
                    execStatus = [[MPKitExecStatus alloc] initWithSDKCode:kitRegister.code
                                                              returnCode:MPKitReturnCodeFail];
                    MPILogError(@"Forwarded selector: %@ is not supported by this kit",
                                NSStringFromSelector(effectiveSelector));
                    break;
                case MPKitInvocationOutcomeMissingArguments:
                    execStatus = [[MPKitExecStatus alloc] initWithSDKCode:kitRegister.code
                                                              returnCode:MPKitReturnCodeFail];
                    MPILogError(@"Forwarded selector: %@ is missing required arguments",
                                NSStringFromSelector(effectiveSelector));
                    break;
                case MPKitInvocationOutcomeUnknownSelector:
                    execStatus = [[MPKitExecStatus alloc] initWithSDKCode:kitRegister.code
                                                              returnCode:MPKitReturnCodeFail];
                    break;
            }
            
            if (execStatus.success) {
                MPILogDebug(@"Successfully forwarded SDK call to kit: %@ (code: %@)", kitRegister.name, kitRegister.code);
            } else {
                MPILogError(@"Failed to forward SDK call to kit: %@ (code: %@)", kitRegister.name, kitRegister.code);
            }
        } @catch (NSException *e) {
            execStatus = [[MPKitExecStatus alloc] initWithSDKCode:kitRegister.code returnCode:MPKitReturnCodeFail];
            MPILogError(@"Kit handler threw an exception: %@", e);
        }
        
        NSNumber *currentKit = kitRegister.code;
        if (execStatus.success && ![lastKit isEqualToNumber:currentKit] && messageType != MPMessageTypeUnknown && messageType != MPMessageTypeMedia) {
            lastKit = currentKit;
            
            if (!kitFilter.appliedProjections) {
                [self forwardEventRecord:kitFilter messageType:messageType userInfo:userInfo execStatus:execStatus event:kitFilter.originalEvent];
            } else if (kitFilter.originalCommerceEventCopy) {
                [self forwardCommerceEventRecord:kitFilter execStatus:execStatus commerceEvent:kitFilter.originalCommerceEventCopy];
            } else if (kitFilter.originalEventCopy) {
                [self forwardEventRecord:kitFilter messageType:messageType userInfo:userInfo execStatus:execStatus event:kitFilter.originalEventCopy];
            }
        }
    });
}

- (void)forwardEventRecord:(MPKitFilter *)kitFilter messageType:(MPMessageType)messageType userInfo:(NSDictionary *)userInfo execStatus:(MPKitExecStatus*) execStatus event:(MPBaseEvent *)event{
    MPForwardRecord *forwardRecord = nil;
    
    if (messageType == MPMessageTypeOptOut || messageType == MPMessageTypePushRegistration) {
        forwardRecord = [[MPForwardRecord alloc] initWithMessageType:messageType
                                                          execStatus:execStatus
                                                           stateFlag:[userInfo[@"state"] boolValue]];
    } else {
        
        forwardRecord = [[MPForwardRecord alloc] initWithMessageType:messageType
                                                          execStatus:execStatus
                                                           kitFilter:kitFilter
                                                       originalEvent:event];
    }
    
    if (forwardRecord != nil) {
        dispatch_async([MParticle messageQueue], ^{
            [[MParticle sharedInstance].persistenceAdapter saveForwardRecord:forwardRecord.implementation];
        });
    }
}

- (void)forwardCommerceEventRecord:(MPKitFilter *)kitFilter execStatus:(MPKitExecStatus*) execStatus commerceEvent:(MPCommerceEvent *)commerceEvent{
    MPForwardRecord *forwardRecord = [[MPForwardRecord alloc] initWithMessageType:MPMessageTypeCommerceEvent
                                                                       execStatus:execStatus
                                                                        kitFilter:kitFilter
                                                                    originalEvent:commerceEvent];
    dispatch_async([MParticle messageQueue], ^{
        [[MParticle sharedInstance].persistenceAdapter saveForwardRecord:forwardRecord.implementation];
    });
}

- (void)forwardSDKCall:(SEL)selector userAttributeKey:(NSString *)key value:(id)value kitHandler:(void (^)(id<MPKitProtocol> kit, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler {
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    SEL setUserAttributeSelector = @selector(setUserAttribute:value:);
    SEL setUserAttributeListSelector = @selector(setUserAttribute:values:);
    SEL otherUserAttributeSelector = NULL;
    
    if (selector == setUserAttributeListSelector) {
        otherUserAttributeSelector = setUserAttributeSelector;
    } else if (selector == setUserAttributeSelector) {
        otherUserAttributeSelector = setUserAttributeListSelector;
    }
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:selector] || (otherUserAttributeSelector && [kitRegister.wrapperInstance respondsToSelector:otherUserAttributeSelector])) {
            MPKitFilter *kitFilter = [self filter:kitRegister forUserAttributeKey:key value:value];
            
            if (!kitFilter.shouldFilter) {
                MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
                
                @try {
                    kitHandler(kitRegister.wrapperInstance, kitConfiguration);
                } @catch (NSException *e) {
                    MPILogError(@"Kit handler threw an exception: %@", e);
                }
                
                MPILogDebug(@"Forwarded user attribute key: %@ value: %@ to kit: %@", key, value, kitRegister.name);
            }
        }
    }
}

- (void)forwardSDKCall:(SEL)selector userAttributes:(NSDictionary *)userAttributes kitHandler:(void (^)(id<MPKitProtocol> kit, NSDictionary *forwardAttributes, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler {
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:selector]) {
            MPKitFilter *kitFilter = [self filter:kitRegister forUserAttributes:userAttributes];
            
            MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
            
            @try {
                kitHandler(kitRegister.wrapperInstance, kitFilter.filteredAttributes, kitConfiguration);
            } @catch (NSException *e) {
                MPILogError(@"Kit handler threw an exception: %@", e);
            }
            
            MPILogDebug(@"Forwarded user attributes to kit: %@", kitRegister.name);
        }
    }
}

- (void)forwardSDKCall:(SEL)selector userIdentity:(NSString *)identityString identityType:(MPUserIdentity)identityType kitHandler:(void (^)(id<MPKitProtocol> kit, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler {
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:selector]) {
            MPKitFilter *kitFilter = [self filter:kitRegister forUserIdentityKey:identityString identityType:identityType];
            
            if (!kitFilter.shouldFilter) {
                MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
                
                @try {
                    kitHandler(kitRegister.wrapperInstance, kitConfiguration);
                } @catch (NSException *e) {
                    MPILogError(@"Kit handler threw an exception: %@", e);
                }
                
                MPILogDebug(@"Forwarded setting user identity: %@ to kit: %@", identityString, kitRegister.name);
            }
        }
    }
}

- (void)forwardSDKCall:(SEL)selector consentState:(MPConsentState *)state kitHandler:(void (^)(id<MPKitProtocol> kit, MPConsentState *filteredConsentState, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler {
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:selector]) {
            MPKitFilter *kitFilter = [self filter:kitRegister forConsentState:state];
            if (!kitFilter.shouldFilter) {
                MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
                
                @try {
                    kitHandler(kitRegister.wrapperInstance, kitFilter.forwardConsentState, kitConfiguration);
                } @catch (NSException *e) {
                    MPILogError(@"Kit handler threw an exception: %@", e);
                }
                
                MPILogDebug(@"Forwarded user attributes to kit: %@", kitRegister.name);
            }
        }
    }
}

- (void)forwardIdentitySDKCall:(SEL)selector kitHandler:(void (^)(id<MPKitProtocol> kit, MPKitConfiguration *kitConfiguration))kitHandler {
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:selector]) {
            MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
            
            MPILogDebug(@"Forwarding %@ call to kit: %@", NSStringFromSelector(selector), kitRegister.name);
            @try {
                kitHandler(kitRegister.wrapperInstance, kitConfiguration);
                [self scheduleConsentReplayForKit:kitRegister];
            } @catch (NSException *e) {
                MPILogError(@"Kit handler threw an exception: %@", e);
            }
        }
    }

    if (selector == @selector(onLogoutComplete:request:)) {
        // A logout that retains the same MPID skips reconfigureKits, and activeKitsRegistry
        // excludes kits whose excludeAnonymousUsers flag now filters out the logged-out user.
        // Scoped to Radar (MPKitInstanceRadar) so other excludeAnonymousUsers kits (such as
        // Braze or Rokt) keep their existing logout lifecycle: detach and tear down a started
        // Radar kit that implements -stop so background tracking and kit identity do not
        // persist past logout, and so the next login builds a fresh kit instance through
        // startKitRegister: instead of calling -start on a torn-down wrapper.
        dispatch_semaphore_wait(kitsSemaphore, DISPATCH_TIME_FOREVER);
        id<MPKitProtocol> radarToStop = nil;
        NSNumber *radarIntegrationId = nil;
        for (id<MPExtensionKitProtocol> kitRegister in [MPKitContainer_PRIVATE registeredKits]) {
            if (![kitRegister.code isEqualToNumber:@(MPKitInstanceRadar)]) {
                continue;
            }
            id<MPKitProtocol> kitInstance = kitRegister.wrapperInstance;
            MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
            if (kitInstance != nil &&
                MPKitIsStarted(kitInstance) &&
                ![activeKitsRegistry containsObject:kitRegister] &&
                [self isExcludedAsAnonymousUser:kitConfiguration] &&
                [kitInstance respondsToSelector:@selector(stop)]) {
                kitRegister.wrapperInstance = nil;
                radarToStop = kitInstance;
                radarIntegrationId = kitRegister.code;
            }
            break;
        }
        dispatch_semaphore_signal(kitsSemaphore);

        if (radarToStop != nil && radarIntegrationId != nil) {
            @try {
                [self teardownDetachedWrapperInstance:radarToStop forIntegrationId:radarIntegrationId];
            } @catch (NSException *e) {
                MPILogError(@"Kit stop threw an exception: %@", e);
            }
        }
    }
}

- (void)forwardSDKCall:(SEL)selector batch:(NSDictionary *)batch kitHandler:(void (^)(id<MPKitProtocol> kit, NSDictionary *batch, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler {
    NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
    
    for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
        if ([kitRegister.wrapperInstance respondsToSelector:selector]) {
            MPKitConfiguration *kitConfiguration = self.kitConfigurations[kitRegister.code];
            
            @try {
                kitHandler(kitRegister.wrapperInstance, batch, kitConfiguration);
            } @catch (NSException *e) {
                MPILogError(@"Kit handler threw an exception: %@", e);
            }
            
            MPILogDebug(@"Forwarded batch to kit: %@", kitRegister.name);
        }
    }
}

- (nullable NSDictionary<NSString *, NSString *> *)integrationAttributesForKit:(nonnull NSNumber *)integrationId {
    NSArray<MPIntegrationAttributes *> *array = [[MParticle sharedInstance].persistenceAdapter fetchIntegrationAttributes];
    __block NSDictionary<NSString *, NSString *> *dictionary = nil;
    [array enumerateObjectsUsingBlock:^(MPIntegrationAttributes * _Nonnull obj, NSUInteger idx, BOOL * _Nonnull stop) {
        if (obj.integrationId.intValue == integrationId.intValue) {
            dictionary = obj.attributes;
            *stop = YES;
        }
    }];
    return dictionary;
}


/*
 * Original intention of this method is to ensure that any kits that set
 * integration attributes have done so prior to the SDK's first upload.
 */
- (BOOL)shouldDelayUpload: (NSTimeInterval) maxWaitTime  {
    NSTimeInterval timeInterval = -1 * [_initializedTime timeIntervalSinceNow];
    if (timeInterval > maxWaitTime) {
        return NO;
    } else if (!self.kitsInitialized) {
        return YES;
    } else {
        NSArray<id<MPExtensionKitProtocol>> *activeKitsRegistry = [self activeKitsRegistry];
        for (id<MPExtensionKitProtocol>kitRegister in activeKitsRegistry) {
            if ([kitRegister.wrapperInstance respondsToSelector:@selector(shouldDelayMParticleUpload)] &&
                [kitRegister.wrapperInstance shouldDelayMParticleUpload]) {
                MPILogDebug(@"Delaying initial upload for kit: %@", kitRegister.name);
                return YES;
            }
        }
    }
    return NO;
}

- (BOOL)hasKitBatchingKits {
    // Not cached: the active set changes as kits start, as consent, user or configuration changes,
    // and across reset or a workspace switch.
    for (id<MPExtensionKitProtocol>kitRegister in [self activeKitsRegistry]) {
        if ([kitRegister.wrapperInstance respondsToSelector:@selector(logBatch:)]) {
            return YES;
        }
    }
    return NO;
}

@end
