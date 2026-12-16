#import "MPKitRadar.h"
#import <CoreLocation/CoreLocation.h>

#if defined(__has_include) && __has_include(<RadarSDK/Radar.h>)
    #import <RadarSDK/Radar.h>
#else
    #import "Radar.h"
#endif

NSString *const KEY_PUBLISHABLE_KEY = @"publishableKey";
NSString *const KEY_RUN_AUTOMATICALLY = @"runAutomatically";
static NSString *const kMPRadarLastKitUserIdDefaultsKey = @"mParticle.MPKitRadar.lastKitUserId";
static NSString *const kMPRadarTrackingStartedByKitDefaultsKey = @"mParticle.MPKitRadar.trackingStartedByKit";
static NSString *const kMPRadarTrackingOwnershipInitializedDefaultsKey = @"mParticle.MPKitRadar.trackingOwnershipInitialized";
static NSString *const kMPRadarUserIdOwnershipInitializedDefaultsKey = @"mParticle.MPKitRadar.userIdOwnershipInitialized";

static uint64_t activeRadarKitGeneration = 0;
static BOOL activeRadarKitTrackingStarted = NO;
static NSString *activeRadarKitUserId = nil;
static Class radarVendorClassOverride = nil;
static NSNumber *radarLocationAuthOverride = nil;
static void (^radarKitActiveQueryOverride)(void (^completion)(BOOL)) = nil;

@interface MPKitRadar () {
    BOOL runAutomatically;
    BOOL trackingStartedByKit;
    BOOL pendingActiveNotification;
    uint64_t ownershipGeneration;
    uint64_t reconcileSequence;
    NSString *initializedPublishableKey;
    NSString *lastKitUserId;
}

@end

@implementation MPKitRadar

+ (Class)radarVendorClass {
    @synchronized ([MPKitRadar class]) {
        return radarVendorClassOverride ?: [Radar class];
    }
}

+ (void)setRadarVendorClass:(Class)vendorClass {
    @synchronized ([MPKitRadar class]) {
        radarVendorClassOverride = vendorClass;
    }
}

+ (void)setLocationAuthorizationStatusOverride:(NSNumber *)statusNumber {
    @synchronized ([MPKitRadar class]) {
        radarLocationAuthOverride = statusNumber;
    }
}

+ (void)setKitActiveQueryHandler:(void (^)(void (^completion)(BOOL)))handler {
    @synchronized ([MPKitRadar class]) {
        radarKitActiveQueryOverride = [handler copy];
    }
}

+ (NSNumber *)kitCode {
    return @117;
}

+ (void)load {
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"Radar" className:@"MPKitRadar"];
    [MParticle registerExtension:kitRegister];
}

- (instancetype)init {
    self = [super init];
    return self;
}

- (void)dealloc {
    BOOL ownsSingleton = NO;
    @synchronized ([MPKitRadar class]) {
        reconcileSequence++;
        pendingActiveNotification = NO;
        if (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
            ownsSingleton = YES;
            activeRadarKitGeneration++;
            activeRadarKitTrackingStarted = NO;
            activeRadarKitUserId = nil;
            if (trackingStartedByKit) {
                [[NSUserDefaults standardUserDefaults] removeObjectForKey:kMPRadarTrackingStartedByKitDefaultsKey];
            }
        }
        ownershipGeneration = 0;
    }
    if (ownsSingleton) {
        Class radarClass = [[self class] radarVendorClass];
        if (trackingStartedByKit) {
            [radarClass stopTracking];
            trackingStartedByKit = NO;
        }
        if (_started) {
            NSDictionary *existingMetadata = [radarClass getMetadata];
            if (existingMetadata != nil && existingMetadata[@"mParticleId"] != nil) {
                NSMutableDictionary *metadata = [existingMetadata mutableCopy];
                [metadata removeObjectForKey:@"mParticleId"];
                [radarClass setMetadata:metadata];
            }
            if (lastKitUserId != nil) {
                if ([lastKitUserId isEqual:[radarClass getUserId]]) {
                    [radarClass setUserId:nil];
                }
                lastKitUserId = nil;
                [[NSUserDefaults standardUserDefaults] removeObjectForKey:kMPRadarLastKitUserIdDefaultsKey];
            }
        }
    } else {
        trackingStartedByKit = NO;
        lastKitUserId = nil;
    }
}

