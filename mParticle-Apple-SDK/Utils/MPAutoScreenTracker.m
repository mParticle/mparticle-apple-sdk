#import "MPAutoScreenTracker.h"
#import "MPIConstants.h"
#import "MPILogger.h"
#import "mParticle.h"
#import <objc/runtime.h>
#import <string.h>

@import mParticle_Apple_SDK_Swift;

NS_ASSUME_NONNULL_BEGIN

@interface MParticle (MPAutoScreenInternal)
- (void)mp_logAutomaticScreen:(NSString *)screenName
                   attributes:(nullable NSDictionary<NSString *, id> *)attributes
                   controller:(nullable UIViewController *)controller
                        scene:(nullable UIWindowScene *)scene
                   completion:(nullable void (^)(BOOL))completion;
- (nullable NSString *)mp_logSwiftUIClaimScreen:(NSString *)screenName
                                     attributes:(nullable NSDictionary<NSString *, id> *)attributes
                                     controller:(nullable UIViewController *)controller
                                          scene:(nullable UIWindowScene *)scene
                                     completion:(nullable void (^)(BOOL))completion;
- (nullable NSString *)mp_logWrapperScreen:(NSString *)screenName
                                attributes:(nullable NSDictionary<NSString *, id> *)attributes
                                controller:(nullable UIViewController *)controller
                                     scene:(nullable UIWindowScene *)scene
                                completion:(nullable void (^)(BOOL))completion;
@end

static const void *kMPForwardQueueParametersRouteKey = &kMPForwardQueueParametersRouteKey;
static const void *kMPForwardQueueParametersUserSwitchGenerationKey = &kMPForwardQueueParametersUserSwitchGenerationKey;

void MPForwardQueueParametersSetWrapperRouteKey(id parameters, NSString * _Nullable routeKey) {
    if (!parameters) return;
    objc_setAssociatedObject(parameters, kMPForwardQueueParametersRouteKey, [routeKey copy], OBJC_ASSOCIATION_COPY_NONATOMIC);
}

NSString * _Nullable MPForwardQueueParametersGetWrapperRouteKey(id parameters) {
    if (!parameters) return nil;
    id value = objc_getAssociatedObject(parameters, kMPForwardQueueParametersRouteKey);
    return [value isKindOfClass:[NSString class]] ? (NSString *)value : nil;
}

void MPForwardQueueParametersSetScopedUserSwitchGeneration(id parameters, uint64_t generation) {
    if (!parameters) return;
    objc_setAssociatedObject(parameters, kMPForwardQueueParametersUserSwitchGenerationKey, @(generation), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

NSNumber * _Nullable MPForwardQueueParametersGetScopedUserSwitchGeneration(id parameters) {
    if (!parameters) return nil;
    id value = objc_getAssociatedObject(parameters, kMPForwardQueueParametersUserSwitchGenerationKey);
    return [value isKindOfClass:[NSNumber class]] ? (NSNumber *)value : nil;
}

static BOOL (^ _Nullable sIsWindowSceneEligibleOverride)(UIWindowScene *scene) = nil;
static NSArray<UIWindowScene *> * (^ _Nullable sConnectedWindowScenesOverride)(UIApplication *application) = nil;
static NSTimeInterval sWrapperMissingRouteWarningDelayOverride = -1.0;
static NSTimeInterval sEarlyPlacementAppearTimeoutOverride = -1.0;
const NSTimeInterval kMPEarlyPlacementAppearTimeout = 2.0;

static NSLock *sAppearanceLock = nil;
static NSHashTable<UIViewController *> *sAppearedControllers = nil;
static NSHashTable<UIViewController *> *sLifecycleSeenControllers = nil;
static NSMapTable<UIViewController *, NSMutableArray *> *sViewDidAppearWaiters = nil;

@interface MPViewDidAppearWaiter : NSObject {
@public
    BOOL _completed;
    void (^_completion)(BOOL appeared);
}
@end

@implementation MPViewDidAppearWaiter
@end

@interface MPStateMachine_PRIVATE (MPEarlyPlacement)
- (BOOL)mp_hasActivePlacementWindow;
- (nullable UIViewController *)mp_topVisibleControllerForEarlyPlacement:(BOOL *)isAmbiguous
                                                              isOverlay:(BOOL *)isOverlay;
@end

static const NSTimeInterval kMPWrapperMissingRouteWarningDelay = 5.0;
// Longest time an early lookup waits for the page view of a SwiftUI screen.
static const NSTimeInterval kMPSwiftUIScreenOpeningTimeout = 0.5;

/// A SwiftUI `.mpScreen` page, from the moment SwiftUI builds it until it is claimed or gone. Main thread only.
@interface MPSwiftUIOpening : NSObject
@property (nonatomic, copy) NSString *claimId;
/// SwiftUI can build a page without showing it. Only a page that appeared can own an offer.
@property (nonatomic, assign) BOOL appeared;
@property (nonatomic, assign) BOOL claimed;
@property (nonatomic, copy, nullable) NSString *screenViewId;
@property (nonatomic, weak, nullable) UIViewController *controller;
@property (nonatomic, strong, nullable) NSMutableArray<dispatch_block_t> *waiters;
@end

@implementation MPSwiftUIOpening
@end

static NSArray<MPSwiftUIOpening *> *sSwiftUIOpenings;

static NSArray<MPSwiftUIOpening *> *MPCurrentSwiftUIOpenings(void) {
    return sSwiftUIOpenings ?: @[];
}

static MPSwiftUIOpening * _Nullable MPFindSwiftUIOpening(NSString * _Nullable claimId) {
    for (MPSwiftUIOpening *opening in sSwiftUIOpenings) {
        if ([opening.claimId isEqualToString:claimId]) return opening;
    }
    return nil;
}

static NSArray<MPSwiftUIOpening *> *MPAppearedOpenings(NSArray<MPSwiftUIOpening *> *openings) {
    return [openings filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"appeared == YES"]];
}

/// Ends the wait of one page. Its lookups continue on the next main-queue turn, outside SwiftUI's view update.
static void MPFinishSwiftUIOpening(MPSwiftUIOpening * _Nullable opening) {
    if (!opening) return;
    sSwiftUIOpenings = [sSwiftUIOpenings filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != %@", opening]];
    for (dispatch_block_t waiter in opening.waiters) {
        dispatch_async(dispatch_get_main_queue(), waiter);
    }
    opening.waiters = nil;
}

/// Calls `done` once, when the page is claimed, disappears or times out, or at `deadline`.
static void MPWaitForSwiftUIOpening(MPSwiftUIOpening *opening, CFTimeInterval deadline, dispatch_block_t done) {
    NSTimeInterval remaining = deadline - NSProcessInfo.processInfo.systemUptime;
    if (opening.waiters == nil || remaining <= 0.0) {
        done();
        return;
    }
    __block dispatch_block_t pending = [done copy];
    dispatch_block_t finish = ^{
        dispatch_block_t block = pending;
        pending = nil;
        if (block) block();
    };
    [opening.waiters addObject:finish];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(remaining * NSEC_PER_SEC)), dispatch_get_main_queue(), finish);
}

static UIViewController * _Nullable MPEarlyPlacementTopController(id stateMachine, BOOL * _Nullable isAmbiguous, BOOL * _Nullable isOverlay) {
    if (![stateMachine respondsToSelector:@selector(mp_topVisibleControllerForEarlyPlacement:isOverlay:)]) return nil;
    return [(MPStateMachine_PRIVATE *)stateMachine mp_topVisibleControllerForEarlyPlacement:isAmbiguous isOverlay:isOverlay];
}

static BOOL MPIsEarlyPlacementCurrent(id<MPStateMachineProtocol> _Nullable stateMachine, uint64_t capturedGeneration) {
    return stateMachine != nil && !stateMachine.optOut && [stateMachine screenViewIdGeneration] == capturedGeneration;
}

static NSString *const kMPWrapperMissingRouteWarning =
    @"Automatic screen tracking is enabled on a wrapper host, but no wrapper route has been reported. "
    @"Attach your wrapper SDK's navigation tracking helper (or report routes via mp_reportWrapperRoute) so screen views are logged.";
static NSString *const kMPSwiftUIMissingScreenWarning =
    @"Automatic screen tracking is enabled on a SwiftUI hosting controller, but no .mpScreen claim has been reported. "
    @"Attach .mpScreen(...) to your SwiftUI views for accurate SwiftUI screen tracking.";

static const char *const kExplicitSystemCSV =
    ",UIAlertController,SFSafariViewController,UIActivityViewController,"
    "UIImagePickerController,PHPickerViewController,UIDocumentPickerViewController,"
    "UIDocumentBrowserViewController,UISearchController,UIColorPickerViewController,"
    "UIFontPickerViewController,UIReferenceLibraryViewController,"
    "MFMailComposeViewController,MFMessageComposeViewController,"
    "PKPaymentAuthorizationViewController,SKStoreProductViewController,"
    "ASWebAuthenticationSession,SFAuthenticationViewController,"
    "UIInputWindowController,UICompatibilityInputViewController,UIPredictionViewController,";

static const char *const kBareUIKitCSV =
    ",UIViewController,UITableViewController,UICollectionViewController,"
    "UINavigationController,UITabBarController,UISplitViewController,UIPageViewController,";

static const char *const kWrapperControllersCSV =
    ",RNSNavigationController,RCTRootViewController,RCTModalHostViewController,"
    "RCTFabricModalHostViewController,"
    "FlutterViewController,UnityDefaultViewController,UnityViewControllerBase,"
    "CDVViewController,CAPBridgeViewController,";

static const char *const kWrapperViewsCSV =
    ",RCTRootView,RCTSurfaceHostingProxyRootView,RCTSurfaceHostingView,FlutterView,";

static const char *const kOverlayExactClassesCSV =
    ",BTDropInController,BTDropInBaseViewController,"
    "SFSafariViewController,SFAuthenticationViewController,"
    "STDSChallengeResponseViewController,STDSProgressViewController,"
    "CDVWKInAppBrowserViewController,";

static const char *const kUnnamedHostingRootsCSV =
    ",AnyView,EmptyView,TupleView,_ConditionalContent,Group,_VariadicView,"
    "NavigationStack,NavigationSplitView,TabView,ModifiedContent,Optional,";

@interface MPAutoScreenClaimRecord : NSObject {
@package
    __weak UIViewController *_controller;
    __weak UIViewController *_suppressionController;
    NSString * _Nullable _name;
    NSString * _Nullable _claimId;
    NSDictionary<NSString *, id> * _Nullable _attributes;
    uint64_t _claimToken;
    BOOL _hasDeferredSuppressionTarget;
    BOOL _needsSessionReemit;
    BOOL _isReleasedSheetSuppression;
}
@end

@implementation MPAutoScreenClaimRecord
@end

@interface MPAutoScreenWrapperRouteRecord : NSObject {
@package
    NSString *_name;
    NSString * _Nullable _routeKey;
    NSDictionary<NSString *, id> * _Nullable _attributes;
    __weak UIViewController *_hostController;
    __weak UIViewController * _Nullable _coveredHost;
    BOOL _hadHostController;
    uint64_t _emissionId;
    BOOL _hasEmitted;
    BOOL _needsReemit;
    BOOL _didRetryOnFailure;
}
@end

@implementation MPAutoScreenWrapperRouteRecord
@end

@interface MPAutoScreenPendingClaim : NSObject {
@package
    uint64_t _token;
    uintptr_t _sceneKey;
    uint64_t _generation;
    uint64_t _activityOrder;
    uint64_t _prevActivityOrder;
    __weak UIViewController * _Nullable _controller;
    BOOL _tracksHostClaim;
}
@end

@implementation MPAutoScreenPendingClaim
@end

@interface MPAutoScreenDeferredSettle : NSObject {
@package
    uintptr_t _sceneKey;
    UIWindowScene * _Nullable _scene;
    UIWindow * _Nullable _window;
    UIViewController * _Nullable _root;
}
@end

@implementation MPAutoScreenDeferredSettle
@end

@interface MPAutoScreenSceneState : NSObject {
@package
    uintptr_t _key;
    __weak UIWindowScene *_scene;
    __weak UIWindow *_window;
    __weak UIViewController *_activeController;
    NSString * _Nullable _activeScreenName;
    uint64_t _emissionId;
    uint64_t _lastActivityOrder;
    uint64_t _suppressedReturnOrder;
    uint64_t _deferredPeerInvalidationOrder;
    __weak UIViewController *_suppressedReturnRoot;
    uint64_t _settleToken;
    BOOL _hasPendingSettle;
    BOOL _pendingSettleRequiresActive;
    MPAutoScreenClaimRecord * _Nullable _activeClaim;
    MPAutoScreenClaimRecord * _Nullable _committedClaim;
    NSMutableArray<MPAutoScreenClaimRecord *> *_presentedClaims;
    NSMutableArray<MPAutoScreenClaimRecord *> *_suspendedClaims;
    MPAutoScreenWrapperRouteRecord * _Nullable _wrapperRoute;
    MPAutoScreenWrapperRouteRecord * _Nullable _dismissedRoute;
    __weak UIViewController * _Nullable _dismissedPresenter;
    MPAutoScreenSceneState * _Nullable _next;
}
@end

@implementation MPAutoScreenSceneState

- (instancetype)init {
    if ((self = [super init])) {
        _presentedClaims = [[NSMutableArray alloc] init];
        _suspendedClaims = [[NSMutableArray alloc] init];
    }
    return self;
}

@end

@interface MPWrapperRouteScreenViewIdEntry : NSObject {
@public
    NSString *_screenViewId;
    __weak UIViewController * _Nullable _ownerController;
    uint64_t _emissionId;
}
@end
@implementation MPWrapperRouteScreenViewIdEntry
@end

@implementation MPAutoScreenTracker {
@package
    NSLock *_lock;
    BOOL _enabled;
    BOOL _hooksInstalled;
    BOOL _observing;
    BOOL _hasLoggedInitialScreenInSession;
    BOOL _hasLoggedManualLatchWrapperWarning;
    BOOL _hasLoggedMissingRouteWrapperWarning;
    BOOL _hasPendingMissingRouteWarning;
    uint64_t _missingRouteWarningSequence;
    uintptr_t _pendingMissingRouteWarningSceneKey;
    __weak UIViewController * _Nullable _pendingMissingRouteWarningHost;
    BOOL _hasLoggedMissingSwiftUIScreenWarning;
    BOOL _hasPendingMissingSwiftUIScreenWarning;
    uint64_t _missingSwiftUIScreenWarningSequence;
    uintptr_t _pendingMissingSwiftUIScreenWarningSceneKey;
    __weak UIViewController * _Nullable _pendingMissingSwiftUIScreenWarningHost;
    BOOL _lastNotifiedActiveState;
    BOOL _notifyingObservers;
    BOOL _pendingObserverNotify;
    uint64_t _stateGeneration;
    uint64_t _fullResetGeneration;
    uint64_t _emissionSequence;
    uint64_t _observerSequence;
    uint64_t _activitySequence;
    uint64_t _settleSequence;
    MPAutoScreenSceneState * _Nullable _headState;
    NSMutableArray<MPAutoScreenPendingClaim *> *_pendingSwiftUIClaims;
    NSMutableArray<MPAutoScreenPendingClaim *> *_pendingAutoEmissions;
    NSMapTable<UIViewController *, NSNumber *> *_noTrackCounts;
    NSMutableDictionary<NSNumber *, void (^)(BOOL)> *_enabledObservers;
    NSMutableDictionary<NSString *, MPWrapperRouteScreenViewIdEntry *> *_wrapperRouteScreenViewIds;
    NSMutableArray<NSString *> *_wrapperRouteScreenViewIdOrder;
    NSMapTable<UIViewController *, MPAutoScreenWrapperRouteRecord *> *_pendingUnattachedWrapperRoutes;
    NSMapTable<Class, NSNumber *> *_wrapperControllerClassCache;
    NSMapTable<Class, NSNumber *> *_wrapperViewClassCache;

    __weak MPStateMachine_PRIVATE *_stateMachine;
    BOOL _hasStateMachine;
    NSHashTable<MPStateMachine_PRIVATE *> *_retiredStateMachines;
    BOOL (^ _Nullable _isOptedOutProvider)(void);
    BOOL (^ _Nullable _isManualLatchedProvider)(void);
    void (^ _Nullable _emitAutomaticScreen)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL));
    void (^ _Nullable _emitWrapperScreen)(NSString *, NSDictionary<NSString *, id> *, UIViewController * _Nullable, UIWindowScene * _Nullable, void (^)(BOOL));
}

// MARK: - String & Name Helpers

static BOOL MPContainsCSV(__unsafe_unretained NSString *name, const char *csv) {
    const char *needle = name.UTF8String;
    if (!needle || !needle[0]) return NO;
    size_t nLen = strlen(needle);
    for (const char *p = strchr(csv, ','); p && p[1]; p = strchr(p + 1, ',')) {
        if (strncmp(p + 1, needle, nLen) == 0 && p[1 + nLen] == ',') return YES;
    }
    return NO;
}

static NSString *MPUTF8Slice(const char *s, const char *e, BOOL trim) {
    if (trim) {
        while (s < e && (unsigned char)*s <= 0x20) s++;
        while (e > s && (unsigned char)*(e - 1) <= 0x20) e--;
    }
    ptrdiff_t len = e - s;
    if (len <= 0) return @"";
    return [[NSString alloc] initWithBytes:s length:(NSUInteger)len encoding:NSUTF8StringEncoding] ?: @"";
}

static NSString *MPShortClassName(__unsafe_unretained NSString *raw) {
    const char *base = raw.UTF8String;
    if (!base) return @"";
    const char *end = base;
    while (*end && *end != '<') end++;
    const char *start = base;
    while (start < end && (unsigned char)*start <= 0x20) start++;
    while (end > start && (unsigned char)*(end - 1) <= 0x20) end--;
    for (const char *scan = end; scan > start; ) {
        if (*--scan == '.') {
            start = scan + 1;
            break;
        }
    }
    return MPUTF8Slice(start, end, NO);
}

static BOOL MPHasHostingName(__unsafe_unretained NSString *name) {
    const char *p = name.UTF8String;
    return p && (strstr(p, "UIHostingController<") != NULL || strstr(p, "SwiftUI.UIHostingController") != NULL);
}

static NSString * _Nullable MPFirstGenericArg(__unsafe_unretained NSString *text) {
    const char *p = text.UTF8String;
    if (!p) return nil;
    p = strchr(p, '<');
    if (!p) return nil;
    const char *start = ++p;
    int depth = 0;
    const char *lastGt = NULL;
    for (; *p; p++) {
        if (*p == '<') depth++;
        else if (*p == '>') {
            if (depth == 0) lastGt = p;
            else depth--;
        } else if (*p == ',' && depth == 0) {
            return MPUTF8Slice(start, p, YES);
        }
    }
    return lastGt ? MPUTF8Slice(start, lastGt, YES) : nil;
}

static NSString * _Nullable MPExtractHostingRoot(__unsafe_unretained NSString *describedType) {
    NSString *current = MPFirstGenericArg(describedType);
    if (!current) return nil;
    for (NSInteger depth = 0; depth < 64; depth++) {
        const char *p = current.UTF8String;
        if (p && (strncmp(p, "ModifiedContent<", 16) == 0 || strncmp(p, "Optional<", 9) == 0)) {
            NSString *inner = MPFirstGenericArg(current);
            if (inner) {
                current = inner;
                continue;
            }
        }
        break;
    }
    NSString *clean = MPShortClassName(current);
    const char *u = clean.UTF8String;
    if (!u || !u[0] || u[0] == '_' || MPContainsCSV(clean, kUnnamedHostingRootsCSV)) return nil;
    return clean;
}

static NSString * _Nullable MPScreenNameForVC(__unsafe_unretained UIViewController *vc) {
    Class cls = [vc class];
    NSString *described = [MPStateMachine_PRIVATE mp_className:cls reflected:NO];
    NSString *reflected = [MPStateMachine_PRIVATE mp_className:cls reflected:YES];
    if (MPHasHostingName(reflected) || MPHasHostingName(described)) {
        return MPExtractHostingRoot(described);
    }
    NSString *shortName = MPShortClassName(described);
    const char *u = shortName.UTF8String;
    if (!u || !u[0] || u[0] == '_' || MPContainsCSV(shortName, kBareUIKitCSV)) return nil;
    return shortName;
}

// MARK: - Window, Scene & Geometry Helpers

static BOOL MPCoversSize(CGRect rect, CGSize size, CGFloat ratio) {
    return !CGRectIsNull(rect) && rect.size.width >= size.width * ratio && rect.size.height >= size.height * ratio;
}

static CGSize MPWindowRefSize(__unsafe_unretained UIWindow *window) {
    UIWindowScene *scene = window.windowScene;
    return scene ? scene.coordinateSpace.bounds.size : window.screen.bounds.size;
}

static uintptr_t MPSceneKey(__unsafe_unretained UIWindowScene * _Nullable scene) {
    return scene ? (uintptr_t)(__bridge void *)scene : 0;
}

static UIApplication * _Nullable MPSharedApp(void) {
    id app = [[UIApplication class] valueForKey:@"sharedApplication"];
    return [app isKindOfClass:[UIApplication class]] ? (UIApplication *)app : nil;
}

static NSArray<UIWindow *> * _Nullable MPLegacyWindows(__unsafe_unretained UIApplication * _Nullable app) {
    if (!app) return nil;
    id windows = [app valueForKey:@"windows"];
    return [windows isKindOfClass:[NSArray class]] ? (NSArray<UIWindow *> *)windows : nil;
}

static BOOL MPWindowsContain(__unsafe_unretained NSArray<UIWindow *> *windows, __unsafe_unretained UIWindow *target) {
    for (UIWindow *w in windows) {
        if (w == target) return YES;
    }
    return NO;
}

static UIWindow * _Nullable MPPrimaryWindow(__unsafe_unretained NSArray<UIWindow *> *windows) {
    UIWindow *bestFull = nil;
    CGFloat bestFullArea = -1;
    UIWindow *bestAny = nil;
    CGFloat bestAnyArea = -1;
    for (UIWindow *w in windows) {
        if (w.isHidden || w.rootViewController == nil) continue;
        CGSize ref = MPWindowRefSize(w);
        BOOL covers = (ref.width <= 0 || ref.height <= 0 || MPCoversSize(w.bounds, ref, 0.6));
        if (w.isKeyWindow && w.windowLevel >= UIWindowLevelNormal && covers) {
            return (w.windowLevel == UIWindowLevelNormal) ? w : nil;
        }
        if (w.windowLevel != UIWindowLevelNormal) continue;
        CGFloat area = w.bounds.size.width * w.bounds.size.height;
        if (covers && area >= bestFullArea) {
            bestFull = w; bestFullArea = area;
        }
        if (!bestAny || (w.isKeyWindow && !bestAny.isKeyWindow) || (!bestAny.isKeyWindow && area >= bestAnyArea)) {
            bestAny = w; bestAnyArea = area;
        }
    }
    return bestFull ?: bestAny;
}

static BOOL MPIsResolvedPrimaryWindow(__unsafe_unretained UIWindow *window) {
    if (window.windowLevel != UIWindowLevelNormal) return NO;
    UIWindowScene *scene = window.windowScene;
    if (scene) return MPPrimaryWindow(scene.windows) == window;
    NSArray<UIWindow *> *legacy = MPLegacyWindows(MPSharedApp());
    if (legacy && MPWindowsContain(legacy, window)) return MPPrimaryWindow(legacy) == window;
    return window.isKeyWindow;
}

static BOOL MPIsInPrimaryAndCovers(__unsafe_unretained UIViewController *vc) {
    if (!vc.isViewLoaded) return NO;
    UIView *view = vc.view;
    UIWindow *window = view.window;
    if (!view || !window || window.isHidden || !MPIsResolvedPrimaryWindow(window)) return NO;
    CGSize ref = MPWindowRefSize(window);
    if (ref.width <= 0 || ref.height <= 0) return NO;
    return MPCoversSize(CGRectIntersection([view convertRect:view.bounds toView:window], window.bounds), ref, 0.6);
}

static NSArray<UIWindowScene *> *MPConnectedWindowScenes(__unsafe_unretained UIApplication * _Nullable application) {
    if (!application) return @[];
    NSArray<UIWindowScene *> * (^override)(UIApplication *) = sConnectedWindowScenesOverride;
    if (override) {
        return override(application) ?: @[];
    }
    NSMutableArray<UIWindowScene *> *result = nil;
    for (UIScene *raw in application.connectedScenes) {
        if ([raw isKindOfClass:[UIWindowScene class]]) {
            if (!result) result = [[NSMutableArray alloc] init];
            [result addObject:(UIWindowScene *)raw];
        }
    }
    return result ?: @[];
}

