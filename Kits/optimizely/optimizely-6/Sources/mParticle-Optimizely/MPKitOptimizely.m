#import "MPKitOptimizely.h"

#if defined(__has_include) && __has_include(<Optimizely/Optimizely-Swift.h>)
#import <Optimizely/Optimizely-Swift.h>
#elif defined(__has_include) && __has_include(<Optimizely-Swift.h>)
#import "Optimizely-Swift.h"
#elif defined(__has_include) && __has_include(<Optimizely/Optimizely.h>)
#import <Optimizely/Optimizely.h>
#elif defined(__has_include) && __has_include(<Optimizely.h>)
#import "Optimizely.h"
#else
@import Optimizely;
#endif

NSString *const MPKitOptimizelyEventName = @"Optimizely.EventName";
NSString *const MPKitOptimizelyEventKeyValue = @"Optimizely.Value";
NSString *const MPKitOptimizelyCustomUserId = @"Optimizely.UserId";

@implementation MPKitOptimizely {
    BOOL _hasRefreshedConfiguration;
    BOOL _registeredInContainer;
    uint64_t _kitToken;
}

@synthesize configuration = _configuration;
@synthesize started = _started;

static OptimizelyClient *optimizelyClient;
static NSString *configuredSDKKey;
static NSString *lastManagedSDKKey;
static BOOL clientIsManuallyConfigured = NO;
static BOOL pendingManagedRebind = NO;
static uint64_t rebindGeneration = 0;
static uint64_t nextKitToken = 0;
static uint64_t activeKitToken = 0;
static BOOL activeClientRegisteredInContainer = NO;
static const NSUInteger kMPKitOptimizelyMaxRebindRetries = 5;

static NSString *const oiAPIKey = @"projectId";
static NSString *const oiEventInterval = @"eventInterval";
static NSString *const oiDataFileInterval = @"datafileInterval";
static NSString *const oiuserIdKey = @"userIdField";

static NSString *const oiuserIdCustomerIDValue = @"customerId";
static NSString *const oiuserIdEmailValue = @"email";
static NSString *const oiuserIdOther = @"otherid";
static NSString *const oiuserIdOther2 = @"otherid2";
static NSString *const oiuserIdOther3 = @"otherid3";
static NSString *const oiuserIdOther4 = @"otherid4";
static NSString *const oiuserIdMPIDValue = @"mpid";
static NSString *const oiuserIdDeviceStampValue = @"deviceApplicationStamp";

#pragma mark Static Methods

+ (NSNumber *)kitCode {
    return @(MPKitInstanceOptimizely);
}

+ (void)load {
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"Optimizely" className:@"MPKitOptimizely"];
    [MParticle registerExtension:kitRegister];
}

+ (OptimizelyClient *)optimizelyClient {
    @synchronized ([MPKitOptimizely class]) {
        return optimizelyClient;
    }
}

+ (void)setOptimizelyClient:(OptimizelyClient *)client {
    if (client != nil) {
        @synchronized ([MPKitOptimizely class]) {
            optimizelyClient = client;
            configuredSDKKey = nil;
            lastManagedSDKKey = nil;
            clientIsManuallyConfigured = YES;
            pendingManagedRebind = NO;
            rebindGeneration += 1;
            activeClientRegisteredInContainer = NO;
        }
    }
}

+ (void)resetOptimizelyClient {
    @synchronized ([MPKitOptimizely class]) {
        optimizelyClient = nil;
        configuredSDKKey = nil;
        lastManagedSDKKey = nil;
        clientIsManuallyConfigured = NO;
        pendingManagedRebind = NO;
        rebindGeneration += 1;
        activeKitToken = 0;
        activeClientRegisteredInContainer = NO;
    }
}

- (instancetype)init {
    self = [super init];
    if (self) {
        @synchronized ([MPKitOptimizely class]) {
            _kitToken = ++nextKitToken;
        }
    }
    return self;
}