- (void)claimRadarOwnership {
    Class radarClass = [[self class] radarVendorClass];
    BOOL needsUpgradeSeedCheck = NO;
    BOOL needsUserIdUpgradeSeedCheck = NO;
    @synchronized ([MPKitRadar class]) {
        if (ownershipGeneration == 0 || ownershipGeneration != activeRadarKitGeneration) {
            ownershipGeneration = ++activeRadarKitGeneration;
            if (activeRadarKitTrackingStarted) {
                trackingStartedByKit = YES;
            } else {
                id persistedTracking = [[NSUserDefaults standardUserDefaults] objectForKey:kMPRadarTrackingStartedByKitDefaultsKey];
                if (persistedTracking != nil) {
                    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kMPRadarTrackingOwnershipInitializedDefaultsKey];
                    if ([persistedTracking respondsToSelector:@selector(boolValue)] && [persistedTracking boolValue]) {
                        trackingStartedByKit = YES;
                        activeRadarKitTrackingStarted = YES;
                    }
                } else if (runAutomatically &&
                           ![[NSUserDefaults standardUserDefaults] boolForKey:kMPRadarTrackingOwnershipInitializedDefaultsKey]) {
                    needsUpgradeSeedCheck = YES;
                }
            }
            if (lastKitUserId == nil) {
                if (activeRadarKitUserId != nil) {
                    lastKitUserId = [activeRadarKitUserId copy];
                } else {
                    id persisted = [[NSUserDefaults standardUserDefaults] objectForKey:kMPRadarLastKitUserIdDefaultsKey];
                    if ([persisted isKindOfClass:[NSString class]] && [(NSString *)persisted length] > 0) {
                        lastKitUserId = [(NSString *)persisted copy];
                        activeRadarKitUserId = [lastKitUserId copy];
                    } else if (![[NSUserDefaults standardUserDefaults] boolForKey:kMPRadarUserIdOwnershipInitializedDefaultsKey]) {
                        needsUserIdUpgradeSeedCheck = YES;
                    }
                }
            }
        }
    }
    if (needsUpgradeSeedCheck) {
        BOOL radarIsTracking = [radarClass isTracking];
        @synchronized ([MPKitRadar class]) {
            if (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
                [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kMPRadarTrackingOwnershipInitializedDefaultsKey];
                if (radarIsTracking) {
                    trackingStartedByKit = YES;
                    activeRadarKitTrackingStarted = YES;
                    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kMPRadarTrackingStartedByKitDefaultsKey];
                }
            }
        }
    }
    if (needsUserIdUpgradeSeedCheck) {
        NSDictionary *existingMetadata = [radarClass getMetadata];
        NSString *existingUserId = [radarClass getUserId];
        BOOL matchesCurrentKitIdentity = NO;
        if (existingMetadata[@"mParticleId"] != nil &&
            [existingUserId isKindOfClass:[NSString class]] &&
            existingUserId.length > 0) {
            FilteredMParticleUser *currentUser = [[self kitApi] getCurrentUserWithKit:self];
            NSString *currentCustomerId = [currentUser.userIdentities objectForKey:[NSNumber numberWithInt:MPUserIdentityCustomerId]];
            matchesCurrentKitIdentity = ([currentCustomerId isKindOfClass:[NSString class]] &&
                                         currentCustomerId.length > 0 &&
                                         [existingUserId isEqualToString:currentCustomerId]);
        }
        @synchronized ([MPKitRadar class]) {
            if (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
                [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kMPRadarUserIdOwnershipInitializedDefaultsKey];
                if (lastKitUserId == nil && matchesCurrentKitIdentity) {
                    lastKitUserId = [existingUserId copy];
                    activeRadarKitUserId = [lastKitUserId copy];
                    [[NSUserDefaults standardUserDefaults] setObject:lastKitUserId forKey:kMPRadarLastKitUserIdDefaultsKey];
                }
            }
        }
    }
}