static UIWindowScene * _Nullable MPEligibleWindowSceneExcluding(
    __unsafe_unretained UIApplication * _Nullable application,
    __unsafe_unretained UIWindowScene * _Nullable excludedScene,
    BOOL activeOnly
) {
    if (!application) return nil;
    BOOL (^override)(UIWindowScene *) = sIsWindowSceneEligibleOverride;
    if (override) {
        UIWindowScene *matched = nil;
        NSInteger matchCount = 0;
        for (UIWindowScene *ws in MPConnectedWindowScenes(application)) {
            if (ws == excludedScene) continue;
            NSString *role = ws.session.role;
            if (role != nil && ![role isEqualToString:UIWindowSceneSessionRoleApplication]) continue;
            if (activeOnly && ws.activationState != UISceneActivationStateForegroundActive) continue;
            if (override(ws)) {
                matched = ws;
                matchCount++;
            }
        }
        return matchCount == 1 ? matched : nil;
    }
    UIWindowScene *active = nil, *inactive = nil;
    NSInteger activeCount = 0, inactiveCount = 0;
    for (UIWindowScene *ws in MPConnectedWindowScenes(application)) {
        if (ws == excludedScene) continue;
        if (![ws.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) continue;
        if (ws.activationState == UISceneActivationStateForegroundActive) {
            active = ws; activeCount++;
        } else if (ws.activationState == UISceneActivationStateForegroundInactive) {
            inactive = ws; inactiveCount++;
        }
    }
    if (activeOnly) return activeCount == 1 ? active : nil;
    return activeCount > 0 ? (activeCount == 1 ? active : nil) : (inactiveCount == 1 ? inactive : nil);
}

static UIWindowScene * _Nullable MPEligibleWindowScene(__unsafe_unretained UIApplication * _Nullable application) {
    return MPEligibleWindowSceneExcluding(application, nil, NO);
}

static BOOL MPIsEligibleScene(__unsafe_unretained UIWindowScene *scene) {
    BOOL (^override)(UIWindowScene *) = sIsWindowSceneEligibleOverride;
    if (override) return override(scene);
    if (![scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) return NO;
    if (scene.activationState != UISceneActivationStateForegroundActive &&
        scene.activationState != UISceneActivationStateForegroundInactive) return NO;
    UIApplication *app = MPSharedApp();
    return !app || MPEligibleWindowScene(app) == scene;
}

// MARK: - View Hierarchy & Classification Helpers

static BOOL MPIsViewVisible(__unsafe_unretained UIView *view, __unsafe_unretained UIView *ancestor) {
    for (__unsafe_unretained UIView *cur = view; cur; cur = cur.superview) {
        if (cur.isHidden || cur.alpha <= 0.01) return NO;
        if (cur == ancestor) return YES;
    }
    return NO;
}

static BOOL MPIsControllerVisible(__unsafe_unretained UIViewController *vc) {
    if (!vc.isViewLoaded || vc.isBeingDismissed) return NO;
    UIView *view = vc.view;
    UIWindow *window = view.window;
    return view && window && !window.isHidden && MPIsViewVisible(view, window);
}

static CGRect MPClippedRect(__unsafe_unretained UIView *view, __unsafe_unretained UIView *ref) {
    CGRect rect = CGRectIntersection([view convertRect:view.bounds toView:ref], ref.bounds);
    for (__unsafe_unretained UIView *a = view.superview; a && a != ref; a = a.superview) {
        if (a.clipsToBounds) {
            rect = CGRectIntersection(rect, [a convertRect:a.bounds toView:ref]);
            if (CGRectIsNull(rect) || CGRectIsEmpty(rect)) return CGRectNull;
        }
    }
    return rect;
}

static NSInteger MPViewDepth(__unsafe_unretained UIView *view, __unsafe_unretained UIWindow *window) {
    NSInteger d = 0;
    for (__unsafe_unretained UIView *cur = view; cur; cur = cur.superview, d++) {
        if (cur == window) return d;
    }
    return -1;
}

static BOOL MPIsViewInFront(__unsafe_unretained UIView *candidate, __unsafe_unretained UIView *reference) {
    UIWindow *window = reference.window;
    if (candidate == reference || !window || candidate.window != window) return NO;
    if ([candidate isDescendantOfView:reference]) return YES;
    if ([reference isDescendantOfView:candidate]) return NO;
    NSInteger cd = MPViewDepth(candidate, window), rd = MPViewDepth(reference, window);
    if (cd <= 0 || rd <= 0) return NO;
    __unsafe_unretained UIView *c = candidate, *r = reference;
    while (cd > rd) { c = c.superview; if (!c) return NO; cd--; }
    while (rd > cd) { r = r.superview; if (!r) return NO; rd--; }
    while (c.superview != r.superview) {
        c = c.superview; r = r.superview;
        if (!c || !r) return NO;
    }
    UIView *parent = c.superview;
    if (!parent) return NO;
    if (c.layer.zPosition != r.layer.zPosition) return c.layer.zPosition > r.layer.zPosition;
    BOOL seenRef = NO;
    for (UIView *sub in parent.subviews) {
        if (sub == r) seenRef = YES;
        else if (sub == c) return seenRef;
    }
    return NO;
}

static BOOL MPIsOverlayOrAlert(__unsafe_unretained UIViewController *vc) {
    if ([vc isKindOfClass:[UIAlertController class]]) return YES;
    static const char *const kMods[] = {
        "Rokt_Widget.", "RoktUXHelper.",
        "Stripe.", "StripePayments.", "StripePaymentsUI.", "StripePaymentSheet.",
        "PayPalCheckout.", "PayPalWebPayments.", "PayPalNativePayments.", "PayPalPayments.",
        "OTPublishersHeadlessSDK.", "UsercentricsUI.", "ConsentViewController.",
        "Didomi.", "QuantcastChoice.", "Auth0.",
        "BraintreeDropIn.", "Adyen.", "AdyenDropIn.", "AdyenComponents.",
        "KlarnaMobileSDK."
    };
    const size_t kModsCount = sizeof(kMods) / sizeof(kMods[0]);
    Class leafCls = [vc class];
    Class rootStop = [UIViewController class];
    Class nsObjectClass = [NSObject class];
    for (Class cur = leafCls; cur && cur != rootStop && cur != nsObjectClass; cur = class_getSuperclass(cur)) {
        NSString *reflected = [MPStateMachine_PRIVATE mp_className:cur reflected:YES];
        const char *r = reflected.UTF8String;
        if (r) {
            for (size_t i = 0; i < kModsCount; i++) {
                for (const char *p = r; (p = strstr(p, kMods[i])) != NULL; p++) {
                    if (p == r || p[-1] == '.') return YES;
                }
            }
        }
        NSString *names[3] = { reflected, [MPStateMachine_PRIVATE mp_className:cur reflected:NO], NSStringFromClass(cur) };
        for (int i = 0; i < 3; i++) {
            NSString *shortName = MPShortClassName(names[i]);
            if (MPContainsCSV(shortName, kOverlayExactClassesCSV)) return YES;
            if (cur == leafCls) {
                const char *u = shortName.UTF8String;
                if (!u) continue;
                if (strncmp(u, "RoktModal", 9) == 0 || strncmp(u, "RoktUX", 6) == 0 || strncmp(u, "RoktOverlay", 11) == 0) return YES;
            }
        }
    }
    return NO;
}

static BOOL MPIsStandardContainer(__unsafe_unretained UIViewController *vc) {
#if !TARGET_OS_TV
    if ([vc isKindOfClass:[UIPageViewController class]]) return YES;
#endif
    return [vc isKindOfClass:[UINavigationController class]] ||
           [vc isKindOfClass:[UITabBarController class]] ||
           [vc isKindOfClass:[UISplitViewController class]];
}

static BOOL MPHasSwiftUINoTrack(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *vc) {
    [t->_lock lock];
    NSNumber *count = [t->_noTrackCounts objectForKey:vc];
    BOOL marked = (count != nil && count.integerValue > 0);
    [t->_lock unlock];
    return marked;
}

static BOOL MPHasUIKitNoTrack(__unsafe_unretained UIViewController *vc) {
    SEL s1 = NSSelectorFromString(@"mpNoTrack"), s2 = NSSelectorFromString(@"isMpNoTrack");
    if ([vc respondsToSelector:s1] || [vc respondsToSelector:s2]) {
        id v = [vc valueForKey:@"mpNoTrack"];
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v boolValue];
    }
    return NO;
}

static BOOL MPHasNoTrack(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *vc) {
    return MPHasSwiftUINoTrack(t, vc) || MPHasUIKitNoTrack(vc);
}

static BOOL MPIsOpaqueFullScreen(__unsafe_unretained UIViewController *vc) {
    if (vc.modalPresentationStyle == UIModalPresentationFullScreen) return YES;
    if (vc.modalPresentationStyle != UIModalPresentationOverFullScreen ||
        !vc.isViewLoaded || !MPIsInPrimaryAndCovers(vc)) return NO;
    UIView *view = vc.view;
    if (!view) return NO;
    if (view.backgroundColor && CGColorGetAlpha(view.backgroundColor.CGColor) >= 0.99) return YES;
    CGRect bounds = view.bounds;
    if (bounds.size.width <= 0 || bounds.size.height <= 0) return NO;
    for (UIView *sub in view.subviews) {
        if (sub.isHidden || sub.alpha < 0.99) continue;
        if (sub.backgroundColor && CGColorGetAlpha(sub.backgroundColor.CGColor) >= 0.99 &&
            MPCoversSize(CGRectIntersection(sub.frame, bounds), bounds.size, 0.8)) return YES;
    }
    return NO;
}

static UIViewController * _Nullable MPFullBoundsChild(__unsafe_unretained UIViewController *container) {
    NSArray<UIViewController *> *children = container.childViewControllers;
    if (children.count == 0 || !container.isViewLoaded) return nil;
    CGSize size = container.view.bounds.size;
    if (size.width <= 0 || size.height <= 0) return nil;
    UIViewController *bestChild = nil;
    UIView *bestView = nil;
    for (UIViewController *child in children) {
        if (MPIsOverlayOrAlert(child) || !child.isViewLoaded) continue;
        UIView *cv = child.view;
        if (!cv || !cv.window || !MPIsViewVisible(cv, container.view)) continue;
        if (MPCoversSize(MPClippedRect(cv, container.view), size, 0.8) &&
            (!bestView || MPIsViewInFront(cv, bestView))) {
            bestChild = child; bestView = cv;
        }
    }
    return bestChild;
}

static BOOL MPIsWrapperControllerName(__unsafe_unretained NSString *shortName) {
    if (MPContainsCSV(shortName, kWrapperControllersCSV)) return YES;
    const char *u = shortName.UTF8String;
    return u != NULL && (strncmp(u, "RNSScreen", 9) == 0 ||
                         strncmp(u, "Microsoft_Maui_", 15) == 0 ||
                         strncmp(u, "Xamarin_Forms_", 14) == 0);
}

static BOOL MPIsWrapperControllerClass(__unsafe_unretained MPAutoScreenTracker *t, Class cls) {
    if (!cls) return NO;
    [t->_lock lock];
    NSNumber *cached = [t->_wrapperControllerClassCache objectForKey:cls];
    [t->_lock unlock];
    if (cached != nil) return cached.boolValue;

    BOOL matched = NO;
    Class rootStop = [UIViewController class];
    Class nsObjectClass = [NSObject class];
    for (Class cur = cls; cur && cur != rootStop && cur != nsObjectClass; cur = class_getSuperclass(cur)) {
        NSString *shortName = MPShortClassName([MPStateMachine_PRIVATE mp_className:cur reflected:NO]);
        if (MPIsWrapperControllerName(shortName)) {
            matched = YES;
            break;
        }
        NSString *objcShort = MPShortClassName(NSStringFromClass(cur));
        if (MPIsWrapperControllerName(objcShort)) {
            matched = YES;
            break;
        }
    }

    [t->_lock lock];
    [t->_wrapperControllerClassCache setObject:@(matched) forKey:cls];
    [t->_lock unlock];
    return matched;
}

static BOOL MPIsWrapperViewClass(__unsafe_unretained MPAutoScreenTracker *t, Class cls) {
    if (!cls) return NO;
    [t->_lock lock];
    NSNumber *cached = [t->_wrapperViewClassCache objectForKey:cls];
    [t->_lock unlock];
    if (cached != nil) return cached.boolValue;

    BOOL matched = NO;
    Class rootStop = [UIView class];
    Class nsObjectClass = [NSObject class];
    for (Class cur = cls; cur && cur != rootStop && cur != nsObjectClass; cur = class_getSuperclass(cur)) {
        NSString *viewShort = MPShortClassName([MPStateMachine_PRIVATE mp_className:cur reflected:NO]);
        if (MPContainsCSV(viewShort, kWrapperViewsCSV)) {
            matched = YES;
            break;
        }
        NSString *objcShort = MPShortClassName(NSStringFromClass(cur));
        if (MPContainsCSV(objcShort, kWrapperViewsCSV)) {
            matched = YES;
            break;
        }
    }

    [t->_lock lock];
    [t->_wrapperViewClassCache setObject:@(matched) forKey:cls];
    [t->_lock unlock];
    return matched;
}

// 0: trackable, 1: opt-out, 2: overlay/alert, 3: wrapper, 4: container,
// 5: system bundle, 6: erased hosting / private '_', 7: bare UIKit, 8: explicit system skip
static NSInteger MPClassifyController(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *vc) {
    if (MPHasNoTrack(t, vc)) return 1;
    if (MPIsOverlayOrAlert(vc)) return 2;
    Class cls = [vc class];
    NSString *described = [MPStateMachine_PRIVATE mp_className:cls reflected:NO];
    NSString *shortName = MPShortClassName(described);
    if (MPContainsCSV(shortName, kExplicitSystemCSV)) return 8;
    if (MPIsWrapperControllerClass(t, cls)) return 3;
    if (vc.isViewLoaded && vc.view && MPIsWrapperViewClass(t, [vc.view class])) return 3;
    if (MPIsStandardContainer(vc)) return 4;
    NSString *reflected = [MPStateMachine_PRIVATE mp_className:cls reflected:YES];
    if (MPHasHostingName(reflected) || MPHasHostingName(described)) {
        return MPExtractHostingRoot(described) == nil ? 6 : 0;
    }
    if (MPContainsCSV(shortName, kBareUIKitCSV)) return 7;
    const char *bundlePath = [NSBundle bundleForClass:cls].bundlePath.UTF8String;
    if (bundlePath && (strstr(bundlePath, "/System/Library/") != NULL || strncmp(bundlePath, "/Library/", 9) == 0)) return 5;
    const char *shortU = shortName.UTF8String;
    if (shortU && shortU[0] == '_') return 6;
    return 0;
}

static BOOL MPIsSmallEmbeddedChild(__unsafe_unretained UIViewController *vc) {
    UIViewController *parent = vc.parentViewController;
    if (!parent || MPIsStandardContainer(parent)) return NO;
    if (!vc.isViewLoaded || !vc.view.window) return YES;
    CGSize ref = (parent.isViewLoaded && parent.view.bounds.size.width > 0 && parent.view.bounds.size.height > 0)
        ? parent.view.bounds.size : vc.view.window.bounds.size;
    if (ref.width <= 0 || ref.height <= 0) return NO;
    CGSize size = vc.view.bounds.size;
    return size.width < ref.width * 0.8 || size.height < ref.height * 0.8;
}

static BOOL MPIsFallbackEligible(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *child, BOOL followPresented, NSInteger depth) {
    if (depth >= 32) return NO;
    if (followPresented) {
        UIViewController *presented = child.presentedViewController;
        if (presented && !presented.isBeingDismissed &&
            (MPHasNoTrack(t, presented) || MPIsOpaqueFullScreen(presented))) return NO;
    }
    NSInteger kind = MPClassifyController(t, child);
    if (kind >= 1 && kind <= 4) return NO;
    UIViewController *grand = MPFullBoundsChild(child);
    return grand ? MPIsFallbackEligible(t, grand, followPresented, depth + 1) : (kind >= 5);
}

static BOOL MPShouldSkip(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *vc) {
    if (MPClassifyController(t, vc) != 0 || MPIsSmallEmbeddedChild(vc)) return YES;
    UIViewController *fullChild = MPFullBoundsChild(vc);
    return fullChild && !MPIsFallbackEligible(t, fullChild, NO, 0);
}

static UIViewController * _Nullable MPFallbackParentHost(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *child) {
    if (!MPIsFallbackEligible(t, child, YES, 0)) return nil;
    UIViewController *cur = child.parentViewController;
    for (NSInteger depth = 0; cur && depth < 32; cur = cur.parentViewController, depth++) {
        if (MPIsStandardContainer(cur) || MPHasNoTrack(t, cur)) return nil;
        if (!MPShouldSkip(t, cur)) return cur;
    }
    return nil;
}

static UIViewController * _Nullable MPFullBoundsFallbackParentHost(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *child) {
    if (!MPIsFallbackEligible(t, child, YES, 0)) return nil;
    UIViewController *cur = child;
    for (NSInteger depth = 0; depth < 32; depth++) {
        UIViewController *parent = cur.parentViewController;
        if (!parent) break;
        if (MPIsStandardContainer(parent) || MPHasNoTrack(t, parent)) return nil;
        if (MPFullBoundsChild(parent) != cur) return nil;
        if (!MPShouldSkip(t, parent)) return parent;
        cur = parent;
    }
    return nil;
}

static BOOL MPIsNonStandardDescendant(__unsafe_unretained UIViewController *vc, __unsafe_unretained UIViewController *ancestor) {
    __unsafe_unretained UIViewController *cur = vc.parentViewController;
    for (NSInteger depth = 0; cur && depth < 32; cur = cur.parentViewController, depth++) {
        if (MPIsStandardContainer(cur)) return NO;
        if (cur == ancestor) return YES;
    }
    return NO;
}

static BOOL MPIsBeingDismissedInParentChain(__unsafe_unretained UIViewController *vc) {
    UIViewController *cursor = vc;
    for (NSInteger depth = 0; cursor && depth < 32; cursor = cursor.parentViewController, depth++) {
        if (cursor.isBeingDismissed) return YES;
    }
    return NO;
}

static UIViewController *MPTopParentAncestor(__unsafe_unretained UIViewController *vc) {
    UIViewController *cur = vc;
    for (NSInteger depth = 0; depth < 32; depth++) {
        UIViewController *p = cur.parentViewController;
        if (!p) break;
        cur = p;
    }
    return cur;
}

static BOOL MPIsSameOrParentDescendant(__unsafe_unretained UIViewController *vc, __unsafe_unretained UIViewController *ancestor) {
    UIViewController *cur = vc;
    for (NSInteger depth = 0; cur && depth < 32; cur = cur.parentViewController, depth++) {
        if (cur == ancestor) return YES;
    }
    return NO;
}

static BOOL MPIsInRootHierarchy(__unsafe_unretained UIViewController *vc,
                                __unsafe_unretained UIViewController *root) {
    UIViewController *cur = vc;
    for (NSInteger depth = 0; cur && depth < 32; depth++) {
        if (MPIsSameOrParentDescendant(cur, root)) return YES;
        UIViewController *top = MPTopParentAncestor(cur);
        if (top.isBeingDismissed) return NO;
        UIViewController *presenter = top.presentingViewController;
        if (!presenter || presenter == top || presenter == cur) break;
        cur = presenter;
    }
    return NO;
}

static BOOL MPIsClaimStillPresented(__unsafe_unretained UIViewController *vc) {
    UIViewController *top = MPTopParentAncestor(vc);
    if (top.isBeingDismissed) return NO;
    if (vc.viewIfLoaded.window != nil) return YES;
    return top.presentedViewController != nil || top.presentingViewController != nil;
}

static BOOL MPIsControllerPresentedAbove(__unsafe_unretained UIViewController *candidate, __unsafe_unretained UIViewController *leaf) {
    if (candidate == leaf) return NO;
    UIViewController *candidateTop = MPTopParentAncestor(candidate);
    UIViewController *leafTop = MPTopParentAncestor(leaf);
    if (candidateTop == leafTop || candidateTop.isBeingDismissed) return NO;

    UIViewController *anchor = leaf;
    for (NSInteger anchorDepth = 0; anchor && anchorDepth < 32; anchorDepth++) {
        UIViewController *presented = anchor.presentedViewController;
        for (NSInteger presentedDepth = 0; presented && presentedDepth < 32; presentedDepth++) {
            if (presented.isBeingDismissed) break;
            if (presented == candidateTop) return YES;
            presented = presented.presentedViewController;
        }
        if (anchor == leafTop) break;
        anchor = anchor.parentViewController;
    }

    UIViewController *cur = candidateTop;
    for (NSInteger depth = 0; depth < 32 && !cur.isBeingDismissed; depth++) {
        UIViewController *presenter = cur.presentingViewController;
        if (!presenter) break;
        if (MPIsSameOrParentDescendant(leaf, presenter)) return YES;
        UIViewController *presenterTop = MPTopParentAncestor(presenter);
        if (presenterTop == cur) break;
        cur = presenterTop;
    }
    return NO;
}

static BOOL MPIsControllerVisiblyPresentedAbove(__unsafe_unretained UIViewController *candidate, __unsafe_unretained UIViewController *leaf) {
    if (candidate == leaf || !MPIsControllerVisible(candidate)) return NO;
    UIView *candidateView = candidate.view;
    UIWindow *window = candidateView.window;
    if (!candidateView || !window) return NO;
    CGRect visibleRect = MPClippedRect(candidateView, window);
    if (CGRectIsNull(visibleRect) || CGRectIsEmpty(visibleRect)) return NO;
    return MPIsControllerPresentedAbove(candidate, leaf);
}

// The page a modal's route covers. It has already reported a route of its own.
static UIViewController * _Nullable MPCoveredHost(__unsafe_unretained UIViewController * _Nullable below,
                                                    __unsafe_unretained UIViewController * _Nullable prevCovered,
                                                    __unsafe_unretained UIViewController *host) {
    if (below && MPIsControllerPresentedAbove(host, below)) return below;
    return (prevCovered && prevCovered != host &&
            (below == host || MPIsControllerPresentedAbove(host, prevCovered)))
        ? prevCovered : nil;
}

static BOOL MPIsBlockingPresentation(__unsafe_unretained MPAutoScreenTracker *t,
                                     __unsafe_unretained UIViewController * _Nullable presented) {
    return presented != nil && !presented.isBeingDismissed &&
           (!MPIsOverlayOrAlert(presented) || MPIsOpaqueFullScreen(presented) || MPHasNoTrack(t, presented));
}

static BOOL MPIsAnyModalPresentedAbove(__unsafe_unretained MPAutoScreenTracker *t,
                                       __unsafe_unretained UIViewController *vc) {
    UIViewController *anchor = vc;
    for (NSInteger depth = 0; anchor && depth < 32; anchor = anchor.parentViewController, depth++) {
        if (MPIsBlockingPresentation(t, anchor.presentedViewController)) {
            return YES;
        }
    }
    return NO;
}

static BOOL MPChildCoversContainer(__unsafe_unretained UIViewController *child,
                                   __unsafe_unretained UIViewController *container) {
    if (!child.isViewLoaded || !container.isViewLoaded) return NO;
    UIView *cv = child.view;
    UIView *pv = container.view;
    if (!cv || !pv || !cv.window || !MPIsViewVisible(cv, pv)) return NO;
    CGSize size = pv.bounds.size;
    if (size.width <= 0 || size.height <= 0) return NO;
    return MPCoversSize(MPClippedRect(cv, pv), size, 0.8);
}

static BOOL MPPresentedCoversContainer(__unsafe_unretained UIViewController *presented,
                                       __unsafe_unretained UIViewController *container) {
    if (!presented || presented.isBeingDismissed || !presented.isViewLoaded || !container.isViewLoaded) return NO;
    UIView *pv = presented.view;
    UIView *cv = container.view;
    UIWindow *w = pv.window;
    if (!pv || !cv || !w || cv.window != w || w.isHidden ||
        !MPIsViewVisible(pv, w) || !MPIsViewVisible(cv, w) ||
        !MPIsViewInFront(pv, cv)) return NO;
    CGRect pvWin = MPClippedRect(pv, w);
    CGRect cvWin = MPClippedRect(cv, w);
    if (CGRectIsNull(pvWin) || CGRectIsEmpty(pvWin) ||
        CGRectIsNull(cvWin) || CGRectIsEmpty(cvWin)) return NO;
    CGRect initialCover = CGRectIntersection(pvWin, cvWin);
    if (!MPCoversSize(initialCover, cvWin.size, 0.8)) return NO;
    NSArray<UIViewController *> *panes = nil;
    if ([container isKindOfClass:[UISplitViewController class]]) {
        panes = ((UISplitViewController *)container).viewControllers;
    }
#if !TARGET_OS_TV
    if (!panes && [container isKindOfClass:[UIPageViewController class]]) {
        panes = ((UIPageViewController *)container).viewControllers;
    }
#endif
    if (panes.count == 0) return YES;

    // Requires a single unobscured rectangle covering at least 80% of the container in both dimensions.
    enum { kMaxVisibleRects = 64 };
    CGRect visibleRects[kMaxVisibleRects];
    NSUInteger visibleCount = 1;
    visibleRects[0] = initialCover;

    for (UIViewController *pane in panes) {
        if (pane == container || !MPIsControllerVisible(pane)) continue;
        UIView *paneView = pane.view;
        if (!paneView || paneView.window != w || MPIsViewInFront(pv, paneView)) continue;
        CGRect paneWin = MPClippedRect(paneView, w);
        if (CGRectIsNull(paneWin) || CGRectIsEmpty(paneWin)) continue;

        CGRect nextRects[kMaxVisibleRects];
        NSUInteger nextCount = 0;
        for (NSUInteger i = 0; i < visibleCount; i++) {
            CGRect r = visibleRects[i];
            CGRect ov = CGRectIntersection(r, paneWin);
            if (CGRectIsNull(ov) || CGRectIsEmpty(ov)) {
                if (nextCount < kMaxVisibleRects) {
                    nextRects[nextCount++] = r;
                }
                continue;
            }
            CGRect candidates[4] = {
                CGRectMake(CGRectGetMinX(r), CGRectGetMinY(r), CGRectGetMinX(ov) - CGRectGetMinX(r), CGRectGetHeight(r)),
                CGRectMake(CGRectGetMaxX(ov), CGRectGetMinY(r), CGRectGetMaxX(r) - CGRectGetMaxX(ov), CGRectGetHeight(r)),
                CGRectMake(CGRectGetMinX(r), CGRectGetMinY(r), CGRectGetWidth(r), CGRectGetMinY(ov) - CGRectGetMinY(r)),
                CGRectMake(CGRectGetMinX(r), CGRectGetMaxY(ov), CGRectGetWidth(r), CGRectGetMaxY(r) - CGRectGetMaxY(ov)),
            };
            for (NSUInteger c = 0; c < 4; c++) {
                CGRect sub = candidates[c];
                if (sub.size.width <= 0 || sub.size.height <= 0 ||
                    !MPCoversSize(sub, cvWin.size, 0.8)) continue;
                BOOL dominated = NO;
                for (NSUInteger j = 0; j < nextCount; j++) {
                    if (CGRectContainsRect(nextRects[j], sub)) {
                        dominated = YES;
                        break;
                    }
                }
                if (!dominated && nextCount < kMaxVisibleRects) {
                    nextRects[nextCount++] = sub;
                }
            }
        }
        if (nextCount == 0) return NO;
        for (NSUInteger k = 0; k < nextCount; k++) {
            visibleRects[k] = nextRects[k];
        }
        visibleCount = nextCount;
    }
    return visibleCount > 0;
}

static UIViewController * _Nullable MPCoveringBlockingPresentationInChain(
    __unsafe_unretained MPAutoScreenTracker *t,
    __unsafe_unretained UIViewController * _Nullable startPresented,
    __unsafe_unretained UIViewController *container) {
    UIViewController *cur = startPresented;
    for (NSInteger pDepth = 0; cur && !cur.isBeingDismissed && pDepth < 32; pDepth++) {
        if (MPIsBlockingPresentation(t, cur) && MPPresentedCoversContainer(cur, container)) {
            return cur;
        }
        cur = cur.presentedViewController;
    }
    return nil;
}

static BOOL MPIsSplitOrPageContainer(__unsafe_unretained UIViewController *vc) {
#if !TARGET_OS_TV
    if ([vc isKindOfClass:[UIPageViewController class]]) return YES;
#endif
    return [vc isKindOfClass:[UISplitViewController class]];
}

static UIViewController * _Nullable MPCoveringBlockingPresentationOnDescendantPath(
    __unsafe_unretained MPAutoScreenTracker *t,
    __unsafe_unretained UIViewController *vc,
    __unsafe_unretained UIViewController *container,
    NSInteger depth) {
    if (!vc || depth >= 32) return nil;
    UIViewController *covering = MPCoveringBlockingPresentationInChain(
        t, vc.presentedViewController, container);
    if (covering) return covering;
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *child = ((UINavigationController *)vc).topViewController;
        if (child && child != vc) {
            return MPCoveringBlockingPresentationOnDescendantPath(t, child, container, depth + 1);
        }
        return nil;
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)vc).selectedViewController;
        if (selected && selected != vc) {
            return MPCoveringBlockingPresentationOnDescendantPath(t, selected, container, depth + 1);
        }
        return nil;
    }
    if ([vc isKindOfClass:[UISplitViewController class]]) {
        NSArray<UIViewController *> *vcs = ((UISplitViewController *)vc).viewControllers;
        for (NSUInteger i = vcs.count; i > 0; ) {
            UIViewController *child = vcs[--i];
            if (child == vc) continue;
            covering = MPCoveringBlockingPresentationOnDescendantPath(t, child, container, depth + 1);
            if (covering) return covering;
        }
        return nil;
    }
#if !TARGET_OS_TV
    if ([vc isKindOfClass:[UIPageViewController class]]) {
        NSArray<UIViewController *> *pages = ((UIPageViewController *)vc).viewControllers;
        for (UIViewController *page in pages) {
            if (page == vc) continue;
            covering = MPCoveringBlockingPresentationOnDescendantPath(t, page, container, depth + 1);
            if (covering) return covering;
        }
        return nil;
    }
#endif
    for (UIViewController *child in vc.childViewControllers) {
        if (child == vc) continue;
        covering = MPCoveringBlockingPresentationOnDescendantPath(t, child, container, depth + 1);
        if (covering) return covering;
    }
    return nil;
}

static BOOL MPControllerOrFullChildHasNoTrack(__unsafe_unretained MPAutoScreenTracker *t,
                                              __unsafe_unretained UIViewController *vc) {
    if (MPHasNoTrack(t, vc)) return YES;
    int childDepth = 0;
    for (UIViewController *child = MPFullBoundsChild(vc); child && childDepth < 32; child = MPFullBoundsChild(child), childDepth++) {
        if (MPHasNoTrack(t, child)) return YES;
    }
    return NO;
}

static UIViewController * _Nullable MPFirstNoTrackPresentedInChain(__unsafe_unretained MPAutoScreenTracker *t,
                                                                   __unsafe_unretained UIViewController * _Nullable vc) {
    UIViewController *anchor = vc;
    for (NSInteger anchorDepth = 0; anchor && anchorDepth < 32; anchor = anchor.parentViewController, anchorDepth++) {
        UIViewController *presented = anchor.presentedViewController;
        for (NSInteger depth = 0; presented && depth < 32; depth++) {
            if (!presented.isBeingDismissed && MPControllerOrFullChildHasNoTrack(t, presented)) {
                return presented;
            }
            presented = presented.presentedViewController;
        }
    }
    return nil;
}

static BOOL MPHasNoTrackOnVisiblePath(
    __unsafe_unretained MPAutoScreenTracker *t,
    __unsafe_unretained UIViewController *vc,
    NSInteger depth,
    __unsafe_unretained UIViewController * _Nullable * _Nullable outBlockingPresented) {
    if (depth >= 32) return YES;
    if (depth > 0) {
        UIViewController *presented = vc.presentedViewController;
        if (MPIsBlockingPresentation(t, presented)) {
            if (outBlockingPresented) *outBlockingPresented = presented;
            return YES;
        }
        for (NSInteger pDepth = 0; presented && pDepth < 32; pDepth++) {
            if (presented.isBeingDismissed) break;
            if (MPControllerOrFullChildHasNoTrack(t, presented)) {
                if (outBlockingPresented) *outBlockingPresented = presented;
                return YES;
            }
            presented = presented.presentedViewController;
        }
    }
    if (MPHasNoTrack(t, vc)) return YES;
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *child = ((UINavigationController *)vc).topViewController;
        if (child && child != vc) {
            return MPHasNoTrackOnVisiblePath(t, child, depth + 1, outBlockingPresented);
        }
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)vc).selectedViewController;
        if (selected && selected != vc) {
            return MPHasNoTrackOnVisiblePath(t, selected, depth + 1, outBlockingPresented);
        }
    }
    if ([vc isKindOfClass:[UISplitViewController class]]) {
        UISplitViewController *split = (UISplitViewController *)vc;
        NSArray<UIViewController *> *vcs = split.viewControllers;
        BOOL sawVisible = NO;
        BOOL allVisibleOptedOut = YES;
        for (NSUInteger i = vcs.count; i > 0; ) {
            UIViewController *child = vcs[--i];
            if (child == vc) continue;
            UIViewController *covering = MPCoveringBlockingPresentationOnDescendantPath(
                t, child, split, depth + 1);
            if (covering) {
                if (outBlockingPresented) *outBlockingPresented = covering;
                return YES;
            }
            if (!MPIsControllerVisible(child)) continue;
            sawVisible = YES;
            __unsafe_unretained UIViewController *blockingPresented = nil;
            BOOL childOptedOut = MPHasNoTrackOnVisiblePath(t, child, depth + 1, &blockingPresented);
            if (childOptedOut && MPChildCoversContainer(child, split)) {
                if (blockingPresented && outBlockingPresented) *outBlockingPresented = blockingPresented;
                return YES;
            }
            if (!childOptedOut) {
                allVisibleOptedOut = NO;
            }
        }
        return sawVisible && allVisibleOptedOut;
    }
#if !TARGET_OS_TV
    if ([vc isKindOfClass:[UIPageViewController class]]) {
        UIPageViewController *pageVC = (UIPageViewController *)vc;
        NSArray<UIViewController *> *pages = pageVC.viewControllers;
        BOOL sawVisible = NO;
        BOOL allVisibleOptedOut = YES;
        for (UIViewController *page in pages) {
            if (page == vc) continue;
            UIViewController *covering = MPCoveringBlockingPresentationOnDescendantPath(
                t, page, pageVC, depth + 1);
            if (covering) {
                if (outBlockingPresented) *outBlockingPresented = covering;
                return YES;
            }
            if (!MPIsControllerVisible(page)) continue;
            sawVisible = YES;
            __unsafe_unretained UIViewController *blockingPresented = nil;
            BOOL pageOptedOut = MPHasNoTrackOnVisiblePath(t, page, depth + 1, &blockingPresented);
            if (pageOptedOut && MPChildCoversContainer(page, pageVC)) {
                if (blockingPresented && outBlockingPresented) *outBlockingPresented = blockingPresented;
                return YES;
            }
            if (!pageOptedOut) {
                allVisibleOptedOut = NO;
            }
        }
        return sawVisible && allVisibleOptedOut;
    }
#endif
    UIViewController *fullChild = MPFullBoundsChild(vc);
    if (fullChild && fullChild != vc) {
        return MPHasNoTrackOnVisiblePath(t, fullChild, depth + 1, outBlockingPresented);
    }
    return NO;
}

static BOOL MPIsActiveExposed(__unsafe_unretained UIViewController *active, __unsafe_unretained UIViewController *skipped) {
    if (!MPIsControllerVisible(active)) return NO;
    UIView *av = active.view;
    UIWindow *w = av.window;
    if (!av || !w) return NO;
    CGFloat wArea = w.bounds.size.width * w.bounds.size.height;
    CGRect af = [av convertRect:av.bounds toView:w];
    CGFloat aArea = af.size.width * af.size.height;
    CGRect vis = MPClippedRect(av, w);
    if (wArea <= 0 || aArea <= 0 || CGRectIsNull(vis) || CGRectIsEmpty(vis)) return NO;

    CGFloat overlapArea = 0;
    if (skipped.isViewLoaded) {
        UIView *sv = skipped.view;
        if (sv && sv.window == w && MPIsViewVisible(sv, w) && MPIsViewInFront(sv, av)) {
            CGRect ov = CGRectIntersection(vis, MPClippedRect(sv, w));
            if (!CGRectIsNull(ov) && !CGRectIsEmpty(ov)) overlapArea = ov.size.width * ov.size.height;
        }
    }
    CGFloat uncovered = MAX((CGFloat)0.0, vis.size.width * vis.size.height - overlapArea);
    return uncovered >= wArea * 0.15 && uncovered >= aArea * 0.25;
}

static UIViewController * _Nullable MPResolveLeaf(__unsafe_unretained MPAutoScreenTracker *t,
                                                  __unsafe_unretained UIViewController *root,
                                                  BOOL followPresented,
                                                  NSInteger depth,
                                                  BOOL initialNavigationRootOnly);

static BOOL MPShouldClearActive(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIViewController *vc, __unsafe_unretained UIViewController * _Nullable active) {
    if (MPIsSmallEmbeddedChild(vc) || !vc.isViewLoaded) return NO;
    UIWindow *w = vc.view.window;
    if (!w || w.isHidden || !MPIsResolvedPrimaryWindow(w)) return NO;
    if (active && (MPIsActiveExposed(active, vc) ||
                   (MPIsNonStandardDescendant(vc, active) && MPIsFallbackEligible(t, vc, YES, 0)))) return NO;
    UIViewController *top = MPTopParentAncestor(vc);
    UIViewController *anc = vc.parentViewController;
    for (NSInteger ancDepth = 0; anc && ancDepth < 32; anc = anc.parentViewController, ancDepth++) {
        NSInteger ancKind = MPClassifyController(t, anc);
        if (ancKind == 2 || ancKind == 8) return NO;
    }
    if (!(active && MPTopParentAncestor(active) == top)) {
        if (!MPIsInPrimaryAndCovers(vc) ||
            (top.presentingViewController != nil && !MPIsOpaqueFullScreen(top))) return NO;
    }
    NSInteger kind = MPClassifyController(t, vc);
    if (kind == 1 || kind == 3) return YES;
    if (kind == 2 || kind == 4) return NO;
    if (MPFullBoundsChild(vc) != nil && (kind != 5 || MPResolveLeaf(t, vc, NO, 0, NO) != nil)) return NO;
    return kind == 5 || kind == 6 || kind == 7;
}

static UIViewController * _Nullable MPResolveLeaf(__unsafe_unretained MPAutoScreenTracker *t,
                                                  __unsafe_unretained UIViewController *root,
                                                  BOOL followPresented,
                                                  NSInteger depth,
                                                  BOOL initialNavigationRootOnly) {
    if (depth >= 32) return nil;
    if (followPresented) {
        UIViewController *presented = root.presentedViewController;
        if (presented && !presented.isBeingDismissed) {
            UIViewController *leaf = MPResolveLeaf(t, presented, YES, depth + 1, initialNavigationRootOnly);
            if (leaf) return leaf;
            if (MPHasNoTrack(t, presented) || MPIsOpaqueFullScreen(presented)) return nil;
            return MPResolveLeaf(t, root, NO, depth + 1, initialNavigationRootOnly);
        }
    }
    NSInteger kind = MPClassifyController(t, root);
    if (kind == 1 || kind == 2 || kind == 3 || kind == 8) return nil;
    if ([root isKindOfClass:[UINavigationController class]]) {
        UINavigationController *nav = (UINavigationController *)root;
        UIViewController *child = nav.topViewController;
        if (child && child != root) {
            if (initialNavigationRootOnly && nav.viewControllers.count > 1) return nil;
            return MPResolveLeaf(t, child, followPresented, depth + 1, initialNavigationRootOnly);
        }
    }
    if ([root isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)root).selectedViewController;
        if (selected && selected != root) return MPResolveLeaf(t, selected, followPresented, depth + 1, initialNavigationRootOnly);
    }
    if ([root isKindOfClass:[UISplitViewController class]]) {
        UISplitViewController *split = (UISplitViewController *)root;
        NSArray<UIViewController *> *vcs = split.viewControllers;
        if (vcs.count > 1 && !split.isCollapsed) return nil;
        for (NSUInteger i = vcs.count; i > 0; ) {
            UIViewController *child = vcs[--i];
            if (child != root && MPIsControllerVisible(child) && !MPHasNoTrack(t, child)) {
                UIViewController *leaf = MPResolveLeaf(t, child, followPresented, depth + 1, initialNavigationRootOnly);
                if (leaf) return leaf;
            }
        }
        return nil;
    }
#if !TARGET_OS_TV
    if ([root isKindOfClass:[UIPageViewController class]]) {
        NSArray<UIViewController *> *pages = ((UIPageViewController *)root).viewControllers;
        UIViewController *first = (pages.count == 1) ? pages.firstObject : nil;
        return (first && first != root) ? MPResolveLeaf(t, first, followPresented, depth + 1, initialNavigationRootOnly) : nil;
    }
#endif
    UIViewController *fullChild = MPFullBoundsChild(root);
    if (fullChild) {
        UIViewController *leaf = MPResolveLeaf(t, fullChild, followPresented, depth + 1, initialNavigationRootOnly);
        if (leaf) return leaf;
        if (!MPIsFallbackEligible(t, fullChild, followPresented, 0)) return nil;
    }
    return (MPIsControllerVisible(root) && !MPShouldSkip(t, root)) ? root : nil;
}

static UIViewController * _Nullable MPResolveUnderlyingPresentedLeaf(
    __unsafe_unretained MPAutoScreenTracker *t,
    __unsafe_unretained UIViewController *controller,
    __unsafe_unretained UIViewController * _Nullable previousActiveController,
    __unsafe_unretained NSArray<MPAutoScreenClaimRecord *> *existingPresentedClaims
) {
    NSInteger count = (NSInteger)existingPresentedClaims.count;
    for (NSInteger i = count - 1; i >= 0; i--) {
        MPAutoScreenClaimRecord *rec = existingPresentedClaims[(NSUInteger)i];
        if (rec->_controller == controller) {
            UIViewController *leaf = rec->_suppressionController;
            if (leaf && MPIsControllerPresentedAbove(controller, leaf)) return leaf;
            break;
        }
    }
    if (previousActiveController) {
        if (!MPShouldSkip(t, previousActiveController) &&
            MPIsControllerPresentedAbove(controller, previousActiveController)) {
            return previousActiveController;
        }
        for (NSInteger i = count - 1; i >= 0; i--) {
            MPAutoScreenClaimRecord *rec = existingPresentedClaims[(NSUInteger)i];
            if (rec->_controller == previousActiveController) {
                UIViewController *leaf = rec->_suppressionController;
                if (leaf && MPIsControllerPresentedAbove(controller, leaf)) return leaf;
                break;
            }
        }
    }
    for (NSInteger i = count - 1; i >= 0; i--) {
        MPAutoScreenClaimRecord *rec = existingPresentedClaims[(NSUInteger)i];
        UIViewController *claimOwner = rec->_controller;
        if (claimOwner && MPIsControllerPresentedAbove(controller, claimOwner)) {
            if (!MPShouldSkip(t, claimOwner)) return claimOwner;
            UIViewController *leaf = rec->_suppressionController;
            if (leaf && MPIsControllerPresentedAbove(controller, leaf)) return leaf;
        }
    }
    UIViewController *cur = MPTopParentAncestor(controller);
    for (NSInteger depth = 0; depth < 32; depth++) {
        UIViewController *presenter = cur.presentingViewController;
        if (!presenter) break;
        UIViewController *leaf = MPResolveLeaf(t, presenter, NO, 0, NO);
        if (leaf && !MPShouldSkip(t, leaf) && MPIsControllerPresentedAbove(controller, leaf)) return leaf;
        UIViewController *presenterTop = MPTopParentAncestor(presenter);
        if (presenterTop == cur) break;
        cur = presenterTop;
    }
    UIViewController *root = controller.viewIfLoaded.window.rootViewController;
    if (root) {
        UIViewController *leaf = MPResolveLeaf(t, root, NO, 0, NO);
        if (leaf && !MPShouldSkip(t, leaf) && MPIsControllerPresentedAbove(controller, leaf)) return leaf;
    }
    return nil;
}

// MARK: - State, Locking & Swizzling Helpers

typedef struct {
    uint64_t token;
    uint8_t flags;
} MPClaimTokenFlag;

static uint8_t MPFindTokenFlags(const MPClaimTokenFlag * _Nullable list, NSUInteger count, uint64_t token) {
    for (NSUInteger i = 0; i < count; i++) {
        if (list[i].token == token) return list[i].flags;
    }
    return 0;
}

static MPAutoScreenClaimRecord *MPNewClaimRecord(
    __unsafe_unretained UIViewController * _Nullable controller,
    __unsafe_unretained UIViewController * _Nullable suppression,
    __unsafe_unretained NSString * _Nullable name,
    __unsafe_unretained NSString * _Nullable claimId,
    __unsafe_unretained NSDictionary<NSString *, id> * _Nullable attrs,
    uint64_t token,
    BOOL deferred
) {
    MPAutoScreenClaimRecord *r = [[MPAutoScreenClaimRecord alloc] init];
    r->_controller = controller;
    r->_suppressionController = suppression;
    r->_name = name;
    r->_claimId = claimId;
    r->_attributes = attrs;
    r->_claimToken = token;
    r->_hasDeferredSuppressionTarget = deferred;
    return r;
}

static NSArray<MPAutoScreenClaimRecord *> *MPSnapshotPresentedClaimsLocked(
    __unsafe_unretained NSArray<MPAutoScreenClaimRecord *> * _Nullable source
) {
    NSUInteger n = source.count;
    if (n == 0) return @[];
    NSMutableArray<MPAutoScreenClaimRecord *> *copy = [NSMutableArray arrayWithCapacity:n];
    for (NSUInteger i = 0; i < n; i++) {
        MPAutoScreenClaimRecord *rec = source[i];
        [copy addObject:MPNewClaimRecord(
            rec->_controller, rec->_suppressionController, nil, nil, nil, rec->_claimToken, rec->_hasDeferredSuppressionTarget
        )];
    }
    return copy;
}

static BOOL MPClaimMatches(__unsafe_unretained MPAutoScreenClaimRecord *rec,
                           __unsafe_unretained UIViewController *vc,
                           __unsafe_unretained NSString * _Nullable name,
                           __unsafe_unretained NSString * _Nullable claimId) {
    if (rec->_controller != vc) return NO;
    if (claimId != nil) return [rec->_claimId isEqualToString:claimId];
    return name == nil || [rec->_name isEqualToString:name];
}

static BOOL MPActiveMatches(__unsafe_unretained MPAutoScreenSceneState *st,
                            __unsafe_unretained UIViewController *vc,
                            __unsafe_unretained NSString * _Nullable name,
                            __unsafe_unretained NSString * _Nullable claimId) {
    MPAutoScreenClaimRecord *c = st->_committedClaim;
    UIViewController *owner = c ? c->_controller : nil;
    if (owner ? (owner != vc) : (st->_activeController != vc)) return NO;
    if (claimId != nil) return c != nil && [c->_claimId isEqualToString:claimId];
    return name == nil || [st->_activeScreenName isEqualToString:name] || (c != nil && [c->_name isEqualToString:name]);
}

static BOOL MPStateMatchesMode(__unsafe_unretained MPAutoScreenSceneState *st,
                               int mode, uint64_t token,
                               __unsafe_unretained UIViewController * _Nullable vc,
                               __unsafe_unretained NSString * _Nullable name,
                               __unsafe_unretained NSString * _Nullable claimId) {
    if (mode == 0) {
        if ((st->_activeClaim && st->_activeClaim->_claimToken == token) || st->_emissionId == token) return YES;
        for (NSUInteger i = 0, n = st->_presentedClaims.count; i < n; i++) {
            if (st->_presentedClaims[i]->_claimToken == token) return YES;
        }
        for (NSUInteger i = 0, n = st->_suspendedClaims.count; i < n; i++) {
            if (st->_suspendedClaims[i]->_claimToken == token) return YES;
        }
        return NO;
    }
    if (mode == 1) return st->_activeClaim != nil && MPClaimMatches(st->_activeClaim, vc, name, claimId);
    if (mode == 2) {
        for (NSUInteger i = 0, n = st->_presentedClaims.count; i < n; i++) {
            if (MPClaimMatches(st->_presentedClaims[i], vc, name, claimId)) return YES;
        }
        return NO;
    }
    return MPActiveMatches(st, vc, name, claimId);
}

static MPAutoScreenSceneState * _Nullable MPFindMatchingStateLocked(
    __unsafe_unretained MPAutoScreenTracker *t,
    __unsafe_unretained MPAutoScreenSceneState * _Nullable explicitState,
    int mode, uint64_t token,
    __unsafe_unretained UIViewController * _Nullable vc,
    __unsafe_unretained NSString * _Nullable name,
    __unsafe_unretained NSString * _Nullable claimId
) {
    if (explicitState && MPStateMatchesMode(explicitState, mode, token, vc, name, claimId)) return explicitState;
    for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
        if (MPStateMatchesMode(cur, mode, token, vc, name, claimId)) return cur;
    }
    return nil;
}

static void MPStateClear(__unsafe_unretained MPAutoScreenSceneState *s, BOOL clearClaim) {
    s->_activeController = nil;
    s->_activeScreenName = nil;
    s->_emissionId = 0;
    s->_committedClaim = nil;
    s->_suppressedReturnOrder = 0;
    s->_deferredPeerInvalidationOrder = 0;
    s->_suppressedReturnRoot = nil;
    if (clearClaim) s->_activeClaim = nil;
}

static void MPClearDismissedRouteLocked(__unsafe_unretained MPAutoScreenSceneState *s) {
    s->_dismissedRoute = nil;
    s->_dismissedPresenter = nil;
}

static UIViewController * _Nullable MPActiveContainerSelection(__unsafe_unretained UIViewController *vc) {
    if ([vc isKindOfClass:[UINavigationController class]]) {
        UIViewController *child = ((UINavigationController *)vc).topViewController;
        return (child && child != vc) ? child : nil;
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)vc).selectedViewController;
        return (selected && selected != vc) ? selected : nil;
    }
    return nil;
}

static UIViewController * _Nullable MPActiveVisibleChild(__unsafe_unretained UIViewController *vc) {
    UIViewController *selected = MPActiveContainerSelection(vc);
    return selected ?: MPFullBoundsChild(vc);
}