- (void)dealloc {
    @synchronized ([MPKitOptimizely class]) {
        if (activeKitToken == _kitToken) {
            activeClientRegisteredInContainer = NO;
        }
    }
}

- (MPKitExecStatus *)execStatus:(MPKitReturnCode)returnCode {
    return [[MPKitExecStatus alloc] initWithSDKCode:self.class.kitCode returnCode:returnCode];
}

#pragma mark Private methods

// Server configuration is parsed JSON, and the container rewrites it on every config refresh, so
// neither the dictionary nor its values are guaranteed to have the type the mParticle UI collects.
- (id)configurationValueForKey:(NSString *)key inConfiguration:(NSDictionary *)configuration {
    return [configuration isKindOfClass:[NSDictionary class]] ? configuration[key] : nil;
}

- (NSString *)configurationStringForKey:(NSString *)key inConfiguration:(NSDictionary *)configuration {
    id value = [self configurationValueForKey:key inConfiguration:configuration];
    if (value != nil && ![value isKindOfClass:[NSString class]]) {
        NSLog(@"Ignoring configuration value for %@: expected a string, got %@", key, [value class]);
        return nil;
    }
    return value;
}

- (NSDictionary *)configuration {
    @synchronized ([MPKitOptimizely class]) {
        return _configuration;
    }
}

- (BOOL)started {
    @synchronized ([MPKitOptimizely class]) {
        return _started;
    }
}