- (BOOL)isActiveRadarOwner {
    @synchronized ([MPKitRadar class]) {
        return ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration;
    }
}

- (BOOL)relinquishRadarOwnership {
    @synchronized ([MPKitRadar class]) {
        BOOL ownsSingleton = (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration);
        if (ownsSingleton) {
            activeRadarKitGeneration++;
            activeRadarKitTrackingStarted = NO;
            activeRadarKitUserId = nil;
        }
        ownershipGeneration = 0;
        return ownsSingleton;
    }
}

- (void)stopKitRadarTracking {
    [[[self class] radarVendorClass] stopTracking];
    trackingStartedByKit = NO;
    @synchronized ([MPKitRadar class]) {
        if (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
            activeRadarKitTrackingStarted = NO;
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:kMPRadarTrackingStartedByKitDefaultsKey];
        }
    }
}

- (BOOL)isEffectivelyOptedOut {
    return [MParticle sharedInstance].optOut;
}

- (CLAuthorizationStatus)currentLocationAuthorizationStatus {
    @synchronized ([MPKitRadar class]) {
        if (radarLocationAuthOverride != nil) {
            return (CLAuthorizationStatus)radarLocationAuthOverride.integerValue;
        }
    }
    return [CLLocationManager authorizationStatus];
}

- (void)tryStartTracking {
    CLAuthorizationStatus status = [self currentLocationAuthorizationStatus];
    BOOL hasAuthorized = status == kCLAuthorizationStatusAuthorizedAlways;

    if (hasAuthorized) {
        [[[self class] radarVendorClass] startTrackingWithOptions:RadarTrackingOptions.presetEfficient];
        trackingStartedByKit = YES;
        @synchronized ([MPKitRadar class]) {
            if (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
                activeRadarKitTrackingStarted = YES;
                [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kMPRadarTrackingStartedByKitDefaultsKey];
                [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kMPRadarTrackingOwnershipInitializedDefaultsKey];
            }
        }
    }
}

- (void)tryTrackOnce {
    CLAuthorizationStatus status = [self currentLocationAuthorizationStatus];
    BOOL hasAuthorized = status == kCLAuthorizationStatusAuthorizedAlways || status == kCLAuthorizationStatusAuthorizedWhenInUse;

    if (hasAuthorized) {
        [[[self class] radarVendorClass] trackOnceWithCompletionHandler:nil];
    }
}

#pragma mark Private methods

// Server configuration is parsed JSON, and the container rewrites it on every config refresh, so
// neither the dictionary nor its values are guaranteed to have the type the mParticle UI collects.
- (id)configurationValueForKey:(NSString *)key {
    return [_configuration isKindOfClass:[NSDictionary class]] ? _configuration[key] : nil;
}

- (NSString *)configurationStringForKey:(NSString *)key {
    id value = [self configurationValueForKey:key];
    if (value != nil && ![value isKindOfClass:[NSString class]]) {
        NSLog(@"Ignoring configuration value for %@: expected a string, got %@", key, [value class]);
        return nil;
    }
    return value;
}

- (BOOL)configurationBoolForKey:(NSString *)key {
    id value = [self configurationValueForKey:key];
    if (value != nil && !([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]])) {
        NSLog(@"Ignoring configuration value for %@: expected a string or number, got %@", key, [value class]);
        return NO;
    }
    return [value boolValue];
}

#pragma mark - MPKitInstanceProtocol methods

#pragma mark Kit instance and lifecycle

- (void)setConfiguration:(NSDictionary *)configuration {
    if (![configuration isKindOfClass:[NSDictionary class]]) {
        NSLog(@"Ignoring configuration: expected a dictionary, got %@", [configuration class]);
        _configuration = @{};
    } else {
        _configuration = [configuration copy];
    }
    [self updateConfiguredSettings];
}

- (uint64_t)invalidatePendingReconciliations {
    @synchronized ([MPKitRadar class]) {
        return ++reconcileSequence;
    }
}

