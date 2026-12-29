//
//  MPRokt.m
//  mParticle-Apple-SDK
//
//  Created by Brandon Stalnaker on 4/22/25.
//

#import "MPRokt.h"
#import "MPRokt+MParticlePrivate.h"
#import "MPAutoScreenTracker.h"
#import "MPRoktSession.h"
@import RoktContracts;
#import "mParticle.h"
@import mParticle_Apple_SDK_Swift;
#import "MPILogger.h"
#import "MPExtensionProtocol.h"
#import "Kits/MPKitContainer+MParticlePrivate.h"
#import <objc/runtime.h>

// The placement-attribute mapping and hashed-email identity constants that used to live here
// moved into the kit alongside the logic that reads them, in MPRoktKitImplementation.swift. The
// kit identifier is kMPRoktKitCode, declared below next to the dispatch-target helper.

@interface MParticle ()

+ (dispatch_queue_t)messageQueue;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;
@property (nonatomic, strong) id<MPStateMachineProtocol> stateMachine;

@end

@interface MPIdentityApi ()

+ (BOOL)hasRequestInFlight;
- (uint64_t)mp_nonZeroUserSwitchGeneration;

@end

static id<MPRoktKitDispatchTarget> MPRoktKitAsDispatchTarget(id kitInstance) {
    if (![kitInstance conformsToProtocol:@protocol(MPRoktKitDispatchTarget)]) {
        return nil;
    }
    return kitInstance;
}

static NSInteger const kMPRoktKitCode = 181;

// Main-queue turns a queued Rokt call waits for the kits replay before it is forwarded anyway, so a
// replay count that never returns to zero delays Rokt calls rather than stopping them.
static NSInteger const kMPRoktMaxReplayWaitTurns = 100;

// Matches Android COLD_START_TIMEOUT_MS (3,000 ms) and the Rokt iOS SDK cold-start wait budget.
static NSTimeInterval const kMPRoktColdStartTimeout = 3.0;
static NSTimeInterval sColdStartTimeoutOverride = -1.0;
static const void *kMPForwardQueueParametersColdStartWaitKey = &kMPForwardQueueParametersColdStartWaitKey;