- (nullable NSString *)validSDKKeyFromConfiguration:(NSDictionary *)configuration {
    if (![configuration isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    id value = configuration[oiAPIKey];
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *trimmed = [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed.length > 0 ? trimmed : nil;
}

- (OptimizelyClient *)createOptimizelyClientWithSDKKey:(NSString *)sdkKey {
    return [[OptimizelyClient alloc] initWithSdkKey:sdkKey];
}

- (void)startOptimizelyClient:(OptimizelyClient *)client
                   completion:(void (^)(NSData *data, NSError *error))completion {
    [client startWithCompletion:completion];
}

- (NSTimeInterval)managedRebindRetryDelayForAttempt:(NSUInteger)attempt {
    NSTimeInterval delay = (NSTimeInterval)(1UL << MIN(attempt, 6UL));
    return MIN(delay, 60.0);
}

- (void)postKitDidBecomeActiveNotification {
    NSDictionary *userInfo = @{mParticleKitInstanceKey: [[self class] kitCode]};
    [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeActiveNotification
                                                        object:nil
                                                      userInfo:userInfo];
}

- (BOOL)isDetachedFromContainer {
    BOOL registered = NO;
    BOOL replacedByNewerInstance = NO;
    @synchronized ([MPKitOptimizely class]) {
        registered = self->_registeredInContainer;
        replacedByNewerInstance = (activeKitToken != 0 && activeKitToken != _kitToken);
    }
    if (replacedByNewerInstance) {
        @synchronized ([MPKitOptimizely class]) {
            self->_started = NO;
        }
        return YES;
    }
    // A transient per-user filter (consent, bracket, excludeAnonymousUsers) makes isKitActive:
    // return NO without detaching the kit; block activation while filtered out, but keep
    // _started and the shared OptimizelyClient intact so tracking resumes when eligible again.
    if (registered && ![[MParticle sharedInstance] isKitActive:[[self class] kitCode]]) {
        return YES;
    }
    return NO;
}

- (BOOL)snapshotAuthorizedClient:(OptimizelyClient * _Nullable * _Nonnull)outClient
                   configuration:(NSDictionary * _Nullable * _Nonnull)outConfiguration {
    @synchronized ([MPKitOptimizely class]) {
        if (!self->_started || optimizelyClient == nil) {
            return NO;
        }
        if (activeKitToken != 0 && activeKitToken != _kitToken) {
            self->_started = NO;
            return NO;
        }
        NSString *configSDKKey = [self validSDKKeyFromConfiguration:_configuration];
        if (configSDKKey == nil) {
            return NO;
        }
        if (!clientIsManuallyConfigured) {
            if (configuredSDKKey == nil ||
                ![configSDKKey isEqualToString:configuredSDKKey]) {
                return NO;
            }
        }
        if (outClient != NULL) {
            *outClient = optimizelyClient;
        }
        if (outConfiguration != NULL) {
            *outConfiguration = _configuration;
        }
        return YES;
    }
}

- (void)scheduleManagedClientRebindWithSDKKey:(NSString *)sdkKey
                              candidateClient:(OptimizelyClient *)candidateClient
                                   generation:(uint64_t)scheduledGeneration {
    [self scheduleManagedClientRebindWithSDKKey:sdkKey
                                candidateClient:candidateClient
                                     generation:scheduledGeneration
                                        attempt:0];
}

- (void)scheduleManagedClientRebindWithSDKKey:(NSString *)sdkKey
                              candidateClient:(OptimizelyClient *)candidateClient
                                   generation:(uint64_t)scheduledGeneration
                                      attempt:(NSUInteger)attempt {
    NSString *sdkKeyCopy = [sdkKey copy];
    __weak typeof(self) weakSelf = self;
    dispatch_block_t startBlock = ^{
        MPKitOptimizely *strongSelf = weakSelf;
        OptimizelyClient *replacementClient = nil;
        @synchronized ([MPKitOptimizely class]) {
            if (rebindGeneration != scheduledGeneration) {
                return;
            }
            if (!strongSelf || clientIsManuallyConfigured) {
                pendingManagedRebind = NO;
                return;
            }
            if (activeKitToken != 0 && activeKitToken != strongSelf->_kitToken) {
                pendingManagedRebind = NO;
                strongSelf->_started = NO;
                return;
            }
            NSString *currentKey = [strongSelf validSDKKeyFromConfiguration:strongSelf->_configuration];
            if (currentKey == nil || ![currentKey isEqualToString:sdkKeyCopy]) {
                pendingManagedRebind = NO;
                return;
            }
            replacementClient = candidateClient ?: [strongSelf createOptimizelyClientWithSDKKey:sdkKeyCopy];
            if (replacementClient == nil) {
                pendingManagedRebind = NO;
                return;
            }
        }

        __block BOOL completionHandled = NO;
        [strongSelf startOptimizelyClient:replacementClient completion:^(NSData *data, NSError *error) {
            BOOL startupSucceeded = (error == nil && data != nil);
            BOOL shouldNotify = NO;
            BOOL shouldRetry = NO;
            MPKitOptimizely *callbackSelf = weakSelf;
            @synchronized ([MPKitOptimizely class]) {
                if (completionHandled || rebindGeneration != scheduledGeneration || !pendingManagedRebind) {
                    return;
                }
                completionHandled = YES;
                if (!callbackSelf || clientIsManuallyConfigured) {
                    pendingManagedRebind = NO;
                    return;
                }
                if (activeKitToken != 0 && activeKitToken != callbackSelf->_kitToken) {
                    pendingManagedRebind = NO;
                    callbackSelf->_started = NO;
                    return;
                }
                NSString *currentKey = [callbackSelf validSDKKeyFromConfiguration:callbackSelf->_configuration];
                if (currentKey == nil || ![currentKey isEqualToString:sdkKeyCopy]) {
                    pendingManagedRebind = NO;
                    return;
                }
                if (!startupSucceeded) {
                    optimizelyClient = nil;
                    configuredSDKKey = nil;
                    callbackSelf->_started = NO;
                    if (attempt < kMPKitOptimizelyMaxRebindRetries) {
                        shouldRetry = YES;
                    } else {
                        pendingManagedRebind = NO;
                    }
                } else {
                    pendingManagedRebind = NO;
                    optimizelyClient = replacementClient;
                    configuredSDKKey = sdkKeyCopy;
                    lastManagedSDKKey = sdkKeyCopy;
                    clientIsManuallyConfigured = NO;
                    callbackSelf->_started = YES;
                    shouldNotify = YES;
                }
            }
            if (shouldRetry) {
                [callbackSelf scheduleManagedClientRebindWithSDKKey:sdkKeyCopy
                                                    candidateClient:nil
                                                         generation:scheduledGeneration
                                                            attempt:attempt + 1];
                return;
            }
            if (shouldNotify) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    MPKitOptimizely *notifySelf = weakSelf;
                    if (!notifySelf) {
                        return;
                    }
                    @synchronized ([MPKitOptimizely class]) {
                        if (!notifySelf->_started ||
                            clientIsManuallyConfigured ||
                            optimizelyClient != replacementClient ||
                            (activeKitToken != 0 && activeKitToken != notifySelf->_kitToken)) {
                            return;
                        }
                    }
                    if (![notifySelf isDetachedFromContainer]) {
                        [notifySelf postKitDidBecomeActiveNotification];
                    }
                });
            }
        }];
    };

    if (attempt == 0) {
        dispatch_async(dispatch_get_main_queue(), startBlock);
    } else {
        NSTimeInterval delay = [self managedRebindRetryDelayForAttempt:attempt - 1];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(),
                       startBlock);
    }
}