- (void)updateConfiguredSettings {
    runAutomatically = [self configurationBoolForKey:KEY_RUN_AUTOMATICALLY];
    [self invalidatePendingReconciliations];

    if (!_started) {
        return;
    }

    NSString *publishableKey = [self configurationStringForKey:KEY_PUBLISHABLE_KEY];
    if (publishableKey.length == 0) {
        NSLog(@"MPKitRadar: stopping kit after configuration refresh without a non-empty %@", KEY_PUBLISHABLE_KEY);
        [self stop];
        return;
    }

    if (![self isActiveRadarOwner]) {
        return;
    }

    BOOL currentlyOptedOut = [self isEffectivelyOptedOut];
    if (currentlyOptedOut) {
        if (trackingStartedByKit) {
            [self stopKitRadarTracking];
        }
        [self clearRadarMParticleIdMetadata];
        [self clearRadarUserIdIfStillOwnedByKit];
        return;
    }

    if (!runAutomatically && trackingStartedByKit) {
        [self stopKitRadarTracking];
    }

    [self scheduleReconcileRadarStateWithNotification:NO];
}

- (BOOL)isCurrentReconcileGeneration:(uint64_t)expectedGeneration sequence:(uint64_t)expectedSequence {
    @synchronized ([MPKitRadar class]) {
        return expectedGeneration != 0 &&
               expectedGeneration == activeRadarKitGeneration &&
               ownershipGeneration == expectedGeneration &&
               reconcileSequence == expectedSequence;
    }
}

- (void)scheduleReconcileRadarStateWithNotification:(BOOL)postActiveNotification {
    uint64_t expectedGeneration;
    uint64_t expectedSequence;
    void (^queryHandler)(void (^completion)(BOOL)) = nil;
    @synchronized ([MPKitRadar class]) {
        expectedGeneration = ownershipGeneration;
        expectedSequence = ++reconcileSequence;
        if (postActiveNotification) {
            pendingActiveNotification = YES;
        }
        queryHandler = radarKitActiveQueryOverride;
    }
    if (expectedGeneration == 0) {
        return;
    }

    __weak typeof(self) weakSelf = self;
    void (^deliverResult)(BOOL) = ^(BOOL kitActive) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MPKitRadar *mainSelf = weakSelf;
            if (!mainSelf) {
                return;
            }
            BOOL shouldPostNotification = NO;
            @synchronized ([MPKitRadar class]) {
                if (expectedGeneration != activeRadarKitGeneration ||
                    mainSelf->ownershipGeneration != expectedGeneration ||
                    mainSelf->reconcileSequence != expectedSequence) {
                    return;
                }
                shouldPostNotification = mainSelf->pendingActiveNotification;
                mainSelf->pendingActiveNotification = NO;
            }
            if (!mainSelf->_started) {
                return;
            }
            [mainSelf reconcileRadarStateWithKitActive:kitActive
                                    expectedGeneration:expectedGeneration
                                      expectedSequence:expectedSequence];
            if (shouldPostNotification && mainSelf->_started && [mainSelf isCurrentReconcileGeneration:expectedGeneration sequence:expectedSequence]) {
                NSDictionary *userInfo = @{mParticleKitInstanceKey: [[mainSelf class] kitCode]};
                [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeActiveNotification object:nil userInfo:userInfo];
            }
        });
    };

    if (queryHandler != nil) {
        queryHandler(deliverResult);
        return;
    }

    // Query isKitActive: off the main queue so Radar reconciliation never deadlocks if
    // configureKits: holds kitsSemaphore while waiting on the main queue.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        MPKitRadar *strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (![strongSelf isCurrentReconcileGeneration:expectedGeneration sequence:expectedSequence]) {
            return;
        }
        BOOL kitActive = [[MParticle sharedInstance] isKitActive:[[strongSelf class] kitCode]];
        deliverResult(kitActive);
    });
}