static void MPRoktRunOnMain(dispatch_block_t block) {
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

@interface MPRoktColdStartWait : NSObject {
@public
    // Read and written only on the main queue (timer fire, kit invoke, clearSession cancel).
    BOOL _finished;
}
@end

@implementation MPRoktColdStartWait
@end

@interface MPRoktPendingCall : NSObject {
@public
    BOOL _ready;
    BOOL _cancelled;
    BOOL _isDeferredPlacement;
    MPRoktColdStartWait *_coldStartWait;
    dispatch_block_t _block;
}
@end

@implementation MPRoktPendingCall
@end

static void MPForwardQueueParametersSetColdStartWait(id parameters, MPRoktColdStartWait *wait) {
    if (!parameters || !wait) {
        return;
    }
    objc_setAssociatedObject(parameters, kMPForwardQueueParametersColdStartWaitKey, wait, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL MPRoktHasValidCallerScreenViewId(NSString * _Nullable callerScreenViewId) {
    if (callerScreenViewId == nil || callerScreenViewId.length > 4096) {
        return NO;
    }
    return [callerScreenViewId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length > 0;
}

// mParticle uses 0 before the first identity response assigns an MPID.
static BOOL MPRoktIsKnownUserId(NSNumber * _Nullable userId) {
    return userId != nil && userId.longLongValue != 0;
}

static uint64_t MPRoktCurrentUserSwitchGeneration(void) {
    MPIdentityApi *identity = [[MParticle sharedInstance] identity];
    if ([identity respondsToSelector:@selector(mp_nonZeroUserSwitchGeneration)]) {
        return [identity mp_nonZeroUserSwitchGeneration];
    }
    return 0;
}

@interface MPStateMachine_PRIVATE (MPRoktEarlyPlacement)
- (BOOL)mp_hasActivePlacementWindow;
- (BOOL)mp_shouldDeferEarlyPlacements;
@end

static BOOL MPRoktShouldDeferForAutoLogPageView(id<MPStateMachineProtocol> stateMachine) {
    if (stateMachine == nil) {
        return NO;
    }
    if ([(id)stateMachine respondsToSelector:@selector(mp_shouldDeferEarlyPlacements)]) {
        return [(MPStateMachine_PRIVATE *)stateMachine mp_shouldDeferEarlyPlacements];
    }
    return stateMachine.enableAutoLogPageView;
}

@interface MPRokt () {
    NSInteger _queuedRoktCallCount;
    NSMutableArray<dispatch_block_t> *_forwardsAwaitingReplay;
    NSMutableArray<MPRoktPendingCall *> *_pendingDeferredOrder;
    BOOL _drainingDeferredOrder;
    uint64_t _placementCancelSequence;
    // Accessed only on the main queue.
    NSMutableDictionary<NSString *, void (^)(RoktEvent * _Nonnull)> *_pendingColdStartEventHandlers;
    NSMutableArray<void (^)(RoktEvent * _Nonnull)> *_pendingColdStartGlobalEventHandlers;
    NSInteger _pendingColdStartWaitCount;
}
@end

BOOL MPForwardQueueParametersConsumeColdStartWait(id _Nullable parameters) {
    if (!parameters) {
        return YES;
    }
    MPRoktColdStartWait *wait = objc_getAssociatedObject(parameters, kMPForwardQueueParametersColdStartWaitKey);
    if (!wait) {
        return YES;
    }
    if (wait->_finished) {
        return NO;
    }
    wait->_finished = YES;
    return YES;
}

@implementation MPRokt

+ (NSTimeInterval)coldStartTimeoutOverride {
    return sColdStartTimeoutOverride;
}

+ (void)setColdStartTimeoutOverride:(NSTimeInterval)override {
    sColdStartTimeoutOverride = override;
}

+ (NSTimeInterval)effectiveColdStartTimeout {
    return sColdStartTimeoutOverride >= 0.0 ? sColdStartTimeoutOverride : kMPRoktColdStartTimeout;
}

- (MPRoktColdStartWait *)createColdStartWaitWithIdentifier:(NSString * _Nullable)identifier
                                                   onEvent:(void (^ _Nullable)(RoktEvent * _Nonnull))onEvent {
    NSTimeInterval timeout = [MPRokt effectiveColdStartTimeout];
    NSString *handlerKey = identifier ?: @"";
    MPRoktColdStartWait *wait = [[MPRoktColdStartWait alloc] init];

    __weak MPRokt *weakSelf = self;
    MPRoktRunOnMain(^{
        __strong MPRokt *strongSelf = weakSelf;
        if (!strongSelf || wait->_finished) {
            return;
        }
        strongSelf->_pendingColdStartWaitCount += 1;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC)),
                       dispatch_get_main_queue(),
                       ^{
            __strong MPRokt *innerSelf = weakSelf;
            if (!wait->_finished) {
                wait->_finished = YES;
                MPILogWarning(@"Rokt Kit did not initialize within %.1fs; dropping placement '%@'.",
                              timeout, handlerKey);
                RoktPlacementFailure *failure = [[RoktPlacementFailure alloc] initWithIdentifier:handlerKey];
                if (onEvent) {
                    onEvent(failure);
                }
                if (innerSelf) {
                    void (^eventHandler)(RoktEvent * _Nonnull) = innerSelf->_pendingColdStartEventHandlers[handlerKey];
                    NSArray<void (^)(RoktEvent * _Nonnull)> *globalHandlers = [innerSelf->_pendingColdStartGlobalEventHandlers copy];
                    if (eventHandler) {
                        eventHandler(failure);
                    }
                    for (void (^globalHandler)(RoktEvent * _Nonnull) in globalHandlers) {
                        globalHandler(failure);
                    }
                }
            }
            if (innerSelf) {
                innerSelf->_pendingColdStartWaitCount -= 1;
                if (innerSelf->_pendingColdStartWaitCount == 0 &&
                    [MParticle sharedInstance].kitContainer_PRIVATE.kitsInitialized) {
                    [innerSelf->_pendingColdStartEventHandlers removeAllObjects];
                    [innerSelf->_pendingColdStartGlobalEventHandlers removeAllObjects];
                }
            }
        });
    });
    return wait;
}

/// Forwards a Rokt call to the kit container straight away once kits are running, and otherwise
/// through the message queue. Every Rokt call stays on the queued path while an earlier Rokt call
/// or a call queued for kits before they initialized has not been handed on yet, so calls reach the
/// kit in the order they were made. A pending identity or user attribute change does not hold a
/// call back: the kit reads the current user when the call reaches it.
- (void)forwardRoktCallNowOrQueue:(dispatch_block_t)forward {
    MPKitContainer_PRIVATE *kitContainer = [MParticle sharedInstance].kitContainer_PRIVATE;
    BOOL forwardNow;
    @synchronized (self) {
        forwardNow = _queuedRoktCallCount == 0
            && kitContainer.kitsInitialized
            && ![kitContainer hasUnreplayedForwards]
            && [kitContainer activeKitsRegistryWithoutWaiting] != nil;
        if (!forwardNow) {
            _queuedRoktCallCount += 1;
        }
    }
    if (forwardNow) {
        forward();
        return;
    }
    dispatch_async([MParticle messageQueue], ^{
        [self forwardQueuedRoktCall:forward];
    });
}

- (void)forwardRoktCall:(dispatch_block_t)forward {
    BOOL deferBehindPending;
    @synchronized (self) {
        deferBehindPending = _drainingDeferredOrder || _pendingDeferredOrder.count > 0;
        if (deferBehindPending) {
            if (!_pendingDeferredOrder) {
                _pendingDeferredOrder = [NSMutableArray array];
            }
            MPRoktPendingCall *entry = [[MPRoktPendingCall alloc] init];
            entry->_ready = YES;
            entry->_block = [forward copy];
            [_pendingDeferredOrder addObject:entry];
        }
    }
    if (deferBehindPending) {
        return;
    }
    [self forwardRoktCallNowOrQueue:forward];
}

- (void)drainPendingDeferredOrder {
    while (YES) {
        MPRoktPendingCall *next = nil;
        @synchronized (self) {
            if (_drainingDeferredOrder) {
                return;
            }
            MPRoktPendingCall *first = _pendingDeferredOrder.firstObject;
            if (!first || !first->_ready) {
                return;
            }
            [_pendingDeferredOrder removeObjectAtIndex:0];
            if (first->_cancelled || !first->_block) {
                continue;
            }
            _drainingDeferredOrder = YES;
            next = first;
        }
        [self forwardRoktCallNowOrQueue:next->_block];
        @synchronized (self) {
            _drainingDeferredOrder = NO;
        }
    }
}

- (void)cancelDeferredPlacementsAndForward:(dispatch_block_t)forward {
    BOOL deferBehindPending;
    NSMutableArray<MPRoktColdStartWait *> *cancelledWaits = nil;
    @synchronized (self) {
        _placementCancelSequence += 1;
        for (MPRoktPendingCall *entry in _pendingDeferredOrder) {
            if (entry->_isDeferredPlacement) {
                entry->_cancelled = YES;
                entry->_ready = YES;
                entry->_block = nil;
                if (entry->_coldStartWait) {
                    if (!cancelledWaits) {
                        cancelledWaits = [NSMutableArray array];
                    }
                    [cancelledWaits addObject:entry->_coldStartWait];
                    entry->_coldStartWait = nil;
                }
            }
        }
        deferBehindPending = _drainingDeferredOrder || _pendingDeferredOrder.count > 0;
        if (deferBehindPending) {
            if (!_pendingDeferredOrder) {
                _pendingDeferredOrder = [NSMutableArray array];
            }
            MPRoktPendingCall *entry = [[MPRoktPendingCall alloc] init];
            entry->_ready = YES;
            entry->_block = [forward copy];
            [_pendingDeferredOrder addObject:entry];
        }
    }
    if (cancelledWaits.count > 0) {
        MPRoktRunOnMain(^{
            for (MPRoktColdStartWait *wait in cancelledWaits) {
                wait->_finished = YES;
            }
        });
    }
    if (deferBehindPending) {
        [self drainPendingDeferredOrder];
        return;
    }
    [self forwardRoktCallNowOrQueue:forward];
}

- (void)deferPlacementWithStateMachine:(id<MPStateMachineProtocol>)stateMachine
                    capturedGeneration:(uint64_t)capturedGeneration
                        capturedUserId:(NSNumber * _Nullable)capturedUserId
               placementCancelSequence:(uint64_t)capturedCancelSequence
                           forwardBody:(void (^)(NSString * _Nullable resolvedScreenViewId))forwardBody {
    [self deferPlacementWithStateMachine:stateMachine
                      capturedGeneration:capturedGeneration
                          capturedUserId:capturedUserId
            capturedUserSwitchGeneration:MPRoktCurrentUserSwitchGeneration()
                 placementCancelSequence:capturedCancelSequence
                           coldStartWait:nil
                             forwardBody:forwardBody];
}

- (void)deferPlacementWithStateMachine:(id<MPStateMachineProtocol>)stateMachine
                    capturedGeneration:(uint64_t)capturedGeneration
                        capturedUserId:(NSNumber * _Nullable)capturedUserId
          capturedUserSwitchGeneration:(uint64_t)capturedUserSwitchGeneration
               placementCancelSequence:(uint64_t)capturedCancelSequence
                           forwardBody:(void (^)(NSString * _Nullable resolvedScreenViewId))forwardBody {
    [self deferPlacementWithStateMachine:stateMachine
                      capturedGeneration:capturedGeneration
                          capturedUserId:capturedUserId
            capturedUserSwitchGeneration:capturedUserSwitchGeneration
                 placementCancelSequence:capturedCancelSequence
                           coldStartWait:nil
                             forwardBody:forwardBody];
}

- (void)deferPlacementWithStateMachine:(id<MPStateMachineProtocol>)stateMachine
                    capturedGeneration:(uint64_t)capturedGeneration
                        capturedUserId:(NSNumber * _Nullable)capturedUserId
          capturedUserSwitchGeneration:(uint64_t)capturedUserSwitchGeneration
               placementCancelSequence:(uint64_t)capturedCancelSequence
                         coldStartWait:(MPRoktColdStartWait * _Nullable)coldStartWait
                           forwardBody:(void (^)(NSString * _Nullable resolvedScreenViewId))forwardBody {
    if (MPRoktShouldDeferForAutoLogPageView(stateMachine)) {
        [MPAutoScreenTracker installAppearanceHooksIfNeeded];
    }
    MPRoktPendingCall *entry = [[MPRoktPendingCall alloc] init];
    entry->_isDeferredPlacement = YES;
    BOOL cancelledBeforeDefer = NO;
    @synchronized (self) {
        if (self->_placementCancelSequence != capturedCancelSequence) {
            cancelledBeforeDefer = YES;
        } else {
            entry->_coldStartWait = coldStartWait;
            if (!self->_pendingDeferredOrder) {
                self->_pendingDeferredOrder = [NSMutableArray array];
            }
            [self->_pendingDeferredOrder addObject:entry];
        }
    }
    if (cancelledBeforeDefer) {
        if (coldStartWait) {
            MPRoktRunOnMain(^{
                coldStartWait->_finished = YES;
            });
        }
        return;
    }

    NSTimeInterval overrideTimeout = MPAutoScreenTracker.earlyPlacementAppearTimeoutOverride;
    NSTimeInterval timeout = overrideTimeout >= 0.0 ? overrideTimeout : kMPEarlyPlacementAppearTimeout;
    CFTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + timeout;
    [MPAutoScreenTracker resolveEarlyPlacementScreenViewIdWithStateMachine:stateMachine
                                                        capturedGeneration:capturedGeneration
                                                                  deadline:deadline
                                                                completion:^(NSString * _Nullable resolvedId) {
        BOOL cancelled;
        @synchronized (self) {
            cancelled = entry->_cancelled || (self->_placementCancelSequence != capturedCancelSequence);
            if (cancelled) {
                entry->_cancelled = YES;
                entry->_ready = YES;
                entry->_block = nil;
            }
        }
        if (cancelled) {
            [self drainPendingDeferredOrder];
            return;
        }
        id<MPStateMachineProtocol> liveStateMachine = [MParticle sharedInstance].stateMachine;
        NSNumber *liveUserId = [[[MParticle sharedInstance] identity] currentUser].userId;
        BOOL userMatches = MPRoktIsKnownUserId(capturedUserId)
            ? (liveUserId == nil || [capturedUserId isEqual:liveUserId])
            : (MPRoktCurrentUserSwitchGeneration() == capturedUserSwitchGeneration);
        BOOL valid = (liveStateMachine == stateMachine &&
                      [liveStateMachine screenViewIdGeneration] == capturedGeneration &&
                      !liveStateMachine.optOut &&
                      userMatches);
        NSString *effectiveId = valid ? resolvedId : nil;
        @synchronized (self) {
            if (!entry->_cancelled && self->_placementCancelSequence == capturedCancelSequence) {
                entry->_block = [^{
                    forwardBody(effectiveId);
                } copy];
            } else {
                entry->_cancelled = YES;
                entry->_block = nil;
            }
            entry->_ready = YES;
        }
        [self drainPendingDeferredOrder];
    }];
}

// Runs on the message queue. The kits replay hands each call on from its own main-queue block, so a
// call that forwarded from here while the replay is pending would reach the kit ahead of it. Those
// calls wait on the main queue instead, in order, until the replay is done.
- (void)forwardQueuedRoktCall:(dispatch_block_t)forward {
    MPKitContainer_PRIVATE *kitContainer = [MParticle sharedInstance].kitContainer_PRIVATE;
    BOOL waitForReplay;
    BOOL startWaiting = NO;
    @synchronized (self) {
        waitForReplay = _forwardsAwaitingReplay.count > 0
            || (kitContainer.kitsInitialized && [kitContainer hasUnreplayedForwards]);
        if (waitForReplay) {
            if (!_forwardsAwaitingReplay) {
                _forwardsAwaitingReplay = [NSMutableArray array];
            }
            [_forwardsAwaitingReplay addObject:[forward copy]];
            startWaiting = _forwardsAwaitingReplay.count == 1;
        }
    }
    if (!waitForReplay) {
        forward();
        @synchronized (self) {
            _queuedRoktCallCount -= 1;
        }
        return;
    }
    if (startWaiting) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self forwardAfterReplay:kMPRoktMaxReplayWaitTurns];
        });
    }
}