#pragma mark MPKitInstanceProtocol methods
- (void)setConfiguration:(NSDictionary *)configuration {
    NSDictionary *configurationCopy = [configuration isKindOfClass:[NSDictionary class]] ? [configuration copy] : nil;
    NSString *sdkKey = [self validSDKKeyFromConfiguration:configurationCopy];
    OptimizelyClient *newClient = nil;

    // Pre-create candidate client outside lock only if needed; swap configuration and client atomically.
    BOOL needsClient = NO;
    @synchronized ([MPKitOptimizely class]) {
        if (!clientIsManuallyConfigured && sdkKey != nil &&
            (optimizelyClient == nil || ![sdkKey isEqualToString:configuredSDKKey])) {
            needsClient = YES;
        }
    }
    if (needsClient) {
        newClient = [self createOptimizelyClientWithSDKKey:sdkKey];
    }

    BOOL shouldNotify = NO;
    BOOL shouldDeferRebind = NO;
    uint64_t scheduledGeneration = 0;
    @synchronized ([MPKitOptimizely class]) {
        if (activeKitToken != 0 && activeKitToken > _kitToken) {
            self->_started = NO;
            return;
        }
        BOOL wasStarted = self->_started;
        _configuration = configurationCopy;
        _hasRefreshedConfiguration = YES;
        activeKitToken = _kitToken;
        rebindGeneration += 1;

        if (clientIsManuallyConfigured) {
            pendingManagedRebind = NO;
            if (optimizelyClient != nil && sdkKey != nil) {
                self->_started = YES;
                shouldNotify = !wasStarted;
            } else if (sdkKey == nil) {
                self->_started = NO;
            }
        } else if (sdkKey == nil) {
            pendingManagedRebind = NO;
            optimizelyClient = nil;
            configuredSDKKey = nil;
            self->_started = NO;
            return;
        } else if (lastManagedSDKKey != nil &&
                   (![sdkKey isEqualToString:lastManagedSDKKey] || optimizelyClient == nil)) {
            // Stop forwarding immediately so main-queue payloads already filtered for the old
            // project drain without reaching either project, then start and bind the replacement
            // client once those queued blocks have executed.
            optimizelyClient = nil;
            configuredSDKKey = nil;
            self->_started = NO;
            pendingManagedRebind = YES;
            scheduledGeneration = rebindGeneration;
            shouldDeferRebind = YES;
        } else {
            pendingManagedRebind = NO;
            if (lastManagedSDKKey == nil) {
                lastManagedSDKKey = [sdkKey copy];
            }
            if (optimizelyClient == nil || ![sdkKey isEqualToString:configuredSDKKey]) {
                optimizelyClient = newClient ?: [self createOptimizelyClientWithSDKKey:sdkKey];
                configuredSDKKey = [sdkKey copy];
                clientIsManuallyConfigured = NO;
            }
            self->_started = YES;
            shouldNotify = !wasStarted;
        }
    }
    if (shouldDeferRebind) {
        [self scheduleManagedClientRebindWithSDKKey:sdkKey candidateClient:newClient generation:scheduledGeneration];
        return;
    }
    if (shouldNotify) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            MPKitOptimizely *strongSelf = weakSelf;
            if (!strongSelf || ![strongSelf started]) {
                return;
            }
            if (![strongSelf isDetachedFromContainer]) {
                [strongSelf postKitDidBecomeActiveNotification];
            }
        });
    }
}

- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration {
    // Server configuration is parsed JSON, so a value is not guaranteed to have the type the mParticle UI collects.
    NSDictionary *configurationCopy = [configuration isKindOfClass:[NSDictionary class]] ? [configuration copy] : nil;
    NSString *sdkKey = [self validSDKKeyFromConfiguration:configurationCopy];
    OptimizelyClient *candidateClient = nil;
    BOOL shouldCreateCandidate = NO;
    @synchronized ([MPKitOptimizely class]) {
        if (!_hasRefreshedConfiguration && sdkKey != nil &&
            !(clientIsManuallyConfigured && optimizelyClient != nil) &&
            (optimizelyClient == nil || ![sdkKey isEqualToString:configuredSDKKey])) {
            shouldCreateCandidate = YES;
        }
    }
    if (shouldCreateCandidate) {
        candidateClient = [self createOptimizelyClientWithSDKKey:sdkKey];
    }

    BOOL shouldNotify = NO;
    BOOL shouldDeferRebind = NO;
    uint64_t scheduledGeneration = 0;
    BOOL requirementsNotMet = NO;
    BOOL supersededByNewerInstance = NO;

    @synchronized ([MPKitOptimizely class]) {
        if (activeKitToken != 0 && activeKitToken > _kitToken) {
            self->_started = NO;
            supersededByNewerInstance = YES;
        } else if (_hasRefreshedConfiguration) {
            // A config refresh arrived inline before this queued launch ran; keep the newer configuration.
            NSString *refreshedKey = [self validSDKKeyFromConfiguration:_configuration];
            if (refreshedKey == nil) {
                self->_started = NO;
                requirementsNotMet = YES;
            } else if (!clientIsManuallyConfigured && pendingManagedRebind) {
                self->_started = NO;
            } else if (optimizelyClient == nil) {
                self->_started = NO;
                requirementsNotMet = YES;
            } else if (!clientIsManuallyConfigured &&
                       (configuredSDKKey == nil || ![refreshedKey isEqualToString:configuredSDKKey])) {
                self->_started = NO;
                requirementsNotMet = YES;
            } else {
                BOOL wasStarted = self->_started;
                self->_started = YES;
                shouldNotify = !wasStarted;
            }
        } else {
            rebindGeneration += 1;
            if (sdkKey == nil) {
                pendingManagedRebind = NO;
                _configuration = configurationCopy;
                if (!clientIsManuallyConfigured) {
                    optimizelyClient = nil;
                    configuredSDKKey = nil;
                }
                self->_started = NO;
                requirementsNotMet = YES;
            } else if (!clientIsManuallyConfigured &&
                       lastManagedSDKKey != nil &&
                       (![sdkKey isEqualToString:lastManagedSDKKey] || optimizelyClient == nil)) {
                _configuration = configurationCopy;
                activeKitToken = _kitToken;
                optimizelyClient = nil;
                configuredSDKKey = nil;
                self->_started = NO;
                pendingManagedRebind = YES;
                scheduledGeneration = rebindGeneration;
                shouldDeferRebind = YES;
            } else {
                pendingManagedRebind = NO;
                _configuration = configurationCopy;
                activeKitToken = _kitToken;
                if (!(clientIsManuallyConfigured && optimizelyClient != nil)) {
                    if (lastManagedSDKKey == nil) {
                        lastManagedSDKKey = [sdkKey copy];
                    }
                    if (optimizelyClient == nil || ![sdkKey isEqualToString:configuredSDKKey]) {
                        optimizelyClient = candidateClient ?: [self createOptimizelyClientWithSDKKey:sdkKey];
                        configuredSDKKey = [sdkKey copy];
                        clientIsManuallyConfigured = NO;
                    }
                }
                self->_started = YES;
                shouldNotify = YES;
            }
        }
    }

    if (supersededByNewerInstance) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    if (requirementsNotMet) {
        return [self execStatus:MPKitReturnCodeRequirementsNotMet];
    }

    if (shouldDeferRebind) {
        [self scheduleManagedClientRebindWithSDKKey:sdkKey candidateClient:candidateClient generation:scheduledGeneration];
        return [self execStatus:MPKitReturnCodeSuccess];
    }

    if (shouldNotify) {
        [self postKitDidBecomeActiveNotification];
    }

    return [self execStatus:MPKitReturnCodeSuccess];
}