- (void)reconcileRadarStateWithKitActive:(BOOL)kitActive
                      expectedGeneration:(uint64_t)expectedGeneration
                        expectedSequence:(uint64_t)expectedSequence {
    if (!_started || ![self isCurrentReconcileGeneration:expectedGeneration sequence:expectedSequence]) {
        return;
    }

    NSString *currentKey = [self configurationStringForKey:KEY_PUBLISHABLE_KEY];
    if (currentKey.length == 0) {
        [self stop];
        return;
    }

    BOOL optedOutNow = [self isEffectivelyOptedOut];
    if (optedOutNow || !kitActive) {
        if (trackingStartedByKit) {
            [self stopKitRadarTracking];
        }
        [self clearRadarMParticleIdMetadata];
        [self clearRadarUserIdIfStillOwnedByKit];
        return;
    }

    if (![self isCurrentReconcileGeneration:expectedGeneration sequence:expectedSequence]) {
        return;
    }

    BOOL keyChanged = ![initializedPublishableKey isEqualToString:currentKey];
    if (keyChanged) {
        [[[self class] radarVendorClass] initializeWithPublishableKey:currentKey];
        initializedPublishableKey = [currentKey copy];
    }

    FilteredMParticleUser *user = [[self kitApi] getCurrentUserWithKit:self];
    if (![self isCurrentReconcileGeneration:expectedGeneration sequence:expectedSequence]) {
        return;
    }
    [self syncIdentityForUser:user];

    BOOL shouldRunAutomatically = [self configurationBoolForKey:KEY_RUN_AUTOMATICALLY];
    runAutomatically = shouldRunAutomatically;

    if (!shouldRunAutomatically) {
        if (trackingStartedByKit) {
            [self stopKitRadarTracking];
        }
    } else if (keyChanged || !trackingStartedByKit) {
        if (![self isCurrentReconcileGeneration:expectedGeneration sequence:expectedSequence]) {
            return;
        }
        [self tryStartTracking];
    }
}

- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration {
    if (![configuration isKindOfClass:[NSDictionary class]]) {
        NSLog(@"Ignoring launch configuration: expected a dictionary, got %@", [configuration class]);
        _configuration = @{};
        return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeRequirementsNotMet];
    }

    _configuration = [configuration copy];

    NSString *publishableKey = [self configurationStringForKey:KEY_PUBLISHABLE_KEY];
    if (publishableKey.length == 0) {
        NSLog(@"MPKitRadar: cannot launch without a non-empty %@ configuration value", KEY_PUBLISHABLE_KEY);
        return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeRequirementsNotMet];
    }

    // After the requirements check, so a rejected configuration leaves no tracking state behind.
    [self updateConfiguredSettings];

    [self start];

    return [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
}

- (void)start {
    NSString *publishableKey = [self configurationStringForKey:KEY_PUBLISHABLE_KEY];
    if (publishableKey.length == 0) {
        NSLog(@"MPKitRadar: cannot start without a non-empty %@ configuration value", KEY_PUBLISHABLE_KEY);
        return;
    }

    runAutomatically = [self configurationBoolForKey:KEY_RUN_AUTOMATICALLY];

    [self claimRadarOwnership];
    [self invalidatePendingReconciliations];

    if (![initializedPublishableKey isEqualToString:publishableKey]) {
        [[[self class] radarVendorClass] initializeWithPublishableKey:publishableKey];
        initializedPublishableKey = [publishableKey copy];
    }

    BOOL currentlyOptedOut = [self isEffectivelyOptedOut];
    if (currentlyOptedOut) {
        if (trackingStartedByKit || runAutomatically) {
            [self stopKitRadarTracking];
        }
        [self clearRadarMParticleIdMetadata];
        [self clearRadarUserIdIfStillOwnedByKit];
    } else if (!runAutomatically && trackingStartedByKit) {
        [self stopKitRadarTracking];
    }

    _started = YES;

    [self scheduleReconcileRadarStateWithNotification:YES];
}