- (void)forwardAfterReplay:(NSInteger)turnsLeft {
    if (turnsLeft > 0 && [[MParticle sharedInstance].kitContainer_PRIVATE hasUnreplayedForwards]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self forwardAfterReplay:turnsLeft - 1];
        });
        return;
    }
    // Each call stays in the list until it has been forwarded, so a call queued meanwhile joins the
    // list rather than forwarding ahead of it.
    while (YES) {
        dispatch_block_t forward;
        @synchronized (self) {
            forward = _forwardsAwaitingReplay.firstObject;
        }
        if (!forward) {
            return;
        }
        forward();
        @synchronized (self) {
            [_forwardsAwaitingReplay removeObjectAtIndex:0];
            _queuedRoktCallCount -= 1;
        }
    }
}

/// Displays a Rokt ad placement with the specified identifier and user attributes.
/// This is a convenience method that calls the full selectPlacements method with nil for optional parameters.
/// - Parameters:
///   - identifier: The Rokt placement identifier configured in the Rokt dashboard (e.g., "checkout_confirmation")
///   - attributes: Optional dictionary of user attributes to pass to Rokt (e.g., email, firstName, etc.)
- (void)selectPlacements:(NSString *)identifier
              attributes:(NSDictionary<NSString *, NSString *> * _Nullable)attributes {
    MPILogDebug(@"MPRokt selectPlacements (short) called - identifier: %@, attributes count: %lu",
                identifier, (unsigned long)attributes.count);
    [self selectPlacements:identifier attributes:attributes embeddedViews:nil config:nil onEvent:nil];
}