- (id const)providerKitInstance {
    if (![self started]) {
        return nil;
    }
    if (![[MParticle sharedInstance] isKitActive:[[self class] kitCode]]) {
        return nil;
    }
    @synchronized ([MPKitOptimizely class]) {
        self->_registeredInContainer = YES;
        if (activeKitToken == _kitToken) {
            activeClientRegisteredInContainer = YES;
        }
    }
    return self;
}

- (NSString *)activateWithExperimentKey:(nonnull NSString *)key customUserId:(nullable NSString *)customUserID {
    if ([self isDetachedFromContainer]) {
        return nil;
    }

    OptimizelyClient *client = nil;
    NSDictionary *configSnapshot = nil;
    if (![self snapshotAuthorizedClient:&client configuration:&configSnapshot]) {
        return nil;
    }

    FilteredMParticleUser *currentUser = [[self kitApi] getCurrentUserWithKit:self];
    NSString *userId = customUserID != nil ? customUserID : [self userIdForOptimizely:currentUser configuration:configSnapshot];

    if (!userId) {
        return nil;
    }

    NSDictionary *transformedUserInfo = [currentUser.userAttributes transformValuesToString];

    return [client activateWithExperimentKey:key userId:userId attributes:transformedUserInfo error:nil];
}

- (MPKitExecStatus *)logBaseEvent:(MPBaseEvent *)event {
    if ([event isKindOfClass:[MPEvent class]]) {
        return [self routeEvent:(MPEvent *)event];
    } else if ([event isKindOfClass:[MPCommerceEvent class]]) {
        return [self routeCommerceEvent:(MPCommerceEvent *)event];
    } else {
        return [self execStatus:MPKitReturnCodeFail];
    }
}