- (void)stop {
    BOOL ownsSingleton = NO;
    @synchronized ([MPKitRadar class]) {
        reconcileSequence++;
        pendingActiveNotification = NO;
        ownsSingleton = (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration);
        if (ownsSingleton) {
            activeRadarKitGeneration++;
            activeRadarKitTrackingStarted = NO;
            activeRadarKitUserId = nil;
            if (trackingStartedByKit) {
                [[NSUserDefaults standardUserDefaults] removeObjectForKey:kMPRadarTrackingStartedByKitDefaultsKey];
            }
        }
        ownershipGeneration = 0;
    }
    if (ownsSingleton) {
        if (trackingStartedByKit) {
            [[[self class] radarVendorClass] stopTracking];
        }
        if (_started) {
            [self clearRadarMParticleIdMetadata];
            [self clearRadarUserIdIfStillOwnedByKit];
        }
    } else {
        lastKitUserId = nil;
    }
    trackingStartedByKit = NO;
    initializedPublishableKey = nil;
    runAutomatically = NO;
    _started = NO;
}

- (MPKitAPI *)kitApi {
    if (_kitApi == nil) {
        _kitApi = [[MPKitAPI alloc] init];
    }

    return _kitApi;
}

- (id const)providerKitInstance {
    return nil;
}

#pragma mark Application

- (MPKitExecStatus *)didBecomeActive {
    if (_started && [self isActiveRadarOwner] && initializedPublishableKey.length > 0 && ![self isEffectivelyOptedOut] && runAutomatically) {
        [self tryTrackOnce];
        if (!trackingStartedByKit) {
            [self tryStartTracking];
        }
    }

    return [[MPKitExecStatus alloc] initWithSDKCode:[MPKitRadar kitCode] returnCode:MPKitReturnCodeSuccess];
}

#pragma mark User attributes and identities

- (NSString *)getMpId:(FilteredMParticleUser *)user {
    if (user != nil && user.userId != nil && user.userId.integerValue != 0) {
        return [user.userId stringValue];
    } else {
        return nil;
    }
}

- (void)setRadarMetadata:(NSString *)mpId {
    Class radarClass = [[self class] radarVendorClass];
    NSDictionary *existingMetadata = [radarClass getMetadata];
    if ([mpId isEqual:existingMetadata[@"mParticleId"]]) {
        return;
    }
    if (existingMetadata != nil) {
        NSMutableDictionary *metadata = [existingMetadata mutableCopy];
        [metadata setObject:mpId forKey:@"mParticleId"];
        [radarClass setMetadata:metadata];
    } else {
        NSDictionary *metadata = @{@"mParticleId": mpId};
        [radarClass setMetadata:metadata];
    }
}

- (void)clearRadarMParticleIdMetadata {
    Class radarClass = [[self class] radarVendorClass];
    NSDictionary *existingMetadata = [radarClass getMetadata];
    if (existingMetadata != nil && existingMetadata[@"mParticleId"] != nil) {
        NSMutableDictionary *metadata = [existingMetadata mutableCopy];
        [metadata removeObjectForKey:@"mParticleId"];
        [radarClass setMetadata:metadata];
    }
}

- (void)syncIdentityForUser:(FilteredMParticleUser *)user {
    NSString *mpId = [self getMpId:user];
    if (mpId != nil) {
        [self setRadarMetadata:mpId];
        [self setRadarUserId:user];
    } else {
        [self clearRadarMParticleIdMetadata];
        [self clearRadarUserIdIfStillOwnedByKit];
    }
}

- (void)clearRadarUserIdIfStillOwnedByKit {
    if (lastKitUserId != nil) {
        Class radarClass = [[self class] radarVendorClass];
        if ([lastKitUserId isEqual:[radarClass getUserId]]) {
            [radarClass setUserId:nil];
        }
        lastKitUserId = nil;
        @synchronized ([MPKitRadar class]) {
            if (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
                activeRadarKitUserId = nil;
            }
        }
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kMPRadarLastKitUserIdDefaultsKey];
    }
}