/// Displays a Rokt ad placement with full configuration options.
/// This method handles user identity synchronization, attribute mapping, and forwards the request to the Rokt Kit.
/// Device identifiers (IDFA/IDFV) are automatically added if available.
/// - Parameters:
///   - identifier: The Rokt placement identifier configured in the Rokt dashboard
///   - attributes: Optional dictionary of user attributes (email, firstName, etc.). Attributes will be mapped according to dashboard configuration.
///   - embeddedViews: Optional dictionary mapping placement identifiers to embedded view containers for inline placements
///   - config: Optional Rokt configuration object (e.g., for dark mode or custom styling)
///   - onEvent: Optional callback block to handle Rokt events
- (void)selectPlacements:(NSString *)identifier
              attributes:(NSDictionary<NSString *, NSString *> * _Nullable)attributes
           embeddedViews:(NSDictionary<NSString *, RoktEmbeddedView *> * _Nullable)embeddedViews
                  config:(RoktConfig * _Nullable)config
                 onEvent:(void (^ _Nullable)(RoktEvent * _Nonnull))onEvent {
    [self mp_selectPlacements:identifier
                   attributes:attributes
                embeddedViews:embeddedViews
                       config:config
                      onEvent:onEvent
                     routeKey:nil];
}

- (void)mp_selectPlacements:(NSString *)identifier
                 attributes:(NSDictionary<NSString *, NSString *> * _Nullable)attributes
              embeddedViews:(NSDictionary<NSString *, RoktEmbeddedView *> * _Nullable)embeddedViews
                     config:(RoktConfig * _Nullable)config
                    onEvent:(void (^ _Nullable)(RoktEvent * _Nonnull))onEvent
                   routeKey:(NSString * _Nullable)routeKey {
    NSDictionary<NSString *, NSString *> *attributesSnapshot = [attributes copy];
    NSString *routeKeySnapshot = ([routeKey isKindOfClass:[NSString class]] &&
        [routeKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length > 0)
        ? [routeKey copy]
        : nil;
    [self logRoktApiDiagnostic:@"SELECT_PLACEMENTS"];
    MPILogDebug(@"MPRokt selectPlacements (full) called - identifier: %@, attributes count: %lu, embeddedViews count: %lu, config: %@, onEvent: %@",
                identifier,
                (unsigned long)attributesSnapshot.count,
                (unsigned long)embeddedViews.count,
                config ? @"present" : @"nil",
                onEvent ? @"present" : @"nil");
    
    // Capture the timestamp, screen visit ID, and generation immediately when selectPlacements is called
    long long jointSdkSelectPlacementsTimestamp = (long long)([[NSDate date] timeIntervalSince1970] * 1000);
    RoktPlacementOptions *placementOptions = [[RoktPlacementOptions alloc] initWithTimestamp:jointSdkSelectPlacementsTimestamp];
    id rawCallerScreenViewId = attributesSnapshot[@"screen_view_id"];
    NSString *callerScreenViewId = [rawCallerScreenViewId isKindOfClass:[NSString class]] ? [(NSString *)rawCallerScreenViewId copy] : nil;
    id<MPStateMachineProtocol> stateMachine = [MParticle sharedInstance].stateMachine;
    if (stateMachine.optOut) {
        MPILogDebug(@"MPRokt selectPlacements skipped - user is opted out");
        return;
    }
    uint64_t capturedGeneration = [stateMachine screenViewIdGeneration];
    uint64_t capturedUserSwitchGeneration = MPRoktCurrentUserSwitchGeneration();
    NSNumber *capturedUserId = [[[MParticle sharedInstance] identity] currentUser].userId;
    MPILogVerbose(@"MParticle.Rokt selectPlacements called with attributes: %@", attributesSnapshot);

    void (^onEventCopy)(RoktEvent * _Nonnull) = [onEvent copy];
    NSString *identifierCopy = [identifier copy];
    BOOL kitsInitializedAtCall = [MParticle sharedInstance].kitContainer_PRIVATE.kitsInitialized;
    MPRoktColdStartWait *coldStartWait = kitsInitializedAtCall
        ? nil
        : [self createColdStartWaitWithIdentifier:identifierCopy onEvent:onEventCopy];

    void (^dispatchPlacement)(NSString * _Nullable) = ^(NSString * _Nullable capturedScreenViewId) {
        id<MPStateMachineProtocol> liveStateMachine = [MParticle sharedInstance].stateMachine;
        if (liveStateMachine.optOut) {
            MPILogDebug(@"MPRokt selectPlacements skipped - user is opted out");
            return;
        }
        // Like the Android SDK, a placement does not wait for an identity request, so it can go out
        // for the user from before that request.
        if ([MPIdentityApi hasRequestInFlight]) {
            MPILogWarning(@"MParticle.Rokt selectPlacements ran while an identity request was in flight; the placement uses the current user, which may not reflect that request yet.");
        }
        BOOL sameGeneration = (liveStateMachine == stateMachine && [liveStateMachine screenViewIdGeneration] == capturedGeneration);
        NSString *effectiveScreenViewId = sameGeneration ? capturedScreenViewId : nil;
        NSDictionary<NSString *, NSString *> *effectiveAttributes = attributesSnapshot ?: @{};
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:identifierCopy];
        [queueParameters addParameter:effectiveAttributes];
        [queueParameters addParameter:embeddedViews];
        [queueParameters addParameter:config];
        [queueParameters addParameter:onEventCopy];
        [queueParameters addParameter:placementOptions];
        BOOL attachRouteKey = (sameGeneration && routeKeySnapshot.length > 0 && !MPRoktHasValidCallerScreenViewId(callerScreenViewId));
        if (effectiveScreenViewId != nil || attachRouteKey) {
            queueParameters.scopedScreenViewId = effectiveScreenViewId;
            queueParameters.scopedScreenViewIdGeneration = @(capturedGeneration);
            queueParameters.scopedScreenViewIdUserId = capturedUserId;
            MPForwardQueueParametersSetScopedUserSwitchGeneration(queueParameters, capturedUserSwitchGeneration);
        }
        if (attachRouteKey) {
            MPForwardQueueParametersSetWrapperRouteKey(queueParameters, routeKeySnapshot);
        }

        MPKitContainer_PRIVATE *liveContainer = [MParticle sharedInstance].kitContainer_PRIVATE;
        if (coldStartWait) {
            MPForwardQueueParametersSetColdStartWait(queueParameters, coldStartWait);
        }

        SEL roktSelector = @selector(selectPlacementsWithIdentifier:attributes:embeddedViews:config:onEvent:filteredUser:options:);
        [liveContainer forwardSDKCall:roktSelector
                                event:nil
                           parameters:queueParameters
                          messageType:MPMessageTypeEvent
                             userInfo:nil
        ];
    };

    BOOL shouldDefer = (!MPRoktHasValidCallerScreenViewId(callerScreenViewId) &&
                        routeKeySnapshot.length == 0 &&
                        stateMachine != nil &&
                        MPRoktShouldDeferForAutoLogPageView(stateMachine) &&
                        !stateMachine.optOut &&
                        [NSThread isMainThread] &&
                        ![MPStateMachine_PRIVATE isAppExtension] &&
                        [(id)stateMachine respondsToSelector:@selector(mp_hasActivePlacementWindow)] &&
                        [(MPStateMachine_PRIVATE *)stateMachine mp_hasActivePlacementWindow]);
    if (shouldDefer) {
        uint64_t cancelSeq;
        @synchronized (self) {
            cancelSeq = _placementCancelSequence;
        }
        [self deferPlacementWithStateMachine:stateMachine
                          capturedGeneration:capturedGeneration
                              capturedUserId:capturedUserId
                capturedUserSwitchGeneration:capturedUserSwitchGeneration
                     placementCancelSequence:cancelSeq
                               coldStartWait:coldStartWait
                                 forwardBody:dispatchPlacement];
        return;
    }

    NSString *capturedScreenViewId = [stateMachine resolvePlacementScreenViewIdWithCallerId:callerScreenViewId];
    [self forwardRoktCall:^{
        dispatchPlacement(capturedScreenViewId);
    }];
}