- (MPKitExecStatus *)routeCommerceEvent:(MPCommerceEvent *)commerceEvent {
    if ([self isDetachedFromContainer]) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    OptimizelyClient *client = nil;
    NSDictionary *configSnapshot = nil;
    if (!commerceEvent || ![self snapshotAuthorizedClient:&client configuration:&configSnapshot]) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    FilteredMParticleUser *currentUser = [[self kitApi] getCurrentUserWithKit:self];
    NSString *userId = [self userIdForOptimizely:currentUser configuration:configSnapshot];
    if (!userId) {
        return [self execStatus:MPKitReturnCodeFail];
    }
    NSArray<MPCommerceEventInstruction *> *expandedInstructions = [commerceEvent expandedInstructions];
    NSDictionary<NSString *, __kindof NSArray<NSString *> *> *customFlags = commerceEvent.customFlags;

    NSString *customCommerceEventName = nil;
    if (customFlags) {
        if (customFlags[MPKitOptimizelyEventName].count != 0) {
            customCommerceEventName = customFlags[MPKitOptimizelyEventName][0];
        }
        if (customFlags[MPKitOptimizelyCustomUserId].count != 0 && customFlags[MPKitOptimizelyCustomUserId][0] != nil) {
            userId = customFlags[MPKitOptimizelyCustomUserId][0];
        }
    }

    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:self.class.kitCode
                                                                returnCode:MPKitReturnCodeSuccess
                                                              forwardCount:0];
    BOOL hadError = NO;

    for (MPCommerceEventInstruction *commerceEventInstruction in expandedInstructions) {
        BOOL isPurchaseTotal = commerceEventInstruction.event.type == MPEventTypeTransaction &&
                               [commerceEventInstruction.event.name isEqualToString:@"eCommerce - purchase - Total"];

        NSMutableDictionary *baseProductAttributes = [[NSMutableDictionary alloc] init];
        NSDictionary *transactionAttributes = commerceEventInstruction.event.customAttributes;
        NSNumber *revenueInCents = nil;
        if (transactionAttributes) {
            [baseProductAttributes addEntriesFromDictionary:transactionAttributes];
        }
        if (isPurchaseTotal) {
            if (commerceEvent.transactionAttributes.revenue != nil) {
                NSDecimalNumber *revenueDecimal = [NSDecimalNumber decimalNumberWithDecimal:commerceEvent.transactionAttributes.revenue.decimalValue];
                if (![revenueDecimal isEqualToNumber:[NSDecimalNumber notANumber]]) {
                    NSDecimalNumberHandler *roundingBehavior = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundPlain
                                                                                                                      scale:0
                                                                                                           raiseOnExactness:NO
                                                                                                            raiseOnOverflow:NO
                                                                                                           raiseOnUnderflow:NO
                                                                                                        raiseOnDivideByZero:NO];
                    NSDecimalNumber *centsDecimal = [[revenueDecimal decimalNumberByMultiplyingByPowerOf10:2] decimalNumberByRoundingAccordingToBehavior:roundingBehavior];
                    if (![centsDecimal isEqualToNumber:[NSDecimalNumber notANumber]]) {
                        revenueInCents = @([centsDecimal integerValue]);
                        [baseProductAttributes setObject:revenueInCents forKey:@"revenue"];
                    }
                }
            }
        }
        if (customCommerceEventName != nil) {
            commerceEventInstruction.event.name = customCommerceEventName;
        }

        NSMutableDictionary *transformedEventInfo = [baseProductAttributes transformValuesToString].mutableCopy;
        if (revenueInCents != nil) {
            [transformedEventInfo setObject:revenueInCents forKey:@"revenue"]; // Re-set so revenue is not sent as string
        }

        NSError *error = nil;
        BOOL tracked = [client trackWithEventKey:commerceEventInstruction.event.name
                                          userId:userId
                                      attributes:currentUser.userAttributes
                                       eventTags:transformedEventInfo
                                           error:&error];
        if (tracked && error == nil) {
            [execStatus incrementForwardCount];
        } else {
            hadError = YES;
        }
    }

    if (hadError) {
        execStatus.returnCode = MPKitReturnCodeFail;
    }

    return execStatus;
}