- (void)setRadarUserId:(FilteredMParticleUser *)user {
    NSString *customerId = [user.userIdentities objectForKey:[NSNumber numberWithInt:MPUserIdentityCustomerId]];
    if (customerId.length > 0) {
        Class radarClass = [[self class] radarVendorClass];
        if (![customerId isEqual:[radarClass getUserId]]) {
            [radarClass setUserId:customerId];
        }
        lastKitUserId = [customerId copy];
        @synchronized ([MPKitRadar class]) {
            if (ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
                activeRadarKitUserId = [customerId copy];
            }
        }
        [[NSUserDefaults standardUserDefaults] setObject:lastKitUserId forKey:kMPRadarLastKitUserIdDefaultsKey];
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kMPRadarUserIdOwnershipInitializedDefaultsKey];
    } else {
        [self clearRadarUserIdIfStillOwnedByKit];
    }
}

- (void)postPendingActiveNotificationIfNeeded {
    BOOL shouldNotifyActive = NO;
    uint64_t expectedGeneration = 0;
    @synchronized ([MPKitRadar class]) {
        if (pendingActiveNotification && _started && ownershipGeneration != 0 && ownershipGeneration == activeRadarKitGeneration) {
            shouldNotifyActive = YES;
            pendingActiveNotification = NO;
            expectedGeneration = ownershipGeneration;
        }
    }
    if (!shouldNotifyActive) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MPKitRadar *mainSelf = weakSelf;
        if (!mainSelf || !mainSelf->_started || [mainSelf isEffectivelyOptedOut]) {
            return;
        }
        @synchronized ([MPKitRadar class]) {
            if (expectedGeneration != activeRadarKitGeneration ||
                mainSelf->ownershipGeneration != expectedGeneration) {
                return;
            }
        }
        NSDictionary *userInfo = @{mParticleKitInstanceKey: [[mainSelf class] kitCode]};
        [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeActiveNotification object:nil userInfo:userInfo];
    });
}

- (void)setUserAndTrack:(FilteredMParticleUser *)user {
    [self invalidatePendingReconciliations];
    if (!_started || ![self isActiveRadarOwner] || [self isEffectivelyOptedOut]) {
        return;
    }
    [self postPendingActiveNotificationIfNeeded];
    NSString *currentKey = [self configurationStringForKey:KEY_PUBLISHABLE_KEY];
    if (currentKey.length == 0) {
        if (initializedPublishableKey.length == 0) {
            return;
        }
    } else if (![initializedPublishableKey isEqualToString:currentKey]) {
        [[[self class] radarVendorClass] initializeWithPublishableKey:currentKey];
        initializedPublishableKey = [currentKey copy];
    }
    [self syncIdentityForUser:user];
    if (runAutomatically) {
        [self tryTrackOnce];
        [self tryStartTracking];
    }
}

- (MPKitExecStatus *)onLoginComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    [self setUserAndTrack:user];
    return [[MPKitExecStatus alloc] initWithSDKCode:[MPKitRadar kitCode] returnCode:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)onLogoutComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    [self setUserAndTrack:user];
    return [[MPKitExecStatus alloc] initWithSDKCode:[MPKitRadar kitCode] returnCode:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)onIdentifyComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    [self setUserAndTrack:user];
    return [[MPKitExecStatus alloc] initWithSDKCode:[MPKitRadar kitCode] returnCode:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)onModifyComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    [self setUserAndTrack:user];
    return [[MPKitExecStatus alloc] initWithSDKCode:[MPKitRadar kitCode] returnCode:MPKitReturnCodeSuccess];
}

#pragma mark Assorted

- (MPKitExecStatus *)setOptOut:(BOOL)optOut {
    [self invalidatePendingReconciliations];
    if (optOut || [self isEffectivelyOptedOut]) {
        if ([self isActiveRadarOwner]) {
            if (runAutomatically || trackingStartedByKit) {
                [self stopKitRadarTracking];
            }
            [self clearRadarMParticleIdMetadata];
            [self clearRadarUserIdIfStillOwnedByKit];
        } else {
            lastKitUserId = nil;
            trackingStartedByKit = NO;
        }
    } else if (_started && [self isActiveRadarOwner] && initializedPublishableKey.length > 0) {
        [self scheduleReconcileRadarStateWithNotification:NO];
    }

    return [[MPKitExecStatus alloc] initWithSDKCode:[MPKitRadar kitCode] returnCode:MPKitReturnCodeSuccess];
}

@end