/// Notifies Rokt that a purchase from a placement offer has been finalized.
/// Call this method to inform Rokt about the completion status of an offer purchase initiated from a placement.
/// - Parameters:
///   - identifier: The identifier of the placement where the offer was displayed
///   - catalogItemId: The identifier of the catalog item that was purchased
///   - success: Whether the purchase was successful (YES) or failed (NO)
- (void)purchaseFinalized:(NSString * _Nonnull)identifier catalogItemId:(NSString * _Nonnull)catalogItemId success:(BOOL)success {
    [self logRoktApiDiagnostic:@"PURCHASE_FINALIZED"];
    MPILogDebug(@"MPRokt purchaseFinalized - identifier: %@, catalogItemId: %@, success: %@",
                identifier, catalogItemId, success ? @"YES" : @"NO");
    [self forwardRoktCall:^{
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:identifier];
        [queueParameters addParameter:catalogItemId];
        [queueParameters addParameter:@(success)];
        
        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:@selector(purchaseFinalized:catalogItemId:success:)
                                                                  event:nil
                                                             parameters:queueParameters
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/// Registers a callback to receive events from a specific Rokt placement.
/// Use this to listen for events like placement shown, offer selected, placement closed, etc.
/// - Parameters:
///   - identifier: The Rokt placement identifier to listen for events from
///   - onEvent: Callback block that receives RoktEvent objects when placement events occur
- (void)events:(NSString * _Nonnull)identifier onEvent:(void (^ _Nullable)(RoktEvent * _Nonnull))onEvent {
    [self logRoktApiDiagnostic:@"ROKT_EVENTS"];
    MPILogDebug(@"MPRokt events called - identifier: %@, onEvent: %@",
                identifier, onEvent ? @"present" : @"nil");
    void (^onEventCopy)(RoktEvent * _Nonnull) = [onEvent copy];
    NSString *identifierCopy = [identifier copy];
    NSString *handlerKey = identifierCopy ?: @"";
    __weak MPRokt *weakSelf = self;
    MPRoktRunOnMain(^{
        __strong MPRokt *strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (!onEventCopy) {
            [strongSelf->_pendingColdStartEventHandlers removeObjectForKey:handlerKey];
        } else if (![MParticle sharedInstance].kitContainer_PRIVATE.kitsInitialized ||
                   strongSelf->_pendingColdStartWaitCount > 0) {
            if (!strongSelf->_pendingColdStartEventHandlers) {
                strongSelf->_pendingColdStartEventHandlers = [NSMutableDictionary dictionary];
            }
            strongSelf->_pendingColdStartEventHandlers[handlerKey] = onEventCopy;
        } else {
            [strongSelf->_pendingColdStartEventHandlers removeAllObjects];
            [strongSelf->_pendingColdStartGlobalEventHandlers removeAllObjects];
        }
    });
    [self forwardRoktCall:^{
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:identifierCopy];
        [queueParameters addParameter:onEventCopy];

        SEL roktSelector = @selector(events:onEvent:);
        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:roktSelector
                                                                  event:nil
                                                             parameters:queueParameters
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/// Registers a callback to receive global events from all Rokt sources.
/// Additional events that are not associated with a view (such as InitComplete) will also be delivered.
/// - Parameters:
///   - onEvent: Callback block that receives RoktEvent objects when events occur
- (void)globalEvents:(void (^ _Nonnull)(RoktEvent * _Nonnull))onEvent {
    [self logRoktApiDiagnostic:@"ROKT_GLOBAL_EVENTS"];
    void (^onEventCopy)(RoktEvent * _Nonnull) = [onEvent copy];
    __weak MPRokt *weakSelf = self;
    MPRoktRunOnMain(^{
        __strong MPRokt *strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        if (onEventCopy && (![MParticle sharedInstance].kitContainer_PRIVATE.kitsInitialized ||
                            strongSelf->_pendingColdStartWaitCount > 0)) {
            if (!strongSelf->_pendingColdStartGlobalEventHandlers) {
                strongSelf->_pendingColdStartGlobalEventHandlers = [NSMutableArray array];
            }
            [strongSelf->_pendingColdStartGlobalEventHandlers addObject:onEventCopy];
        } else if ([MParticle sharedInstance].kitContainer_PRIVATE.kitsInitialized &&
                   strongSelf->_pendingColdStartWaitCount == 0) {
            [strongSelf->_pendingColdStartEventHandlers removeAllObjects];
            [strongSelf->_pendingColdStartGlobalEventHandlers removeAllObjects];
        }
    });
    [self forwardRoktCall:^{
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:onEventCopy];

        SEL roktSelector = @selector(globalEvents:);
        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:roktSelector
                                                                  event:nil
                                                             parameters:queueParameters
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/// Closes any currently displayed Rokt placement.
/// Call this method to programmatically dismiss an active Rokt overlay or embedded placement.
- (void)close {
    [self logRoktApiDiagnostic:@"ROKT_CLOSE"];
    MPILogDebug(@"MPRokt close called");
    [self forwardRoktCall:^{
        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:@selector(close)
                                                                  event:nil
                                                             parameters:nil
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/// Set the session (id + token) to use for the next execute call.
/// Use this when you have a session from a non-native integration (e.g. WebView)
/// and want Bearer-authorized offers/events to stay consistent across integrations.
/// - Note: Pass a non-empty sessionId, sessionToken, and expiresAt. Incomplete sessions are
///   ignored; use setSessionId: for the legacy id-only handoff.
/// - Parameters:
///   - session: The session id, JWT session token, and token expiry to apply.
- (void)setSession:(MPRoktSession * _Nonnull)session {
    [self logRoktApiDiagnostic:@"ROKT_SET_SESSION"];
    MPILogDebug(@"MPRokt setSession called - sessionId: %@, sessionToken: %@",
                session.sessionId.length ? @"present" : @"nil",
                session.sessionToken.length ? @"present" : @"nil");
    // Forwarded through forwardRoktCall: like selectPlacements, so a partner calling setSession
    // then selectPlacements always seeds the handed-off token before the placement runs.
    [self forwardRoktCall:^{
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:session];

        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:@selector(setSession:)
                                                                  event:nil
                                                             parameters:queueParameters
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/// Get the current session (id + token) for use within a non-native integration e.g. WebView.
/// - Returns: The complete token-bearing session, or nil if none is present or the token expired.
- (MPRoktSession * _Nullable)getSession {
    [self logRoktApiDiagnostic:@"ROKT_GET_SESSION"];
    MPILogDebug(@"MPRokt getSession called");
    __block MPRoktSession *result = nil;

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistry];

    if (!activeKits || activeKits.count == 0) {
        MPILogDebug(@"MPRokt getSession - no active kits found");
        return nil;
    }

    for (id<MPExtensionKitProtocol> kitRegister in activeKits) {
        if ([kitRegister.code integerValue] == kMPRoktKitCode) {
            id<MPRoktKitDispatchTarget> target = MPRoktKitAsDispatchTarget(kitRegister.wrapperInstance);
            if (target && [target respondsToSelector:@selector(getSession)]) {
                result = [target getSession];
                MPILogDebug(@"MPRokt getSession returning: %@", result ? @"session present" : @"nil");
                break;
            } else {
                MPILogDebug(@"MPRokt getSession - kit found but doesn't adopt MPRoktKitDispatchTarget or getSession");
            }
        }
    }

    if (!result) {
        MPILogDebug(@"MPRokt getSession - Rokt Kit not found in active kits");
    }

    return result;
}

/// Set the session id to use for the next execute call.
/// This is useful for cases where you have a session id from a non-native integration,
/// e.g. WebView, and you want the session to be consistent across integrations.
/// - Note: Empty strings are ignored and will not update the session.
/// Prefer `-setSession:` so the session token is also applied for offers and events.
/// - Parameters:
///   - sessionId: The session id to be set. Must be a non-empty string.
- (void)setSessionId:(NSString * _Nonnull)sessionId {
    [self logRoktApiDiagnostic:@"ROKT_SET_SESSION_ID"];
    MPILogDebug(@"MPRokt setSessionId called - sessionId: %@", sessionId ? @"present" : @"nil");
    // Same path as setSession:/selectPlacements so id-only handoff stays ordered too.
    [self forwardRoktCall:^{
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:sessionId];

        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:@selector(setSessionId:)
                                                                  event:nil
                                                             parameters:queueParameters
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/// End the current Rokt session so the next selectPlacements call starts a new one.
///
/// Intended for self-service terminals where a queue of unrelated customers shares one
/// device. Fire-and-forget, mirroring `close`: the kit performs the reset synchronously on
/// its side, so there is nothing to return here.
- (void)clearSession {
    [self logRoktApiDiagnostic:@"ROKT_CLEAR_SESSION"];
    MPILogDebug(@"MPRokt clearSession called");
    // Forwarded through forwardRoktCall: like selectPlacements, so a partner calling clearSession
    // then selectPlacements never sends the departing customer's token.
    [self cancelDeferredPlacementsAndForward:^{
        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:@selector(clearSession)
                                                                  event:nil
                                                             parameters:nil
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/// Get the session id to use within a non-native integration e.g. WebView.
/// - Returns: The session id or nil if no session is present.
- (NSString * _Nullable)getSessionId {
    [self logRoktApiDiagnostic:@"ROKT_GET_SESSION_ID"];
    MPILogDebug(@"MPRokt getSessionId called");
    __block NSString *result = nil;

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistry];
    
    if (!activeKits || activeKits.count == 0) {
        MPILogDebug(@"MPRokt getSessionId - no active kits found");
        return nil;
    }
    
    for (id<MPExtensionKitProtocol> kitRegister in activeKits) {
        if ([kitRegister.code integerValue] == kMPRoktKitCode) {
            id<MPRoktKitDispatchTarget> target = MPRoktKitAsDispatchTarget(kitRegister.wrapperInstance);
            if (target && [target respondsToSelector:@selector(getSessionId)]) {
                result = [target getSessionId];
                MPILogDebug(@"MPRokt getSessionId returning: %@", result ? @"session present" : @"nil");
                break;
            } else {
                MPILogDebug(@"MPRokt getSessionId - kit found but doesn't adopt MPRoktKitDispatchTarget or getSessionId");
            }
        }
    }
    
    if (!result) {
        MPILogDebug(@"MPRokt getSessionId - Rokt Kit not found in active kits");
    }

    return result;
}

- (void)logRoktApiDiagnostic:(NSString *)code {
    if (code.length == 0) {
        return;
    }
    // Diagnostics are best-effort. Most public APIs log one, including those a kit calls while it is
    // being launched under the registry lock, so skip the diagnostic rather than wait for it.
    NSArray<id<MPExtensionKitProtocol>> *activeKits = [[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistryWithoutWaiting];
    for (id<MPExtensionKitProtocol> kitRegister in activeKits) {
        if ([kitRegister.code integerValue] == kMPRoktKitCode) {
            id<MPRoktKitDispatchTarget> target = MPRoktKitAsDispatchTarget(kitRegister.wrapperInstance);
            if ([target respondsToSelector:@selector(logMParticleApiDiagnostic:)]) {
                [target logMParticleApiDiagnostic:code];
            }
            break;
        }
    }
}

/**
 * Registers a payment extension for Shoppable Ads.
 * The payment extension handles payment processing (e.g., Apple Pay via Stripe).
 *
 * For the mParticle path, the Rokt kit reads `stripePublishableKey` from kit configuration
 * (dashboard) and passes it to Rokt as `stripeKey`. The partner still supplies platform-specific
 * setup in the payment extension (e.g., Apple Pay merchant ID).
 *
 * @param paymentExtension An object conforming to RoktPaymentExtension (PaymentExtension in Swift; from RoktContracts)
 */
- (void)registerPaymentExtension:(id<RoktPaymentExtension> _Nonnull)paymentExtension {
    [self logRoktApiDiagnostic:@"REGISTER_PAYMENT_EXTENSION"];
    [self forwardRoktCall:^{
        MPILogDebug(@"MPRokt forwarding to kit - registerPaymentExtension: %@",
                    paymentExtension);
        // Forwarding call to kits
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:paymentExtension];
        
        SEL roktSelector = @selector(registerPaymentExtension:);
        [[MParticle sharedInstance].kitContainer_PRIVATE forwardSDKCall:roktSelector
                                                                  event:nil
                                                             parameters:queueParameters
                                                            messageType:MPMessageTypeEvent
                                                               userInfo:nil
        ];
    }];
}

/**
 * Displays a Shoppable Ads overlay placement.
 * Requires a payment extension to be registered first via registerPaymentExtension:.
 *
 * @param identifier The view name / placement identifier
 * @param attributes User attributes for targeting
 */
- (void)selectShoppableAds:(NSString * _Nonnull)identifier
                attributes:(NSDictionary<NSString *, NSString *> * _Nonnull)attributes {
    MPILogDebug(@"MPRokt selectShoppableAds (short) called - identifier: %@, attributes count: %lu",
                identifier, (unsigned long)attributes.count);
    [self selectShoppableAds:identifier attributes:attributes config:nil onEvent:nil];
}

/**
 * Displays a Shoppable Ads overlay placement with configuration and callbacks.
 *
 * @param identifier The view name / placement identifier
 * @param attributes User attributes for targeting
 * @param config Optional display configuration (color mode, caching)
 * @param onEvent Optional callback block to handle Rokt events
 */
- (void)selectShoppableAds:(NSString * _Nonnull)identifier
                attributes:(NSDictionary<NSString *, NSString *> * _Nonnull)attributes
                    config:(RoktConfig * _Nullable)config
                   onEvent:(void (^ _Nullable)(RoktEvent * _Nonnull))onEvent {
    NSDictionary<NSString *, NSString *> *attributesSnapshot = [attributes copy];
    [self logRoktApiDiagnostic:@"SELECT_SHOPPABLE_ADS"];
    MPILogDebug(@"MPRokt selectShoppableAds (full) called - identifier: %@, attributes count: %lu, config: %@, onEvent: %@",
                identifier,
                (unsigned long)attributesSnapshot.count,
                config ? @"present" : @"nil",
                onEvent ? @"present" : @"nil");
    
    id rawCallerScreenViewId = attributesSnapshot[@"screen_view_id"];
    NSString *callerScreenViewId = [rawCallerScreenViewId isKindOfClass:[NSString class]] ? [(NSString *)rawCallerScreenViewId copy] : nil;
    id<MPStateMachineProtocol> stateMachine = [MParticle sharedInstance].stateMachine;
    if (stateMachine.optOut) {
        MPILogDebug(@"MPRokt selectShoppableAds skipped - user is opted out");
        return;
    }
    uint64_t capturedGeneration = [stateMachine screenViewIdGeneration];
    uint64_t capturedUserSwitchGeneration = MPRoktCurrentUserSwitchGeneration();
    NSNumber *capturedUserId = [[[MParticle sharedInstance] identity] currentUser].userId;
    MPILogVerbose(@"MParticle.Rokt selectShoppableAds called with attributes: %@", attributesSnapshot);

    void (^onEventCopy)(RoktEvent * _Nonnull) = [onEvent copy];
    NSString *identifierCopy = [identifier copy];
    BOOL kitsInitializedAtCall = [MParticle sharedInstance].kitContainer_PRIVATE.kitsInitialized;
    MPRoktColdStartWait *coldStartWait = kitsInitializedAtCall
        ? nil
        : [self createColdStartWaitWithIdentifier:identifierCopy onEvent:onEventCopy];

    void (^dispatchShoppable)(NSString * _Nullable) = ^(NSString * _Nullable capturedScreenViewId) {
        id<MPStateMachineProtocol> liveStateMachine = [MParticle sharedInstance].stateMachine;
        if (liveStateMachine.optOut) {
            MPILogDebug(@"MPRokt selectShoppableAds skipped - user is opted out");
            return;
        }
        BOOL sameGeneration = (liveStateMachine == stateMachine && [liveStateMachine screenViewIdGeneration] == capturedGeneration);
        NSString *effectiveScreenViewId = sameGeneration ? capturedScreenViewId : nil;
        NSDictionary<NSString *, NSString *> *effectiveAttributes = attributesSnapshot ?: @{};
        MPForwardQueueParameters *queueParameters = [[MPForwardQueueParameters alloc] init];
        [queueParameters addParameter:identifierCopy];
        [queueParameters addParameter:effectiveAttributes];
        [queueParameters addParameter:config];
        [queueParameters addParameter:onEventCopy];
        if (effectiveScreenViewId != nil) {
            queueParameters.scopedScreenViewId = effectiveScreenViewId;
            queueParameters.scopedScreenViewIdGeneration = @(capturedGeneration);
            queueParameters.scopedScreenViewIdUserId = capturedUserId;
            MPForwardQueueParametersSetScopedUserSwitchGeneration(queueParameters, capturedUserSwitchGeneration);
        }

        MPKitContainer_PRIVATE *liveContainer = [MParticle sharedInstance].kitContainer_PRIVATE;
        if (coldStartWait) {
            MPForwardQueueParametersSetColdStartWait(queueParameters, coldStartWait);
        }

        SEL roktSelector = @selector(selectShoppableAdsWithIdentifier:attributes:config:onEvent:filteredUser:);
        [liveContainer forwardSDKCall:roktSelector
                                event:nil
                           parameters:queueParameters
                          messageType:MPMessageTypeEvent
                             userInfo:nil
        ];
    };

    BOOL shouldDefer = (!MPRoktHasValidCallerScreenViewId(callerScreenViewId) &&
                        stateMachine != nil &&
                        MPRoktShouldDeferForAutoLogPageView(stateMachine) &&
                        !stateMachine.optOut &&
                        [NSThread isMainThread] &&
                        ![MPStateMachine_PRIVATE isAppExtension] &&
                        [(id)stateMachine respondsToSelector:@selector(mp_hasActivePlacementWindow)] &&
                        [(MPStateMachine_PRIVATE *)stateMachine mp_hasActivePlacementWindow]);
    if (shouldDefer) {
        uint64_t cancelSeq;
        @synchronized (self) {
            cancelSeq = _placementCancelSequence;
        }
        [self deferPlacementWithStateMachine:stateMachine
                          capturedGeneration:capturedGeneration
                              capturedUserId:capturedUserId
                capturedUserSwitchGeneration:capturedUserSwitchGeneration
                     placementCancelSequence:cancelSeq
                               coldStartWait:coldStartWait
                                 forwardBody:dispatchShoppable];
        return;
    }

    NSString *capturedScreenViewId = [stateMachine resolvePlacementScreenViewIdWithCallerId:callerScreenViewId];
    [self forwardRoktCall:^{
        dispatchShoppable(capturedScreenViewId);
    }];
}

/// Forwards a redirect URL (e.g. Afterpay, PayPal) to the registered Rokt payment extension(s) via the Rokt Kit.
/// Uses a synchronous kit lookup (not \c forwardSDKCall) because the caller relies on the BOOL return value.
/// - Parameter url: The URL received by the app's URL handler.
/// - Returns: YES if a registered payment extension claimed the URL; NO otherwise (including when the Rokt Kit is not registered).
- (BOOL)handleURLCallback:(NSURL * _Nonnull)url {
    [self logRoktApiDiagnostic:@"ROKT_HANDLE_URL_CALLBACK"];
    MPILogDebug(@"MPRokt handleURLCallback called - url: %@", url);
    if (!url) {
        return NO;
    }

    NSArray<id<MPExtensionKitProtocol>> *activeKits = [[MParticle sharedInstance].kitContainer_PRIVATE activeKitsRegistry];
    if (!activeKits || activeKits.count == 0) {
        MPILogDebug(@"MPRokt handleURLCallback - no active kits found");
        return NO;
    }

    for (id<MPExtensionKitProtocol> kitRegister in activeKits) {
        if ([kitRegister.code integerValue] == kMPRoktKitCode) {
            id<MPRoktKitDispatchTarget> target = MPRoktKitAsDispatchTarget(kitRegister.wrapperInstance);
            if (target && [target respondsToSelector:@selector(handleURLCallback:)]) {
                BOOL handled = [target handleURLCallback:url];
                MPILogDebug(@"MPRokt handleURLCallback returning: %@", handled ? @"YES" : @"NO");
                return handled;
            }
            MPILogDebug(@"MPRokt handleURLCallback - kit found but doesn't adopt MPRoktKitDispatchTarget or handleURLCallback:");
            return NO;
        }
    }

    MPILogDebug(@"MPRokt handleURLCallback - Rokt Kit not found in active kits");
    return NO;
}

@end