static BOOL MPActiveChainContains(__unsafe_unretained UIViewController *root,
                                  __unsafe_unretained UIViewController *target) {
    UIViewController *cur = root;
    for (NSInteger depth = 0; cur && depth < 32; depth++) {
        if (cur == target) return YES;
        UIViewController *child = MPActiveVisibleChild(cur);
        if (!child || child == cur) break;
        cur = child;
    }
    return NO;
}

static UIViewController * _Nullable MPRemappedDismissedPresenter(__unsafe_unretained UIViewController * _Nullable presenter) {
    UIViewController *cur = presenter;
    for (NSInteger depth = 0; cur && depth < 32; depth++) {
        UIViewController *child = MPActiveContainerSelection(cur);
        if (!child || child == cur) break;
        cur = child;
    }
    return cur;
}

static BOOL MPDismissedPresenterMatches(__unsafe_unretained MPAutoScreenSceneState *s,
                                        __unsafe_unretained UIViewController * _Nullable host) {
    if (s->_dismissedRoute == nil || host == nil) return NO;
    UIViewController *anchor = s->_dismissedPresenter;
    if (anchor == nil) return NO;
    return host == anchor ||
           MPActiveChainContains(anchor, host) ||
           MPActiveChainContains(host, anchor);
}

static MPAutoScreenSceneState * _Nullable MPFindStateLocked(__unsafe_unretained MPAutoScreenTracker *t, uintptr_t key) {
    for (__unsafe_unretained MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
        if (cur->_key == key) return cur;
    }
    return nil;
}

static void MPStateRecordContainerLocked(__unsafe_unretained MPAutoScreenSceneState *s,
                                         __unsafe_unretained UIWindowScene * _Nullable scene,
                                         __unsafe_unretained UIWindow * _Nullable window) {
    if (scene) s->_scene = scene;
    if (window) s->_window = window;
}

static void MPSaveSuspendedClaimLocked(__unsafe_unretained MPAutoScreenSceneState *s,
                                       __unsafe_unretained MPAutoScreenClaimRecord * _Nullable claim) {
    if (!claim || !claim->_controller || claim->_name.length == 0) return;
    UIViewController *owner = claim->_controller;
    NSInteger replaceIndex = -1;
    for (NSInteger i = (NSInteger)s->_suspendedClaims.count - 1; i >= 0; i--) {
        MPAutoScreenClaimRecord *existing = s->_suspendedClaims[(NSUInteger)i];
        if (!existing->_controller) {
            [s->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
            if (replaceIndex > i) replaceIndex -= 1;
        } else if (existing->_controller == owner) {
            if (replaceIndex < 0) {
                replaceIndex = i;
                if (claim->_claimToken >= existing->_claimToken) {
                    s->_suspendedClaims[(NSUInteger)i] = claim;
                }
            } else {
                [s->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
                replaceIndex -= 1;
            }
        }
    }
    if (replaceIndex < 0) {
        [s->_suspendedClaims addObject:claim];
    }
}

static uint64_t MPMaxInFlightPeerOrderLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                             uintptr_t sceneKey,
                                             uint64_t minOrderExclusive,
                                             uint64_t maxOrderInclusive) {
    uint64_t best = 0;
    NSArray<MPAutoScreenPendingClaim *> *lists[2] = { t->_pendingAutoEmissions, t->_pendingSwiftUIClaims };
    for (int l = 0; l < 2; l++) {
        NSArray<MPAutoScreenPendingClaim *> *entries = lists[l];
        for (NSUInteger i = 0, n = entries.count; i < n; i++) {
            MPAutoScreenPendingClaim *entry = entries[i];
            if (entry->_generation != t->_stateGeneration || entry->_sceneKey == sceneKey) continue;
            if (entry->_activityOrder <= minOrderExclusive) continue;
            if (maxOrderInclusive != 0 && entry->_activityOrder > maxOrderInclusive) continue;
            if (entry->_activityOrder > best) best = entry->_activityOrder;
        }
    }
    return best;
}

static BOOL MPHasNewerPendingClaimLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                         uintptr_t sceneKey,
                                         uint64_t afterOrder) {
    for (NSUInteger i = 0, n = t->_pendingSwiftUIClaims.count; i < n; i++) {
        MPAutoScreenPendingClaim *entry = t->_pendingSwiftUIClaims[i];
        if (entry->_generation == t->_stateGeneration &&
            entry->_sceneKey == sceneKey &&
            entry->_activityOrder > afterOrder) {
            return YES;
        }
    }
    return NO;
}

static void MPNoteSuppressedEvaluationLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                             __unsafe_unretained MPAutoScreenSceneState *s,
                                             __unsafe_unretained UIWindowScene * _Nullable scene,
                                             __unsafe_unretained UIViewController * _Nullable root) {
    uint64_t peerOrder = MPMaxInFlightPeerOrderLocked(t, s->_key, s->_lastActivityOrder, 0);
    if (s->_deferredPeerInvalidationOrder > peerOrder &&
        s->_deferredPeerInvalidationOrder > s->_lastActivityOrder) {
        peerOrder = s->_deferredPeerInvalidationOrder;
    }
    if (peerOrder == 0) return;
    MPStateRecordContainerLocked(s, scene, root.viewIfLoaded.window);
    s->_suppressedReturnOrder = peerOrder;
    s->_suppressedReturnRoot = root;
}

static void MPClearStaleSuppressedReturnsLocked(__unsafe_unretained MPAutoScreenTracker *t) {
    for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
        if (cur->_suppressedReturnOrder == 0) continue;
        uint64_t remaining = MPMaxInFlightPeerOrderLocked(
            t, cur->_key, cur->_lastActivityOrder, cur->_suppressedReturnOrder
        );
        if (cur->_deferredPeerInvalidationOrder > remaining &&
            cur->_deferredPeerInvalidationOrder <= cur->_suppressedReturnOrder) {
            remaining = cur->_deferredPeerInvalidationOrder;
        }
        if (remaining == 0) {
            cur->_suppressedReturnOrder = 0;
            cur->_suppressedReturnRoot = nil;
        } else {
            cur->_suppressedReturnOrder = remaining;
        }
    }
}

static NSDictionary<NSString *, id> * _Nullable MPWrapperAttributesWithoutScreenViewId(
    __unsafe_unretained NSDictionary<NSString *, id> * _Nullable attributes
) {
    if (!attributes || attributes[@"screen_view_id"] == nil) {
        return attributes;
    }
    NSMutableDictionary<NSString *, id> *copy = [attributes mutableCopy];
    [copy removeObjectForKey:@"screen_view_id"];
    return copy.count > 0 ? [copy copy] : nil;
}

static MPAutoScreenDeferredSettle * _Nullable MPInvalidateSceneStateLocked(
    __unsafe_unretained MPAutoScreenSceneState *cur,
    uint64_t activityOrder
) {
    uint64_t suppressedOrder = cur->_suppressedReturnOrder;
    UIViewController *suppressedRoot = cur->_suppressedReturnRoot;
    UIWindowScene *scene = cur->_scene;
    UIWindow *window = cur->_window;
    MPAutoScreenClaimRecord *claim =
        (cur->_activeClaim != nil && cur->_activeClaim->_controller != nil && cur->_activeClaim->_name.length > 0)
            ? cur->_activeClaim
            : cur->_committedClaim;
    if (claim && claim->_controller != nil && claim->_name.length > 0) {
        MPSaveSuspendedClaimLocked(cur, claim);
    }
    MPStateClear(cur, YES);
    MPClearDismissedRouteLocked(cur);
    for (NSInteger i = (NSInteger)cur->_presentedClaims.count - 1; i >= 0; i--) {
        MPAutoScreenClaimRecord *rec = cur->_presentedClaims[(NSUInteger)i];
        if (rec->_controller == nil) {
            [cur->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
        } else if (!rec->_isReleasedSheetSuppression && rec->_name.length > 0) {
            rec->_needsSessionReemit = YES;
        }
    }
    if (cur->_wrapperRoute != nil) {
        if (cur->_wrapperRoute->_hadHostController && cur->_wrapperRoute->_hostController == nil) {
            cur->_wrapperRoute = nil;
        } else {
            if (cur->_wrapperRoute->_hasEmitted) {
                cur->_wrapperRoute->_attributes = MPWrapperAttributesWithoutScreenViewId(cur->_wrapperRoute->_attributes);
            }
            cur->_wrapperRoute->_needsReemit = YES;
            cur->_wrapperRoute->_didRetryOnFailure = NO;
        }
    }
    if (suppressedOrder >= activityOrder && (scene != nil || (cur->_key == 0 && window != nil))) {
        MPAutoScreenDeferredSettle *target = [[MPAutoScreenDeferredSettle alloc] init];
        target->_sceneKey = cur->_key;
        target->_scene = scene;
        target->_window = window;
        target->_root = suppressedRoot;
        return target;
    }
    return nil;
}

static NSMutableArray<MPAutoScreenDeferredSettle *> * _Nullable MPInvalidateOtherScenesLocked(
    __unsafe_unretained MPAutoScreenTracker *t,
    uintptr_t activeKey,
    uint64_t activityOrder
) {
    NSMutableArray<MPAutoScreenDeferredSettle *> *toSettle = nil;
    for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
        if (cur->_key == activeKey) continue;
        if (cur->_lastActivityOrder > activityOrder) continue;
        if (MPHasNewerPendingClaimLocked(t, cur->_key, activityOrder)) {
            if (cur->_deferredPeerInvalidationOrder < activityOrder) {
                cur->_deferredPeerInvalidationOrder = activityOrder;
            }
            continue;
        }
        MPAutoScreenDeferredSettle *target = MPInvalidateSceneStateLocked(cur, activityOrder);
        if (target) {
            if (!toSettle) toSettle = [[NSMutableArray alloc] init];
            [toSettle addObject:target];
        }
    }
    return toSettle;
}

static BOOL MPStateOwnsControllerLocked(__unsafe_unretained MPAutoScreenSceneState *cur,
                                        __unsafe_unretained UIViewController *vc) {
    if (cur->_activeController != nil && MPIsSameOrParentDescendant(cur->_activeController, vc)) return YES;
    if (cur->_committedClaim && cur->_committedClaim->_controller != nil &&
        MPIsSameOrParentDescendant(cur->_committedClaim->_controller, vc)) return YES;
    if (cur->_activeClaim &&
        ((cur->_activeClaim->_controller != nil && MPIsSameOrParentDescendant(cur->_activeClaim->_controller, vc)) ||
         (cur->_activeClaim->_suppressionController != nil && MPIsSameOrParentDescendant(cur->_activeClaim->_suppressionController, vc)))) {
        return YES;
    }
    for (NSUInteger i = 0, n = cur->_presentedClaims.count; i < n; i++) {
        UIViewController *owner = cur->_presentedClaims[i]->_controller;
        if (owner && MPIsSameOrParentDescendant(owner, vc)) return YES;
    }
    for (NSUInteger i = 0, n = cur->_suspendedClaims.count; i < n; i++) {
        UIViewController *owner = cur->_suspendedClaims[i]->_controller;
        if (owner && MPIsSameOrParentDescendant(owner, vc)) return YES;
    }
    if (cur->_wrapperRoute && cur->_wrapperRoute->_hostController != nil &&
        MPIsSameOrParentDescendant(cur->_wrapperRoute->_hostController, vc)) return YES;
    if (cur->_dismissedPresenter != nil &&
        MPIsSameOrParentDescendant(cur->_dismissedPresenter, vc)) return YES;
    return NO;
}

static MPAutoScreenSceneState *MPStateLocked(__unsafe_unretained MPAutoScreenTracker *t, uintptr_t key) {
    MPAutoScreenSceneState *existing = MPFindStateLocked(t, key);
    if (existing) return existing;
    MPAutoScreenSceneState *created = [[MPAutoScreenSceneState alloc] init];
    created->_key = key;
    created->_next = t->_headState;
    t->_headState = created;
    return created;
}

static void MPCancelMissingRouteWarningLocked(__unsafe_unretained MPAutoScreenTracker *t) {
    t->_missingRouteWarningSequence += 1;
    t->_hasPendingMissingRouteWarning = NO;
    t->_pendingMissingRouteWarningSceneKey = 0;
    t->_pendingMissingRouteWarningHost = nil;
}

static void MPCancelMissingSwiftUIScreenWarningLocked(__unsafe_unretained MPAutoScreenTracker *t) {
    t->_missingSwiftUIScreenWarningSequence += 1;
    t->_hasPendingMissingSwiftUIScreenWarning = NO;
    t->_pendingMissingSwiftUIScreenWarningSceneKey = 0;
    t->_pendingMissingSwiftUIScreenWarningHost = nil;
}

static void MPClearStateLocked(__unsafe_unretained MPAutoScreenTracker *t,
                               BOOL preserveClaims,
                               BOOL reemitPreservedClaims,
                               BOOL preserveWrapperRoutes) {
    t->_stateGeneration += 1;
    t->_hasLoggedInitialScreenInSession = NO;
    MPCancelMissingRouteWarningLocked(t);
    MPCancelMissingSwiftUIScreenWarningLocked(t);
    [t->_pendingSwiftUIClaims removeAllObjects];
    [t->_pendingAutoEmissions removeAllObjects];
    [t->_wrapperRouteScreenViewIds removeAllObjects];
    [t->_wrapperRouteScreenViewIdOrder removeAllObjects];
    if (!preserveWrapperRoutes) {
        t->_fullResetGeneration += 1;
        t->_hasLoggedManualLatchWrapperWarning = NO;
        [t->_pendingUnattachedWrapperRoutes removeAllObjects];
    } else {
        for (UIViewController *host in t->_pendingUnattachedWrapperRoutes) {
            MPAutoScreenWrapperRouteRecord *rec = [t->_pendingUnattachedWrapperRoutes objectForKey:host];
            if (rec != nil) {
                rec->_attributes = MPWrapperAttributesWithoutScreenViewId(rec->_attributes);
                rec->_hasEmitted = NO;
                rec->_needsReemit = YES;
            }
        }
    }
    if (!preserveClaims) {
        t->_headState = nil;
        [t->_wrapperControllerClassCache removeAllObjects];
        [t->_wrapperViewClassCache removeAllObjects];
        return;
    }
    MPAutoScreenSceneState *keptHead = nil;
    MPAutoScreenSceneState *cur = t->_headState;
    while (cur) {
        MPAutoScreenSceneState *next = cur->_next;
        if (cur->_activeClaim != nil && cur->_activeClaim->_controller == nil) {
            cur->_activeClaim = nil;
        }
        if (cur->_activeClaim != nil) {
            if (reemitPreservedClaims) cur->_activeClaim->_needsSessionReemit = YES;
        } else {
            MPAutoScreenClaimRecord *committed = cur->_committedClaim;
            UIViewController *owner = committed ? committed->_controller : nil;
            if (owner != nil && committed->_name != nil) {
                UIViewController *suppressed = cur->_activeController;
                committed->_suppressionController = suppressed ?: owner;
                committed->_hasDeferredSuppressionTarget = (suppressed == nil);
                committed->_needsSessionReemit = reemitPreservedClaims;
                committed->_claimToken = cur->_emissionId;
                cur->_activeClaim = committed;
            }
        }
        MPStateClear(cur, NO);
        cur->_settleToken += 1;
        cur->_hasPendingSettle = NO;
        for (NSInteger i = (NSInteger)cur->_presentedClaims.count - 1; i >= 0; i--) {
            MPAutoScreenClaimRecord *rec = cur->_presentedClaims[(NSUInteger)i];
            if (rec->_controller == nil) {
                [cur->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
            } else if (reemitPreservedClaims && !rec->_isReleasedSheetSuppression) {
                rec->_needsSessionReemit = YES;
            }
        }
        for (NSInteger i = (NSInteger)cur->_suspendedClaims.count - 1; i >= 0; i--) {
            MPAutoScreenClaimRecord *rec = cur->_suspendedClaims[(NSUInteger)i];
            if (rec->_controller == nil) {
                [cur->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
            } else if (reemitPreservedClaims) {
                rec->_needsSessionReemit = YES;
            }
        }
        MPClearDismissedRouteLocked(cur);
        if (!preserveWrapperRoutes) {
            cur->_wrapperRoute = nil;
        } else if (cur->_wrapperRoute != nil) {
            if (cur->_wrapperRoute->_hadHostController && cur->_wrapperRoute->_hostController == nil) {
                cur->_wrapperRoute = nil;
            } else {
                cur->_wrapperRoute->_attributes = MPWrapperAttributesWithoutScreenViewId(cur->_wrapperRoute->_attributes);
                cur->_wrapperRoute->_hasEmitted = NO;
                cur->_wrapperRoute->_needsReemit = YES;
                cur->_wrapperRoute->_didRetryOnFailure = NO;
            }
        }
        if (cur->_activeClaim != nil || cur->_presentedClaims.count > 0 || cur->_suspendedClaims.count > 0 ||
            cur->_wrapperRoute != nil) {
            cur->_next = keptHead;
            keptHead = cur;
        } else {
            cur->_next = nil;
        }
        cur = next;
    }
    t->_headState = keptHead;
}

static BOOL MPNullableStringsEqual(__unsafe_unretained NSString * _Nullable a,
                                   __unsafe_unretained NSString * _Nullable b) {
    return (a == b) || (a != nil && b != nil && [a isEqualToString:b]);
}

static BOOL MPCanTrackNow(__unsafe_unretained MPAutoScreenTracker *t) {
    if ([MPStateMachine_PRIVATE isAppExtension]) return NO;
    [t->_lock lock];
    BOOL active = t->_enabled;
    BOOL (^optedOut)(void) = t->_isOptedOutProvider;
    BOOL (^manualLatched)(void) = t->_isManualLatchedProvider;
    MPStateMachine_PRIVATE *sm = t->_stateMachine;
    BOOL hasSM = t->_hasStateMachine;
    [t->_lock unlock];
    if (!active) return NO;
    BOOL isOptedOut = optedOut ? optedOut() : (hasSM ? (sm ? sm.optOut : YES) : NO);
    BOOL isLatched = manualLatched ? manualLatched() : (sm ? [sm isManualScreenLoggingLatched] : NO);
    return !isOptedOut && !isLatched;
}

static void MPNotifyAutoScreenEnabledObservers(__unsafe_unretained MPAutoScreenTracker *t) {
    [t->_lock lock];
    if (t->_notifyingObservers) {
        t->_pendingObserverNotify = YES;
        [t->_lock unlock];
        return;
    }
    t->_notifyingObservers = YES;
    for (;;) {
        t->_pendingObserverNotify = NO;
        [t->_lock unlock];
        BOOL active = MPCanTrackNow(t);
        NSArray<void (^)(BOOL)> *callbacks = nil;
        [t->_lock lock];
        if (t->_lastNotifiedActiveState != active) {
            t->_lastNotifiedActiveState = active;
            if (t->_enabledObservers.count > 0) {
                callbacks = [t->_enabledObservers.allValues copy];
            }
        }
        [t->_lock unlock];
        for (void (^cb)(BOOL) in callbacks) {
            cb(active);
        }
        [t->_lock lock];
        if (!t->_pendingObserverNotify) {
            t->_notifyingObservers = NO;
            [t->_lock unlock];
            return;
        }
    }
}

static id _Nullable MPDeepCopyWrapperValue(__unsafe_unretained id _Nullable obj, NSInteger depth) {
    if (obj == nil || depth >= 16) {
        return nil;
    }
    if ([obj isKindOfClass:[NSString class]]) {
        return [(NSString *)obj copy];
    }
    if ([obj isKindOfClass:[NSNumber class]] ||
        [obj isKindOfClass:[NSNull class]] ||
        [obj isKindOfClass:[NSDate class]] ||
        [obj isKindOfClass:[NSData class]]) {
        return [obj copy];
    }
    if ([obj isKindOfClass:[NSArray class]]) {
        NSArray *arr = (NSArray *)obj;
        NSMutableArray *outArr = [NSMutableArray arrayWithCapacity:arr.count];
        for (id elem in arr) {
            id copiedElem = MPDeepCopyWrapperValue(elem, depth + 1);
            if (copiedElem != nil) {
                [outArr addObject:copiedElem];
            }
        }
        return [outArr copy];
    }
    if ([obj isKindOfClass:[NSSet class]]) {
        NSSet *set = (NSSet *)obj;
        NSMutableSet *outSet = [NSMutableSet setWithCapacity:set.count];
        for (id elem in set) {
            id copiedElem = MPDeepCopyWrapperValue(elem, depth + 1);
            if (copiedElem != nil) {
                [outSet addObject:copiedElem];
            }
        }
        return [outSet copy];
    }
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        NSMutableDictionary *outDict = [NSMutableDictionary dictionaryWithCapacity:dict.count];
        [dict enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) {
            if (![k isKindOfClass:[NSString class]]) return;
            NSString *copiedKey = [(NSString *)k copy];
            id copiedVal = MPDeepCopyWrapperValue(v, depth + 1);
            if (copiedVal != nil) {
                outDict[copiedKey] = copiedVal;
            }
        }];
        return [outDict copy];
    }
    return [obj conformsToProtocol:@protocol(NSCopying)] ? [obj copy] : obj;
}

static NSDictionary<NSString *, id> * _Nullable MPDeepCopyWrapperAttributes(
    __unsafe_unretained NSDictionary<NSString *, id> * _Nullable attributes
) {
    if (![attributes isKindOfClass:[NSDictionary class]] || attributes.count == 0) {
        return nil;
    }
    NSMutableDictionary<NSString *, id> *copied = [NSMutableDictionary dictionaryWithCapacity:attributes.count];
    [attributes enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
        if (![key isKindOfClass:[NSString class]]) return;
        NSString *copiedKey = [(NSString *)key copy];
        if (copiedKey.length == 0 || (NSInteger)copiedKey.length > LIMIT_ATTR_KEY_LENGTH) return;
        id copiedVal = MPDeepCopyWrapperValue(obj, 0);
        if (copiedVal == nil) return;
        if ([copiedVal isKindOfClass:[NSString class]] &&
            (NSInteger)((NSString *)copiedVal).length > LIMIT_ATTR_VALUE_LENGTH) {
            return;
        }
        copied[copiedKey] = copiedVal;
    }];
    return copied.count > 0 ? [copied copy] : nil;
}

static BOOL MPPresentedChainHasNoTrack(__unsafe_unretained MPAutoScreenTracker *t,
                                       __unsafe_unretained UIViewController * _Nullable vc) {
    return MPFirstNoTrackPresentedInChain(t, vc) != nil;
}

static BOOL MPIsBlockedByPresentedController(__unsafe_unretained MPAutoScreenTracker *t,
                                             __unsafe_unretained UIViewController *vc) {
    return MPIsAnyModalPresentedAbove(t, vc) || MPPresentedChainHasNoTrack(t, vc);
}

static BOOL MPControllerOrAncestorHasNoTrack(__unsafe_unretained MPAutoScreenTracker *t,
                                             __unsafe_unretained UIViewController * _Nullable vc,
                                             __unsafe_unretained UIViewController * _Nullable stopAt) {
    if (!vc) return NO;
    int depth = 0;
    for (UIViewController *child = MPFullBoundsChild(vc); child && depth < 32; child = MPFullBoundsChild(child), depth++) {
        if (MPHasNoTrack(t, child)) return YES;
    }
    for (UIViewController *cur = vc; cur; cur = cur.parentViewController) {
        if (MPHasNoTrack(t, cur)) return YES;
        if (stopAt && cur == stopAt) break;
    }
    return NO;
}

static NSDictionary<NSString *, id> *MPWrapperAttributesWithAutoFlag(
    __unsafe_unretained NSDictionary<NSString *, id> * _Nullable attributes
) {
    if (attributes.count == 0) {
        return @{ @"is_auto_page_view": @"true" };
    }
    NSMutableDictionary<NSString *, id> *merged = [attributes mutableCopy];
    merged[@"is_auto_page_view"] = @"true";
    return [merged copy];
}

static void MPSettleDeferredScenes(__unsafe_unretained MPAutoScreenTracker *t,
                                   __unsafe_unretained NSArray<MPAutoScreenDeferredSettle *> * _Nullable targets);

static uint64_t MPBeginPendingAutoEmissionLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                                 __unsafe_unretained MPAutoScreenSceneState *s,
                                                 uint64_t emitId,
                                                 uint64_t evalGen,
                                                 uint64_t *outPrevActivityOrder) {
    uint64_t prevActivityOrder = s->_lastActivityOrder;
    if (++t->_activitySequence == 0) t->_activitySequence = 1;
    uint64_t activityOrder = t->_activitySequence;
    s->_lastActivityOrder = activityOrder;
    s->_suppressedReturnOrder = 0;
    s->_deferredPeerInvalidationOrder = 0;
    s->_suppressedReturnRoot = nil;
    MPAutoScreenPendingClaim *pendingEmission = [[MPAutoScreenPendingClaim alloc] init];
    pendingEmission->_token = emitId;
    pendingEmission->_sceneKey = s->_key;
    pendingEmission->_generation = evalGen;
    pendingEmission->_activityOrder = activityOrder;
    [t->_pendingAutoEmissions addObject:pendingEmission];
    if (outPrevActivityOrder) *outPrevActivityOrder = prevActivityOrder;
    return activityOrder;
}

static void MPScheduleSettleForWindow(__unsafe_unretained MPAutoScreenTracker *t,
                                      __unsafe_unretained UIWindow * _Nullable window,
                                      __unsafe_unretained UIWindowScene * _Nullable scene,
                                      __unsafe_unretained UIViewController * _Nullable fallbackRoot);

static void MPRollbackWrapperEmission(__unsafe_unretained MPAutoScreenTracker *t,
                                      uintptr_t key,
                                      uint64_t emitId,
                                      uint64_t gen,
                                      BOOL prevLogged,
                                      uint64_t activityOrder,
                                      uint64_t prevActivityOrder,
                                      NSDictionary<NSString *, id> * _Nullable rollbackAttributes) {
    BOOL canTrack = MPCanTrackNow(t);
    BOOL shouldRetry = NO;
    UIWindowScene *retryScene = nil;
    UIWindow *retryWindow = nil;
    UIViewController *retryHost = nil;
    UIWindow *retryHostWindow = nil;
    [t->_lock lock];
    for (NSInteger i = (NSInteger)t->_pendingAutoEmissions.count - 1; i >= 0; i--) {
        if (t->_pendingAutoEmissions[(NSUInteger)i]->_activityOrder == activityOrder) {
            [t->_pendingAutoEmissions removeObjectAtIndex:(NSUInteger)i];
            break;
        }
    }
    if (t->_stateGeneration == gen) {
        MPAutoScreenSceneState *s = MPFindStateLocked(t, key);
        if (s) {
            if (s->_lastActivityOrder == activityOrder) {
                s->_lastActivityOrder = prevActivityOrder;
            }
            if (s->_dismissedRoute && s->_dismissedRoute->_emissionId == emitId) {
                MPClearDismissedRouteLocked(s);
            }
            if (s->_wrapperRoute && s->_wrapperRoute->_emissionId == emitId) {
                s->_wrapperRoute->_hasEmitted = NO;
                s->_wrapperRoute->_needsReemit = YES;
                if (s->_emissionId == emitId) {
                    if (rollbackAttributes != nil) {
                        s->_wrapperRoute->_attributes = rollbackAttributes;
                    }
                    if (canTrack && t->_enabled &&
                        !s->_wrapperRoute->_didRetryOnFailure &&
                        s->_wrapperRoute->_hostController != nil) {
                        shouldRetry = YES;
                        retryScene = s->_scene;
                        retryWindow = s->_window;
                        retryHost = s->_wrapperRoute->_hostController;
                    }
                }
            }
            if (s->_emissionId == emitId) {
                MPStateClear(s, NO);
            }
        }
        if (!prevLogged) {
            BOOL anyActive = NO;
            for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
                if (cur->_activeController || (cur->_wrapperRoute && cur->_wrapperRoute->_hasEmitted)) {
                    anyActive = YES;
                    break;
                }
            }
            if (!anyActive) t->_hasLoggedInitialScreenInSession = NO;
        }
    }
    MPClearStaleSuppressedReturnsLocked(t);
    [t->_lock unlock];
    if (shouldRetry && retryHost != nil) {
        retryHostWindow = retryHost.viewIfLoaded.window;
        UIWindow *targetWindow = (retryHostWindow && !retryHostWindow.isHidden) ? retryHostWindow :
            ((retryWindow && !retryWindow.isHidden) ? retryWindow : nil);
        if (targetWindow != nil) {
            [t->_lock lock];
            MPAutoScreenSceneState *s = MPFindStateLocked(t, key);
            if (s && s->_wrapperRoute && s->_wrapperRoute->_emissionId == emitId && !s->_wrapperRoute->_didRetryOnFailure) {
                s->_wrapperRoute->_didRetryOnFailure = YES;
            } else {
                targetWindow = nil;
            }
            [t->_lock unlock];
            if (targetWindow != nil) {
                MPScheduleSettleForWindow(t, targetWindow, retryScene ?: targetWindow.windowScene, retryHost);
            }
        }
    }
}

static const NSUInteger kMPMaxWrapperRouteScreenViewIds = 64;

static void MPRecordWrapperRouteScreenViewIdLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                                   NSString * _Nullable routeKey,
                                                   NSString * _Nullable screenViewId,
                                                   UIViewController * _Nullable ownerController,
                                                   uint64_t emitId) {
    if (routeKey.length == 0 || screenViewId.length == 0) return;
    MPWrapperRouteScreenViewIdEntry *entry = [[MPWrapperRouteScreenViewIdEntry alloc] init];
    entry->_screenViewId = [screenViewId copy];
    entry->_ownerController = ownerController;
    entry->_emissionId = emitId;
    [t->_wrapperRouteScreenViewIdOrder removeObject:routeKey];
    t->_wrapperRouteScreenViewIds[routeKey] = entry;
    [t->_wrapperRouteScreenViewIdOrder addObject:[routeKey copy]];
    while (t->_wrapperRouteScreenViewIdOrder.count > kMPMaxWrapperRouteScreenViewIds) {
        NSString *oldestKey = t->_wrapperRouteScreenViewIdOrder.firstObject;
        [t->_wrapperRouteScreenViewIdOrder removeObjectAtIndex:0];
        if (oldestKey) {
            [t->_wrapperRouteScreenViewIds removeObjectForKey:oldestKey];
        }
    }
}

static BOOL MPDismissedRouteMatchesLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                          __unsafe_unretained MPAutoScreenSceneState *s,
                                          __unsafe_unretained NSString * _Nullable name,
                                          __unsafe_unretained NSString * _Nullable routeKey,
                                          __unsafe_unretained UIViewController *host) {
    MPAutoScreenWrapperRouteRecord *dismissed = s->_dismissedRoute;
    if (dismissed == nil ||
        s->_wrapperRoute != nil ||
        name.length == 0 ||
        routeKey.length == 0 ||
        host == dismissed->_hostController ||
        (s->_emissionId != 0 && s->_emissionId != dismissed->_emissionId) ||
        ![dismissed->_name isEqualToString:name] ||
        !MPNullableStringsEqual(dismissed->_routeKey, routeKey) ||
        !MPDismissedPresenterMatches(s, host)) {
        return NO;
    }
    MPWrapperRouteScreenViewIdEntry *cachedEntry = t->_wrapperRouteScreenViewIds[routeKey];
    if (cachedEntry != nil && cachedEntry->_emissionId != dismissed->_emissionId) {
        return NO;
    }
    return YES;
}

static MPAutoScreenWrapperRouteRecord * _Nullable MPRestoreDismissedRouteIfMatchingLocked(
    __unsafe_unretained MPAutoScreenTracker *t,
    __unsafe_unretained MPAutoScreenSceneState *s,
    __unsafe_unretained NSString * _Nullable name,
    __unsafe_unretained NSString * _Nullable routeKey,
    __unsafe_unretained NSDictionary<NSString *, id> * _Nullable attributes,
    __unsafe_unretained UIViewController *host
) {
    MPAutoScreenWrapperRouteRecord *dismissed = s->_dismissedRoute;
    BOOL matches = MPDismissedRouteMatchesLocked(t, s, name, routeKey, host);
    MPClearDismissedRouteLocked(s);
    if (matches && dismissed != nil) {
        // The route was reported just before its modal closed: the same visit, now on the page below.
        dismissed->_coveredHost = nil;
        dismissed->_hostController = host;
        dismissed->_attributes = MPWrapperAttributesWithoutScreenViewId(attributes);
        s->_wrapperRoute = dismissed;
        s->_activeController = host;
        s->_activeScreenName = [name copy];
        s->_emissionId = dismissed->_emissionId;
        MPWrapperRouteScreenViewIdEntry *entry = t->_wrapperRouteScreenViewIds[routeKey];
        if (entry && entry->_emissionId == dismissed->_emissionId) {
            entry->_ownerController = host;
        }
        return dismissed;
    }
    return nil;
}

static void MPRemoveWrapperRouteScreenViewIdLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                                   NSString * _Nullable routeKey) {
    if (![routeKey isKindOfClass:[NSString class]] || routeKey.length == 0) return;
    [t->_wrapperRouteScreenViewIds removeObjectForKey:routeKey];
    [t->_wrapperRouteScreenViewIdOrder removeObject:routeKey];
}

static void MPInvalidateWrapperRoutesAfterCacheRemovalLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                                             NSString * _Nullable routeKey,
                                                             UIViewController * _Nullable controller,
                                                             uint64_t expectedEmitId) {
    if (![routeKey isKindOfClass:[NSString class]] || routeKey.length == 0) return;
    for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
        if (controller != nil &&
            cur->_wrapperRoute &&
            cur->_wrapperRoute->_hostController == controller &&
            MPNullableStringsEqual(cur->_wrapperRoute->_routeKey, routeKey)) {
            cur->_wrapperRoute->_needsReemit = YES;
        }
        if (cur->_dismissedRoute &&
            cur->_dismissedRoute->_hostController == controller &&
            MPNullableStringsEqual(cur->_dismissedRoute->_routeKey, routeKey) &&
            (expectedEmitId == 0 || cur->_dismissedRoute->_emissionId == expectedEmitId)) {
            MPClearDismissedRouteLocked(cur);
        }
    }
}

static void MPRemoveWrapperRouteScreenViewIdForControllerLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                                                NSString * _Nullable routeKey,
                                                                UIViewController * _Nullable controller,
                                                                uint64_t expectedEmitId) {
    if (![routeKey isKindOfClass:[NSString class]] || routeKey.length == 0) return;
    MPWrapperRouteScreenViewIdEntry *cached = t->_wrapperRouteScreenViewIds[routeKey];
    if (cached != nil) {
        if (expectedEmitId != 0 && cached->_emissionId > expectedEmitId) {
            return;
        }
        UIViewController *cachedOwner = cached->_ownerController;
        if (cachedOwner != nil && cachedOwner != controller &&
            (expectedEmitId == 0 || cached->_emissionId != expectedEmitId)) {
            return;
        }
        MPRemoveWrapperRouteScreenViewIdLocked(t, routeKey);
    }
    MPInvalidateWrapperRoutesAfterCacheRemovalLocked(t, routeKey, controller, expectedEmitId);
}