- (MPKitExecStatus *)routeEvent:(MPEvent *)event {
    if ([self isDetachedFromContainer]) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    OptimizelyClient *client = nil;
    NSDictionary *configSnapshot = nil;
    if (!event || ![self snapshotAuthorizedClient:&client configuration:&configSnapshot]) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    FilteredMParticleUser *currentUser = [[self kitApi] getCurrentUserWithKit:self];
    NSString *userId = [self userIdForOptimizely:currentUser configuration:configSnapshot];

    if (!userId) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    NSDictionary<NSString *, __kindof NSArray<NSString *> *> *customFlags = event.customFlags;

    NSString *customEventName = nil;
    NSNumber *customTrackedValue = nil;
    if (customFlags) {
        if (customFlags[MPKitOptimizelyEventName].count != 0) {
            customEventName = customFlags[MPKitOptimizelyEventName][0];
        }
        if (customFlags[MPKitOptimizelyEventKeyValue].count != 0) {
            id rawValue = customFlags[MPKitOptimizelyEventKeyValue][0];
            if ([rawValue isKindOfClass:[NSString class]]) {
                NSNumberFormatter *localeFormatter = [[NSNumberFormatter alloc] init];
                localeFormatter.numberStyle = NSNumberFormatterDecimalStyle;
                customTrackedValue = [localeFormatter numberFromString:(NSString *)rawValue];
                if (customTrackedValue == nil) {
                    NSNumberFormatter *posixFormatter = [[NSNumberFormatter alloc] init];
                    posixFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                    posixFormatter.numberStyle = NSNumberFormatterDecimalStyle;
                    posixFormatter.usesGroupingSeparator = NO;
                    customTrackedValue = [posixFormatter numberFromString:(NSString *)rawValue];
                }
            }
        }
        if (customFlags[MPKitOptimizelyCustomUserId].count != 0 && customFlags[MPKitOptimizelyCustomUserId][0] != nil) {
            userId = customFlags[MPKitOptimizelyCustomUserId][0];
        }
    }

    NSMutableDictionary *baseProductAttributes = [[NSMutableDictionary alloc] init];
    NSDictionary *transactionAttributes = event.customAttributes;

    if (customEventName != nil) {
        event.name = customEventName;
    }

    if (customTrackedValue != nil) {
        [baseProductAttributes setObject:customTrackedValue forKey:@"value"];
    }

    if (transactionAttributes) {
        [baseProductAttributes addEntriesFromDictionary:transactionAttributes];
    }

    NSError *error = nil;
    BOOL tracked = [client trackWithEventKey:event.name
                                      userId:userId
                                  attributes:currentUser.userAttributes
                                   eventTags:baseProductAttributes
                                       error:&error];
    if (!tracked || error != nil) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    return [self execStatus:MPKitReturnCodeSuccess];
}

- (NSString *)userIdForOptimizely:(FilteredMParticleUser *)currentUser {
    return [self userIdForOptimizely:currentUser configuration:self.configuration];
}

- (NSString *)userIdForOptimizely:(FilteredMParticleUser *)currentUser configuration:(NSDictionary *)configuration {
    NSString *userId = [[[MParticle sharedInstance] identity] deviceApplicationStamp];
    NSString *key = currentUser != nil ? [self configurationStringForKey:oiuserIdKey inConfiguration:configuration] : nil;
    if (key != nil) {
        if ([key isEqualToString:oiuserIdCustomerIDValue] && currentUser.userIdentities[@(MPUserIdentityCustomerId)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityCustomerId)];
        } else if ([key isEqualToString:oiuserIdEmailValue] && currentUser.userIdentities[@(MPUserIdentityEmail)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityEmail)];
        } else if ([key isEqualToString:oiuserIdOther] && currentUser.userIdentities[@(MPUserIdentityOther)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther)];
        } else if ([key isEqualToString:oiuserIdOther2] && currentUser.userIdentities[@(MPUserIdentityOther2)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther2)];
        } else if ([key isEqualToString:oiuserIdOther3] && currentUser.userIdentities[@(MPUserIdentityOther3)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther3)];
        } else if ([key isEqualToString:oiuserIdOther4] && currentUser.userIdentities[@(MPUserIdentityOther4)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther4)];
        } else if ([key isEqualToString:oiuserIdMPIDValue] && currentUser.userId != nil) {
            userId = currentUser.userId != 0 ? [currentUser.userId stringValue] : @"0" ;
        } else if ([key isEqualToString:oiuserIdDeviceStampValue]) {
            userId = [[[MParticle sharedInstance] identity] deviceApplicationStamp];
        }
    }
    return userId;
}

@end