static void MPDispatchWrapperEmission(
    __unsafe_unretained MPAutoScreenTracker *t,
    uintptr_t key,
    uint64_t emitId,
    uint64_t evalGen,
    BOOL previousHasLogged,
    uint64_t activityOrder,
    uint64_t prevActivityOrder,
    NSString *emitName,
    NSString * _Nullable emitRouteKey,
    NSDictionary<NSString *, id> * _Nullable emitAttributes,
    UIViewController * _Nullable emitController,
    UIWindowScene * _Nullable resolvedScene,
    void (^ _Nullable emitWrapper)(NSString *, NSDictionary<NSString *, id> *, UIViewController * _Nullable, UIWindowScene * _Nullable, void (^)(BOOL)),
    void (^ _Nullable emitAuto)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)),
    MPStateMachine_PRIVATE * _Nullable sm,
    BOOL hasSM
) {
    if (!MPCanTrackNow(t)) {
        if (emitRouteKey.length > 0) {
            [t->_lock lock];
            MPWrapperRouteScreenViewIdEntry *cached = t->_wrapperRouteScreenViewIds[emitRouteKey];
            if (cached == nil || emitId >= cached->_emissionId) {
                MPRemoveWrapperRouteScreenViewIdForControllerLocked(t, emitRouteKey, emitController, emitId);
            }
            [t->_lock unlock];
        }
        MPRollbackWrapperEmission(t, key, emitId, evalGen, previousHasLogged, activityOrder, prevActivityOrder, emitAttributes);
        return;
    }
    NSDictionary<NSString *, id> *attrs = MPWrapperAttributesWithAutoFlag(emitAttributes);
    __block NSString *mintedScreenViewId = nil;
    __weak MPAutoScreenTracker *weakSelf = t;
    void (^done)(BOOL) = ^(BOOL succeeded) {
        void (^finish)(void) = ^{
            MPAutoScreenTracker *strongSelf = weakSelf;
            if (!strongSelf) return;
            if (succeeded) {
                NSMutableArray<MPAutoScreenDeferredSettle *> *toSettle = nil;
                [strongSelf->_lock lock];
                BOOL matched = NO;
                for (NSInteger i = (NSInteger)strongSelf->_pendingAutoEmissions.count - 1; i >= 0; i--) {
                    if (strongSelf->_pendingAutoEmissions[(NSUInteger)i]->_activityOrder == activityOrder) {
                        [strongSelf->_pendingAutoEmissions removeObjectAtIndex:(NSUInteger)i];
                        matched = YES;
                        break;
                    }
                }
                if (matched && strongSelf->_enabled && strongSelf->_stateGeneration == evalGen) {
                    MPAutoScreenSceneState *state = MPFindStateLocked(strongSelf, key);
                    if (state) {
                        if (state->_wrapperRoute && state->_wrapperRoute->_emissionId == emitId) {
                            state->_wrapperRoute->_didRetryOnFailure = NO;
                        }
                        if (state->_dismissedRoute && state->_dismissedRoute->_emissionId == emitId) {
                            state->_dismissedRoute->_didRetryOnFailure = NO;
                        }
                    }
                    toSettle = MPInvalidateOtherScenesLocked(strongSelf, key, activityOrder);
                }
                if (matched) {
                    MPClearStaleSuppressedReturnsLocked(strongSelf);
                }
                [strongSelf->_lock unlock];
                if (toSettle.count > 0) {
                    MPSettleDeferredScenes(strongSelf, toSettle);
                }
            } else {
                if (emitRouteKey.length > 0) {
                    [strongSelf->_lock lock];
                    MPWrapperRouteScreenViewIdEntry *cached = strongSelf->_wrapperRouteScreenViewIds[emitRouteKey];
                    if (mintedScreenViewId.length > 0) {
                        if (cached &&
                            cached->_emissionId == emitId &&
                            [cached->_screenViewId isEqualToString:mintedScreenViewId]) {
                            MPRemoveWrapperRouteScreenViewIdLocked(strongSelf, emitRouteKey);
                            MPInvalidateWrapperRoutesAfterCacheRemovalLocked(strongSelf, emitRouteKey, emitController, emitId);
                        }
                    } else if (cached != nil && cached->_emissionId == emitId) {
                        MPRemoveWrapperRouteScreenViewIdLocked(strongSelf, emitRouteKey);
                        MPInvalidateWrapperRoutesAfterCacheRemovalLocked(strongSelf, emitRouteKey, emitController, emitId);
                    } else if (cached == nil || emitId > cached->_emissionId) {
                        MPRemoveWrapperRouteScreenViewIdForControllerLocked(strongSelf, emitRouteKey, emitController, emitId);
                    }
                    [strongSelf->_lock unlock];
                }
                MPRollbackWrapperEmission(strongSelf, key, emitId, evalGen, previousHasLogged, activityOrder, prevActivityOrder, emitAttributes);
            }
        };
        if ([NSThread isMainThread]) {
            finish();
        } else {
            dispatch_async(dispatch_get_main_queue(), finish);
        }
    };
    if (emitWrapper) {
        emitWrapper(emitName, attrs, emitController, resolvedScene, done);
    } else if (emitAuto && emitController != nil) {
        emitAuto(emitName, attrs, emitController, resolvedScene, done);
    } else if (sm) {
        if (!sm.optOut && ![sm isManualScreenLoggingLatched]) {
            mintedScreenViewId = [MParticle.sharedInstance mp_logWrapperScreen:emitName
                                                                    attributes:emitAttributes
                                                                    controller:emitController
                                                                         scene:resolvedScene
                                                                    completion:done];
        } else {
            done(NO);
        }
    } else {
        done(NO);
    }
    if (emitRouteKey.length > 0 && mintedScreenViewId.length > 0) {
        [t->_lock lock];
        if (t->_stateGeneration == evalGen) {
            MPRecordWrapperRouteScreenViewIdLocked(t, emitRouteKey, mintedScreenViewId, emitController, emitId);
        }
        [t->_lock unlock];
    }
}

static void MPRollbackEmission(__unsafe_unretained MPAutoScreenTracker *t,
                               uintptr_t key,
                               uint64_t emitId,
                               uint64_t gen,
                               BOOL prevLogged,
                               uint64_t activityOrder,
                               uint64_t prevActivityOrder,
                               __unsafe_unretained UIViewController * _Nullable emittedLeaf,
                               __unsafe_unretained NSArray<MPAutoScreenClaimRecord *> * _Nullable presentedLeafBackups,
                               __unsafe_unretained MPAutoScreenClaimRecord * _Nullable rollbackClaim,
                               __unsafe_unretained MPAutoScreenClaimRecord * _Nullable rollbackPresentedClaim,
                               __unsafe_unretained MPAutoScreenClaimRecord * _Nullable rollbackSuspendedClaim,
                               __unsafe_unretained UIViewController * _Nullable prevSuspendedSuppression,
                               BOOL prevSuspendedDeferredFlag) {
    [t->_lock lock];
    for (NSInteger i = (NSInteger)t->_pendingAutoEmissions.count - 1; i >= 0; i--) {
        if (t->_pendingAutoEmissions[(NSUInteger)i]->_activityOrder == activityOrder) {
            [t->_pendingAutoEmissions removeObjectAtIndex:(NSUInteger)i];
            break;
        }
    }
    NSUInteger backupCount = presentedLeafBackups.count;
    if (backupCount > 0) {
        MPAutoScreenSceneState *s = MPFindStateLocked(t, key);
        if (s) {
            NSUInteger pcCount = s->_presentedClaims.count;
            for (NSUInteger bi = 0; bi < backupCount; bi++) {
                MPAutoScreenClaimRecord *backup = presentedLeafBackups[bi];
                for (NSUInteger pi = 0; pi < pcCount; pi++) {
                    MPAutoScreenClaimRecord *rec = s->_presentedClaims[pi];
                    if (rec->_claimToken == backup->_claimToken) {
                        if (rec->_suppressionController == emittedLeaf) {
                            rec->_suppressionController = backup->_suppressionController;
                            rec->_needsSessionReemit = backup->_needsSessionReemit;
                        }
                        break;
                    }
                }
            }
        }
    }
    if (t->_stateGeneration == gen) {
        MPAutoScreenSceneState *s = MPFindStateLocked(t, key);
        if (s) {
            if (s->_lastActivityOrder == activityOrder) {
                s->_lastActivityOrder = prevActivityOrder;
            }
            if (rollbackPresentedClaim) {
                if ([s->_presentedClaims containsObject:rollbackPresentedClaim]) {
                    rollbackPresentedClaim->_needsSessionReemit = YES;
                }
                if (s->_activeClaim && s->_activeClaim->_claimToken == rollbackPresentedClaim->_claimToken) {
                    s->_activeClaim->_needsSessionReemit = YES;
                }
            } else if (s->_emissionId == emitId) {
                MPStateClear(s, NO);
                if (rollbackSuspendedClaim) {
                    rollbackSuspendedClaim->_suppressionController = prevSuspendedSuppression;
                    rollbackSuspendedClaim->_hasDeferredSuppressionTarget = prevSuspendedDeferredFlag;
                    MPSaveSuspendedClaimLocked(s, rollbackSuspendedClaim);
                } else if (rollbackClaim && s->_activeClaim == nil) {
                    s->_activeClaim = rollbackClaim;
                    for (NSUInteger pi = 0, pn = s->_presentedClaims.count; pi < pn; pi++) {
                        MPAutoScreenClaimRecord *rec = s->_presentedClaims[pi];
                        if (rec->_claimToken == rollbackClaim->_claimToken && !rec->_isReleasedSheetSuppression) {
                            rec->_needsSessionReemit = YES;
                        }
                    }
                }
            }
        }
        if (!prevLogged) {
            BOOL anyActive = NO;
            for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
                if (cur->_activeController) { anyActive = YES; break; }
            }
            if (!anyActive) t->_hasLoggedInitialScreenInSession = NO;
        }
    }
    MPClearStaleSuppressedReturnsLocked(t);
    [t->_lock unlock];
}

static void MPScheduleSettle(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIWindowScene * _Nullable scene, __unsafe_unretained UIViewController * _Nullable rootHint);
static void MPScheduleMissingRouteWarningEvaluation(__unsafe_unretained MPAutoScreenTracker *t,
                                                    __unsafe_unretained UIWindowScene * _Nullable scene,
                                                    __unsafe_unretained UIViewController * _Nullable rootHint);
static void MPScheduleMissingSwiftUIScreenWarningEvaluation(__unsafe_unretained MPAutoScreenTracker *t,
                                                            __unsafe_unretained UIWindowScene * _Nullable scene,
                                                            __unsafe_unretained UIViewController * _Nullable rootHint);
static BOOL MPIsSwiftUIHostingController(__unsafe_unretained UIViewController *vc);

static void MPScheduleSettleForWindow(__unsafe_unretained MPAutoScreenTracker *t,
                                      __unsafe_unretained UIWindow * _Nullable window,
                                      __unsafe_unretained UIWindowScene * _Nullable scene,
                                      __unsafe_unretained UIViewController * _Nullable fallbackRoot) {
    if (window && !window.isHidden) {
        MPScheduleSettle(t, scene ?: window.windowScene, window.rootViewController ?: fallbackRoot);
    }
}

static void MPScheduleSettleWithActiveRequirement(__unsafe_unretained MPAutoScreenTracker *t,
                                                  __unsafe_unretained UIWindowScene * _Nullable scene,
                                                  __unsafe_unretained UIViewController * _Nullable rootHint,
                                                  BOOL requireActive);

static void MPSettleDeferredScenes(__unsafe_unretained MPAutoScreenTracker *t,
                                   __unsafe_unretained NSArray<MPAutoScreenDeferredSettle *> * _Nullable targets) {
    if (!targets.count || !MPCanTrackNow(t)) return;
    for (MPAutoScreenDeferredSettle *target in targets) {
        UIWindowScene *scene = target->_scene;
        if (scene) {
            if (scene.activationState != UISceneActivationStateForegroundActive || !MPIsEligibleScene(scene)) continue;
            UIViewController *root = MPPrimaryWindow(scene.windows).rootViewController ?: target->_root;
            if (root) MPScheduleSettleWithActiveRequirement(t, scene, root, YES);
        } else if (target->_sceneKey == 0) {
            UIWindow *win = target->_window;
            if (win && !win.isHidden) {
                UIViewController *root = win.rootViewController ?: target->_root;
                if (root) MPScheduleSettleWithActiveRequirement(t, nil, root, YES);
            }
        }
    }
}

static void MPPerformClaimCommit(__unsafe_unretained MPAutoScreenTracker *t, uint64_t token) {
    NSMutableArray<MPAutoScreenDeferredSettle *> *toSettle = nil;
    [t->_lock lock];
    MPAutoScreenPendingClaim *matched = nil;
    for (NSInteger i = (NSInteger)t->_pendingSwiftUIClaims.count - 1; i >= 0; i--) {
        MPAutoScreenPendingClaim *entry = t->_pendingSwiftUIClaims[(NSUInteger)i];
        if (entry->_token == token) {
            matched = entry;
            [t->_pendingSwiftUIClaims removeObjectAtIndex:(NSUInteger)i];
            break;
        }
    }
    if (matched && t->_enabled && t->_stateGeneration == matched->_generation) {
        MPAutoScreenSceneState *ownerState = MPFindStateLocked(t, matched->_sceneKey);
        if (ownerState) {
            if (ownerState->_lastActivityOrder < matched->_activityOrder) {
                ownerState->_lastActivityOrder = matched->_activityOrder;
            }
            if (ownerState->_deferredPeerInvalidationOrder <= matched->_activityOrder) {
                ownerState->_deferredPeerInvalidationOrder = 0;
            }
            if (ownerState->_suppressedReturnOrder <= matched->_activityOrder) {
                ownerState->_suppressedReturnOrder = 0;
                ownerState->_suppressedReturnRoot = nil;
            }
        }
        toSettle = MPInvalidateOtherScenesLocked(t, matched->_sceneKey, matched->_activityOrder);
    }
    if (matched) {
        MPClearStaleSuppressedReturnsLocked(t);
    }
    [t->_lock unlock];
    if (toSettle.count > 0) {
        MPSettleDeferredScenes(t, toSettle);
    }
}

static void MPPerformClaimRollback(__unsafe_unretained MPAutoScreenTracker *t,
                                   uint64_t token,
                                   __unsafe_unretained UIViewController * _Nullable controller,
                                   __unsafe_unretained UIWindowScene * _Nullable scene) {
    UIWindowScene *resolvedScene = scene ?: controller.viewIfLoaded.window.windowScene;
    uintptr_t explicitKey = MPSceneKey(resolvedScene);
    UIViewController *targetController = nil;
    BOOL didMatch = NO;

    [t->_lock lock];
    MPAutoScreenPendingClaim *removedPending = nil;
    for (NSInteger i = (NSInteger)t->_pendingSwiftUIClaims.count - 1; i >= 0; i--) {
        if (t->_pendingSwiftUIClaims[(NSUInteger)i]->_token == token) {
            removedPending = t->_pendingSwiftUIClaims[(NSUInteger)i];
            [t->_pendingSwiftUIClaims removeObjectAtIndex:(NSUInteger)i];
            break;
        }
    }
    if (removedPending && t->_stateGeneration == removedPending->_generation) {
        MPAutoScreenSceneState *pendingState = MPFindStateLocked(t, removedPending->_sceneKey);
        if (pendingState && pendingState->_lastActivityOrder == removedPending->_activityOrder) {
            pendingState->_lastActivityOrder = removedPending->_prevActivityOrder;
        }
    }
    MPAutoScreenSceneState *matchedState = MPFindMatchingStateLocked(t, MPFindStateLocked(t, explicitKey), 0, token, nil, nil, nil);
    if (matchedState) {
        if (matchedState->_activeClaim && matchedState->_activeClaim->_claimToken == token) {
            targetController = matchedState->_activeClaim->_controller ?: controller;
            matchedState->_activeClaim = nil;
            didMatch = YES;
        }
        for (NSUInteger i = 0, n = matchedState->_presentedClaims.count; i < n; i++) {
            MPAutoScreenClaimRecord *rec = matchedState->_presentedClaims[i];
            if (rec->_claimToken == token) {
                if (!targetController) targetController = rec->_controller ?: controller;
                [matchedState->_presentedClaims removeObjectAtIndex:i];
                didMatch = YES;
                break;
            }
        }
        for (NSUInteger i = 0, n = matchedState->_suspendedClaims.count; i < n; i++) {
            MPAutoScreenClaimRecord *rec = matchedState->_suspendedClaims[i];
            if (rec->_claimToken == token) {
                if (!targetController) targetController = rec->_controller ?: controller;
                [matchedState->_suspendedClaims removeObjectAtIndex:i];
                didMatch = YES;
                break;
            }
        }
        if (matchedState->_emissionId == token) {
            if (!targetController) {
                UIViewController *owner = matchedState->_committedClaim ? matchedState->_committedClaim->_controller : nil;
                targetController = owner ?: matchedState->_activeController ?: controller;
            }
            MPStateClear(matchedState, NO);
            didMatch = YES;
        }
    }
    BOOL shouldReschedule = didMatch && t->_enabled;
    NSMutableArray<MPAutoScreenDeferredSettle *> *toSettle = nil;
    if (removedPending && t->_stateGeneration == removedPending->_generation) {
        MPAutoScreenSceneState *pendingState = MPFindStateLocked(t, removedPending->_sceneKey);
        if (pendingState && pendingState->_deferredPeerInvalidationOrder > 0) {
            if (pendingState->_lastActivityOrder > pendingState->_deferredPeerInvalidationOrder) {
                pendingState->_deferredPeerInvalidationOrder = 0;
            } else if (!MPHasNewerPendingClaimLocked(t, pendingState->_key, pendingState->_deferredPeerInvalidationOrder)) {
                uint64_t deferredPeerOrder = pendingState->_deferredPeerInvalidationOrder;
                pendingState->_deferredPeerInvalidationOrder = 0;
                if (t->_enabled) {
                    MPAutoScreenDeferredSettle *target = MPInvalidateSceneStateLocked(pendingState, deferredPeerOrder);
                    if (target) {
                        toSettle = [[NSMutableArray alloc] initWithObjects:target, nil];
                    }
                }
            }
        }
    }
    MPClearStaleSuppressedReturnsLocked(t);
    [t->_lock unlock];

    if (toSettle.count > 0) {
        MPSettleDeferredScenes(t, toSettle);
    }
    if (shouldReschedule && targetController) {
        MPScheduleSettleForWindow(t, targetController.viewIfLoaded.window, resolvedScene, targetController);
    }
}

static void MPScheduleSettleWithActiveRequirement(__unsafe_unretained MPAutoScreenTracker *t,
                                                  __unsafe_unretained UIWindowScene * _Nullable scene,
                                                  __unsafe_unretained UIViewController * _Nullable rootHint,
                                                  BOOL requireActive) {
    uintptr_t key = MPSceneKey(scene);
    UIWindow *hintWindow = rootHint.viewIfLoaded.window;
    [t->_lock lock];
    uint64_t gen = t->_stateGeneration;
    MPAutoScreenSceneState *s = MPStateLocked(t, key);
    MPStateRecordContainerLocked(s, scene, hintWindow);
    if (++t->_settleSequence == 0) t->_settleSequence = 1;
    uint64_t token = t->_settleSequence;
    BOOL effectiveRequireActive = requireActive && !(s->_hasPendingSettle && !s->_pendingSettleRequiresActive);
    s->_settleToken = token;
    s->_hasPendingSettle = YES;
    s->_pendingSettleRequiresActive = effectiveRequireActive;
    [t->_lock unlock];

    __weak MPAutoScreenTracker *weakSelf = t;
    __weak UIWindowScene *weakScene = scene;
    __weak UIViewController *weakHint = rootHint;
    dispatch_async(dispatch_get_main_queue(), ^{
        MPAutoScreenTracker *strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf->_lock lock];
        BOOL shouldRun = NO;
        if (strongSelf->_stateGeneration == gen) {
            MPAutoScreenSceneState *st = MPFindStateLocked(strongSelf, key);
            if (st && st->_settleToken == token) {
                st->_hasPendingSettle = NO;
                st->_pendingSettleRequiresActive = NO;
                shouldRun = YES;
            }
        }
        [strongSelf->_lock unlock];
        if (!shouldRun) return;

        UIWindowScene *strongScene = weakScene;
        UIViewController *strongHint = weakHint;
        UIViewController *resolvedRoot = nil;
        if (strongScene) {
            if (effectiveRequireActive && strongScene.activationState != UISceneActivationStateForegroundActive) return;
            if (!MPIsEligibleScene(strongScene)) return;
            NSArray<UIWindow *> *sceneWindows = strongScene.windows;
            UIWindow *hintWindow = strongHint.viewIfLoaded.window;
            if (hintWindow && !MPWindowsContain(sceneWindows, hintWindow) &&
                !hintWindow.isHidden && hintWindow.windowLevel == UIWindowLevelNormal &&
                hintWindow.windowScene == strongScene) {
                resolvedRoot = hintWindow.rootViewController ?: strongHint;
            } else {
                resolvedRoot = MPPrimaryWindow(sceneWindows).rootViewController;
            }
        } else {
            NSArray<UIWindow *> *legacy = MPLegacyWindows(MPSharedApp());
            UIWindow *hintWindow = strongHint.viewIfLoaded.window;
            resolvedRoot = (legacy && hintWindow && MPWindowsContain(legacy, hintWindow))
                ? MPPrimaryWindow(legacy).rootViewController : strongHint;
        }
        if (resolvedRoot) [strongSelf evaluateVisibleScreenNowWithRoot:resolvedRoot scene:strongScene];
    });
}

static void MPScheduleSettle(__unsafe_unretained MPAutoScreenTracker *t, __unsafe_unretained UIWindowScene * _Nullable scene, __unsafe_unretained UIViewController * _Nullable rootHint) {
    MPScheduleSettleWithActiveRequirement(t, scene, rootHint, NO);
}

static void MPEvaluateInitialIfNeeded(__unsafe_unretained MPAutoScreenTracker * _Nullable t) {
    if (!t || ![NSThread isMainThread] || !MPCanTrackNow(t)) return;
    UIApplication *app = MPSharedApp();
    [t->_lock lock];
    BOOL alreadyLogged = t->_hasLoggedInitialScreenInSession;
    [t->_lock unlock];
    if (alreadyLogged) return;

    BOOL hasWindowScene = MPConnectedWindowScenes(app).count > 0;
    UIWindowScene *targetScene = nil;
    UIViewController *targetRoot = nil;
    NSArray<UIWindow *> *legacy = nil;
    if (hasWindowScene) {
        targetScene = MPEligibleWindowScene(app);
        if (targetScene) targetRoot = MPPrimaryWindow(targetScene.windows).rootViewController;
    } else if (app && app.applicationState != UIApplicationStateBackground) {
        legacy = MPLegacyWindows(app);
        if (legacy) targetRoot = MPPrimaryWindow(legacy).rootViewController;
    }
    {
        NSMutableArray *candidateScenes = nil;
        NSMutableArray *candidateWindows = nil;
        NSMutableArray *candidateHosts = nil;
        [t->_lock lock];
        if (t->_enabled) {
            for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
                MPAutoScreenWrapperRouteRecord *rec = cur->_wrapperRoute;
                if (!rec) continue;
                if (rec->_hadHostController && rec->_hostController == nil) {
                    cur->_wrapperRoute = nil;
                    continue;
                }
                if (!(rec->_needsReemit || !rec->_hasEmitted) || rec->_name.length == 0) continue;
                if (cur->_scene != nil || !hasWindowScene) {
                    if (!candidateScenes) {
                        candidateScenes = [[NSMutableArray alloc] init];
                        candidateWindows = [[NSMutableArray alloc] init];
                        candidateHosts = [[NSMutableArray alloc] init];
                    }
                    [candidateScenes addObject:cur->_scene ?: (id)[NSNull null]];
                    [candidateWindows addObject:cur->_window ?: (id)[NSNull null]];
                    [candidateHosts addObject:rec->_hostController ?: (id)[NSNull null]];
                }
            }
        }
        [t->_lock unlock];
        BOOL ambiguousConnectedScenes = NO;
        if (hasWindowScene && targetScene == nil) {
            NSInteger eligCount = 0;
            BOOL (^override)(UIWindowScene *) = sIsWindowSceneEligibleOverride;
            for (UIWindowScene *ws in MPConnectedWindowScenes(app)) {
                if (override) {
                    if (override(ws)) eligCount++;
                } else if ([ws.session.role isEqualToString:UIWindowSceneSessionRoleApplication] &&
                           (ws.activationState == UISceneActivationStateForegroundActive ||
                            ws.activationState == UISceneActivationStateForegroundInactive)) {
                    eligCount++;
                }
            }
            ambiguousConnectedScenes = (eligCount > 1);
        }
        UIWindowScene *matchedScene = nil;
        UIViewController *matchedRoot = nil;
        NSInteger matchedCount = 0;
        for (NSUInteger i = 0; i < candidateScenes.count; i++) {
            id rawScene = candidateScenes[i];
            id rawWindow = candidateWindows[i];
            id rawHost = candidateHosts[i];
            UIWindowScene *sc = (rawScene != [NSNull null]) ? (UIWindowScene *)rawScene : nil;
            UIViewController *hostVC = (rawHost != [NSNull null]) ? (UIViewController *)rawHost : nil;
            UIWindow *w = (rawWindow != [NSNull null]) ? (UIWindow *)rawWindow : hostVC.viewIfLoaded.window;
            if (w == nil) continue;
            if (targetRoot != nil && hostVC != nil && MPIsInRootHierarchy(hostVC, targetRoot)) continue;
            if (sc != nil) {
                if (ambiguousConnectedScenes || (targetScene != nil && sc != targetScene)) continue;
                if (!MPIsEligibleScene(sc) || w.windowScene != sc) continue;
                if (sc == targetScene && MPWindowsContain(sc.windows, w)) continue;
            } else {
                if (hasWindowScene || (app && app.applicationState == UIApplicationStateBackground)) continue;
                if (legacy && MPWindowsContain(legacy, w)) continue;
            }
            if (w.isHidden || w.windowLevel != UIWindowLevelNormal || w.rootViewController == nil) continue;
            matchedScene = sc;
            matchedRoot = w.rootViewController;
            matchedCount++;
        }
        if (matchedCount == 1) {
            targetScene = matchedScene;
            targetRoot = matchedRoot;
        }
    }
    if (!targetRoot) {
        if (hasWindowScene || (app && app.applicationState == UIApplicationStateBackground)) {
            return;
        }
        MPAutoScreenWrapperRouteRecord *pendingWrapper = nil;
        uintptr_t pendingKey = 0;
        UIViewController *pendingController = nil;
        UIWindowScene *pendingScene = nil;
        uint64_t emitId = 0;
        uint64_t evalGen = 0;
        BOOL previousHasLogged = NO;
        void (^emitWrapper)(NSString *, NSDictionary<NSString *, id> *, UIViewController * _Nullable, UIWindowScene * _Nullable, void (^)(BOOL)) = nil;
        void (^emitAuto)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)) = nil;
        MPStateMachine_PRIVATE *sm = nil;
        BOOL hasSM = NO;
        NSMutableArray<MPAutoScreenWrapperRouteRecord *> *candidates = nil;
        [t->_lock lock];
        if (t->_enabled) {
            for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
                MPAutoScreenWrapperRouteRecord *rec = cur->_wrapperRoute;
                if (!rec) continue;
                if (rec->_hadHostController && rec->_hostController == nil) {
                    cur->_wrapperRoute = nil;
                    continue;
                }
                if (cur->_scene != nil) continue;
                if ((rec->_needsReemit || !rec->_hasEmitted) && rec->_name.length > 0) {
                    if (!candidates) candidates = [[NSMutableArray alloc] init];
                    [candidates addObject:rec];
                }
            }
        }
        [t->_lock unlock];

        MPAutoScreenWrapperRouteRecord *eligibleCandidate = nil;
        for (MPAutoScreenWrapperRouteRecord *rec in candidates) {
            UIViewController *candidateHost = rec->_hostController;
            if (candidateHost != nil &&
                (MPControllerOrAncestorHasNoTrack(t, candidateHost, nil) ||
                 MPIsBlockedByPresentedController(t, candidateHost) ||
                 (candidateHost.isViewLoaded && candidateHost.view.window != nil && !MPIsControllerVisible(candidateHost)))) {
                continue;
            }
            eligibleCandidate = rec;
            break;
        }
        if (!eligibleCandidate) return;

        NSDictionary<NSString *, id> *pendingEmitAttrs = nil;
        uint64_t activityOrder = 0;
        uint64_t prevActivityOrder = 0;
        [t->_lock lock];
        if (t->_enabled) {
            for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
                MPAutoScreenWrapperRouteRecord *rec = cur->_wrapperRoute;
                if (rec != eligibleCandidate) continue;
                if (rec->_hadHostController && rec->_hostController == nil) {
                    cur->_wrapperRoute = nil;
                    break;
                }
                if (cur->_scene == nil && (rec->_needsReemit || !rec->_hasEmitted) && rec->_name.length > 0) {
                    if (++t->_emissionSequence == 0) t->_emissionSequence = 1;
                    emitId = t->_emissionSequence;
                    evalGen = t->_stateGeneration;
                    previousHasLogged = t->_hasLoggedInitialScreenInSession;
                    pendingEmitAttrs = rec->_attributes;
                    rec->_attributes = MPWrapperAttributesWithoutScreenViewId(pendingEmitAttrs);
                    rec->_emissionId = emitId;
                    rec->_hasEmitted = YES;
                    rec->_needsReemit = NO;
                    pendingWrapper = rec;
                    pendingKey = cur->_key;
                    pendingController = rec->_hostController;
                    pendingScene = cur->_scene;
                    cur->_activeController = pendingController;
                    cur->_activeScreenName = [rec->_name copy];
                    cur->_emissionId = emitId;
                    MPClearDismissedRouteLocked(cur);
                    cur->_committedClaim = nil;
                    t->_hasLoggedInitialScreenInSession = YES;
                    activityOrder = MPBeginPendingAutoEmissionLocked(t, cur, emitId, evalGen, &prevActivityOrder);
                    emitWrapper = t->_emitWrapperScreen;
                    emitAuto = t->_emitAutomaticScreen;
                    sm = t->_stateMachine;
                    hasSM = t->_hasStateMachine;
                }
                break;
            }
        }
        [t->_lock unlock];
        if (pendingWrapper) {
            MPDispatchWrapperEmission(
                t, pendingKey, emitId, evalGen, previousHasLogged,
                activityOrder, prevActivityOrder,
                pendingWrapper->_name, pendingWrapper->_routeKey, pendingEmitAttrs,
                pendingController, pendingScene,
                emitWrapper, emitAuto, sm, hasSM
            );
        }
        return;
    }
    uintptr_t key = MPSceneKey(targetScene);
    [t->_lock lock];
    MPAutoScreenSceneState *st = MPFindStateLocked(t, key);
    BOOL hasPending = st ? st->_hasPendingSettle : NO;
    [t->_lock unlock];
    if (!hasPending) MPScheduleSettle(t, targetScene, targetRoot);
}

static void MPInitializeAppearanceTrackingState(void) {
    static dispatch_once_t stateOnceToken;
    dispatch_once(&stateOnceToken, ^{
        sAppearanceLock = [[NSLock alloc] init];
        sAppearedControllers = [NSHashTable hashTableWithOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality)];
        sLifecycleSeenControllers = [NSHashTable hashTableWithOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality)];
        sViewDidAppearWaiters = [NSMapTable weakToStrongObjectsMapTable];
    });
}

static void MPCompleteViewDidAppearWaiters(UIViewController *vc) {
    if (!sAppearanceLock) return;
    NSMutableArray<MPViewDidAppearWaiter *> *ready = nil;
    [sAppearanceLock lock];
    [sLifecycleSeenControllers addObject:vc];
    [sAppearedControllers addObject:vc];
    NSMutableArray<MPViewDidAppearWaiter *> *waiters = [sViewDidAppearWaiters objectForKey:vc];
    if (waiters.count > 0) {
        ready = [[NSMutableArray alloc] initWithCapacity:waiters.count];
        for (MPViewDidAppearWaiter *waiter in waiters) {
            if (!waiter->_completed) {
                waiter->_completed = YES;
                [ready addObject:waiter];
            }
        }
        [sViewDidAppearWaiters removeObjectForKey:vc];
    }
    [sAppearanceLock unlock];
    for (MPViewDidAppearWaiter *waiter in ready) {
        void (^cb)(BOOL) = waiter->_completion;
        waiter->_completion = nil;
        if (cb) cb(YES);
    }
}

static void MPRecordViewDidDisappear(UIViewController *vc) {
    if (!sAppearanceLock) return;
    [sAppearanceLock lock];
    [sLifecycleSeenControllers addObject:vc];
    [sAppearedControllers removeObject:vc];
    [sAppearanceLock unlock];
}

static BOOL MPViewAppearsVisibleInWindow(UIView *view, UIWindow *window) {
    if (!view || !window || window.isHidden) return NO;
    UIView *current = view;
    while (current) {
        if (current.isHidden || current.alpha <= 0.01) {
            return NO;
        }
        if (current == window) {
            return YES;
        }
        current = current.superview;
    }
    return NO;
}

static BOOL MPControllerAppearsSettledForSeeding(UIViewController *vc, UIWindow *window) {
    if (!vc || !vc.isViewLoaded) return NO;
    if (vc.isBeingPresented ||
        vc.isBeingDismissed ||
        vc.isMovingToParentViewController ||
        vc.isMovingFromParentViewController ||
        vc.transitionCoordinator != nil) {
        return NO;
    }
    return MPViewAppearsVisibleInWindow(vc.view, window);
}

static BOOL MPControllerIsSettledInWindow(UIViewController *vc) {
    return vc != nil && vc.isViewLoaded && MPControllerAppearsSettledForSeeding(vc, vc.view.window);
}

static BOOL MPControllerHasLifecycleBeenSeen(UIViewController *vc) {
    if (!vc) return NO;
    MPInitializeAppearanceTrackingState();
    [sAppearanceLock lock];
    BOOL seen = [sLifecycleSeenControllers containsObject:vc];
    [sAppearanceLock unlock];
    return seen;
}

static void MPCollectSettledControllers(UIViewController *vc,
                                        UIWindow *window,
                                        NSHashTable<UIViewController *> *visited,
                                        NSMutableArray<UIViewController *> *toSeed,
                                        NSUInteger depth) {
    if (!vc || depth >= 32 || [visited containsObject:vc]) return;
    [visited addObject:vc];

    UIViewController *presented = vc.presentedViewController;
    if (presented && !presented.isBeingDismissed) {
        MPCollectSettledControllers(presented, window, visited, toSeed, depth + 1);
    }

    BOOL settled = MPControllerAppearsSettledForSeeding(vc, window);
    if (settled) {
        [toSeed addObject:vc];
    } else if (vc.isBeingPresented ||
               vc.isBeingDismissed ||
               vc.isMovingToParentViewController ||
               vc.isMovingFromParentViewController ||
               vc.transitionCoordinator != nil) {
        return;
    }

    if ([vc isKindOfClass:[UINavigationController class]]) {
        UINavigationController *nav = (UINavigationController *)vc;
        MPCollectSettledControllers(nav.topViewController, window, visited, toSeed, depth + 1);
        return;
    }
    if ([vc isKindOfClass:[UITabBarController class]]) {
        UITabBarController *tab = (UITabBarController *)vc;
        MPCollectSettledControllers(tab.selectedViewController, window, visited, toSeed, depth + 1);
        return;
    }
    if ([vc isKindOfClass:[UISplitViewController class]]) {
        for (UIViewController *child in ((UISplitViewController *)vc).viewControllers) {
            MPCollectSettledControllers(child, window, visited, toSeed, depth + 1);
        }
        return;
    }
#if !TARGET_OS_TV
    if ([vc isKindOfClass:[UIPageViewController class]]) {
        for (UIViewController *page in ((UIPageViewController *)vc).viewControllers) {
            MPCollectSettledControllers(page, window, visited, toSeed, depth + 1);
        }
        return;
    }
#endif
    if (settled) {
        for (UIViewController *child in vc.childViewControllers) {
            MPCollectSettledControllers(child, window, visited, toSeed, depth + 1);
        }
    }
}

static void MPSeedAlreadyVisibleControllers(void) {
    if ([MPStateMachine_PRIVATE isAppExtension] || ![NSThread isMainThread]) return;
    MPInitializeAppearanceTrackingState();
    UIApplication *app = MPSharedApp();
    if (!app) return;
    NSMutableArray<UIWindow *> *windows = [[NSMutableArray alloc] init];
    NSArray<UIWindowScene *> *scenes = MPConnectedWindowScenes(app);
    if (scenes.count > 0) {
        for (UIWindowScene *scene in scenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive &&
                scene.activationState != UISceneActivationStateForegroundInactive) {
                continue;
            }
            for (UIWindow *window in scene.windows) {
                if (window && !window.isHidden && window.rootViewController != nil) {
                    [windows addObject:window];
                }
            }
        }
    } else {
        NSArray<UIWindow *> *legacy = MPLegacyWindows(app);
        for (UIWindow *window in legacy) {
            if (window && !window.isHidden && window.rootViewController != nil) {
                [windows addObject:window];
            }
        }
    }
    if (windows.count == 0) return;
    NSHashTable<UIViewController *> *visited =
        [NSHashTable hashTableWithOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality)];
    NSMutableArray<UIViewController *> *toSeed = [[NSMutableArray alloc] init];
    for (UIWindow *window in windows) {
        MPCollectSettledControllers(window.rootViewController, window, visited, toSeed, 0);
    }
    if (toSeed.count == 0) return;
    [sAppearanceLock lock];
    for (UIViewController *vc in toSeed) {
        if (![sLifecycleSeenControllers containsObject:vc]) {
            [sAppearedControllers addObject:vc];
        }
    }
    [sAppearanceLock unlock];
}

static void MPSwizzleLifecycle(SEL selector, BOOL isAppear) {
    Method method = class_getInstanceMethod([UIViewController class], selector);
    if (!method) return;
    typedef void (*ViewLifecycleIMP)(id, SEL, BOOL);
    ViewLifecycleIMP original = (ViewLifecycleIMP)method_getImplementation(method);
    IMP replacement = imp_implementationWithBlock(^(id receiver, BOOL animated) {
        original(receiver, selector, animated);
        if ([receiver isKindOfClass:[UIViewController class]]) {
            UIViewController *vc = (UIViewController *)receiver;
            if (isAppear) {
                [[MPAutoScreenTracker shared] handleViewDidAppear:vc];
                MPCompleteViewDidAppearWaiters(vc);
            } else {
                MPRecordViewDidDisappear(vc);
                [[MPAutoScreenTracker shared] handleViewDidDisappear:vc];
            }
        }
    });
    method_setImplementation(method, replacement);
}

static void MPInstallHooksOnce(void) {
    MPInitializeAppearanceTrackingState();
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        MPSwizzleLifecycle(@selector(viewDidAppear:), YES);
        MPSwizzleLifecycle(@selector(viewDidDisappear:), NO);
        if ([NSThread isMainThread]) {
            MPSeedAlreadyVisibleControllers();
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                MPSeedAlreadyVisibleControllers();
            });
        }
    });
}

// MARK: - Public ObjC API

+ (MPAutoScreenTracker *)shared {
    static MPAutoScreenTracker *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [[MPAutoScreenTracker alloc] init]; });
    return instance;
}

+ (NSString *)autoPageViewAttributeKey {
    return @"is_auto_page_view";
}

+ (nullable BOOL (^)(UIWindowScene *))isWindowSceneEligibleOverride {
    return sIsWindowSceneEligibleOverride;
}

+ (void)setIsWindowSceneEligibleOverride:(nullable BOOL (^)(UIWindowScene *))override {
    sIsWindowSceneEligibleOverride = [override copy];
}

+ (nullable NSArray<UIWindowScene *> * (^)(UIApplication *))connectedWindowScenesOverride {
    return sConnectedWindowScenesOverride;
}

+ (void)setConnectedWindowScenesOverride:(nullable NSArray<UIWindowScene *> * (^)(UIApplication *))override {
    sConnectedWindowScenesOverride = [override copy];
}

+ (NSTimeInterval)wrapperMissingRouteWarningDelayOverride {
    return sWrapperMissingRouteWarningDelayOverride;
}

+ (void)setWrapperMissingRouteWarningDelayOverride:(NSTimeInterval)override {
    sWrapperMissingRouteWarningDelayOverride = override;
}

+ (NSTimeInterval)earlyPlacementAppearTimeoutOverride {
    return sEarlyPlacementAppearTimeoutOverride;
}

+ (void)setEarlyPlacementAppearTimeoutOverride:(NSTimeInterval)override {
    sEarlyPlacementAppearTimeoutOverride = override;
}

+ (void)installAppearanceHooksIfNeeded {
    if ([MPStateMachine_PRIVATE isAppExtension]) {
        return;
    }
    MPInstallHooksOnce();
}

+ (void)seedAlreadyVisibleControllers {
    MPSeedAlreadyVisibleControllers();
}

+ (BOOL)hasViewControllerAppeared:(UIViewController *)viewController {
    if (!viewController) return NO;
    MPInitializeAppearanceTrackingState();
    [sAppearanceLock lock];
    BOOL appeared = [sAppearedControllers containsObject:viewController];
    [sAppearanceLock unlock];
    return appeared;
}

+ (void)waitForViewDidAppear:(UIViewController *)viewController
                     timeout:(NSTimeInterval)timeout
                  completion:(void (^)(BOOL appeared))completion {
    if (!completion) return;
    if (!viewController) {
        completion(NO);
        return;
    }
    MPInitializeAppearanceTrackingState();
    MPViewDidAppearWaiter *waiter = [[MPViewDidAppearWaiter alloc] init];
    waiter->_completion = [completion copy];
    BOOL alreadyAppeared = NO;
    [sAppearanceLock lock];
    if ([sAppearedControllers containsObject:viewController]) {
        alreadyAppeared = YES;
        waiter->_completed = YES;
    } else {
        NSMutableArray<MPViewDidAppearWaiter *> *list = [sViewDidAppearWaiters objectForKey:viewController];
        if (!list) {
            list = [[NSMutableArray alloc] init];
            [sViewDidAppearWaiters setObject:list forKey:viewController];
        }
        [list addObject:waiter];
    }
    [sAppearanceLock unlock];
    if (alreadyAppeared) {
        void (^cb)(BOOL) = waiter->_completion;
        waiter->_completion = nil;
        if (cb) cb(YES);
        return;
    }
    NSTimeInterval effectiveTimeout = timeout >= 0.0 ? timeout : kMPEarlyPlacementAppearTimeout;
    __weak UIViewController *weakVC = viewController;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(effectiveTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        BOOL timedOut = NO;
        [sAppearanceLock lock];
        if (!waiter->_completed) {
            waiter->_completed = YES;
            timedOut = YES;
            UIViewController *strongVC = weakVC;
            if (strongVC) {
                NSMutableArray<MPViewDidAppearWaiter *> *list = [sViewDidAppearWaiters objectForKey:strongVC];
                [list removeObjectIdenticalTo:waiter];
                if (list.count == 0) {
                    [sViewDidAppearWaiters removeObjectForKey:strongVC];
                }
            }
        }
        [sAppearanceLock unlock];
        if (timedOut) {
            void (^cb)(BOOL) = waiter->_completion;
            waiter->_completion = nil;
            if (cb) cb(NO);
        }
    });
}

+ (void)swiftUIScreenIsOpening:(NSString *)claimId appeared:(BOOL)appeared {
    MPSwiftUIOpening *opening = MPFindSwiftUIOpening(claimId);
    if (!opening) {
        opening = [[MPSwiftUIOpening alloc] init];
        opening.claimId = claimId;
        opening.waiters = [[NSMutableArray alloc] init];
        sSwiftUIOpenings = [MPCurrentSwiftUIOpenings() arrayByAddingObject:opening];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMPSwiftUIScreenOpeningTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MPFinishSwiftUIOpening(MPFindSwiftUIOpening(claimId));
        });
    }
    opening.appeared = opening.appeared || appeared;
}

+ (void)swiftUIScreenWasClaimed:(nullable NSString *)claimId
                     controller:(nullable UIViewController *)controller
                   screenViewId:(nullable NSString *)screenViewId {
    MPSwiftUIOpening *opening = MPFindSwiftUIOpening(claimId);
    opening.appeared = YES;
    opening.claimed = YES;
    opening.controller = controller;
    opening.screenViewId = screenViewId;
    MPFinishSwiftUIOpening(opening);
}

+ (void)swiftUIScreenStoppedOpening:(nullable NSString *)claimId {
    MPFinishSwiftUIOpening(MPFindSwiftUIOpening(claimId));
}

+ (void)resolveEarlyPlacementScreenViewIdWithStateMachine:(id)stateMachine
                                       capturedGeneration:(uint64_t)capturedGeneration
                                               completion:(void (^)(NSString * _Nullable screenViewId))completion {
    NSTimeInterval timeout = sEarlyPlacementAppearTimeoutOverride >= 0.0
        ? sEarlyPlacementAppearTimeoutOverride
        : kMPEarlyPlacementAppearTimeout;
    [self resolveEarlyPlacementScreenViewIdWithStateMachine:stateMachine
                                         capturedGeneration:capturedGeneration
                                                   deadline:NSProcessInfo.processInfo.systemUptime + timeout
                                                 completion:completion];
}

+ (void)resolveEarlyPlacementScreenViewIdWithStateMachine:(id)stateMachine
                                       capturedGeneration:(uint64_t)capturedGeneration
                                                 deadline:(CFTimeInterval)deadline
                                               completion:(void (^)(NSString * _Nullable screenViewId))completion {
    if (!completion) return;
    id<MPStateMachineProtocol> sm = stateMachine;
    // SwiftUI builds a page before it runs any `onAppear` on it, so the page of this offer is in the list already.
    NSArray<MPSwiftUIOpening *> *requestOpenings = [NSThread isMainThread] ? MPCurrentSwiftUIOpenings() : nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!MPIsEarlyPlacementCurrent(sm, capturedGeneration)) {
            completion(nil);
            return;
        }
        NSArray<MPSwiftUIOpening *> *openings = MPAppearedOpenings(requestOpenings ?: MPCurrentSwiftUIOpenings());
        if (openings.count > 1) {
            // Two pages are opening: the offer can belong to either of them.
            completion(nil);
            return;
        }
        MPSwiftUIOpening *opening = openings.firstObject;
        if (opening) {
            MPWaitForSwiftUIOpening(opening, deadline, ^{
                BOOL isAmbiguous = NO;
                MPEarlyPlacementTopController(sm, &isAmbiguous, NULL);
                completion(!isAmbiguous && MPIsEarlyPlacementCurrent(sm, capturedGeneration) ? opening.screenViewId : nil);
            });
            return;
        }
        if (![(id)sm respondsToSelector:@selector(mp_topVisibleControllerForEarlyPlacement:isOverlay:)]) {
            completion([sm resolvePlacementScreenViewIdWithCallerId:nil]);
            return;
        }
        BOOL isAmbiguous = NO;
        BOOL isOverlay = NO;
        UIViewController *topVC = MPEarlyPlacementTopController(sm, &isAmbiguous, &isOverlay);
        if (isAmbiguous || topVC == nil) {
            completion(nil);
            return;
        }
        if (isOverlay ||
            [self hasViewControllerAppeared:topVC] ||
            (!MPControllerHasLifecycleBeenSeen(topVC) && MPControllerIsSettledInWindow(topVC))) {
            completion([sm resolvePlacementScreenViewIdWithCallerId:nil]);
            return;
        }
        NSTimeInterval remaining = deadline - NSProcessInfo.processInfo.systemUptime;
        if (remaining <= 0.0) {
            completion(nil);
            return;
        }
        __weak UIViewController *weakTop = topVC;
        [self waitForViewDidAppear:topVC timeout:remaining completion:^(BOOL appeared) {
            void (^finish)(void) = ^{
                if (!MPIsEarlyPlacementCurrent(sm, capturedGeneration)) {
                    completion(nil);
                    return;
                }
                BOOL nowAmbiguous = NO;
                UIViewController *nowTop = MPEarlyPlacementTopController(sm, &nowAmbiguous, NULL);
                UIViewController *expectedTop = weakTop;
                if (nowAmbiguous || nowTop == nil || expectedTop == nil || nowTop != expectedTop) {
                    completion(nil);
                    return;
                }
                if (!MPControllerIsSettledInWindow(nowTop) &&
                    (!appeared || NSProcessInfo.processInfo.systemUptime > deadline)) {
                    completion(nil);
                    return;
                }
                NSString *screenViewId = [sm resolvePlacementScreenViewIdWithCallerId:nil];
                NSArray<MPSwiftUIOpening *> *lateOpenings = MPAppearedOpenings(MPCurrentSwiftUIOpenings());
                if (lateOpenings.count == 0) {
                    completion(screenViewId);
                    return;
                }
                if (lateOpenings.count > 1) {
                    completion(nil);
                    return;
                }
                // The SwiftUI content of this controller can still wait for its claim. A page on another controller does not count.
                MPSwiftUIOpening *late = lateOpenings.firstObject;
                MPWaitForSwiftUIOpening(late, deadline, ^{
                    if (!late.claimed || !MPIsEarlyPlacementCurrent(sm, capturedGeneration)) {
                        completion(nil);
                        return;
                    }
                    UIViewController *top = weakTop;
                    UIViewController *claimed = late.controller;
                    BOOL isOwnPage = top != nil && claimed != nil &&
                        (MPIsSameOrParentDescendant(claimed, top) || MPIsSameOrParentDescendant(top, claimed));
                    completion(isOwnPage ? late.screenViewId : screenViewId);
                });
            };
            if ([NSThread isMainThread]) {
                finish();
            } else {
                dispatch_async(dispatch_get_main_queue(), finish);
            }
        }];
    });
}

- (instancetype)init {
    if ((self = [super init])) {
        _lock = [[NSLock alloc] init];
        _pendingSwiftUIClaims = [[NSMutableArray alloc] init];
        _pendingAutoEmissions = [[NSMutableArray alloc] init];
        _noTrackCounts = [NSMapTable weakToStrongObjectsMapTable];
        _enabledObservers = [[NSMutableDictionary alloc] init];
        _wrapperRouteScreenViewIds = [[NSMutableDictionary alloc] init];
        _wrapperRouteScreenViewIdOrder = [[NSMutableArray alloc] init];
        _pendingUnattachedWrapperRoutes = [NSMapTable mapTableWithKeyOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality)
                                                                valueOptions:NSPointerFunctionsStrongMemory];
        _wrapperControllerClassCache = [NSMapTable mapTableWithKeyOptions:(NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality)
                                                             valueOptions:NSPointerFunctionsStrongMemory];
        _wrapperViewClassCache = [NSMapTable mapTableWithKeyOptions:(NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality)
                                                       valueOptions:NSPointerFunctionsStrongMemory];
        _retiredStateMachines = [NSHashTable hashTableWithOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality)];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)attachStateMachine:(MPStateMachine_PRIVATE *)stateMachine {
    [_lock lock];
    if (stateMachine != nil) {
        [_retiredStateMachines removeObject:stateMachine];
    }
    if (_hasStateMachine && _stateMachine != stateMachine) {
        MPClearStateLocked(self, YES, YES, NO);
    }
    _stateMachine = stateMachine;
    _hasStateMachine = YES;
    [_lock unlock];
    MPNotifyAutoScreenEnabledObservers(self);
}

- (void)configureCallbacksWithIsOptedOut:(nullable BOOL (^)(void))isOptedOut
                         isManualLatched:(nullable BOOL (^)(void))isManualLatched
                                    emit:(nullable void (^)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)))emit {
    [_lock lock];
    if (isOptedOut) _isOptedOutProvider = [isOptedOut copy];
    if (isManualLatched) _isManualLatchedProvider = [isManualLatched copy];
    if (emit) _emitAutomaticScreen = [emit copy];
    [_lock unlock];
    MPNotifyAutoScreenEnabledObservers(self);
}

- (void)resetManualLatchedProvider {
    [_lock lock];
    _isManualLatchedProvider = nil;
    [_lock unlock];
    MPNotifyAutoScreenEnabledObservers(self);
}

- (void)configureWrapperEmitCallback:(nullable void (^)(NSString *, NSDictionary<NSString *, id> *, UIViewController * _Nullable, UIWindowScene * _Nullable, void (^)(BOOL)))emitWrapper {
    [_lock lock];
    _emitWrapperScreen = [emitWrapper copy];
    [_lock unlock];
}

- (BOOL)isEnabled {
    [_lock lock];
    BOOL v = _enabled;
    [_lock unlock];
    return v;
}

- (BOOL)isAutoScreenTrackingActive {
    return MPCanTrackNow(self);
}

- (nullable id)addAutoScreenEnabledObserver:(void (^)(BOOL active))observer {
    if (!observer) return nil;
    [_lock lock];
    if (++_observerSequence == 0) _observerSequence = 1;
    NSNumber *token = @(_observerSequence);
    _enabledObservers[token] = [observer copy];
    [_lock unlock];
    return token;
}

- (void)removeAutoScreenEnabledObserver:(nullable id)token {
    if (![token isKindOfClass:[NSNumber class]]) return;
    [_lock lock];
    [_enabledObservers removeObjectForKey:(NSNumber *)token];
    [_lock unlock];
}

- (void)notifyAutoScreenActiveStateDidChange {
    MPNotifyAutoScreenEnabledObservers(self);
}

+ (nullable NSDictionary<NSString *, id> *)sanitizedWrapperAttributes:(nullable NSDictionary<NSString *, id> *)attributes {
    return MPDeepCopyWrapperAttributes(attributes);
}

- (BOOL)areHooksInstalled {
    [_lock lock];
    BOOL v = _hooksInstalled;
    [_lock unlock];
    return v;
}

- (void)setEnabled:(BOOL)newEnabled installSwizzles:(BOOL)installSwizzles {
    if ([MPStateMachine_PRIVATE isAppExtension]) {
        [_lock lock];
        _enabled = NO;
        [_lock unlock];
        return;
    }
    [_lock lock];
    BOOL wasEnabled = _enabled;
    _enabled = newEnabled;
    if (newEnabled && installSwizzles) {
        MPInstallHooksOnce();
        _hooksInstalled = YES;
        if (!_observing) {
            _observing = YES;
            NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
            NSNotificationName names[6] = {
                UISceneDidActivateNotification, UIApplicationDidBecomeActiveNotification,
                UIWindowDidBecomeKeyNotification, UIWindowDidBecomeHiddenNotification,
                UISceneDidEnterBackgroundNotification, UISceneDidDisconnectNotification
            };
            SEL sels[6] = {
                @selector(handleSceneDidActivate:), @selector(handleSceneDidActivate:),
                @selector(handleWindowDidBecomeKey:), @selector(handleWindowDidBecomeKey:),
                @selector(handleSceneDidEnterBackground:), @selector(handleSceneDidDisconnect:)
            };
            for (int i = 0; i < 6; i++) {
                [nc addObserver:self selector:sels[i] name:names[i] object:nil];
            }
        }
    }
    BOOL shouldEvaluateInitial = newEnabled && !wasEnabled && !_hasLoggedInitialScreenInSession;
    if (!newEnabled) {
        MPClearStateLocked(self, YES, NO, YES);
        if (_observing) {
            _observing = NO;
            [[NSNotificationCenter defaultCenter] removeObserver:self];
        }
    }
    [_lock unlock];
    MPNotifyAutoScreenEnabledObservers(self);
    if (shouldEvaluateInitial) [self reEvaluateVisibleScreenIfEnabled];
}

- (void)reEvaluateVisibleScreenIfEnabled {
    if (!self.isEnabled) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{ MPEvaluateInitialIfNeeded(weakSelf); });
}

- (void)resetSessionState {
    [_lock lock];
    _hasLoggedMissingRouteWrapperWarning = NO;
    _hasLoggedMissingSwiftUIScreenWarning = NO;
    MPClearStateLocked(self, YES, YES, YES);
    [_lock unlock];
}

- (void)resetWorkspaceState {
    [_lock lock];
    _hasLoggedMissingRouteWrapperWarning = NO;
    _hasLoggedMissingSwiftUIScreenWarning = NO;
    if (_hasStateMachine) {
        if (_stateMachine != nil) {
            [_retiredStateMachines addObject:_stateMachine];
        }
        _stateMachine = nil;
        _enabled = NO;
        if (_observing) {
            _observing = NO;
            [[NSNotificationCenter defaultCenter] removeObserver:self];
        }
    }
    MPClearStateLocked(self, YES, YES, NO);
    [_lock unlock];
    MPNotifyAutoScreenEnabledObservers(self);
}

- (void)resetAllState {
    [_lock lock];
    _hasLoggedMissingRouteWrapperWarning = NO;
    _hasLoggedMissingSwiftUIScreenWarning = NO;
    [_retiredStateMachines removeAllObjects];
    MPClearStateLocked(self, NO, NO, NO);
    [_lock unlock];
    MPNotifyAutoScreenEnabledObservers(self);
}

- (void)reportWrapperRouteWithName:(nullable NSString *)screenName
                          routeKey:(nullable NSString *)routeKey
                        attributes:(nullable NSDictionary<NSString *, id> *)attributes
                        controller:(UIViewController *)controller
                             scene:(nullable UIWindowScene *)scene {
    [self reportWrapperRouteWithName:screenName
                            routeKey:routeKey
                          attributes:attributes
                          controller:controller
                               scene:scene
                        stateMachine:nil];
}

- (void)reportWrapperRouteWithName:(nullable NSString *)screenName
                          routeKey:(nullable NSString *)routeKey
                        attributes:(nullable NSDictionary<NSString *, id> *)attributes
                        controller:(UIViewController *)controller
                             scene:(nullable UIWindowScene *)scene
                      stateMachine:(nullable MPStateMachine_PRIVATE *)expectedStateMachine {
    if (![NSThread isMainThread]) {
        MPILogDebug(@"Ignoring wrapper route report: must be called on the main thread.");
        return;
    }

    [_lock lock];
    if (expectedStateMachine != nil) {
        if ([_retiredStateMachines containsObject:expectedStateMachine]) {
            [_lock unlock];
            return;
        }
        if (_hasStateMachine && _stateMachine != nil && _stateMachine != expectedStateMachine) {
            [_lock unlock];
            return;
        }
    }
    [_lock unlock];

    NSString *copiedRouteKey = ([routeKey isKindOfClass:[NSString class]] &&
        [routeKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length > 0)
        ? [routeKey copy]
        : nil;
    if (![controller isKindOfClass:[UIViewController class]]) {
        MPILogDebug(@"Ignoring wrapper route report: host controller is required.");
        if (copiedRouteKey) {
            [_lock lock];
            MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, nil, 0);
            [_lock unlock];
        }
        return;
    }
    if (![screenName isKindOfClass:[NSString class]] || screenName.length == 0) {
        if (copiedRouteKey) {
            [_lock lock];
            MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, controller, 0);
            [_lock unlock];
        }
        return;
    }
    if ([MPStateMachine_PRIVATE isAppExtension]) {
        if (copiedRouteKey) {
            [_lock lock];
            MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, controller, 0);
            [_lock unlock];
        }
        return;
    }

    [_lock lock];
    if (expectedStateMachine != nil) {
        if ([_retiredStateMachines containsObject:expectedStateMachine]) {
            [_lock unlock];
            return;
        }
        if (_hasStateMachine && _stateMachine != nil) {
            if (_stateMachine != expectedStateMachine) {
                [_lock unlock];
                return;
            }
        } else {
            _stateMachine = expectedStateMachine;
            _hasStateMachine = YES;
        }
    }
    BOOL active = _enabled;
    BOOL (^optedOut)(void) = _isOptedOutProvider;
    BOOL (^manualLatched)(void) = _isManualLatchedProvider;
    MPStateMachine_PRIVATE *sm = _stateMachine;
    BOOL hasSM = _hasStateMachine;
    [_lock unlock];

    BOOL isOptedOut = optedOut ? optedOut() : (hasSM ? (sm ? sm.optOut : YES) : NO);
    if (isOptedOut) {
        if (copiedRouteKey) {
            [_lock lock];
            MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, controller, 0);
            [_lock unlock];
        }
        return;
    }

    BOOL isLatched = manualLatched ? manualLatched() : (sm ? [sm isManualScreenLoggingLatched] : NO);
    if (isLatched) {
        if (copiedRouteKey) {
            [_lock lock];
            MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, controller, 0);
            [_lock unlock];
        }
        if (active) {
            BOOL shouldLogWarning = NO;
            [_lock lock];
            if (!_hasLoggedManualLatchWrapperWarning) {
                _hasLoggedManualLatchWrapperWarning = YES;
                shouldLogWarning = YES;
            }
            [_lock unlock];
            if (shouldLogWarning) {
                MPILogDebug(@"Auto screen tracking suppressed wrapper route because native manual screen logging is latched for this app version.");
            }
        }
        return;
    }

    NSString *copiedName = [screenName copy];
    NSDictionary<NSString *, id> *copiedAttributes = MPDeepCopyWrapperAttributes(attributes);

    UIApplication *app = MPSharedApp();
    NSArray<UIWindowScene *> *connectedScenes = MPConnectedWindowScenes(app);
    BOOL hasWindowScene = connectedScenes.count > 0;

    UIViewController *resolvedController = controller;
    UIWindow *resolvedWindow = resolvedController.viewIfLoaded.window;
    UIWindowScene *resolvedScene = scene ?: resolvedWindow.windowScene;
    if (!resolvedScene && !resolvedWindow && app) {
        resolvedScene = MPEligibleWindowScene(app);
        if (resolvedScene) {
            resolvedWindow = MPPrimaryWindow(resolvedScene.windows);
        } else if (!hasWindowScene && app.applicationState != UIApplicationStateBackground) {
            resolvedWindow = MPPrimaryWindow(MPLegacyWindows(app) ?: @[]);
        }
    }

    uintptr_t key = MPSceneKey(resolvedScene);
    if (MPControllerOrAncestorHasNoTrack(self, resolvedController, nil)) {
        [_lock lock];
        [_pendingUnattachedWrapperRoutes removeObjectForKey:resolvedController];
        MPAutoScreenSceneState *s = MPFindStateLocked(self, key);
        if (s && s->_dismissedRoute != nil &&
            (!s->_dismissedRoute->_hadHostController ||
             s->_dismissedRoute->_hostController == resolvedController ||
             MPDismissedPresenterMatches(s, resolvedController))) {
            MPClearDismissedRouteLocked(s);
        }
        if (s && s->_wrapperRoute != nil &&
            (!s->_wrapperRoute->_hadHostController ||
             s->_wrapperRoute->_hostController == nil ||
             s->_wrapperRoute->_hostController == resolvedController)) {
            s->_wrapperRoute = nil;
        }
        MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, resolvedController, 0);
        [_lock unlock];
        return;
    }
    [_lock lock];
    if (_hasPendingMissingRouteWarning && _pendingMissingRouteWarningSceneKey == key) {
        MPCancelMissingRouteWarningLocked(self);
    }
    [_lock unlock];

    BOOL sceneEligible = resolvedScene
        ? MPIsEligibleScene(resolvedScene)
        : (!hasWindowScene && (!app || app.applicationState != UIApplicationStateBackground));
    BOOL coveredByModal = MPIsBlockedByPresentedController(self, resolvedController);
    UIWindow *hostWindow = resolvedController.viewIfLoaded.window;
    UIViewController *hostWindowRoot = hostWindow.rootViewController;
    BOOL hostAttachedAndVisible =
        (hostWindow != nil &&
         !hostWindow.isHidden &&
         (resolvedScene == nil || hostWindow.windowScene == resolvedScene) &&
         MPIsControllerVisible(resolvedController) &&
         (hostWindowRoot == nil || MPIsInRootHierarchy(resolvedController, hostWindowRoot)));

    MPAutoScreenClaimRecord *snapshotClaim = nil;
    MPAutoScreenWrapperRouteRecord *snapshotExistingWrapper = nil;
    UIViewController * _Nullable snapshotExistingHost = nil;
    UIViewController * _Nullable snapshotExistingCoveredHost = nil;
    [_lock lock];
    MPAutoScreenSceneState *snapState = MPFindStateLocked(self, key);
    snapshotClaim = snapState ? (snapState->_committedClaim ?: snapState->_activeClaim) : nil;
    snapshotExistingWrapper = snapState ? snapState->_wrapperRoute : nil;
    if (snapshotExistingWrapper) {
        snapshotExistingHost = (snapshotExistingWrapper->_hadHostController &&
                                snapshotExistingWrapper->_hasEmitted &&
                                !snapshotExistingWrapper->_needsReemit)
            ? snapshotExistingWrapper->_hostController : nil;
        snapshotExistingCoveredHost = snapshotExistingWrapper->_coveredHost;
    }
    [_lock unlock];

    BOOL wrapperSuspendsClaim = NO;
    if (snapshotClaim != nil && snapshotClaim->_name.length > 0) {
        UIViewController *claimOwner = snapshotClaim->_controller;
        if (claimOwner && claimOwner != resolvedController &&
            MPIsControllerPresentedAbove(resolvedController, claimOwner)) {
            wrapperSuspendsClaim = YES;
        }
    }
    UIViewController * _Nullable coveredHost =
        MPCoveredHost(snapshotExistingHost, snapshotExistingCoveredHost, resolvedController);

    [_lock lock];
    if (expectedStateMachine != nil && _hasStateMachine && _stateMachine != expectedStateMachine) {
        [_lock unlock];
        return;
    }
    if (hostWindow == nil) {
        MPAutoScreenWrapperRouteRecord *stored = [[MPAutoScreenWrapperRouteRecord alloc] init];
        stored->_name = copiedName;
        stored->_routeKey = copiedRouteKey;
        stored->_attributes = copiedAttributes;
        stored->_hostController = resolvedController;
        stored->_hadHostController = YES;
        stored->_hasEmitted = NO;
        stored->_needsReemit = YES;
        [_pendingUnattachedWrapperRoutes setObject:stored forKey:resolvedController];
        BOOL matchesEmittedRoute = NO;
        for (MPAutoScreenSceneState *cur = _headState; cur; cur = cur->_next) {
            MPAutoScreenWrapperRouteRecord *activeRoute = cur->_wrapperRoute;
            if (activeRoute &&
                activeRoute->_hasEmitted &&
                !activeRoute->_needsReemit &&
                activeRoute->_hostController == resolvedController &&
                [activeRoute->_name isEqualToString:copiedName] &&
                MPNullableStringsEqual(activeRoute->_routeKey, copiedRouteKey)) {
                matchesEmittedRoute = YES;
                break;
            }
            if (cur->_key == key &&
                MPDismissedRouteMatchesLocked(self, cur, copiedName, copiedRouteKey, resolvedController)) {
                matchesEmittedRoute = YES;
                break;
            }
        }
        if (!matchesEmittedRoute) {
            MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, resolvedController, 0);
        }
        [_lock unlock];
        return;
    }
    [_pendingUnattachedWrapperRoutes removeObjectForKey:resolvedController];
    MPAutoScreenSceneState *s = MPStateLocked(self, key);
    MPStateRecordContainerLocked(s, resolvedScene, resolvedWindow);
    BOOL blockedByState = (!_enabled || !sceneEligible || coveredByModal || !hostAttachedAndVisible);
    MPAutoScreenWrapperRouteRecord *existing = s->_wrapperRoute;
    if (!blockedByState) {
        MPAutoScreenWrapperRouteRecord *restored =
            MPRestoreDismissedRouteIfMatchingLocked(self, s, copiedName, copiedRouteKey, copiedAttributes, resolvedController);
        if (restored != nil) {
            existing = restored;
        }
    } else if (!_enabled || !sceneEligible ||
               !MPDismissedRouteMatchesLocked(self, s, copiedName, copiedRouteKey, resolvedController)) {
        MPClearDismissedRouteLocked(s);
    } else {
        MPAutoScreenWrapperRouteRecord *stored = [[MPAutoScreenWrapperRouteRecord alloc] init];
        stored->_name = copiedName;
        stored->_routeKey = copiedRouteKey;
        stored->_attributes = copiedAttributes;
        stored->_hostController = resolvedController;
        stored->_hadHostController = YES;
        stored->_hasEmitted = NO;
        stored->_needsReemit = YES;
        [_pendingUnattachedWrapperRoutes setObject:stored forKey:resolvedController];
        [_lock unlock];
        return;
    }
    BOOL sameHost = (existing != nil && existing->_hostController == resolvedController);
    BOOL isUnchangedEmitted =
        (existing != nil &&
         existing->_hasEmitted &&
         !existing->_needsReemit &&
         (sameHost || (copiedRouteKey.length > 0 && hostAttachedAndVisible)) &&
         [existing->_name isEqualToString:copiedName] &&
         MPNullableStringsEqual(existing->_routeKey, copiedRouteKey));
    if (isUnchangedEmitted) {
        if (!sameHost) {
            // The same visit can move to another controller, for example once a modal is presented.
            if (existing == snapshotExistingWrapper) {
                existing->_coveredHost = coveredHost;
            }
            existing->_hostController = resolvedController;
            s->_activeController = resolvedController;
            MPWrapperRouteScreenViewIdEntry *entry = _wrapperRouteScreenViewIds[copiedRouteKey];
            if (entry && entry->_emissionId == existing->_emissionId) {
                entry->_ownerController = resolvedController;
            }
        }
        [_lock unlock];
        return;
    }

    if (blockedByState) {
        MPRemoveWrapperRouteScreenViewIdForControllerLocked(self, copiedRouteKey, resolvedController, 0);
        if (!hostAttachedAndVisible &&
            existing != nil &&
            existing->_hadHostController &&
            existing->_hostController != nil &&
            existing->_hostController != resolvedController) {
            [_lock unlock];
            return;
        }
        MPAutoScreenWrapperRouteRecord *stored = [[MPAutoScreenWrapperRouteRecord alloc] init];
        stored->_name = copiedName;
        stored->_routeKey = copiedRouteKey;
        stored->_attributes = copiedAttributes;
        stored->_hostController = resolvedController;
        stored->_hadHostController = YES;
        stored->_hasEmitted = NO;
        stored->_needsReemit = YES;
        s->_wrapperRoute = stored;
        [_lock unlock];
        return;
    }

    if (++_emissionSequence == 0) _emissionSequence = 1;
    uint64_t emitId = _emissionSequence;
    uint64_t evalGen = _stateGeneration;
    BOOL previousHasLogged = _hasLoggedInitialScreenInSession;

    MPAutoScreenWrapperRouteRecord *rec = [[MPAutoScreenWrapperRouteRecord alloc] init];
    rec->_name = copiedName;
    rec->_routeKey = copiedRouteKey;
    rec->_attributes = MPWrapperAttributesWithoutScreenViewId(copiedAttributes);
    rec->_hostController = resolvedController;
    rec->_coveredHost = (existing == snapshotExistingWrapper) ? coveredHost : nil;
    rec->_hadHostController = YES;
    rec->_emissionId = emitId;
    rec->_hasEmitted = YES;
    rec->_needsReemit = NO;
    s->_wrapperRoute = rec;
    s->_activeController = resolvedController;
    s->_activeScreenName = copiedName;
    s->_emissionId = emitId;
    if (wrapperSuspendsClaim &&
        (s->_committedClaim == snapshotClaim || s->_activeClaim == snapshotClaim)) {
        MPSaveSuspendedClaimLocked(s, snapshotClaim);
        if (s->_activeClaim == snapshotClaim) {
            s->_activeClaim = nil;
        }
    }
    s->_committedClaim = nil;
    _hasLoggedInitialScreenInSession = YES;
    if (_hasPendingMissingSwiftUIScreenWarning &&
        _pendingMissingSwiftUIScreenWarningSceneKey == key &&
        (!_pendingMissingSwiftUIScreenWarningHost ||
         _pendingMissingSwiftUIScreenWarningHost == resolvedController ||
         MPIsSameOrParentDescendant(_pendingMissingSwiftUIScreenWarningHost, resolvedController) ||
         MPIsSameOrParentDescendant(resolvedController, _pendingMissingSwiftUIScreenWarningHost))) {
        MPCancelMissingSwiftUIScreenWarningLocked(self);
    }
    uint64_t prevActivityOrder = 0;
    uint64_t activityOrder = MPBeginPendingAutoEmissionLocked(self, s, emitId, evalGen, &prevActivityOrder);

    void (^emitWrapper)(NSString *, NSDictionary<NSString *, id> *, UIViewController * _Nullable, UIWindowScene * _Nullable, void (^)(BOOL)) = _emitWrapperScreen;
    void (^emitAuto)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)) = _emitAutomaticScreen;
    sm = _stateMachine;
    hasSM = _hasStateMachine;
    [_lock unlock];

    MPDispatchWrapperEmission(
        self, key, emitId, evalGen, previousHasLogged,
        activityOrder, prevActivityOrder,
        copiedName, copiedRouteKey, copiedAttributes,
        resolvedController, resolvedScene,
        emitWrapper, emitAuto, sm, hasSM
    );
}

- (nullable NSString *)screenViewIdForWrapperRouteKey:(nullable NSString *)routeKey
                                         stateMachine:(nullable MPStateMachine_PRIVATE *)expectedStateMachine {
    return [self screenViewIdForWrapperRouteKey:routeKey
                                   stateMachine:expectedStateMachine
                                         status:NULL];
}

- (nullable NSString *)screenViewIdForWrapperRouteKey:(nullable NSString *)routeKey
                                         stateMachine:(nullable MPStateMachine_PRIVATE *)expectedStateMachine
                                               status:(MPWrapperRouteScreenViewIdStatus * _Nullable)statusOut {
    if (![routeKey isKindOfClass:[NSString class]] ||
        [routeKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0) {
        if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusFallbackAllowed;
        return nil;
    }
    [_lock lock];
    if (expectedStateMachine != nil) {
        if ([_retiredStateMachines containsObject:expectedStateMachine]) {
            [_lock unlock];
            if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusFallbackAllowed;
            return nil;
        }
        if (_hasStateMachine && _stateMachine != nil && _stateMachine != expectedStateMachine) {
            [_lock unlock];
            if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusFallbackAllowed;
            return nil;
        }
    }
    BOOL active = _enabled;
    BOOL (^optedOut)(void) = _isOptedOutProvider;
    BOOL (^manualLatched)(void) = _isManualLatchedProvider;
    MPStateMachine_PRIVATE *sm = _stateMachine;
    BOOL hasSM = _hasStateMachine;
    MPWrapperRouteScreenViewIdEntry *cachedEntry = _wrapperRouteScreenViewIds[routeKey];
    NSString *resolvedId = cachedEntry ? [cachedEntry->_screenViewId copy] : nil;
    [_lock unlock];

    MPStateMachine_PRIVATE *effectiveSM = hasSM ? sm : expectedStateMachine;
    BOOL isOptedOut = optedOut ? optedOut() : (hasSM ? (sm ? sm.optOut : YES) : (effectiveSM ? effectiveSM.optOut : NO));
    if (isOptedOut) {
        if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusOptedOut;
        return nil;
    }
    if (!active) {
        if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusFallbackAllowed;
        return nil;
    }
    BOOL isLatched = manualLatched ? manualLatched() : (effectiveSM ? [effectiveSM isManualScreenLoggingLatched] : NO);
    if (isLatched) {
        if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusFallbackAllowed;
        return nil;
    }
    if (resolvedId.length == 0) {
        if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusUnknownRouteKey;
        return nil;
    }
    if (statusOut) *statusOut = MPWrapperRouteScreenViewIdStatusResolved;
    return resolvedId;
}

- (uint64_t)claimSwiftUIScreenWithName:(NSString *)name
                               claimId:(nullable NSString *)claimId
                            attributes:(nullable NSDictionary<NSString *, id> *)attributes
                            controller:(nullable UIViewController *)controller
                                 scene:(nullable UIWindowScene *)scene {
    UIViewController *resolvedController = controller ?: [MPStateMachine_PRIVATE mp_resolveVisibleController];
    UIWindow *claimWindow = resolvedController.viewIfLoaded.window;
    UIWindowScene *resolvedScene = scene ?: claimWindow.windowScene;
    if (!resolvedScene && !claimWindow) {
        resolvedScene = MPEligibleWindowScene(MPSharedApp());
    }
    BOOL isSmallChild = resolvedController ? MPIsSmallEmbeddedChild(resolvedController) : NO;
    UIViewController *resolvedSuppressionLeaf = (resolvedController && !isSmallChild)
        ? MPResolveLeaf(self, resolvedController, NO, 0, NO)
        : nil;
    UIViewController *suppressionTarget = !isSmallChild ? (resolvedSuppressionLeaf ?: resolvedController) : nil;
    BOOL hasDeferredSuppressionTarget = !isSmallChild &&
        resolvedController != nil &&
        (resolvedSuppressionLeaf == nil || resolvedSuppressionLeaf == resolvedController);
    uintptr_t key = MPSceneKey(resolvedScene);

    UIViewController *previousActiveController = nil;
    MPAutoScreenClaimRecord *previousClaim = nil;
    NSArray<MPAutoScreenClaimRecord *> *existingPresentedClaims = @[];
    NSArray<MPAutoScreenClaimRecord *> *existingSuspendedClaims = @[];
    if (!isSmallChild && resolvedController != nil) {
        [_lock lock];
        MPAutoScreenSceneState *snapshotState = MPFindStateLocked(self, key);
        previousActiveController = snapshotState ? snapshotState->_activeController : nil;
        previousClaim = snapshotState ? (snapshotState->_committedClaim ?: snapshotState->_activeClaim) : nil;
        existingPresentedClaims = MPSnapshotPresentedClaimsLocked(snapshotState ? snapshotState->_presentedClaims : nil);
        existingSuspendedClaims = MPSnapshotPresentedClaimsLocked(snapshotState ? snapshotState->_suspendedClaims : nil);
        [_lock unlock];
    }

    NSUInteger snapCount = existingPresentedClaims.count;
    NSMutableData *flagsData = snapCount > 0 ? [NSMutableData dataWithLength:snapCount * sizeof(MPClaimTokenFlag)] : nil;
    MPClaimTokenFlag *flags = (MPClaimTokenFlag *)flagsData.mutableBytes;
    if (flags == NULL) snapCount = 0;
    BOOL hasStale = NO;
    NSUInteger suspCount = existingSuspendedClaims.count;
    NSMutableData *suspFlagsData = suspCount > 0 ? [NSMutableData dataWithLength:suspCount * sizeof(MPClaimTokenFlag)] : nil;
    MPClaimTokenFlag *suspFlags = (MPClaimTokenFlag *)suspFlagsData.mutableBytes;
    if (suspFlags == NULL) suspCount = 0;
    BOOL hasStaleSuspended = NO;
    BOOL suspendsPreviousClaim = NO;
    BOOL claimCoveredByModal = NO;
    UIViewController *underlyingPresentedLeaf = nil;
    UIViewController *resolvedTopAncestor = nil;
    if (!isSmallChild && resolvedController != nil) {
        resolvedTopAncestor = MPTopParentAncestor(resolvedController);
        for (NSUInteger i = 0; i < snapCount; i++) {
            MPAutoScreenClaimRecord *rec = existingPresentedClaims[i];
            flags[i].token = rec->_claimToken;
            UIViewController *owner = rec->_controller;
            if (!owner || !MPIsClaimStillPresented(owner)) {
                flags[i].flags = 1;
                hasStale = YES;
            } else if (MPIsControllerVisiblyPresentedAbove(owner, resolvedController)) {
                claimCoveredByModal = YES;
            }
        }
        if (!claimCoveredByModal) {
            UIViewController *prevClaimOwner = (previousClaim && previousClaim->_name.length > 0)
                ? previousClaim->_controller : nil;
            if (prevClaimOwner && prevClaimOwner != resolvedController &&
                MPIsControllerVisiblyPresentedAbove(prevClaimOwner, resolvedController)) {
                claimCoveredByModal = YES;
            } else if (previousActiveController && previousActiveController != resolvedController &&
                       MPIsControllerVisiblyPresentedAbove(previousActiveController, resolvedController)) {
                claimCoveredByModal = YES;
            }
        }
        if (!claimCoveredByModal) {
            for (NSUInteger i = 0; i < suspCount; i++) {
                MPAutoScreenClaimRecord *rec = existingSuspendedClaims[i];
                suspFlags[i].token = rec->_claimToken;
                UIViewController *owner = rec->_controller;
                if (!owner || owner == resolvedController || !MPIsControllerPresentedAbove(resolvedController, owner)) {
                    suspFlags[i].flags = 1;
                    hasStaleSuspended = YES;
                }
            }
            UIViewController *prevClaimOwner = previousClaim ? previousClaim->_controller : nil;
            if (previousClaim && previousClaim->_name.length > 0 &&
                prevClaimOwner != nil && prevClaimOwner != resolvedController &&
                MPIsControllerPresentedAbove(resolvedController, prevClaimOwner)) {
                suspendsPreviousClaim = YES;
            }
            underlyingPresentedLeaf = MPResolveUnderlyingPresentedLeaf(
                self,
                resolvedController,
                previousActiveController,
                existingPresentedClaims
            );
        }
    }

    [_lock lock];
    if (++_emissionSequence == 0) _emissionSequence = 1;
    uint64_t token = _emissionSequence;
    if (++_activitySequence == 0) _activitySequence = 1;
    uint64_t activityOrder = _activitySequence;
    MPAutoScreenPendingClaim *pending = [[MPAutoScreenPendingClaim alloc] init];
    pending->_token = token;
    pending->_sceneKey = key;
    pending->_generation = _stateGeneration;
    pending->_activityOrder = activityOrder;
    pending->_controller = resolvedController;
    pending->_tracksHostClaim = (!isSmallChild && resolvedController != nil);
    [_pendingSwiftUIClaims addObject:pending];
    if (!isSmallChild &&
        _hasPendingMissingSwiftUIScreenWarning &&
        _pendingMissingSwiftUIScreenWarningSceneKey == key &&
        (!resolvedController ||
         !_pendingMissingSwiftUIScreenWarningHost ||
         _pendingMissingSwiftUIScreenWarningHost == resolvedController ||
         MPIsSameOrParentDescendant(_pendingMissingSwiftUIScreenWarningHost, resolvedController) ||
         MPIsSameOrParentDescendant(resolvedController, _pendingMissingSwiftUIScreenWarningHost))) {
        MPCancelMissingSwiftUIScreenWarningLocked(self);
    }
    if (!isSmallChild) {
        NSDictionary<NSString *, id> *copiedAttributes = attributes.count > 0 ? [attributes copy] : nil;
        NSString *copiedName = [name copy];
        NSString *copiedClaimId = [claimId copy];
        MPAutoScreenSceneState *s = MPStateLocked(self, key);
        MPStateRecordContainerLocked(s, resolvedScene, claimWindow);
        MPAutoScreenClaimRecord *claim = MPNewClaimRecord(
            resolvedController, suppressionTarget, copiedName, copiedClaimId, copiedAttributes, token, hasDeferredSuppressionTarget
        );
        if (claimCoveredByModal) {
            if (hasStale) {
                for (NSInteger i = (NSInteger)s->_presentedClaims.count - 1; i >= 0; i--) {
                    MPAutoScreenClaimRecord *rec = s->_presentedClaims[(NSUInteger)i];
                    if (!rec->_controller || (MPFindTokenFlags(flags, snapCount, rec->_claimToken) & 1)) {
                        [s->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
                    }
                }
            }
            MPSaveSuspendedClaimLocked(s, claim);
            if (_enabled) {
                _hasLoggedInitialScreenInSession = YES;
            }
        } else {
            s->_settleToken += 1;
            s->_hasPendingSettle = NO;
            if (hasStaleSuspended || resolvedController != nil) {
                for (NSInteger i = (NSInteger)s->_suspendedClaims.count - 1; i >= 0; i--) {
                    MPAutoScreenClaimRecord *rec = s->_suspendedClaims[(NSUInteger)i];
                    UIViewController *recOwner = rec->_controller;
                    if (!recOwner || recOwner == resolvedController ||
                        (hasStaleSuspended && (MPFindTokenFlags(suspFlags, suspCount, rec->_claimToken) & 1))) {
                        [s->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
                    }
                }
            }
            if (suspendsPreviousClaim && (s->_committedClaim == previousClaim || s->_activeClaim == previousClaim)) {
                MPSaveSuspendedClaimLocked(s, previousClaim);
            }
            if (s->_wrapperRoute != nil) {
                s->_wrapperRoute->_needsReemit = YES;
            }
            s->_activeClaim = claim;

            if (hasStale || resolvedController != nil) {
                for (NSInteger i = (NSInteger)s->_presentedClaims.count - 1; i >= 0; i--) {
                    MPAutoScreenClaimRecord *rec = s->_presentedClaims[(NSUInteger)i];
                    UIViewController *recOwner = rec->_controller;
                    if (!recOwner ||
                        (hasStale && (MPFindTokenFlags(flags, snapCount, rec->_claimToken) & 1)) ||
                        (resolvedController && (recOwner == resolvedController ||
                            (rec->_isReleasedSheetSuppression && recOwner == resolvedTopAncestor)))) {
                        [s->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
                    }
                }
            }
            if (resolvedController && underlyingPresentedLeaf) {
                [s->_presentedClaims addObject:MPNewClaimRecord(
                    resolvedController, underlyingPresentedLeaf, copiedName, copiedClaimId, copiedAttributes, token, NO
                )];
            }
            if (suppressionTarget) {
                pending->_prevActivityOrder = s->_lastActivityOrder;
                s->_lastActivityOrder = activityOrder;
                s->_suppressedReturnOrder = 0;
                s->_deferredPeerInvalidationOrder = 0;
                s->_suppressedReturnRoot = nil;
                s->_activeController = suppressionTarget;
                s->_activeScreenName = copiedName;
                s->_emissionId = token;
                MPClearDismissedRouteLocked(s);
                s->_committedClaim = claim;
            }
            if (_enabled) {
                _hasLoggedInitialScreenInSession = YES;
            }
        }
    }
    [_lock unlock];
    return token;
}

- (void)commitSwiftUIScreenClaimWithToken:(uint64_t)token
                               controller:(nullable UIViewController *)controller
                                    scene:(nullable UIWindowScene *)scene {
    (void)controller;
    (void)scene;
    if (token == 0) return;
    if ([NSThread isMainThread]) {
        MPPerformClaimCommit(self, token);
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MPAutoScreenTracker *strongSelf = weakSelf;
        if (strongSelf) MPPerformClaimCommit(strongSelf, token);
    });
}

- (void)rollbackSwiftUIScreenClaimWithToken:(uint64_t)token
                                 controller:(nullable UIViewController *)controller
                                      scene:(nullable UIWindowScene *)scene {
    if ([NSThread isMainThread]) {
        MPPerformClaimRollback(self, token, controller, scene);
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakController = controller;
    __weak UIWindowScene *weakScene = scene;
    dispatch_async(dispatch_get_main_queue(), ^{
        MPAutoScreenTracker *strongSelf = weakSelf;
        UIViewController *strongController = weakController;
        UIWindowScene *strongScene = weakScene;
        if (strongSelf) MPPerformClaimRollback(strongSelf, token, strongController, strongScene);
    });
}

- (void)releaseSwiftUIScreenClaimWithName:(nullable NSString *)name
                                  claimId:(nullable NSString *)claimId
                            forController:(UIViewController *)viewController
                                    scene:(nullable UIWindowScene *)scene {
    UIWindowScene *resolvedScene = scene ?: viewController.viewIfLoaded.window.windowScene;
    uintptr_t explicitKey = MPSceneKey(resolvedScene);

    BOOL isDismissing = MPIsBeingDismissedInParentChain(viewController);
    UIViewController *topAncestor = MPTopParentAncestor(viewController);
    NSMutableData *flagsData = nil;
    MPClaimTokenFlag *flags = NULL;
    NSUInteger candCount = 0;

    if (!isDismissing) {
        NSMutableArray<MPAutoScreenClaimRecord *> *candidateRecords = [[NSMutableArray alloc] init];
        [_lock lock];
        MPAutoScreenSceneState *sourceState = MPFindMatchingStateLocked(self, MPFindStateLocked(self, explicitKey), 2, 0, viewController, name, claimId);
        if (sourceState) {
            for (NSUInteger i = 0, n = sourceState->_presentedClaims.count; i < n; i++) {
                MPAutoScreenClaimRecord *rec = sourceState->_presentedClaims[i];
                if (MPClaimMatches(rec, viewController, name, claimId)) {
                    [candidateRecords addObject:MPNewClaimRecord(rec->_controller, rec->_suppressionController, nil, nil, nil, rec->_claimToken, NO)];
                }
            }
        }
        [_lock unlock];

        candCount = candidateRecords.count;
        if (candCount > 0) {
            flagsData = [NSMutableData dataWithLength:candCount * sizeof(MPClaimTokenFlag)];
            flags = (MPClaimTokenFlag *)flagsData.mutableBytes;
            if (flags == NULL) candCount = 0;
            for (NSUInteger i = 0; i < candCount; i++) {
                MPAutoScreenClaimRecord *rec = candidateRecords[i];
                flags[i].token = rec->_claimToken;
                UIViewController *suppressedLeaf = rec->_suppressionController;
                if (suppressedLeaf && MPIsControllerVisiblyPresentedAbove(topAncestor, suppressedLeaf)) {
                    flags[i].flags = 1;
                }
            }
        }
    }

    [_lock lock];
    BOOL released = NO;
    MPAutoScreenSceneState *explicitState = MPFindStateLocked(self, explicitKey);

    MPAutoScreenSceneState *matchedClaimState = MPFindMatchingStateLocked(self, explicitState, 1, 0, viewController, name, claimId);
    if (matchedClaimState) {
        matchedClaimState->_activeClaim = nil;
        released = YES;
    }

    MPAutoScreenSceneState *matchedPresentedState = MPFindMatchingStateLocked(self, explicitState, 2, 0, viewController, name, claimId);
    if (matchedPresentedState) {
        NSMutableArray<MPAutoScreenClaimRecord *> *kept = [[NSMutableArray alloc] init];
        for (NSUInteger i = 0, n = matchedPresentedState->_presentedClaims.count; i < n; i++) {
            MPAutoScreenClaimRecord *rec = matchedPresentedState->_presentedClaims[i];
            if (MPClaimMatches(rec, viewController, name, claimId)) {
                if (!isDismissing && (MPFindTokenFlags(flags, candCount, rec->_claimToken) & 1)) {
                    rec->_controller = topAncestor;
                    rec->_isReleasedSheetSuppression = YES;
                    rec->_needsSessionReemit = NO;
                    rec->_attributes = nil;
                    for (NSInteger j = (NSInteger)kept.count - 1; j >= 0; j--) {
                        MPAutoScreenClaimRecord *existing = kept[(NSUInteger)j];
                        if (existing->_isReleasedSheetSuppression && existing->_controller == topAncestor) {
                            [kept removeObjectAtIndex:(NSUInteger)j];
                        }
                    }
                    [kept addObject:rec];
                }
                released = YES;
            } else if (isDismissing && rec->_isReleasedSheetSuppression && rec->_controller == topAncestor) {
                released = YES;
            } else {
                [kept addObject:rec];
            }
        }
        matchedPresentedState->_presentedClaims = kept;
    }

    MPAutoScreenSceneState *matchedActiveState = MPFindMatchingStateLocked(self, explicitState, 3, 0, viewController, name, claimId);
    if (matchedActiveState) {
        MPStateClear(matchedActiveState, NO);
        released = YES;
    }

    for (MPAutoScreenSceneState *cur = _headState; cur; cur = cur->_next) {
        for (NSInteger i = (NSInteger)cur->_suspendedClaims.count - 1; i >= 0; i--) {
            MPAutoScreenClaimRecord *rec = cur->_suspendedClaims[(NSUInteger)i];
            if (!rec->_controller || MPClaimMatches(rec, viewController, name, claimId)) {
                [cur->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
            }
        }
    }

    MPAutoScreenSceneState *matchedState = matchedActiveState ?: matchedPresentedState ?: matchedClaimState;
    UIWindowScene *matchedScene = matchedState ? matchedState->_scene : nil;
    UIWindow *matchedWindow = matchedState ? matchedState->_window : nil;
    BOOL shouldReschedule = released && _enabled;
    [_lock unlock];

    if (shouldReschedule) {
        UIWindow *fallbackWindow = isDismissing
            ? (viewController.presentingViewController.viewIfLoaded.window ?: matchedWindow)
            : matchedWindow;
        UIWindow *window = viewController.viewIfLoaded.window ?: fallbackWindow;
        UIWindowScene *targetScene = resolvedScene ?: window.windowScene ?: matchedScene;
        UIViewController *rootHint = (isDismissing ? viewController.presentingViewController : nil)
            ?: (window && !window.isHidden ? window.rootViewController : nil)
            ?: viewController;
        if (window && !window.isHidden) {
            MPScheduleSettle(self, targetScene, window.rootViewController ?: rootHint);
        } else if (!window && targetScene) {
            MPScheduleSettle(self, targetScene, rootHint);
        }
    }
}

- (void)setNoTrack:(BOOL)disabled forController:(UIViewController *)viewController {
    BOOL shouldReschedule = NO;
    UIWindow *window = viewController.viewIfLoaded.window;
    UIWindowScene *scene = window.windowScene;
    uintptr_t key = MPSceneKey(scene);

    [_lock lock];
    NSInteger current = [_noTrackCounts objectForKey:viewController].integerValue;
    UIViewController *active = nil;
    MPAutoScreenClaimRecord *stClaim = nil;
    if (disabled) {
        [_noTrackCounts setObject:@(current + 1) forKey:viewController];
        if (_hasPendingMissingSwiftUIScreenWarning &&
            _pendingMissingSwiftUIScreenWarningHost != nil &&
            MPIsSameOrParentDescendant(_pendingMissingSwiftUIScreenWarningHost, viewController)) {
            MPCancelMissingSwiftUIScreenWarningLocked(self);
        }
        MPAutoScreenSceneState *s = (scene || window) ? MPFindStateLocked(self, key) : nil;
        if (!s && !scene && !window) {
            for (MPAutoScreenSceneState *cur = _headState; cur; cur = cur->_next) {
                if (MPStateOwnsControllerLocked(cur, viewController)) {
                    s = cur;
                    break;
                }
            }
        }
        if (s) {
            key = s->_key;
            active = s->_activeController;
            stClaim = s->_committedClaim ?: s->_activeClaim;
            BOOL ownsActiveOrClaim =
                (s->_activeController == viewController) ||
                (s->_committedClaim && s->_committedClaim->_controller == viewController) ||
                (s->_activeClaim && (s->_activeClaim->_controller == viewController ||
                                     s->_activeClaim->_suppressionController == viewController));
            if (ownsActiveOrClaim) {
                if (stClaim != nil && stClaim->_name.length > 0 && stClaim->_controller != nil) {
                    MPSaveSuspendedClaimLocked(s, stClaim);
                }
                if (active) {
                    for (NSUInteger i = 0, n = s->_presentedClaims.count; i < n; i++) {
                        MPAutoScreenClaimRecord *rec = s->_presentedClaims[i];
                        if (rec->_suppressionController == active) rec->_suppressionController = nil;
                    }
                }
                MPStateClear(s, YES);
            }
            for (NSInteger i = (NSInteger)s->_presentedClaims.count - 1; i >= 0; i--) {
                if (s->_presentedClaims[(NSUInteger)i]->_controller == viewController) {
                    [s->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
                }
            }
        }
    } else {
        NSInteger next = MAX((NSInteger)0, current - 1);
        if (next == 0) {
            [_noTrackCounts removeObjectForKey:viewController];
            shouldReschedule = (current > 0) && _enabled;
        } else {
            [_noTrackCounts setObject:@(next) forKey:viewController];
        }
    }
    [_lock unlock];

    if (disabled && active && active != viewController &&
        (MPIsSameOrParentDescendant(active, viewController) ||
         MPShouldClearActive(self, viewController, active))) {
        UIViewController *stClaimOwner = stClaim ? stClaim->_controller : nil;
        BOOL suspendsClaim = (stClaim != nil &&
                              stClaim->_name.length > 0 && stClaimOwner != nil &&
                              (MPIsControllerPresentedAbove(viewController, stClaimOwner) ||
                               MPIsSameOrParentDescendant(viewController, stClaimOwner) ||
                               MPIsSameOrParentDescendant(stClaimOwner, viewController)));
        [_lock lock];
        MPAutoScreenSceneState *cur = MPFindStateLocked(self, key);
        if (cur && cur->_activeController == active) {
            if (suspendsClaim && (cur->_committedClaim == stClaim || cur->_activeClaim == stClaim)) {
                MPSaveSuspendedClaimLocked(cur, stClaim);
            }
            for (NSUInteger i = 0, n = cur->_presentedClaims.count; i < n; i++) {
                MPAutoScreenClaimRecord *rec = cur->_presentedClaims[i];
                if (rec->_suppressionController == active) rec->_suppressionController = nil;
            }
            MPStateClear(cur, YES);
        }
        [_lock unlock];
    }

    if (shouldReschedule) {
        MPScheduleSettleForWindow(self, viewController.viewIfLoaded.window, nil, viewController);
    }
}

- (void)handleViewDidAppear:(UIViewController *)viewController {
    if (!MPCanTrackNow(self)) return;
    UIWindow *window = viewController.viewIfLoaded.window;
    if (!window) return;
    UIWindowScene *scene = window.windowScene;
    if (scene && !MPIsEligibleScene(scene)) return;
    uintptr_t key = MPSceneKey(scene);
    if (MPShouldSkip(self, viewController)) {
        [_lock lock];
        MPAutoScreenSceneState *st = MPFindStateLocked(self, key);
        UIViewController *active = st ? st->_activeController : nil;
        MPAutoScreenClaimRecord *stClaim = st ? (st->_committedClaim ?: st->_activeClaim) : nil;
        [_lock unlock];
        if (MPShouldClearActive(self, viewController, active)) {
            BOOL optedOut = MPHasNoTrack(self, viewController);
            UIViewController *stClaimOwner = stClaim ? stClaim->_controller : nil;
            BOOL suspendsClaim = (stClaim != nil &&
                                  stClaim->_name.length > 0 && stClaimOwner != nil &&
                                  ((stClaimOwner != viewController &&
                                    MPIsControllerPresentedAbove(viewController, stClaimOwner)) ||
                                   (optedOut &&
                                    (MPIsSameOrParentDescendant(viewController, stClaimOwner) ||
                                     MPIsSameOrParentDescendant(stClaimOwner, viewController)))));
            [_lock lock];
            MPAutoScreenSceneState *cur = MPFindStateLocked(self, key);
            if (cur && cur->_activeController == active) {
                UIViewController *claimOwner = cur->_committedClaim ? cur->_committedClaim->_controller : nil;
                if (optedOut ||
                    (cur->_activeController != viewController && claimOwner != viewController)) {
                    if (suspendsClaim && (cur->_committedClaim == stClaim || cur->_activeClaim == stClaim)) {
                        MPSaveSuspendedClaimLocked(cur, stClaim);
                    }
                    if (active) {
                        for (NSUInteger i = 0, n = cur->_presentedClaims.count; i < n; i++) {
                            MPAutoScreenClaimRecord *rec = cur->_presentedClaims[i];
                            if (rec->_suppressionController == active) rec->_suppressionController = nil;
                        }
                    }
                    MPStateClear(cur, NO);
                }
                if (optedOut ||
                    (cur->_activeClaim &&
                     cur->_activeClaim->_controller != viewController &&
                     cur->_activeClaim->_suppressionController != viewController)) {
                    cur->_activeClaim = nil;
                }
                if (optedOut && cur->_presentedClaims.count > 0) {
                    for (NSInteger i = (NSInteger)cur->_presentedClaims.count - 1; i >= 0; i--) {
                        if (cur->_presentedClaims[(NSUInteger)i]->_controller == viewController) {
                            [cur->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
                        }
                    }
                }
            }
            [_lock unlock];
        }
        UIViewController *fallbackHost = MPFallbackParentHost(self, viewController);
        if (fallbackHost && fallbackHost != active && MPIsResolvedPrimaryWindow(window)) {
            MPScheduleSettle(self, scene, window.rootViewController ?: fallbackHost);
            return;
        }
        BOOL shouldReemitWrapper = NO;
        [_lock lock];
        MPAutoScreenSceneState *wrapperState = MPFindStateLocked(self, key);
        MPAutoScreenWrapperRouteRecord *wrapperRec = wrapperState ? wrapperState->_wrapperRoute : nil;
        if (wrapperRec && (wrapperRec->_needsReemit || !wrapperRec->_hasEmitted) && wrapperRec->_name.length > 0) {
            UIViewController *host = wrapperRec->_hostController;
            if (!wrapperRec->_hadHostController ||
                host == viewController ||
                (host != nil && MPIsSameOrParentDescendant(viewController, host))) {
                shouldReemitWrapper = YES;
            }
        }
        if (!shouldReemitWrapper) {
            for (UIViewController *host in _pendingUnattachedWrapperRoutes) {
                MPAutoScreenWrapperRouteRecord *pendingRec = [_pendingUnattachedWrapperRoutes objectForKey:host];
                if (pendingRec &&
                    (pendingRec->_needsReemit || !pendingRec->_hasEmitted) &&
                    pendingRec->_name.length > 0 &&
                    (host == viewController || MPIsSameOrParentDescendant(viewController, host))) {
                    shouldReemitWrapper = YES;
                    break;
                }
            }
        }
        [_lock unlock];
        BOOL isWrapperAppearance = !MPHasNoTrack(self, viewController) &&
            (MPIsWrapperControllerClass(self, [viewController class]) ||
             (viewController.isViewLoaded && viewController.view && MPIsWrapperViewClass(self, [viewController.view class])));
        BOOL isSwiftUIHostingAppearance = !MPHasNoTrack(self, viewController) &&
            MPIsSwiftUIHostingController(viewController);
        if (MPIsResolvedPrimaryWindow(window)) {
            if (shouldReemitWrapper) {
                MPScheduleSettle(self, scene, window.rootViewController ?: viewController);
            } else if (isWrapperAppearance) {
                MPScheduleMissingRouteWarningEvaluation(self, scene, window.rootViewController ?: viewController);
            } else if (isSwiftUIHostingAppearance) {
                MPScheduleMissingSwiftUIScreenWarningEvaluation(self, scene, window.rootViewController ?: viewController);
            }
        }
        return;
    }
    if (!MPIsResolvedPrimaryWindow(window)) return;
    MPScheduleSettle(self, scene, window.rootViewController ?: viewController);
}

static NSArray<UIViewController *> *MPPresenterAncestryChain(__unsafe_unretained UIViewController * _Nullable presenter) {
    if (!presenter) return @[];
    NSMutableArray<UIViewController *> *chain = [[NSMutableArray alloc] init];
    UIViewController *cur = presenter;
    for (NSInteger depth = 0; cur && depth < 32; depth++) {
        if ([chain indexOfObjectIdenticalTo:cur] != NSNotFound) break;
        [chain addObject:cur];
        UIViewController *top = MPTopParentAncestor(cur);
        UIViewController *next = top.presentingViewController;
        if (!next || next == cur || next == top) break;
        cur = next;
    }
    return chain;
}

static BOOL MPHostMatchesPresenterChain(__unsafe_unretained UIViewController *host,
                                        __unsafe_unretained NSArray<UIViewController *> *presenterChain) {
    for (UIViewController *anchor in presenterChain) {
        if (host == anchor ||
            MPIsSameOrParentDescendant(host, anchor) ||
            MPIsSameOrParentDescendant(anchor, host)) {
            return YES;
        }
    }
    return NO;
}

- (void)handleViewDidDisappear:(UIViewController *)viewController {
    if (!MPCanTrackNow(self)) return;
    if (!MPIsBeingDismissedInParentChain(viewController)) return;
    UIViewController *presenter = viewController.presentingViewController;
    NSArray<UIViewController *> *presenterChain = MPPresenterAncestryChain(presenter);
    UIWindow *vcWindow = viewController.viewIfLoaded.window;
    UIWindow *presenterWindow = presenter.viewIfLoaded.window;
    UIWindowScene *scene = vcWindow.windowScene ?: presenterWindow.windowScene;
    uintptr_t key = MPSceneKey(scene);

    [_lock lock];
    MPAutoScreenSceneState *s = (scene || presenterWindow) ? MPFindStateLocked(self, key) : nil;
    if (!s && !scene && !presenterWindow) {
        for (MPAutoScreenSceneState *cur = _headState; cur; cur = cur->_next) {
            if (MPStateOwnsControllerLocked(cur, viewController)) {
                s = cur;
                break;
            }
        }
    }
    UIWindowScene *stateScene = s ? s->_scene : nil;
    UIWindow *stateWindow = s ? s->_window : nil;
    if (!s && !scene && !presenterWindow && !vcWindow) {
        [_lock unlock];
        UIWindowScene *eligibleScene = MPEligibleWindowScene(MPSharedApp());
        if (eligibleScene) {
            scene = eligibleScene;
            key = MPSceneKey(scene);
        }
        [_lock lock];
        s = MPFindStateLocked(self, key);
        if (!s) {
            NSMutableArray<UIWindowScene *> *candidateScenes = nil;
            for (MPAutoScreenSceneState *cur = _headState; cur; cur = cur->_next) {
                MPAutoScreenWrapperRouteRecord *rec = cur->_wrapperRoute;
                if (rec && (rec->_needsReemit || !rec->_hasEmitted) && rec->_name.length > 0 && cur->_scene != nil) {
                    if (!candidateScenes) candidateScenes = [[NSMutableArray alloc] init];
                    [candidateScenes addObject:cur->_scene];
                }
            }
            if (candidateScenes.count > 0) {
                [_lock unlock];
                UIWindowScene *matchedScene = nil;
                NSInteger matchedCount = 0;
                for (UIWindowScene *sc in candidateScenes) {
                    if (MPIsEligibleScene(sc)) {
                        matchedScene = sc;
                        matchedCount++;
                    }
                }
                [_lock lock];
                if (matchedCount == 1 && matchedScene != nil) {
                    scene = matchedScene;
                    key = MPSceneKey(scene);
                    s = MPFindStateLocked(self, key);
                }
            }
        }
        stateScene = s ? s->_scene : nil;
        stateWindow = s ? s->_window : nil;
    }
    UIViewController *activeController = s ? s->_activeController : nil;
    UIViewController *claimOwner = (s && s->_committedClaim) ? s->_committedClaim->_controller : nil;
    BOOL wasTrackedActive =
        (activeController != nil && MPIsSameOrParentDescendant(activeController, viewController)) ||
        (claimOwner != nil && MPIsSameOrParentDescendant(claimOwner, viewController));
    BOOL wasPresentedClaim = NO;
    UIViewController *coveredHost = nil;
    uintptr_t coveredKey = key;
    if (_hasPendingMissingSwiftUIScreenWarning &&
        _pendingMissingSwiftUIScreenWarningHost != nil &&
        MPIsSameOrParentDescendant(_pendingMissingSwiftUIScreenWarningHost, viewController)) {
        MPCancelMissingSwiftUIScreenWarningLocked(self);
    }
    if (s) {
        for (NSInteger i = (NSInteger)s->_presentedClaims.count - 1; i >= 0; i--) {
            UIViewController *owner = s->_presentedClaims[(NSUInteger)i]->_controller;
            if (owner && MPIsSameOrParentDescendant(owner, viewController)) {
                [s->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
                wasPresentedClaim = YES;
            }
        }
        for (NSInteger i = (NSInteger)s->_suspendedClaims.count - 1; i >= 0; i--) {
            UIViewController *owner = s->_suspendedClaims[(NSUInteger)i]->_controller;
            if (!owner || MPIsSameOrParentDescendant(owner, viewController)) {
                [s->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
            }
        }
        coveredKey = s->_key;
        if (s->_dismissedPresenter != nil &&
            MPIsSameOrParentDescendant(s->_dismissedPresenter, viewController)) {
            MPClearDismissedRouteLocked(s);
        }
        if (s->_wrapperRoute && s->_wrapperRoute->_hadHostController &&
            s->_wrapperRoute->_hasEmitted && !s->_wrapperRoute->_needsReemit &&
            s->_wrapperRoute->_hostController != nil &&
            MPIsSameOrParentDescendant(s->_wrapperRoute->_hostController, viewController)) {
            coveredHost = s->_wrapperRoute->_coveredHost;
            if (s->_wrapperRoute->_routeKey.length > 0 && (presenter != nil || coveredHost != nil)) {
                s->_dismissedRoute = s->_wrapperRoute;
                s->_dismissedPresenter = MPRemappedDismissedPresenter(coveredHost ?: presenter);
            }
            s->_wrapperRoute = nil;
        }
        if (wasTrackedActive) {
            BOOL clearClaim = (s->_activeClaim != nil &&
                               ((s->_activeClaim->_controller != nil &&
                                 MPIsSameOrParentDescendant(s->_activeClaim->_controller, viewController)) ||
                                (s->_activeClaim->_suppressionController != nil &&
                                 MPIsSameOrParentDescendant(s->_activeClaim->_suppressionController, viewController))));
            MPStateClear(s, clearClaim);
        }
    }
    MPAutoScreenWrapperRouteRecord *wrapperRec = s ? s->_wrapperRoute : nil;
    BOOL hasPendingWrapperForUncoveredHost =
        (wrapperRec != nil &&
         (wrapperRec->_needsReemit || !wrapperRec->_hasEmitted) &&
         wrapperRec->_name.length > 0 &&
         (!wrapperRec->_hadHostController ||
          wrapperRec->_hostController == nil ||
          presenterChain.count == 0 ||
          MPHostMatchesPresenterChain(wrapperRec->_hostController, presenterChain)));
    if (!hasPendingWrapperForUncoveredHost) {
        for (UIViewController *host in _pendingUnattachedWrapperRoutes) {
            MPAutoScreenWrapperRouteRecord *pendingRec = [_pendingUnattachedWrapperRoutes objectForKey:host];
            if (pendingRec != nil &&
                (pendingRec->_needsReemit || !pendingRec->_hasEmitted) &&
                pendingRec->_name.length > 0 &&
                (presenterChain.count == 0 ||
                 MPHostMatchesPresenterChain(host, presenterChain))) {
                hasPendingWrapperForUncoveredHost = YES;
                break;
            }
        }
    }
    BOOL shouldReevaluate = wasTrackedActive || wasPresentedClaim || activeController == nil || hasPendingWrapperForUncoveredHost;
    [_lock unlock];

    // The page below the modal is current again, but its class name isn't its name: only the wrapper knows that.
    if (coveredHost && !MPShouldSkip(self, coveredHost) && !MPControllerOrAncestorHasNoTrack(self, coveredHost, nil) &&
        MPIsControllerVisible(coveredHost)) {
        NSString *coveredName = [MPScreenNameForVC(coveredHost) copy];
        if (coveredName.length > 0) {
            [_lock lock];
            MPAutoScreenSceneState *st = MPFindStateLocked(self, coveredKey);
            if (st == s && _enabled && st->_activeController == nil && st->_wrapperRoute == nil &&
                st->_activeClaim == nil && st->_committedClaim == nil) {
                st->_activeController = coveredHost;
                st->_activeScreenName = coveredName;
            }
            [_lock unlock];
        }
    }

    BOOL dismissedWrapperHost = !shouldReevaluate &&
        !MPHasNoTrack(self, viewController) &&
        (MPIsWrapperControllerClass(self, [viewController class]) ||
         (viewController.isViewLoaded && viewController.view && MPIsWrapperViewClass(self, [viewController.view class])));
    if (!shouldReevaluate && !dismissedWrapperHost) return;
    UIWindowScene *resolvedScene = scene ?: stateScene;
    UIWindow *resolvedWindow = presenterWindow ?: stateWindow;
    if (resolvedWindow && resolvedWindow.isHidden) {
        resolvedWindow = nil;
    }
    if (!resolvedScene && resolvedWindow) {
        resolvedScene = resolvedWindow.windowScene;
    }
    if (!resolvedScene && !resolvedWindow) {
        UIApplication *app = MPSharedApp();
        resolvedScene = MPEligibleWindowScene(app);
        if (!resolvedScene && app && app.applicationState != UIApplicationStateBackground) {
            resolvedWindow = MPPrimaryWindow(MPLegacyWindows(app) ?: @[]);
        }
    }
    UIViewController *windowRoot = resolvedWindow.rootViewController;
    UIViewController *rootHint = presenterWindow.rootViewController ?: windowRoot ?: presenter;
    if (!resolvedScene && !rootHint) return;
    if (shouldReevaluate) {
        MPScheduleSettle(self, resolvedScene, rootHint);
    } else if (dismissedWrapperHost) {
        MPScheduleMissingSwiftUIScreenWarningEvaluation(self, resolvedScene, rootHint);
    }
}

static BOOL MPWrapperRouteMatchesHost(__unsafe_unretained MPAutoScreenWrapperRouteRecord * _Nullable rec,
                                      __unsafe_unretained UIViewController *host) {
    if (!rec) return NO;
    if (!rec->_hadHostController) return YES;
    UIViewController *owner = rec->_hostController;
    if (!owner) return NO;
    return owner == host ||
           MPIsSameOrParentDescendant(owner, host) ||
           MPIsSameOrParentDescendant(host, owner);
}

static UIViewController * _Nullable MPFindVisibleWrapperHost(__unsafe_unretained MPAutoScreenTracker *t,
                                                             __unsafe_unretained UIViewController *root,
                                                             BOOL followPresented,
                                                             NSInteger depth) {
    if (!root || depth >= 32) return nil;
    if (followPresented) {
        UIViewController *presented = root.presentedViewController;
        if (presented && !presented.isBeingDismissed) {
            UIViewController *nested = MPFindVisibleWrapperHost(t, presented, YES, depth + 1);
            if (nested) return nested;
            if (MPHasNoTrackOnVisiblePath(t, presented, 0, NULL) || MPIsOpaqueFullScreen(presented)) return nil;
            return MPFindVisibleWrapperHost(t, root, NO, depth + 1);
        }
    }
    NSInteger kind = MPClassifyController(t, root);
    if (kind == 3) return MPIsControllerVisible(root) ? root : nil;
    if (kind == 1 || kind == 2 || kind == 8) return nil;
    if ([root isKindOfClass:[UINavigationController class]]) {
        UIViewController *child = ((UINavigationController *)root).topViewController;
        return (child && child != root) ? MPFindVisibleWrapperHost(t, child, followPresented, depth + 1) : nil;
    }
    if ([root isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)root).selectedViewController;
        return (selected && selected != root) ? MPFindVisibleWrapperHost(t, selected, followPresented, depth + 1) : nil;
    }
    if ([root isKindOfClass:[UISplitViewController class]]) {
        UISplitViewController *split = (UISplitViewController *)root;
        NSArray<UIViewController *> *vcs = split.viewControllers;
        for (NSUInteger i = vcs.count; i > 0; ) {
            UIViewController *child = vcs[--i];
            if (child != root && MPIsControllerVisible(child) && !MPHasNoTrack(t, child)) {
                UIViewController *nested = MPFindVisibleWrapperHost(t, child, followPresented, depth + 1);
                if (nested) return nested;
            }
        }
        return nil;
    }
#if !TARGET_OS_TV
    if ([root isKindOfClass:[UIPageViewController class]]) {
        NSArray<UIViewController *> *pages = ((UIPageViewController *)root).viewControllers;
        UIViewController *first = (pages.count == 1) ? pages.firstObject : nil;
        return (first && first != root) ? MPFindVisibleWrapperHost(t, first, followPresented, depth + 1) : nil;
    }
#endif
    UIViewController *fullChild = MPFullBoundsChild(root);
    if (fullChild) {
        return MPFindVisibleWrapperHost(t, fullChild, followPresented, depth + 1);
    }
    return nil;
}

static void MPScheduleMissingRouteWarning(__unsafe_unretained MPAutoScreenTracker *t,
                                          __unsafe_unretained UIViewController *wrapperHost,
                                          __unsafe_unretained UIViewController *root,
                                          __unsafe_unretained UIWindowScene * _Nullable scene,
                                          uintptr_t sceneKey) {
    [t->_lock lock];
    if (t->_hasLoggedMissingRouteWrapperWarning || !t->_enabled) {
        [t->_lock unlock];
        return;
    }
    if (t->_hasPendingMissingRouteWarning &&
        t->_pendingMissingRouteWarningHost == wrapperHost &&
        t->_pendingMissingRouteWarningSceneKey == sceneKey) {
        [t->_lock unlock];
        return;
    }
    uint64_t gen = t->_stateGeneration;
    if (++t->_missingRouteWarningSequence == 0) t->_missingRouteWarningSequence = 1;
    uint64_t token = t->_missingRouteWarningSequence;
    t->_hasPendingMissingRouteWarning = YES;
    t->_pendingMissingRouteWarningSceneKey = sceneKey;
    t->_pendingMissingRouteWarningHost = wrapperHost;
    NSTimeInterval delay = sWrapperMissingRouteWarningDelayOverride >= 0.0
        ? sWrapperMissingRouteWarningDelayOverride
        : kMPWrapperMissingRouteWarningDelay;
    [t->_lock unlock];

    __weak MPAutoScreenTracker *weakSelf = t;
    __weak UIViewController *weakHost = wrapperHost;
    __weak UIViewController *weakRoot = root;
    __weak UIWindowScene *weakScene = scene;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MPAutoScreenTracker *strongSelf = weakSelf;
        if (!strongSelf) return;

        [strongSelf->_lock lock];
        BOOL stillCurrent = (strongSelf->_missingRouteWarningSequence == token &&
                             strongSelf->_hasPendingMissingRouteWarning &&
                             strongSelf->_stateGeneration == gen &&
                             !strongSelf->_hasLoggedMissingRouteWrapperWarning &&
                             strongSelf->_enabled);
        if (stillCurrent) {
            strongSelf->_hasPendingMissingRouteWarning = NO;
            strongSelf->_pendingMissingRouteWarningSceneKey = 0;
            strongSelf->_pendingMissingRouteWarningHost = nil;
        }
        [strongSelf->_lock unlock];

        UIViewController *strongHost = weakHost;
        UIViewController *strongRoot = weakRoot;
        UIWindowScene *strongScene = weakScene;
        if (!stillCurrent || !strongHost || !strongRoot) return;

        if (!MPCanTrackNow(strongSelf)) return;
        UIApplication *app = MPSharedApp();
        BOOL sceneOk = strongScene
            ? MPIsEligibleScene(strongScene)
            : (MPConnectedWindowScenes(app).count == 0 && (!app || app.applicationState != UIApplicationStateBackground));
        if (!sceneOk) return;
        UIWindow *hostWindow = strongHost.viewIfLoaded.window;
        if (!hostWindow || hostWindow.isHidden) return;
        if (strongScene && hostWindow.windowScene != strongScene) return;
        if (MPControllerOrAncestorHasNoTrack(strongSelf, strongHost, nil)) return;
        UIViewController *currentWrapperHost = MPFindVisibleWrapperHost(strongSelf, strongRoot, YES, 0);
        if (currentWrapperHost != strongHost) return;

        MParticle *mp = [MParticle sharedInstance];
        BOOL debugEnabled = (mp != nil && mp.logLevel >= MPILogLevelDebug && mp.logLevel != MPILogLevelNone);
        if (!debugEnabled) return;

        uintptr_t checkKey = MPSceneKey(strongScene ?: hostWindow.windowScene);
        BOOL shouldLog = NO;
        [strongSelf->_lock lock];
        BOOL staleAfterChecks = (strongSelf->_missingRouteWarningSequence != token ||
                                 strongSelf->_stateGeneration != gen ||
                                 strongSelf->_hasLoggedMissingRouteWrapperWarning ||
                                 !strongSelf->_enabled);
        if (!staleAfterChecks) {
            MPAutoScreenSceneState *s = MPFindStateLocked(strongSelf, checkKey);
            BOOL hasMatchingRoute = (s && MPWrapperRouteMatchesHost(s->_wrapperRoute, strongHost)) ||
                                    ([strongSelf->_pendingUnattachedWrapperRoutes objectForKey:strongHost] != nil);
            if (!hasMatchingRoute) {
                strongSelf->_hasLoggedMissingRouteWrapperWarning = YES;
                shouldLog = YES;
            }
        }
        [strongSelf->_lock unlock];

        if (shouldLog) {
            MPILogDebug(@"%@", kMPWrapperMissingRouteWarning);
        }
    });
}

static void MPUpdateMissingRouteWarningForNonEmittedEvaluation(__unsafe_unretained MPAutoScreenTracker *t,
                                                               __unsafe_unretained UIViewController *root,
                                                               __unsafe_unretained UIWindowScene * _Nullable resolvedScene,
                                                               uintptr_t key) {
    UIViewController *wrapperHost = MPFindVisibleWrapperHost(t, root, YES, 0);
    if (wrapperHost == nil) {
        [t->_lock lock];
        if (t->_hasPendingMissingRouteWarning && t->_pendingMissingRouteWarningSceneKey == key) {
            MPCancelMissingRouteWarningLocked(t);
        }
        [t->_lock unlock];
        return;
    }
    BOOL hasMatchingRoute = NO;
    [t->_lock lock];
    MPAutoScreenSceneState *s = MPFindStateLocked(t, key);
    hasMatchingRoute = (s && MPWrapperRouteMatchesHost(s->_wrapperRoute, wrapperHost)) ||
                       ([t->_pendingUnattachedWrapperRoutes objectForKey:wrapperHost] != nil);
    if (hasMatchingRoute && t->_hasPendingMissingRouteWarning && t->_pendingMissingRouteWarningSceneKey == key) {
        MPCancelMissingRouteWarningLocked(t);
    }
    [t->_lock unlock];
    if (!hasMatchingRoute) {
        MPScheduleMissingRouteWarning(t, wrapperHost, root, resolvedScene, key);
    }
}

static void MPScheduleMissingRouteWarningEvaluation(__unsafe_unretained MPAutoScreenTracker *t,
                                                    __unsafe_unretained UIWindowScene * _Nullable scene,
                                                    __unsafe_unretained UIViewController * _Nullable rootHint) {
    [t->_lock lock];
    if (!t->_enabled || t->_hasLoggedMissingRouteWrapperWarning) {
        [t->_lock unlock];
        return;
    }
    uint64_t gen = t->_stateGeneration;
    [t->_lock unlock];

    __weak MPAutoScreenTracker *weakSelf = t;
    __weak UIWindowScene *weakScene = scene;
    __weak UIViewController *weakHint = rootHint;
    dispatch_async(dispatch_get_main_queue(), ^{
        MPAutoScreenTracker *strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf->_lock lock];
        BOOL sameGen = (strongSelf->_stateGeneration == gen &&
                        strongSelf->_enabled &&
                        !strongSelf->_hasLoggedMissingRouteWrapperWarning);
        [strongSelf->_lock unlock];
        if (!sameGen || !MPCanTrackNow(strongSelf)) return;

        UIWindowScene *strongScene = weakScene;
        UIViewController *strongHint = weakHint;
        UIApplication *app = MPSharedApp();
        BOOL sceneOk = strongScene
            ? MPIsEligibleScene(strongScene)
            : (MPConnectedWindowScenes(app).count == 0 && (!app || app.applicationState != UIApplicationStateBackground));
        if (!sceneOk) return;

        UIViewController *resolvedRoot = nil;
        if (strongScene) {
            NSArray<UIWindow *> *sceneWindows = strongScene.windows;
            UIWindow *hintWindow = strongHint.viewIfLoaded.window;
            if (hintWindow && !MPWindowsContain(sceneWindows, hintWindow) &&
                !hintWindow.isHidden && hintWindow.windowLevel == UIWindowLevelNormal &&
                hintWindow.windowScene == strongScene) {
                resolvedRoot = hintWindow.rootViewController ?: strongHint;
            } else {
                resolvedRoot = MPPrimaryWindow(sceneWindows).rootViewController;
            }
        } else {
            NSArray<UIWindow *> *legacy = MPLegacyWindows(app);
            UIWindow *hintWindow = strongHint.viewIfLoaded.window;
            resolvedRoot = (legacy && hintWindow && MPWindowsContain(legacy, hintWindow))
                ? MPPrimaryWindow(legacy).rootViewController : strongHint;
        }
        if (!resolvedRoot) return;
        MPUpdateMissingRouteWarningForNonEmittedEvaluation(strongSelf, resolvedRoot, strongScene, MPSceneKey(strongScene));
    });
}

static BOOL MPIsSwiftUIHostingController(__unsafe_unretained UIViewController *vc) {
    Class rootStop = [UIViewController class];
    Class nsObjectClass = [NSObject class];
    for (Class cur = [vc class]; cur && cur != rootStop && cur != nsObjectClass; cur = class_getSuperclass(cur)) {
        NSString *described = [MPStateMachine_PRIVATE mp_className:cur reflected:NO];
        NSString *reflected = [MPStateMachine_PRIVATE mp_className:cur reflected:YES];
        if (MPHasHostingName(reflected) || MPHasHostingName(described)) {
            return YES;
        }
    }
    return NO;
}

static BOOL MPClaimMatchesHost(__unsafe_unretained MPAutoScreenClaimRecord * _Nullable rec,
                               __unsafe_unretained UIViewController *host) {
    if (!rec || rec->_name.length == 0) return NO;
    UIViewController *owner = rec->_controller;
    UIViewController *sup = rec->_suppressionController;
    if (owner != nil && (owner == host ||
                         MPIsSameOrParentDescendant(owner, host) ||
                         MPIsSameOrParentDescendant(host, owner))) {
        return YES;
    }
    if (sup != nil && (sup == host ||
                       MPIsSameOrParentDescendant(sup, host) ||
                       MPIsSameOrParentDescendant(host, sup))) {
        return YES;
    }
    return NO;
}

static BOOL MPHasMatchingSwiftUIClaimLocked(__unsafe_unretained MPAutoScreenTracker *t,
                                            __unsafe_unretained MPAutoScreenSceneState * _Nullable s,
                                            __unsafe_unretained UIViewController *host,
                                            uintptr_t sceneKey) {
    if (s) {
        if (MPClaimMatchesHost(s->_activeClaim, host) ||
            MPClaimMatchesHost(s->_committedClaim, host)) {
            return YES;
        }
        for (NSUInteger i = 0, n = s->_presentedClaims.count; i < n; i++) {
            MPAutoScreenClaimRecord *rec = s->_presentedClaims[i];
            if (!rec->_isReleasedSheetSuppression && MPClaimMatchesHost(rec, host)) return YES;
        }
        for (NSUInteger i = 0, n = s->_suspendedClaims.count; i < n; i++) {
            if (MPClaimMatchesHost(s->_suspendedClaims[i], host)) return YES;
        }
    }
    for (NSUInteger i = 0, n = t->_pendingSwiftUIClaims.count; i < n; i++) {
        MPAutoScreenPendingClaim *pending = t->_pendingSwiftUIClaims[i];
        if (!pending->_tracksHostClaim ||
            pending->_sceneKey != sceneKey ||
            pending->_generation != t->_stateGeneration) {
            continue;
        }
        UIViewController *pendingVC = pending->_controller;
        if (!pendingVC) continue;
        if (pendingVC == host ||
            MPIsSameOrParentDescendant(pendingVC, host) ||
            MPIsSameOrParentDescendant(host, pendingVC)) {
            return YES;
        }
    }
    return NO;
}

static UIViewController * _Nullable MPFindVisibleSwiftUIHostingController(__unsafe_unretained MPAutoScreenTracker *t,
                                                                          __unsafe_unretained UIViewController *root,
                                                                          BOOL followPresented,
                                                                          NSInteger depth,
                                                                          uintptr_t sceneKey) {
    if (!root || depth >= 32) return nil;
    if (followPresented) {
        UIViewController *presented = root.presentedViewController;
        if (presented && !presented.isBeingDismissed) {
            UIViewController *nested = MPFindVisibleSwiftUIHostingController(t, presented, YES, depth + 1, sceneKey);
            if (nested) return nested;
            if (MPHasNoTrackOnVisiblePath(t, presented, 0, NULL) ||
                MPIsOpaqueFullScreen(presented) ||
                MPIsBlockingPresentation(t, presented)) {
                return nil;
            }
            return MPFindVisibleSwiftUIHostingController(t, root, NO, depth + 1, sceneKey);
        }
    }
    NSInteger kind = MPClassifyController(t, root);
    if (kind == 1 || kind == 2 || kind == 3 || kind == 8) return nil;
    if (MPIsSwiftUIHostingController(root)) {
        UIViewController *fullChild = MPFullBoundsChild(root);
        if (fullChild) {
            UIViewController *nested = MPFindVisibleSwiftUIHostingController(t, fullChild, followPresented, depth + 1, sceneKey);
            if (nested) return nested;
            NSInteger childKind = MPClassifyController(t, fullChild);
            if (childKind == 1 || childKind == 2 || childKind == 3 || childKind == 8) return nil;
        }
        return MPIsControllerVisible(root) ? root : nil;
    }
    if ([root isKindOfClass:[UINavigationController class]]) {
        UIViewController *child = ((UINavigationController *)root).topViewController;
        return (child && child != root) ? MPFindVisibleSwiftUIHostingController(t, child, followPresented, depth + 1, sceneKey) : nil;
    }
    if ([root isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)root).selectedViewController;
        return (selected && selected != root) ? MPFindVisibleSwiftUIHostingController(t, selected, followPresented, depth + 1, sceneKey) : nil;
    }
    if ([root isKindOfClass:[UISplitViewController class]]) {
        UISplitViewController *split = (UISplitViewController *)root;
        NSArray<UIViewController *> *vcs = split.viewControllers;
        UIViewController *fallbackHost = nil;
        for (NSUInteger i = vcs.count; i > 0; ) {
            UIViewController *child = vcs[--i];
            if (child != root && MPIsControllerVisible(child) && !MPHasNoTrack(t, child)) {
                UIViewController *nested = MPFindVisibleSwiftUIHostingController(t, child, followPresented, depth + 1, sceneKey);
                if (nested) {
                    [t->_lock lock];
                    BOOL claimed = MPHasMatchingSwiftUIClaimLocked(t, MPFindStateLocked(t, sceneKey), nested, sceneKey);
                    [t->_lock unlock];
                    if (!claimed) return nested;
                    if (!fallbackHost) fallbackHost = nested;
                }
            }
        }
        return fallbackHost;
    }
#if !TARGET_OS_TV
    if ([root isKindOfClass:[UIPageViewController class]]) {
        NSArray<UIViewController *> *pages = ((UIPageViewController *)root).viewControllers;
        UIViewController *first = (pages.count == 1) ? pages.firstObject : nil;
        return (first && first != root) ? MPFindVisibleSwiftUIHostingController(t, first, followPresented, depth + 1, sceneKey) : nil;
    }
#endif
    UIViewController *fullChild = MPFullBoundsChild(root);
    if (fullChild) {
        return MPFindVisibleSwiftUIHostingController(t, fullChild, followPresented, depth + 1, sceneKey);
    }
    return nil;
}

static void MPScheduleMissingSwiftUIScreenWarning(__unsafe_unretained MPAutoScreenTracker *t,
                                                  __unsafe_unretained UIViewController *hostingController,
                                                  __unsafe_unretained UIViewController *root,
                                                  __unsafe_unretained UIWindowScene * _Nullable scene,
                                                  uintptr_t sceneKey) {
    MParticle *mp = [MParticle sharedInstance];
    if (!mp || mp.logLevel < MPILogLevelDebug || mp.logLevel == MPILogLevelNone) {
        return;
    }
    [t->_lock lock];
    if (t->_hasLoggedMissingSwiftUIScreenWarning || !t->_enabled) {
        [t->_lock unlock];
        return;
    }
    if (t->_hasPendingMissingSwiftUIScreenWarning &&
        t->_pendingMissingSwiftUIScreenWarningHost == hostingController &&
        t->_pendingMissingSwiftUIScreenWarningSceneKey == sceneKey) {
        [t->_lock unlock];
        return;
    }
    uint64_t gen = t->_stateGeneration;
    if (++t->_missingSwiftUIScreenWarningSequence == 0) t->_missingSwiftUIScreenWarningSequence = 1;
    uint64_t token = t->_missingSwiftUIScreenWarningSequence;
    t->_hasPendingMissingSwiftUIScreenWarning = YES;
    t->_pendingMissingSwiftUIScreenWarningSceneKey = sceneKey;
    t->_pendingMissingSwiftUIScreenWarningHost = hostingController;
    NSTimeInterval delay = sWrapperMissingRouteWarningDelayOverride >= 0.0
        ? sWrapperMissingRouteWarningDelayOverride
        : kMPWrapperMissingRouteWarningDelay;
    [t->_lock unlock];

    __weak MPAutoScreenTracker *weakSelf = t;
    __weak UIViewController *weakHost = hostingController;
    __weak UIViewController *weakRoot = root;
    __weak UIWindowScene *weakScene = scene;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MPAutoScreenTracker *strongSelf = weakSelf;
        if (!strongSelf) return;

        [strongSelf->_lock lock];
        BOOL stillCurrent = (strongSelf->_missingSwiftUIScreenWarningSequence == token &&
                             strongSelf->_hasPendingMissingSwiftUIScreenWarning &&
                             strongSelf->_stateGeneration == gen &&
                             !strongSelf->_hasLoggedMissingSwiftUIScreenWarning &&
                             strongSelf->_enabled);
        if (stillCurrent) {
            strongSelf->_hasPendingMissingSwiftUIScreenWarning = NO;
            strongSelf->_pendingMissingSwiftUIScreenWarningSceneKey = 0;
            strongSelf->_pendingMissingSwiftUIScreenWarningHost = nil;
        }
        [strongSelf->_lock unlock];

        UIViewController *strongHost = weakHost;
        UIViewController *strongRoot = weakRoot;
        UIWindowScene *strongScene = weakScene;
        if (!stillCurrent || !strongHost || !strongRoot) return;

        if (!MPCanTrackNow(strongSelf)) return;
        UIApplication *app = MPSharedApp();
        BOOL sceneOk = strongScene
            ? MPIsEligibleScene(strongScene)
            : (MPConnectedWindowScenes(app).count == 0 && (!app || app.applicationState != UIApplicationStateBackground));
        if (!sceneOk) return;
        UIWindow *hostWindow = strongHost.viewIfLoaded.window;
        if (!hostWindow || hostWindow.isHidden || !MPIsResolvedPrimaryWindow(hostWindow)) return;
        if (strongScene && hostWindow.windowScene != strongScene) return;
        if (MPControllerOrAncestorHasNoTrack(strongSelf, strongHost, nil)) return;
        uintptr_t checkKey = MPSceneKey(strongScene ?: hostWindow.windowScene);
        UIViewController *currentHostingController = MPFindVisibleSwiftUIHostingController(strongSelf, strongRoot, YES, 0, checkKey);
        if (currentHostingController != strongHost) return;
        UIViewController *currentWrapperHost = MPFindVisibleWrapperHost(strongSelf, strongRoot, YES, 0);
        if (currentWrapperHost != nil && !MPIsControllerPresentedAbove(strongHost, currentWrapperHost)) return;
        UIViewController *currentLeaf = MPResolveLeaf(strongSelf, strongRoot, YES, 0, NO);
        BOOL currentHasTrackableLeaf = (currentLeaf != nil &&
                                        !MPShouldSkip(strongSelf, currentLeaf) &&
                                        MPScreenNameForVC(currentLeaf) != nil);
        if (currentHasTrackableLeaf &&
            !MPIsControllerPresentedAbove(strongHost, currentLeaf)) {
            return;
        }

        MParticle *mp = [MParticle sharedInstance];
        BOOL debugEnabled = (mp != nil && mp.logLevel >= MPILogLevelDebug && mp.logLevel != MPILogLevelNone);
        if (!debugEnabled) return;

        BOOL shouldLog = NO;
        [strongSelf->_lock lock];
        BOOL staleAfterChecks = (strongSelf->_missingSwiftUIScreenWarningSequence != token ||
                                 strongSelf->_stateGeneration != gen ||
                                 strongSelf->_hasLoggedMissingSwiftUIScreenWarning ||
                                 !strongSelf->_enabled);
        if (!staleAfterChecks) {
            MPAutoScreenSceneState *s = MPFindStateLocked(strongSelf, checkKey);
            BOOL hasMatchingWrapperRoute = (s && MPWrapperRouteMatchesHost(s->_wrapperRoute, strongHost)) ||
                                           ([strongSelf->_pendingUnattachedWrapperRoutes objectForKey:strongHost] != nil);
            BOOL hasMatchingClaim = MPHasMatchingSwiftUIClaimLocked(strongSelf, s, strongHost, checkKey);
            if (!hasMatchingWrapperRoute && !hasMatchingClaim) {
                strongSelf->_hasLoggedMissingSwiftUIScreenWarning = YES;
                shouldLog = YES;
            }
        }
        [strongSelf->_lock unlock];

        if (shouldLog) {
            MPILogDebug(@"%@", kMPSwiftUIMissingScreenWarning);
        }
    });
}

static void MPUpdateMissingSwiftUIScreenWarningForEvaluation(__unsafe_unretained MPAutoScreenTracker *t,
                                                             __unsafe_unretained UIViewController *root,
                                                             __unsafe_unretained UIViewController * _Nullable leaf,
                                                             BOOL hasTrackableLeaf,
                                                             __unsafe_unretained UIWindowScene * _Nullable resolvedScene,
                                                             uintptr_t key) {
    MParticle *mp = [MParticle sharedInstance];
    BOOL debugEnabled = (mp != nil && mp.logLevel >= MPILogLevelDebug && mp.logLevel != MPILogLevelNone);
    [t->_lock lock];
    BOOL skip = (!debugEnabled || t->_hasLoggedMissingSwiftUIScreenWarning || !t->_enabled);
    if (skip && t->_hasPendingMissingSwiftUIScreenWarning) {
        MPCancelMissingSwiftUIScreenWarningLocked(t);
    }
    [t->_lock unlock];
    if (skip) return;

    UIViewController *hostingController = MPFindVisibleSwiftUIHostingController(t, root, YES, 0, key);
    UIViewController *wrapperHost = MPFindVisibleWrapperHost(t, root, YES, 0);
    if (wrapperHost != nil && (hostingController == nil || !MPIsControllerPresentedAbove(hostingController, wrapperHost))) {
        [t->_lock lock];
        if (t->_hasPendingMissingSwiftUIScreenWarning && t->_pendingMissingSwiftUIScreenWarningSceneKey == key) {
            MPCancelMissingSwiftUIScreenWarningLocked(t);
        }
        [t->_lock unlock];
        return;
    }
    if (hostingController == nil ||
        (hasTrackableLeaf && leaf != nil &&
         !MPIsControllerPresentedAbove(hostingController, leaf))) {
        [t->_lock lock];
        if (t->_hasPendingMissingSwiftUIScreenWarning && t->_pendingMissingSwiftUIScreenWarningSceneKey == key) {
            MPCancelMissingSwiftUIScreenWarningLocked(t);
        }
        [t->_lock unlock];
        return;
    }
    BOOL suppressed = NO;
    [t->_lock lock];
    MPAutoScreenSceneState *s = MPFindStateLocked(t, key);
    BOOL hasMatchingWrapperRoute = (s && MPWrapperRouteMatchesHost(s->_wrapperRoute, hostingController)) ||
                                   ([t->_pendingUnattachedWrapperRoutes objectForKey:hostingController] != nil);
    BOOL hasMatchingClaim = MPHasMatchingSwiftUIClaimLocked(t, s, hostingController, key);
    suppressed = hasMatchingWrapperRoute || hasMatchingClaim;
    if (suppressed && t->_hasPendingMissingSwiftUIScreenWarning && t->_pendingMissingSwiftUIScreenWarningSceneKey == key) {
        MPCancelMissingSwiftUIScreenWarningLocked(t);
    }
    [t->_lock unlock];
    if (!suppressed) {
        MPScheduleMissingSwiftUIScreenWarning(t, hostingController, root, resolvedScene, key);
    }
}

static void MPScheduleMissingSwiftUIScreenWarningEvaluation(__unsafe_unretained MPAutoScreenTracker *t,
                                                            __unsafe_unretained UIWindowScene * _Nullable scene,
                                                            __unsafe_unretained UIViewController * _Nullable rootHint) {
    MParticle *mp = [MParticle sharedInstance];
    BOOL debugEnabled = (mp != nil && mp.logLevel >= MPILogLevelDebug && mp.logLevel != MPILogLevelNone);
    [t->_lock lock];
    if (!debugEnabled || !t->_enabled || t->_hasLoggedMissingSwiftUIScreenWarning) {
        if (t->_hasPendingMissingSwiftUIScreenWarning) {
            MPCancelMissingSwiftUIScreenWarningLocked(t);
        }
        [t->_lock unlock];
        return;
    }
    uint64_t gen = t->_stateGeneration;
    [t->_lock unlock];

    __weak MPAutoScreenTracker *weakSelf = t;
    __weak UIWindowScene *weakScene = scene;
    __weak UIViewController *weakHint = rootHint;
    dispatch_async(dispatch_get_main_queue(), ^{
        MPAutoScreenTracker *strongSelf = weakSelf;
        if (!strongSelf) return;
        MParticle *currentMP = [MParticle sharedInstance];
        BOOL currentDebugEnabled = (currentMP != nil && currentMP.logLevel >= MPILogLevelDebug && currentMP.logLevel != MPILogLevelNone);
        [strongSelf->_lock lock];
        BOOL sameGen = (currentDebugEnabled &&
                        strongSelf->_stateGeneration == gen &&
                        strongSelf->_enabled &&
                        !strongSelf->_hasLoggedMissingSwiftUIScreenWarning);
        if (!currentDebugEnabled && strongSelf->_hasPendingMissingSwiftUIScreenWarning) {
            MPCancelMissingSwiftUIScreenWarningLocked(strongSelf);
        }
        [strongSelf->_lock unlock];
        if (!sameGen || !MPCanTrackNow(strongSelf)) return;

        UIWindowScene *strongScene = weakScene;
        UIViewController *strongHint = weakHint;
        UIApplication *app = MPSharedApp();
        BOOL sceneOk = strongScene
            ? MPIsEligibleScene(strongScene)
            : (MPConnectedWindowScenes(app).count == 0 && (!app || app.applicationState != UIApplicationStateBackground));
        if (!sceneOk) return;

        UIViewController *resolvedRoot = nil;
        if (strongScene) {
            NSArray<UIWindow *> *sceneWindows = strongScene.windows;
            UIWindow *hintWindow = strongHint.viewIfLoaded.window;
            if (hintWindow && !MPWindowsContain(sceneWindows, hintWindow) &&
                !hintWindow.isHidden && hintWindow.windowLevel == UIWindowLevelNormal &&
                hintWindow.windowScene == strongScene) {
                resolvedRoot = hintWindow.rootViewController ?: strongHint;
            } else {
                resolvedRoot = MPPrimaryWindow(sceneWindows).rootViewController;
            }
        } else {
            NSArray<UIWindow *> *legacy = MPLegacyWindows(app);
            UIWindow *hintWindow = strongHint.viewIfLoaded.window;
            resolvedRoot = (legacy && hintWindow && MPWindowsContain(legacy, hintWindow))
                ? MPPrimaryWindow(legacy).rootViewController : strongHint;
        }
        if (!resolvedRoot) return;
        UIViewController *leaf = MPResolveLeaf(strongSelf, resolvedRoot, YES, 0, NO);
        BOOL hasTrackableLeaf = (leaf != nil && !MPShouldSkip(strongSelf, leaf) && MPScreenNameForVC(leaf) != nil);
        MPUpdateMissingSwiftUIScreenWarningForEvaluation(
            strongSelf, resolvedRoot, hasTrackableLeaf ? leaf : nil, hasTrackableLeaf, strongScene, MPSceneKey(strongScene)
        );
    });
}

- (void)evaluateVisibleScreenNowWithRoot:(UIViewController *)root scene:(nullable UIWindowScene *)scene {
    if (!MPCanTrackNow(self) || (scene && !MPIsEligibleScene(scene))) return;
    UIViewController *leaf = MPResolveLeaf(self, root, YES, 0, NO);
    BOOL hasTrackableLeaf = (leaf != nil && !MPShouldSkip(self, leaf));
    NSString *name = hasTrackableLeaf ? MPScreenNameForVC(leaf) : nil;
    if (!name) hasTrackableLeaf = NO;
    UIWindow *evalWindow = (hasTrackableLeaf ? leaf.viewIfLoaded.window : nil) ?: root.viewIfLoaded.window;
    UIWindowScene *resolvedScene = scene ?: evalWindow.windowScene;
    if (resolvedScene && !MPIsEligibleScene(resolvedScene)) return;
    uintptr_t key = MPSceneKey(resolvedScene);

    [_lock lock];
    MPAutoScreenSceneState *snapshotState = MPFindStateLocked(self, key);
    MPAutoScreenClaimRecord *pendingClaim = snapshotState ? snapshotState->_activeClaim : nil;
    MPAutoScreenClaimRecord *snapshotCommittedClaim = snapshotState ? snapshotState->_committedClaim : nil;
    NSArray<MPAutoScreenClaimRecord *> *snapshotPresentedClaims =
        MPSnapshotPresentedClaimsLocked(snapshotState ? snapshotState->_presentedClaims : nil);
    NSArray<MPAutoScreenClaimRecord *> *snapshotSuspendedClaims =
        MPSnapshotPresentedClaimsLocked(snapshotState ? snapshotState->_suspendedClaims : nil);
    MPAutoScreenWrapperRouteRecord *snapshotWrapperRoute = snapshotState ? snapshotState->_wrapperRoute : nil;
    NSMutableArray<MPAutoScreenWrapperRouteRecord *> *pendingUnattachedSnapshot = nil;
    for (UIViewController *host in _pendingUnattachedWrapperRoutes) {
        MPAutoScreenWrapperRouteRecord *pendingRec = [_pendingUnattachedWrapperRoutes objectForKey:host];
        if (pendingRec &&
            (pendingRec->_needsReemit || !pendingRec->_hasEmitted) &&
            pendingRec->_name.length > 0 &&
            pendingRec->_hostController != nil) {
            if (!pendingUnattachedSnapshot) pendingUnattachedSnapshot = [[NSMutableArray alloc] init];
            [pendingUnattachedSnapshot addObject:pendingRec];
        }
    }
    UIViewController *committedPage = (snapshotCommittedClaim && snapshotCommittedClaim->_name.length > 0)
        ? snapshotCommittedClaim->_controller : nil;
    UIViewController *wrapperRouteHost = snapshotWrapperRoute ? snapshotWrapperRoute->_hostController : nil;
    BOOL snapshotWrapperHasEmitted = snapshotWrapperRoute ? snapshotWrapperRoute->_hasEmitted : NO;
    BOOL snapshotWrapperPending = (snapshotWrapperRoute != nil &&
                                   (snapshotWrapperRoute->_needsReemit || !snapshotWrapperRoute->_hasEmitted) &&
                                   snapshotWrapperRoute->_name.length > 0);
    [_lock unlock];

    // While a visible named page is current, a wrapper inside or around it must not replace it by itself.
    BOOL wrapperSharesCommittedPage = (committedPage != nil &&
                                       wrapperRouteHost != nil &&
                                       snapshotWrapperHasEmitted &&
                                       MPIsControllerVisible(committedPage) &&
                                       (MPIsSameOrParentDescendant(wrapperRouteHost, committedPage) ||
                                        MPIsSameOrParentDescendant(committedPage, wrapperRouteHost)));
    BOOL hasPendingScopedWrapperRoute = (snapshotWrapperPending && !wrapperSharesCommittedPage);
    BOOL hasPendingWrapperRoute = hasPendingScopedWrapperRoute || (pendingUnattachedSnapshot.count > 0);

    if (!hasTrackableLeaf && snapshotSuspendedClaims.count == 0 && !hasPendingWrapperRoute) {
        BOOL hasEmittedWrapperRoute = (snapshotWrapperRoute != nil &&
                                       snapshotWrapperRoute->_hasEmitted &&
                                       !snapshotWrapperRoute->_needsReemit);
        if (pendingClaim != nil || snapshotCommittedClaim != nil || snapshotPresentedClaims.count > 0 || hasEmittedWrapperRoute) {
            [_lock lock];
            MPAutoScreenSceneState *s = MPFindStateLocked(self, key);
            if (s && (s->_activeClaim != nil ||
                      s->_committedClaim != nil ||
                      s->_presentedClaims.count > 0 ||
                      (s->_wrapperRoute != nil && s->_wrapperRoute->_hasEmitted && !s->_wrapperRoute->_needsReemit))) {
                MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
            }
            [_lock unlock];
        }
        MPUpdateMissingRouteWarningForNonEmittedEvaluation(self, root, resolvedScene, key);
        MPUpdateMissingSwiftUIScreenWarningForEvaluation(self, root, nil, NO, resolvedScene, key);
        return;
    }
    if (hasTrackableLeaf) {
        [_lock lock];
        if (_hasPendingMissingRouteWarning && _pendingMissingRouteWarningSceneKey == key) {
            MPCancelMissingRouteWarningLocked(self);
        }
        [_lock unlock];
    }

    NSUInteger snapCount = snapshotPresentedClaims.count;
    NSMutableData *flagsData = snapCount > 0 ? [NSMutableData dataWithLength:snapCount * sizeof(MPClaimTokenFlag)] : nil;
    MPClaimTokenFlag *flags = (MPClaimTokenFlag *)flagsData.mutableBytes;
    if (flags == NULL) snapCount = 0;
    BOOL hasStale = NO;
    BOOL hasVisiblyAbove = NO;
    BOOL presentedClaimSuppressesLeaf = NO;
    BOOL pendingClaimAlreadyRecorded = NO;
    for (NSUInteger i = 0; i < snapCount; i++) {
        MPAutoScreenClaimRecord *rec = snapshotPresentedClaims[i];
        flags[i].token = rec->_claimToken;
        if (pendingClaim && rec->_claimToken == pendingClaim->_claimToken) {
            pendingClaimAlreadyRecorded = YES;
        }
        UIViewController *owner = rec->_controller;
        if (!owner || !MPIsClaimStillPresented(owner)) {
            flags[i].flags = 1;
            hasStale = YES;
            continue;
        }
        if (hasTrackableLeaf && MPIsControllerVisiblyPresentedAbove(owner, leaf)) {
            uint8_t f = 2;
            hasVisiblyAbove = YES;
            BOOL ownerOptedOut = MPHasNoTrack(self, owner) || MPHasNoTrackOnVisiblePath(self, owner, 0, NULL);
            if (!ownerOptedOut) {
                for (UIViewController *anc = owner.parentViewController; anc; anc = anc.parentViewController) {
                    if (MPHasNoTrack(self, anc)) {
                        ownerOptedOut = YES;
                        break;
                    }
                    if (anc == root) break;
                }
            }
            if (ownerOptedOut) f |= 4;
            flags[i].flags = f;
            if (rec->_suppressionController == leaf) {
                presentedClaimSuppressesLeaf = YES;
            }
        }
    }

    uint64_t restorableSuspendedToken = 0;
    BOOL restorableSuspendedPresentedAboveLeaf = NO;
    BOOL hasStaleSuspended = NO;
    BOOL leafCoveredByBlockingModal = NO;
    for (NSInteger i = (NSInteger)snapshotSuspendedClaims.count - 1; i >= 0; i--) {
        MPAutoScreenClaimRecord *rec = snapshotSuspendedClaims[(NSUInteger)i];
        UIViewController *claimVC = rec->_controller;
        if (!claimVC) {
            hasStaleSuspended = YES;
            continue;
        }
        if (restorableSuspendedToken != 0) continue;
        if (!MPIsControllerVisible(claimVC) || MPHasNoTrack(self, claimVC)) continue;
        BOOL ancestorOptedOut = NO;
        UIViewController *ancestorCovering = nil;
        for (UIViewController *anc = claimVC.parentViewController; anc; anc = anc.parentViewController) {
            if (MPHasNoTrack(self, anc)) {
                ancestorOptedOut = YES;
                break;
            }
            if (MPIsSplitOrPageContainer(anc)) {
                UIViewController *covering = MPCoveringBlockingPresentationOnDescendantPath(self, anc, claimVC, 0);
                if (covering != nil) {
                    ancestorOptedOut = YES;
                    ancestorCovering = covering;
                    break;
                }
            }
            if (anc == root) break;
        }
        if (ancestorOptedOut) {
            if (ancestorCovering != nil && hasTrackableLeaf &&
                MPPresentedCoversContainer(ancestorCovering, leaf)) {
                leafCoveredByBlockingModal = YES;
            }
            continue;
        }
        __unsafe_unretained UIViewController *blockingPresented = nil;
        if (MPHasNoTrackOnVisiblePath(self, claimVC, 0, &blockingPresented)) {
            if (blockingPresented != nil && hasTrackableLeaf &&
                MPPresentedCoversContainer(blockingPresented, leaf)) {
                leafCoveredByBlockingModal = YES;
            }
            continue;
        }
        UIViewController *claimSup = rec->_suppressionController;
        if (claimSup && claimSup != claimVC) {
            BOOL supOptedOut = MPHasNoTrack(self, claimSup);
            for (UIViewController *anc = claimSup.parentViewController; !supOptedOut && anc; anc = anc.parentViewController) {
                if (MPHasNoTrack(self, anc)) supOptedOut = YES;
                if (anc == claimVC || anc == root) break;
            }
            if (supOptedOut) continue;
        }
        if (!MPIsInRootHierarchy(claimVC, root) || MPIsAnyModalPresentedAbove(self, claimVC)) continue;
        UIViewController *chainNoTrack = MPFirstNoTrackPresentedInChain(self, claimVC);
        if (chainNoTrack != nil) {
            if (hasTrackableLeaf) {
                UIViewController *anchor = claimVC;
                for (NSInteger aDepth = 0; anchor && aDepth < 32 && !leafCoveredByBlockingModal; anchor = anchor.parentViewController, aDepth++) {
                    UIViewController *p = anchor.presentedViewController;
                    for (NSInteger pDepth = 0; p && pDepth < 32; p = p.presentedViewController, pDepth++) {
                        if (!p.isBeingDismissed && MPControllerOrFullChildHasNoTrack(self, p) &&
                            MPPresentedCoversContainer(p, leaf)) {
                            leafCoveredByBlockingModal = YES;
                            break;
                        }
                    }
                }
            }
            continue;
        }
        BOOL coveredByPresented = NO;
        for (NSUInteger pi = 0; pi < snapCount; pi++) {
            if (flags[pi].flags & 1) continue;
            UIViewController *pOwner = snapshotPresentedClaims[pi]->_controller;
            if (pOwner && MPIsControllerVisiblyPresentedAbove(pOwner, claimVC)) {
                coveredByPresented = YES;
                break;
            }
        }
        if (coveredByPresented) continue;
        BOOL presentedAboveLeaf = NO;
        if (hasTrackableLeaf) {
            UIViewController *deferredTarget = rec->_hasDeferredSuppressionTarget
                ? MPResolveLeaf(self, claimVC, NO, 0, YES) : nil;
            presentedAboveLeaf = (leaf != claimVC) && MPIsControllerVisiblyPresentedAbove(claimVC, leaf);
            BOOL matchesLeaf = (leaf == claimVC) ||
                (claimSup != nil && leaf == claimSup) ||
                (deferredTarget != nil && (leaf == deferredTarget || MPIsNonStandardDescendant(leaf, deferredTarget))) ||
                (rec->_hasDeferredSuppressionTarget && MPIsNonStandardDescendant(leaf, claimVC)) ||
                (MPFullBoundsFallbackParentHost(self, claimVC) == leaf) ||
                presentedAboveLeaf;
            if (!matchesLeaf) continue;
        }
        restorableSuspendedToken = rec->_claimToken;
        restorableSuspendedPresentedAboveLeaf = presentedAboveLeaf;
    }

    BOOL leafSuspendsCommittedClaim = NO;
    if (hasTrackableLeaf && restorableSuspendedToken == 0 && snapshotCommittedClaim != nil &&
        snapshotCommittedClaim->_name.length > 0) {
        UIViewController *committedOwner = snapshotCommittedClaim->_controller;
        if (committedOwner && committedOwner != leaf && MPIsControllerPresentedAbove(leaf, committedOwner)) {
            leafSuspendsCommittedClaim = YES;
        }
    }

    BOOL deferredPendingClaimPresentedAboveLeaf = NO;
    BOOL pendingClaimOwnerOptedOut = NO;
    UIViewController *pendingClaimTopAncestor = nil;
    if (hasTrackableLeaf && !presentedClaimSuppressesLeaf && !pendingClaimAlreadyRecorded && pendingClaim) {
        UIViewController *claimOwner = pendingClaim->_controller;
        if (claimOwner) {
            deferredPendingClaimPresentedAboveLeaf = MPIsControllerVisiblyPresentedAbove(claimOwner, leaf);
            if (deferredPendingClaimPresentedAboveLeaf) {
                pendingClaimTopAncestor = MPTopParentAncestor(claimOwner);
                pendingClaimOwnerOptedOut = MPHasNoTrack(self, claimOwner);
            }
        }
    }

    UIViewController *reresolvedClaimTarget = nil;
    UIViewController *claimFallbackParent = nil;
    if (hasTrackableLeaf && pendingClaim && !presentedClaimSuppressesLeaf && !deferredPendingClaimPresentedAboveLeaf) {
        UIViewController *claimOwner = pendingClaim->_controller;
        if (claimOwner) {
            if (pendingClaim->_hasDeferredSuppressionTarget) {
                reresolvedClaimTarget = MPResolveLeaf(self, claimOwner, NO, 0, YES);
            }
            if (reresolvedClaimTarget == nil) {
                claimFallbackParent = MPFullBoundsFallbackParentHost(self, claimOwner);
            }
        }
    }

    BOOL wrapperHostValid = NO;
    UIViewController *wrapperHost = nil;
    BOOL wrapperOwnsTrackableLeaf = NO;
    UIViewController *adoptedUnattachedHost = nil;
    for (MPAutoScreenWrapperRouteRecord *pendingRec in pendingUnattachedSnapshot) {
        UIViewController *candHost = pendingRec->_hostController;
        if (!candHost) continue;
        BOOL candValid = NO;
        BOOL candOwnsTrackableLeaf = NO;
        if (!hasTrackableLeaf && restorableSuspendedToken == 0) {
            candValid = (MPIsControllerVisible(candHost) &&
                         !MPControllerOrAncestorHasNoTrack(self, candHost, root) &&
                         MPIsInRootHierarchy(candHost, root) &&
                         !MPIsBlockedByPresentedController(self, candHost));
        } else if (hasTrackableLeaf &&
                   pendingClaim == nil &&
                   !presentedClaimSuppressesLeaf &&
                   candHost == leaf) {
            candValid = (MPIsControllerVisible(candHost) &&
                         !MPControllerOrAncestorHasNoTrack(self, candHost, root) &&
                         MPIsInRootHierarchy(candHost, root) &&
                         !MPIsBlockedByPresentedController(self, candHost));
            candOwnsTrackableLeaf = candValid;
        }
        if (candValid) {
            snapshotWrapperRoute = pendingRec;
            wrapperHost = candHost;
            adoptedUnattachedHost = candHost;
            wrapperHostValid = YES;
            wrapperOwnsTrackableLeaf = candOwnsTrackableLeaf;
            break;
        }
    }
    if (!wrapperHostValid && hasPendingScopedWrapperRoute) {
        wrapperHost = snapshotWrapperRoute->_hostController;
        if (!hasTrackableLeaf && restorableSuspendedToken == 0) {
            if (snapshotWrapperRoute->_hadHostController) {
                wrapperHostValid = (wrapperHost != nil &&
                                    MPIsControllerVisible(wrapperHost) &&
                                    !MPControllerOrAncestorHasNoTrack(self, wrapperHost, root) &&
                                    MPIsInRootHierarchy(wrapperHost, root) &&
                                    !MPIsBlockedByPresentedController(self, wrapperHost));
            } else {
                UIViewController *fallbackTarget = leaf ?: root;
                wrapperHostValid = (fallbackTarget != nil &&
                                    !MPControllerOrAncestorHasNoTrack(self, fallbackTarget, root) &&
                                    !MPIsBlockedByPresentedController(self, fallbackTarget));
            }
        } else if (hasTrackableLeaf &&
                   pendingClaim == nil &&
                   !presentedClaimSuppressesLeaf &&
                   snapshotWrapperRoute->_hadHostController &&
                   wrapperHost != nil &&
                   wrapperHost == leaf) {
            wrapperHostValid = (MPIsControllerVisible(wrapperHost) &&
                                !MPControllerOrAncestorHasNoTrack(self, wrapperHost, root) &&
                                MPIsInRootHierarchy(wrapperHost, root) &&
                                !MPIsBlockedByPresentedController(self, wrapperHost));
            wrapperOwnsTrackableLeaf = wrapperHostValid;
        }
    }

    MPAutoScreenClaimRecord *wrapperSnapshotClaim = snapshotCommittedClaim ?: pendingClaim;
    BOOL wrapperSuspendsClaim = NO;
    if (wrapperHostValid && wrapperSnapshotClaim != nil && wrapperSnapshotClaim->_name.length > 0) {
        UIViewController *wrapperCandidateController = wrapperHost ?: (leaf ?: root);
        UIViewController *claimOwner = wrapperSnapshotClaim->_controller;
        if (wrapperCandidateController != nil && claimOwner != nil &&
            claimOwner != wrapperCandidateController &&
            MPIsControllerPresentedAbove(wrapperCandidateController, claimOwner)) {
            wrapperSuspendsClaim = YES;
        }
    }

    [_lock lock];
    if (!_enabled) { [_lock unlock]; return; }
    MPAutoScreenSceneState *s = MPStateLocked(self, key);
    MPStateRecordContainerLocked(s, resolvedScene, evalWindow);
    if (hasStale) {
        for (NSInteger i = (NSInteger)s->_presentedClaims.count - 1; i >= 0; i--) {
            MPAutoScreenClaimRecord *rec = s->_presentedClaims[(NSUInteger)i];
            if (rec->_controller == nil || (MPFindTokenFlags(flags, snapCount, rec->_claimToken) & 1)) {
                [s->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
            }
        }
    }
    if (hasStaleSuspended) {
        for (NSInteger i = (NSInteger)s->_suspendedClaims.count - 1; i >= 0; i--) {
            if (s->_suspendedClaims[(NSUInteger)i]->_controller == nil) {
                [s->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
            }
        }
    }
    NSString *emitName = name ?: @"";
    UIViewController *emitController = leaf;
    NSDictionary<NSString *, id> * _Nullable emitAttributes = nil;
    BOOL isSwiftUIClaimReemit = NO;
    MPAutoScreenClaimRecord *rollbackClaim = nil;
    MPAutoScreenClaimRecord *rollbackPresentedClaim = nil;
    MPAutoScreenClaimRecord *rollbackSuspendedClaim = nil;
    UIViewController *prevSuspendedSuppression = nil;
    BOOL prevSuspendedDeferredFlag = NO;
    BOOL shouldEmit = NO;
    BOOL previousHasLogged = _hasLoggedInitialScreenInSession;
    uint64_t emitId = 0;
    uint64_t evalGen = _stateGeneration;
    NSMutableArray<MPAutoScreenClaimRecord *> *presentedLeafBackups = nil;

    if (!hasTrackableLeaf || wrapperOwnsTrackableLeaf) {
        MPAutoScreenClaimRecord *suspended = nil;
        if (!wrapperOwnsTrackableLeaf && restorableSuspendedToken != 0) {
            for (NSInteger i = (NSInteger)s->_suspendedClaims.count - 1; i >= 0; i--) {
                MPAutoScreenClaimRecord *rec = s->_suspendedClaims[(NSUInteger)i];
                if (rec->_claimToken == restorableSuspendedToken) {
                    suspended = rec;
                    [s->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
                    break;
                }
            }
        }
        if (!suspended || suspended->_controller == nil || suspended->_name.length == 0) {
            MPAutoScreenWrapperRouteRecord *wrapperRec = s->_wrapperRoute;
            if (adoptedUnattachedHost != nil) {
                MPAutoScreenWrapperRouteRecord *pendingRec = [_pendingUnattachedWrapperRoutes objectForKey:adoptedUnattachedHost];
                if (pendingRec == snapshotWrapperRoute) {
                    if (!wrapperHostValid) {
                        if (s->_activeClaim != nil || s->_committedClaim != nil || s->_presentedClaims.count > 0) {
                            MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                        }
                        [_lock unlock];
                        return;
                    }
                    [_pendingUnattachedWrapperRoutes removeObjectForKey:adoptedUnattachedHost];
                    if (wrapperRec != nil &&
                        wrapperRec->_hasEmitted &&
                        !wrapperRec->_needsReemit &&
                        wrapperRec->_hostController == adoptedUnattachedHost &&
                        [wrapperRec->_name isEqualToString:pendingRec->_name] &&
                        MPNullableStringsEqual(wrapperRec->_routeKey, pendingRec->_routeKey)) {
                        MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                        [_lock unlock];
                        return;
                    }
                    if (wrapperRec == nil) {
                        MPAutoScreenWrapperRouteRecord *restored =
                            MPRestoreDismissedRouteIfMatchingLocked(self, s, pendingRec->_name, pendingRec->_routeKey, pendingRec->_attributes, adoptedUnattachedHost);
                        if (restored != nil) {
                            MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                            [_lock unlock];
                            return;
                        }
                    }
                    s->_wrapperRoute = pendingRec;
                    wrapperRec = pendingRec;
                } else {
                    wrapperRec = nil;
                }
            }
            if (wrapperRec && wrapperRec->_hadHostController && wrapperRec->_hostController == nil) {
                s->_wrapperRoute = nil;
                if (s->_activeClaim != nil || s->_committedClaim != nil || s->_presentedClaims.count > 0) {
                    MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                }
                [_lock unlock];
                return;
            }
            if (!wrapperHostValid ||
                !wrapperRec ||
                wrapperRec != snapshotWrapperRoute ||
                !(wrapperRec->_needsReemit || !wrapperRec->_hasEmitted) ||
                wrapperRec->_name.length == 0) {
                if (s->_activeClaim != nil ||
                    s->_committedClaim != nil ||
                    s->_presentedClaims.count > 0 ||
                    (s->_wrapperRoute != nil && s->_wrapperRoute->_hasEmitted && !s->_wrapperRoute->_needsReemit)) {
                    MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                }
                [_lock unlock];
                MPUpdateMissingRouteWarningForNonEmittedEvaluation(self, root, resolvedScene, key);
                MPUpdateMissingSwiftUIScreenWarningForEvaluation(self, root, leaf, hasTrackableLeaf, resolvedScene, key);
                return;
            }
            if (++_emissionSequence == 0) _emissionSequence = 1;
            emitId = _emissionSequence;
            UIViewController *resolvedWrapperController = wrapperHost ?: (leaf ?: root);
            NSString *wrapperEmitName = wrapperRec->_name;
            NSString *wrapperEmitRouteKey = wrapperRec->_routeKey;
            NSDictionary<NSString *, id> *wrapperEmitAttrs = wrapperRec->_attributes;
            wrapperRec->_attributes = MPWrapperAttributesWithoutScreenViewId(wrapperEmitAttrs);
            wrapperRec->_emissionId = emitId;
            wrapperRec->_hasEmitted = YES;
            wrapperRec->_needsReemit = NO;
            if (!wrapperRec->_hadHostController && resolvedWrapperController != nil) {
                wrapperRec->_hostController = resolvedWrapperController;
                wrapperRec->_hadHostController = YES;
            }
            s->_activeController = resolvedWrapperController;
            s->_activeScreenName = [wrapperRec->_name copy];
            s->_emissionId = emitId;
            MPClearDismissedRouteLocked(s);
            if (wrapperSuspendsClaim &&
                (s->_committedClaim == wrapperSnapshotClaim || s->_activeClaim == wrapperSnapshotClaim)) {
                MPSaveSuspendedClaimLocked(s, wrapperSnapshotClaim);
                if (s->_activeClaim == wrapperSnapshotClaim) {
                    s->_activeClaim = nil;
                }
            }
            s->_committedClaim = nil;
            _hasLoggedInitialScreenInSession = YES;
            if (_hasPendingMissingSwiftUIScreenWarning && _pendingMissingSwiftUIScreenWarningSceneKey == key) {
                MPCancelMissingSwiftUIScreenWarningLocked(self);
            }
            uint64_t prevActivityOrder = 0;
            uint64_t activityOrder = MPBeginPendingAutoEmissionLocked(self, s, emitId, evalGen, &prevActivityOrder);
            void (^emitWrapper)(NSString *, NSDictionary<NSString *, id> *, UIViewController * _Nullable, UIWindowScene * _Nullable, void (^)(BOOL)) = _emitWrapperScreen;
            void (^emitAuto)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)) = _emitAutomaticScreen;
            MPStateMachine_PRIVATE *sm = _stateMachine;
            BOOL hasSM = _hasStateMachine;
            [_lock unlock];

            MPDispatchWrapperEmission(
                self, key, emitId, evalGen, previousHasLogged,
                activityOrder, prevActivityOrder,
                wrapperEmitName, wrapperEmitRouteKey, wrapperEmitAttrs,
                resolvedWrapperController, resolvedScene,
                emitWrapper, emitAuto, sm, hasSM
            );
            return;
        }
        if (++_emissionSequence == 0) _emissionSequence = 1;
        emitId = _emissionSequence;
        uint64_t oldSuspendedToken = suspended->_claimToken;
        suspended->_claimToken = emitId;
        suspended->_needsSessionReemit = NO;
        for (NSUInteger pi = 0, pn = s->_presentedClaims.count; pi < pn; pi++) {
            MPAutoScreenClaimRecord *rec = s->_presentedClaims[pi];
            if (rec->_claimToken == oldSuspendedToken) {
                rec->_claimToken = emitId;
                rec->_needsSessionReemit = NO;
            }
        }
        s->_activeController = suspended->_suppressionController ?: suspended->_controller;
        s->_activeScreenName = [suspended->_name copy];
        s->_emissionId = emitId;
        MPClearDismissedRouteLocked(s);
        s->_committedClaim = suspended;
        s->_activeClaim = nil;
        if (s->_wrapperRoute != nil) {
            s->_wrapperRoute->_needsReemit = YES;
        }
        emitName = suspended->_name;
        emitController = suspended->_controller;
        emitAttributes = suspended->_attributes;
        isSwiftUIClaimReemit = YES;
        prevSuspendedSuppression = suspended->_suppressionController;
        prevSuspendedDeferredFlag = suspended->_hasDeferredSuppressionTarget;
        rollbackSuspendedClaim = suspended;
        _hasLoggedInitialScreenInSession = YES;
        shouldEmit = YES;
    }

    if (hasTrackableLeaf && presentedClaimSuppressesLeaf && hasVisiblyAbove) {
        MPAutoScreenClaimRecord *topMatchedPresented = nil;
        for (NSUInteger i = 0, n = s->_presentedClaims.count; i < n; i++) {
            MPAutoScreenClaimRecord *rec = s->_presentedClaims[i];
            if ((MPFindTokenFlags(flags, snapCount, rec->_claimToken) & 2) && rec->_suppressionController == leaf) {
                topMatchedPresented = rec;
            }
        }
        if (topMatchedPresented &&
            !(restorableSuspendedToken != 0 && topMatchedPresented->_claimToken == restorableSuspendedToken)) {
            BOOL topOptedOut = (MPFindTokenFlags(flags, snapCount, topMatchedPresented->_claimToken) & 4) != 0;
            if (!topMatchedPresented->_needsSessionReemit ||
                topMatchedPresented->_isReleasedSheetSuppression ||
                topMatchedPresented->_name.length == 0 ||
                topOptedOut) {
                if (!topMatchedPresented->_isReleasedSheetSuppression &&
                    topMatchedPresented->_name.length > 0 &&
                    !topOptedOut) {
                    MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                }
                if (_hasPendingMissingSwiftUIScreenWarning && _pendingMissingSwiftUIScreenWarningSceneKey == key) {
                    MPCancelMissingSwiftUIScreenWarningLocked(self);
                }
                [_lock unlock];
                return;
            }
            topMatchedPresented->_needsSessionReemit = NO;
            if (s->_activeClaim && s->_activeClaim->_claimToken == topMatchedPresented->_claimToken) {
                s->_activeClaim->_needsSessionReemit = NO;
            }
            rollbackPresentedClaim = topMatchedPresented;
        }
    }
    if (!rollbackPresentedClaim && deferredPendingClaimPresentedAboveLeaf && s->_activeClaim &&
        pendingClaim && s->_activeClaim->_claimToken == pendingClaim->_claimToken) {
        MPAutoScreenClaimRecord *claim = s->_activeClaim;
        UIViewController *claimOwner = claim->_controller;
        if (claimOwner) {
            for (NSInteger i = (NSInteger)s->_presentedClaims.count - 1; i >= 0; i--) {
                MPAutoScreenClaimRecord *rec = s->_presentedClaims[(NSUInteger)i];
                UIViewController *recOwner = rec->_controller;
                if (!recOwner || recOwner == claimOwner ||
                    (rec->_isReleasedSheetSuppression && recOwner == pendingClaimTopAncestor)) {
                    [s->_presentedClaims removeObjectAtIndex:(NSUInteger)i];
                }
            }
            MPAutoScreenClaimRecord *presented = MPNewClaimRecord(
                claimOwner, leaf, claim->_name, claim->_claimId, claim->_attributes, claim->_claimToken, NO
            );
            [s->_presentedClaims addObject:presented];
            BOOL reemit = claim->_needsSessionReemit && claim->_name.length > 0 && !pendingClaimOwnerOptedOut;
            claim->_needsSessionReemit = NO;
            if (!reemit) {
                if (claim->_name.length > 0 && !pendingClaimOwnerOptedOut) {
                    MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                }
                if (_hasPendingMissingSwiftUIScreenWarning && _pendingMissingSwiftUIScreenWarningSceneKey == key) {
                    MPCancelMissingSwiftUIScreenWarningLocked(self);
                }
                [_lock unlock];
                return;
            }
            rollbackPresentedClaim = presented;
        }
    }
    if (rollbackPresentedClaim) {
        emitName = rollbackPresentedClaim->_name;
        emitController = rollbackPresentedClaim->_controller ?: leaf;
        emitAttributes = rollbackPresentedClaim->_attributes;
        isSwiftUIClaimReemit = YES;
        _hasLoggedInitialScreenInSession = YES;
        shouldEmit = YES;
    }
    if (!shouldEmit && s->_activeClaim) {
        MPAutoScreenClaimRecord *claim = s->_activeClaim;
        s->_activeClaim = nil;
        UIViewController *reresolvedTarget = (pendingClaim && claim->_claimToken == pendingClaim->_claimToken)
            ? reresolvedClaimTarget : nil;
        UIViewController *fallbackParent = (pendingClaim && claim->_claimToken == pendingClaim->_claimToken)
            ? claimFallbackParent : nil;
        UIViewController *claimController = claim->_controller;
        UIViewController *claimSuppression = claim->_suppressionController;
        UIViewController *target = reresolvedTarget ?: claimSuppression ?: claimController;
        BOOL allowOwnerDescendantMatch = claim->_hasDeferredSuppressionTarget || claimSuppression == claimController;
        BOOL matchesClaimTarget =
            (target == leaf) ||
            (fallbackParent == leaf) ||
            (claimSuppression == leaf) ||
            (claimController == leaf) ||
            (target != nil && MPIsNonStandardDescendant(leaf, target)) ||
            (allowOwnerDescendantMatch && claimController != nil && MPIsNonStandardDescendant(leaf, claimController));
        if (matchesClaimTarget) {
            s->_activeController = leaf;
            s->_activeScreenName = [name copy];
            s->_emissionId = claim->_claimToken;
            MPClearDismissedRouteLocked(s);
            claim->_suppressionController = leaf;
            s->_committedClaim = claim;
            if (!claim->_needsSessionReemit || claim->_name.length == 0) {
                if (claim->_name.length > 0) {
                    MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
                }
                [_lock unlock];
                MPUpdateMissingSwiftUIScreenWarningForEvaluation(self, root, leaf, hasTrackableLeaf, resolvedScene, key);
                return;
            }
            for (NSUInteger i = 0, n = s->_presentedClaims.count; i < n; i++) {
                MPAutoScreenClaimRecord *rec = s->_presentedClaims[i];
                if (rec->_claimToken == claim->_claimToken) rec->_needsSessionReemit = NO;
            }
            emitId = claim->_claimToken;
            emitName = claim->_name;
            emitAttributes = claim->_attributes;
            isSwiftUIClaimReemit = YES;
            rollbackClaim = claim;
            _hasLoggedInitialScreenInSession = YES;
            shouldEmit = YES;
        }
    }
    if (!shouldEmit && restorableSuspendedToken != 0) {
        MPAutoScreenClaimRecord *suspended = nil;
        for (NSInteger i = (NSInteger)s->_suspendedClaims.count - 1; i >= 0; i--) {
            MPAutoScreenClaimRecord *rec = s->_suspendedClaims[(NSUInteger)i];
            if (rec->_claimToken == restorableSuspendedToken) {
                suspended = rec;
                [s->_suspendedClaims removeObjectAtIndex:(NSUInteger)i];
                break;
            }
        }
        if (suspended && suspended->_controller != nil && suspended->_name.length > 0) {
            if (++_emissionSequence == 0) _emissionSequence = 1;
            emitId = _emissionSequence;
            uint64_t oldSuspendedToken = suspended->_claimToken;
            suspended->_claimToken = emitId;
            suspended->_needsSessionReemit = NO;
            BOOL hasPresentedRecord = NO;
            for (NSUInteger pi = 0, pn = s->_presentedClaims.count; pi < pn; pi++) {
                MPAutoScreenClaimRecord *rec = s->_presentedClaims[pi];
                if (rec->_claimToken == oldSuspendedToken) {
                    rec->_claimToken = emitId;
                    rec->_needsSessionReemit = NO;
                    hasPresentedRecord = YES;
                }
            }
            prevSuspendedSuppression = suspended->_suppressionController;
            prevSuspendedDeferredFlag = suspended->_hasDeferredSuppressionTarget;
            if (restorableSuspendedPresentedAboveLeaf) {
                s->_activeController = suspended->_controller;
                s->_activeScreenName = [suspended->_name copy];
                if (!hasPresentedRecord && suspended->_controller != nil) {
                    [s->_presentedClaims addObject:MPNewClaimRecord(
                        suspended->_controller, leaf, suspended->_name, suspended->_claimId, suspended->_attributes, emitId, NO
                    )];
                }
            } else {
                s->_activeController = leaf;
                s->_activeScreenName = [name copy];
                suspended->_suppressionController = leaf;
                suspended->_hasDeferredSuppressionTarget = NO;
            }
            s->_emissionId = emitId;
            MPClearDismissedRouteLocked(s);
            s->_committedClaim = suspended;
            if (s->_wrapperRoute != nil) {
                s->_wrapperRoute->_needsReemit = YES;
            }
            emitName = suspended->_name;
            emitController = suspended->_controller ?: leaf;
            emitAttributes = suspended->_attributes;
            isSwiftUIClaimReemit = YES;
            rollbackSuspendedClaim = suspended;
            _hasLoggedInitialScreenInSession = YES;
            shouldEmit = YES;
        }
    }
    if (!shouldEmit) {
        if (leafCoveredByBlockingModal) {
            if (_hasPendingMissingSwiftUIScreenWarning && _pendingMissingSwiftUIScreenWarningSceneKey == key) {
                MPCancelMissingSwiftUIScreenWarningLocked(self);
            }
            [_lock unlock];
            return;
        }
        if (s->_activeController == leaf &&
            ([s->_activeScreenName isEqualToString:name] ||
             (s->_wrapperRoute != nil &&
              s->_wrapperRoute->_hasEmitted &&
              !s->_wrapperRoute->_needsReemit &&
              s->_wrapperRoute->_hadHostController &&
              s->_wrapperRoute->_hostController == leaf &&
              [s->_activeScreenName isEqualToString:s->_wrapperRoute->_name]))) {
            MPNoteSuppressedEvaluationLocked(self, s, resolvedScene, root);
            [_lock unlock];
            MPUpdateMissingSwiftUIScreenWarningForEvaluation(self, root, leaf, hasTrackableLeaf, resolvedScene, key);
            return;
        }
        if (leafSuspendsCommittedClaim && s->_committedClaim == snapshotCommittedClaim) {
            MPSaveSuspendedClaimLocked(s, s->_committedClaim);
        }
        if (++_emissionSequence == 0) _emissionSequence = 1;
        emitId = _emissionSequence;
        s->_activeController = leaf;
        s->_activeScreenName = [name copy];
        s->_emissionId = emitId;
        MPClearDismissedRouteLocked(s);
        s->_committedClaim = nil;
        if (s->_wrapperRoute != nil) {
            s->_wrapperRoute->_needsReemit = YES;
        }
        if (hasVisiblyAbove) {
            for (NSUInteger i = 0, n = s->_presentedClaims.count; i < n; i++) {
                MPAutoScreenClaimRecord *rec = s->_presentedClaims[i];
                if (MPFindTokenFlags(flags, snapCount, rec->_claimToken) & 2) {
                    if (!presentedLeafBackups) presentedLeafBackups = [[NSMutableArray alloc] init];
                    MPAutoScreenClaimRecord *backup = MPNewClaimRecord(nil, rec->_suppressionController, nil, nil, nil, rec->_claimToken, NO);
                    backup->_needsSessionReemit = rec->_needsSessionReemit;
                    [presentedLeafBackups addObject:backup];
                    rec->_suppressionController = leaf;
                    rec->_needsSessionReemit = NO;
                }
            }
        }
        _hasLoggedInitialScreenInSession = YES;
    }
    uint64_t prevActivityOrder = s->_lastActivityOrder;
    if (++_activitySequence == 0) _activitySequence = 1;
    uint64_t activityOrder = _activitySequence;
    s->_lastActivityOrder = activityOrder;
    s->_suppressedReturnOrder = 0;
    s->_deferredPeerInvalidationOrder = 0;
    s->_suppressedReturnRoot = nil;
    MPAutoScreenPendingClaim *pendingEmission = [[MPAutoScreenPendingClaim alloc] init];
    pendingEmission->_token = emitId;
    pendingEmission->_sceneKey = key;
    pendingEmission->_generation = evalGen;
    pendingEmission->_activityOrder = activityOrder;
    [_pendingAutoEmissions addObject:pendingEmission];
    void (^emit)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)) = _emitAutomaticScreen;
    MPStateMachine_PRIVATE *sm = _stateMachine;
    BOOL hasSM = _hasStateMachine;
    [_lock unlock];

    if (!MPCanTrackNow(self)) {
        MPRollbackEmission(self, key, emitId, evalGen, previousHasLogged, activityOrder, prevActivityOrder, leaf, presentedLeafBackups, rollbackClaim, rollbackPresentedClaim, rollbackSuspendedClaim, prevSuspendedSuppression, prevSuspendedDeferredFlag);
        return;
    }
    if (isSwiftUIClaimReemit) {
        [_lock lock];
        if (_hasPendingMissingSwiftUIScreenWarning && _pendingMissingSwiftUIScreenWarningSceneKey == key) {
            MPCancelMissingSwiftUIScreenWarningLocked(self);
        }
        [_lock unlock];
    } else {
        MPUpdateMissingSwiftUIScreenWarningForEvaluation(self, root, leaf, hasTrackableLeaf, resolvedScene, key);
    }
    NSDictionary<NSString *, id> *attrs = isSwiftUIClaimReemit
        ? (emitAttributes ?: @{})
        : @{ @"is_auto_page_view": @"true" };
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakLeaf = leaf;
    __weak UIViewController *weakPrevSuspendedSuppression = prevSuspendedSuppression;
    void (^done)(BOOL) = ^(BOOL succeeded) {
        void (^finish)(void) = ^{
            MPAutoScreenTracker *strongSelf = weakSelf;
            if (!strongSelf) return;
            if (succeeded) {
                NSMutableArray<MPAutoScreenDeferredSettle *> *toSettle = nil;
                [strongSelf->_lock lock];
                BOOL matched = NO;
                for (NSInteger i = (NSInteger)strongSelf->_pendingAutoEmissions.count - 1; i >= 0; i--) {
                    if (strongSelf->_pendingAutoEmissions[(NSUInteger)i]->_activityOrder == activityOrder) {
                        [strongSelf->_pendingAutoEmissions removeObjectAtIndex:(NSUInteger)i];
                        matched = YES;
                        break;
                    }
                }
                if (matched && strongSelf->_enabled && strongSelf->_stateGeneration == evalGen) {
                    toSettle = MPInvalidateOtherScenesLocked(strongSelf, key, activityOrder);
                }
                if (matched) {
                    MPClearStaleSuppressedReturnsLocked(strongSelf);
                }
                [strongSelf->_lock unlock];
                if (toSettle.count > 0) {
                    MPSettleDeferredScenes(strongSelf, toSettle);
                }
            } else {
                MPRollbackEmission(strongSelf, key, emitId, evalGen, previousHasLogged, activityOrder, prevActivityOrder, weakLeaf, presentedLeafBackups, rollbackClaim, rollbackPresentedClaim, rollbackSuspendedClaim, weakPrevSuspendedSuppression, prevSuspendedDeferredFlag);
            }
        };
        if ([NSThread isMainThread]) {
            finish();
        } else {
            dispatch_async(dispatch_get_main_queue(), finish);
        }
    };
    if (emit) {
        emit(emitName, attrs, emitController, resolvedScene, done);
    } else if (sm) {
        if (!sm.optOut && ![sm isManualScreenLoggingLatched]) {
            if (isSwiftUIClaimReemit) {
                [MParticle.sharedInstance mp_logSwiftUIClaimScreen:emitName
                                                        attributes:emitAttributes
                                                        controller:emitController
                                                             scene:resolvedScene
                                                        completion:done];
            } else {
                [MParticle.sharedInstance mp_logAutomaticScreen:emitName
                                                     attributes:attrs
                                                     controller:emitController
                                                          scene:resolvedScene
                                                     completion:done];
            }
        } else {
            done(NO);
        }
    } else {
        done(!hasSM);
    }
}

static void MPSettleRemainingActiveScene(__unsafe_unretained MPAutoScreenTracker *t,
                                         __unsafe_unretained UIWindowScene * _Nullable excludedScene) {
    if (!MPCanTrackNow(t)) return;
    UIWindowScene *remaining = MPEligibleWindowSceneExcluding(MPSharedApp(), excludedScene, YES);
    if (!remaining) return;
    UIViewController *root = MPPrimaryWindow(remaining.windows).rootViewController;
    if (root) MPScheduleSettleWithActiveRequirement(t, remaining, root, YES);
}

- (void)handleSceneDidActivate:(NSNotification *)notification {
    if ([notification.name isEqualToString:UIApplicationDidBecomeActiveNotification]) {
        MPEvaluateInitialIfNeeded(self);
        return;
    }
    if (![notification.object isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *scene = (UIWindowScene *)notification.object;
    if (!MPCanTrackNow(self) || !MPIsEligibleScene(scene)) return;
    UIViewController *root = MPPrimaryWindow(scene.windows).rootViewController;
    if (root) MPScheduleSettle(self, scene, root);
}

- (void)handleSceneDidEnterBackground:(NSNotification *)notification {
    if (![notification.object isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *scene = (UIWindowScene *)notification.object;
    uintptr_t sceneKey = MPSceneKey(scene);
    [_lock lock];
    if (_hasPendingMissingRouteWarning && _pendingMissingRouteWarningSceneKey == sceneKey) {
        MPCancelMissingRouteWarningLocked(self);
    }
    if (_hasPendingMissingSwiftUIScreenWarning && _pendingMissingSwiftUIScreenWarningSceneKey == sceneKey) {
        MPCancelMissingSwiftUIScreenWarningLocked(self);
    }
    [_lock unlock];
    MPSettleRemainingActiveScene(self, scene);
}

- (void)handleSceneDidDisconnect:(NSNotification *)notification {
    if (![notification.object isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *scene = (UIWindowScene *)notification.object;
    uintptr_t key = MPSceneKey(scene);

    [_lock lock];
    if (_hasPendingMissingSwiftUIScreenWarning && _pendingMissingSwiftUIScreenWarningSceneKey == key) {
        MPCancelMissingSwiftUIScreenWarningLocked(self);
    }
    MPAutoScreenSceneState *prev = nil;
    for (MPAutoScreenSceneState *cur = _headState; cur; prev = cur, cur = cur->_next) {
        if (cur->_key == key) {
            cur->_settleToken += 1;
            cur->_hasPendingSettle = NO;
            if (prev) prev->_next = cur->_next;
            else _headState = cur->_next;
            cur->_next = nil;
            break;
        }
    }
    [_lock unlock];

    MPSettleRemainingActiveScene(self, scene);
}

- (void)handleWindowDidBecomeKey:(NSNotification *)notification {
    if (![notification.object isKindOfClass:[UIWindow class]] || !MPCanTrackNow(self)) return;
    UIWindow *window = (UIWindow *)notification.object;
    UIWindowScene *scene = window.windowScene;
    if (scene && !MPIsEligibleScene(scene)) return;
    if ([notification.name isEqualToString:UIWindowDidBecomeHiddenNotification]) {
        if (window.windowLevel == UIWindowLevelNormal) return;
        UIWindow *primary = scene ? MPPrimaryWindow(scene.windows) : MPPrimaryWindow(MPLegacyWindows(MPSharedApp()) ?: @[]);
        UIViewController *root = primary.rootViewController;
        if (root) MPScheduleSettle(self, scene, root);
        return;
    }
    if (window.isHidden || !MPIsResolvedPrimaryWindow(window)) return;
    UIViewController *root = window.rootViewController;
    if (root) MPScheduleSettle(self, scene, root);
}

- (BOOL)shouldSkipController:(UIViewController *)viewController {
    return MPShouldSkip(self, viewController);
}

- (BOOL)isInPrimaryWindowAndCoversMostOfIt:(UIViewController *)viewController {
    return MPIsInPrimaryAndCovers(viewController);
}

+ (nullable UIWindowScene *)eligibleWindowSceneInApplication:(UIApplication *)application {
    return MPEligibleWindowScene(application);
}

+ (nullable NSString *)screenNameForViewController:(UIViewController *)viewController {
    return MPScreenNameForVC(viewController);
}

+ (nullable NSString *)extractHostingRootViewNameFromDescribedType:(NSString *)describedType {
    return MPExtractHostingRoot(describedType);
}

+ (BOOL)isControllerSkippedForScreenId:(UIViewController *)viewController {
    return MPResolveLeaf([self shared], viewController, NO, 0, NO) == nil;
}

@end

NS_ASSUME_NONNULL_END
