#import "MPAutoScreenTracker.h"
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
@end

static BOOL (^ _Nullable sIsWindowSceneEligibleOverride)(UIWindowScene *scene) = nil;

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
    "FlutterViewController,UnityDefaultViewController,UnityViewControllerBase,"
    "CDVViewController,CAPBridgeViewController,";

static const char *const kWrapperViewsCSV =
    ",RCTRootView,RCTSurfaceHostingProxyRootView,RCTSurfaceHostingView,FlutterView,";

static const char *const kUnnamedHostingRootsCSV =
    ",AnyView,EmptyView,TupleView,_ConditionalContent,Group,_VariadicView,"
    "NavigationStack,NavigationSplitView,TabView,ModifiedContent,Optional,";

@interface MPAutoScreenSceneState : NSObject {
@package
    uintptr_t _key;
    __weak UIViewController *_activeController;
    NSString * _Nullable _activeScreenName;
    uint64_t _emissionId;
    uint64_t _settleToken;
    BOOL _hasPendingSettle;
    __weak UIViewController *_claimedController;
    MPAutoScreenSceneState * _Nullable _next;
}
@end

@implementation MPAutoScreenSceneState
@end

@implementation MPAutoScreenTracker {
@package
    NSLock *_lock;
    BOOL _enabled;
    BOOL _hooksInstalled;
    BOOL _observing;
    BOOL _hasLoggedInitialScreenInSession;
    uint64_t _stateGeneration;
    uint64_t _emissionSequence;
    MPAutoScreenSceneState * _Nullable _headState;

    __weak MPStateMachine_PRIVATE *_stateMachine;
    BOOL _hasStateMachine;
    BOOL (^ _Nullable _isOptedOutProvider)(void);
    BOOL (^ _Nullable _isManualLatchedProvider)(void);
    void (^ _Nullable _emitAutomaticScreen)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL));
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

static UIWindowScene * _Nullable MPEligibleWindowScene(__unsafe_unretained UIApplication *application) {
    UIWindowScene *active = nil, *inactive = nil;
    NSInteger activeCount = 0, inactiveCount = 0;
    for (UIScene *raw in application.connectedScenes) {
        if (![raw isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)raw;
        if (![ws.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) continue;
        if (ws.activationState == UISceneActivationStateForegroundActive) {
            active = ws; activeCount++;
        } else if (ws.activationState == UISceneActivationStateForegroundInactive) {
            inactive = ws; inactiveCount++;
        }
    }
    return activeCount > 0 ? (activeCount == 1 ? active : nil) : (inactiveCount == 1 ? inactive : nil);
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
    Class cls = [vc class];
    NSString *reflected = [MPStateMachine_PRIVATE mp_className:cls reflected:YES];
    const char *r = reflected.UTF8String;
    if (r) {
        static const char *const kMods[3] = { "Rokt_Widget.", "RoktUXHelper.", "StripePaymentSheet." };
        for (int i = 0; i < 3; i++) {
            for (const char *p = r; (p = strstr(p, kMods[i])) != NULL; p++) {
                if (p == r || p[-1] == '.') return YES;
            }
        }
    }
    NSString *names[3] = { reflected, [MPStateMachine_PRIVATE mp_className:cls reflected:NO], NSStringFromClass(cls) };
    for (int i = 0; i < 3; i++) {
        const char *u = MPShortClassName(names[i]).UTF8String;
        if (!u) continue;
        if (strncmp(u, "RoktModal", 9) == 0 || strncmp(u, "RoktUX", 6) == 0 || strncmp(u, "RoktOverlay", 11) == 0 ||
            strstr(u, "SFSafariViewController") || strstr(u, "SFAuthenticationViewController") ||
            strstr(u, "PayPal") || strstr(u, "STPPayment") || strstr(u, "PaymentSheet")) return YES;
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

static BOOL MPHasNoTrack(__unsafe_unretained UIViewController *vc) {
    SEL s1 = NSSelectorFromString(@"mpNoTrack"), s2 = NSSelectorFromString(@"isMpNoTrack");
    if ([vc respondsToSelector:s1] || [vc respondsToSelector:s2]) {
        id v = [vc valueForKey:@"mpNoTrack"];
        if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v boolValue];
    }
    return NO;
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

// 0: trackable, 1: opt-out, 2: overlay/alert, 3: wrapper, 4: container,
// 5: system bundle, 6: erased hosting / private '_', 7: bare UIKit, 8: explicit system skip
static NSInteger MPClassifyController(__unsafe_unretained UIViewController *vc) {
    if (MPHasNoTrack(vc)) return 1;
    if (MPIsOverlayOrAlert(vc)) return 2;
    Class cls = [vc class];
    NSString *described = [MPStateMachine_PRIVATE mp_className:cls reflected:NO];
    NSString *shortName = MPShortClassName(described);
    if (MPContainsCSV(shortName, kExplicitSystemCSV)) return 8;
    const char *shortU = shortName.UTF8String;
    if (MPContainsCSV(shortName, kWrapperControllersCSV) || (shortU && strncmp(shortU, "RNSScreen", 9) == 0)) return 3;
    if (vc.isViewLoaded && vc.view) {
        NSString *viewShort = MPShortClassName([MPStateMachine_PRIVATE mp_className:[vc.view class] reflected:NO]);
        if (MPContainsCSV(viewShort, kWrapperViewsCSV)) return 3;
    }
    if (MPIsStandardContainer(vc)) return 4;
    NSString *reflected = [MPStateMachine_PRIVATE mp_className:cls reflected:YES];
    if (MPHasHostingName(reflected) || MPHasHostingName(described)) {
        return MPExtractHostingRoot(described) == nil ? 6 : 0;
    }
    if (MPContainsCSV(shortName, kBareUIKitCSV)) return 7;
    const char *bundlePath = [NSBundle bundleForClass:cls].bundlePath.UTF8String;
    if (bundlePath && (strstr(bundlePath, "/System/Library/") != NULL || strncmp(bundlePath, "/Library/", 9) == 0)) return 5;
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

static BOOL MPIsFallbackEligible(__unsafe_unretained UIViewController *child, BOOL followPresented, NSInteger depth) {
    if (depth >= 32) return NO;
    if (followPresented) {
        UIViewController *presented = child.presentedViewController;
        if (presented && !presented.isBeingDismissed &&
            (MPHasNoTrack(presented) || MPIsOpaqueFullScreen(presented))) return NO;
    }
    NSInteger kind = MPClassifyController(child);
    if (kind >= 1 && kind <= 4) return NO;
    UIViewController *grand = MPFullBoundsChild(child);
    return grand ? MPIsFallbackEligible(grand, followPresented, depth + 1) : (kind >= 5);
}

static BOOL MPShouldSkip(__unsafe_unretained UIViewController *vc) {
    if (MPClassifyController(vc) != 0 || MPIsSmallEmbeddedChild(vc)) return YES;
    UIViewController *fullChild = MPFullBoundsChild(vc);
    return fullChild && !MPIsFallbackEligible(fullChild, NO, 0);
}

static UIViewController * _Nullable MPFallbackParentHost(__unsafe_unretained UIViewController *child) {
    if (!MPIsFallbackEligible(child, YES, 0)) return nil;
    UIViewController *cur = child.parentViewController;
    for (NSInteger depth = 0; cur && depth < 32; cur = cur.parentViewController, depth++) {
        if (MPIsStandardContainer(cur) || MPHasNoTrack(cur)) return nil;
        if (!MPShouldSkip(cur)) return cur;
    }
    return nil;
}

static BOOL MPIsNonStandardDescendant(__unsafe_unretained UIViewController *vc, __unsafe_unretained UIViewController *ancestor) {
    __unsafe_unretained UIViewController *cur = vc.parentViewController;
    for (NSInteger depth = 0; cur && depth < 32; cur = cur.parentViewController, depth++) {
        if (cur == ancestor) return YES;
        if (MPIsStandardContainer(cur)) return NO;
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

static UIViewController * _Nullable MPResolveLeaf(__unsafe_unretained UIViewController *root, BOOL followPresented, NSInteger depth);

static BOOL MPShouldClearActive(__unsafe_unretained UIViewController *vc, __unsafe_unretained UIViewController * _Nullable active) {
    if (MPIsSmallEmbeddedChild(vc) || !vc.isViewLoaded) return NO;
    UIWindow *w = vc.view.window;
    if (!w || w.isHidden || !MPIsResolvedPrimaryWindow(w)) return NO;
    if (active && (MPIsActiveExposed(active, vc) ||
                   (MPIsNonStandardDescendant(vc, active) && MPIsFallbackEligible(vc, YES, 0)))) return NO;
    UIViewController *top = MPTopParentAncestor(vc);
    UIViewController *anc = vc.parentViewController;
    for (NSInteger ancDepth = 0; anc && ancDepth < 32; anc = anc.parentViewController, ancDepth++) {
        NSInteger ancKind = MPClassifyController(anc);
        if (ancKind == 2 || ancKind == 8) return NO;
    }
    if (!(active && MPTopParentAncestor(active) == top)) {
        if (!MPIsInPrimaryAndCovers(vc) ||
            (top.presentingViewController != nil && !MPIsOpaqueFullScreen(top))) return NO;
    }
    NSInteger kind = MPClassifyController(vc);
    if (kind == 1 || kind == 3) return YES;
    if (kind == 2 || kind == 4) return NO;
    if (MPFullBoundsChild(vc) != nil && (kind != 5 || MPResolveLeaf(vc, NO, 0) != nil)) return NO;
    return kind == 5 || kind == 6 || kind == 7;
}

static UIViewController * _Nullable MPResolveLeaf(__unsafe_unretained UIViewController *root, BOOL followPresented, NSInteger depth) {
    if (depth >= 32 || MPHasNoTrack(root)) return nil;
    if (followPresented) {
        UIViewController *presented = root.presentedViewController;
        if (presented && !presented.isBeingDismissed) {
            UIViewController *leaf = MPResolveLeaf(presented, YES, depth + 1);
            if (leaf) return leaf;
            if (MPHasNoTrack(presented) || MPIsOpaqueFullScreen(presented)) return nil;
            return MPResolveLeaf(root, NO, depth + 1);
        }
    }
    NSInteger kind = MPClassifyController(root);
    if (kind == 1 || kind == 2 || kind == 3 || kind == 8) return nil;
    if ([root isKindOfClass:[UINavigationController class]]) {
        UIViewController *child = ((UINavigationController *)root).topViewController;
        if (child && child != root) return MPResolveLeaf(child, followPresented, depth + 1);
    }
    if ([root isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)root).selectedViewController;
        if (selected && selected != root) return MPResolveLeaf(selected, followPresented, depth + 1);
    }
    if ([root isKindOfClass:[UISplitViewController class]]) {
        UISplitViewController *split = (UISplitViewController *)root;
        NSArray<UIViewController *> *vcs = split.viewControllers;
        if (vcs.count > 1 && !split.isCollapsed) return nil;
        for (NSUInteger i = vcs.count; i > 0; ) {
            UIViewController *child = vcs[--i];
            if (child != root && MPIsControllerVisible(child) && !MPHasNoTrack(child)) {
                UIViewController *leaf = MPResolveLeaf(child, followPresented, depth + 1);
                if (leaf) return leaf;
            }
        }
        return nil;
    }
#if !TARGET_OS_TV
    if ([root isKindOfClass:[UIPageViewController class]]) {
        NSArray<UIViewController *> *pages = ((UIPageViewController *)root).viewControllers;
        UIViewController *first = (pages.count == 1) ? pages.firstObject : nil;
        return (first && first != root) ? MPResolveLeaf(first, followPresented, depth + 1) : nil;
    }
#endif
    UIViewController *fullChild = MPFullBoundsChild(root);
    if (fullChild) {
        UIViewController *leaf = MPResolveLeaf(fullChild, followPresented, depth + 1);
        if (leaf) return leaf;
        if (!MPIsFallbackEligible(fullChild, followPresented, 0)) return nil;
    }
    return (MPIsControllerVisible(root) && !MPShouldSkip(root)) ? root : nil;
}

// MARK: - State, Locking & Swizzling Helpers

static void MPStateClear(__unsafe_unretained MPAutoScreenSceneState *s, BOOL clearClaim) {
    s->_activeController = nil;
    s->_activeScreenName = nil;
    s->_emissionId = 0;
    if (clearClaim) s->_claimedController = nil;
}

static MPAutoScreenSceneState * _Nullable MPFindStateLocked(__unsafe_unretained MPAutoScreenTracker *t, uintptr_t key) {
    for (__unsafe_unretained MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
        if (cur->_key == key) return cur;
    }
    return nil;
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

static void MPClearStateLocked(__unsafe_unretained MPAutoScreenTracker *t) {
    t->_stateGeneration += 1;
    t->_hasLoggedInitialScreenInSession = NO;
    t->_headState = nil;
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

static void MPRollbackEmission(MPAutoScreenTracker *t, uintptr_t key, uint64_t emitId, uint64_t gen, BOOL prevLogged) {
    [t->_lock lock];
    if (t->_stateGeneration == gen) {
        MPAutoScreenSceneState *s = MPFindStateLocked(t, key);
        if (s && s->_emissionId == emitId) MPStateClear(s, NO);
        if (!prevLogged) {
            BOOL anyActive = NO;
            for (MPAutoScreenSceneState *cur = t->_headState; cur; cur = cur->_next) {
                if (cur->_activeController) { anyActive = YES; break; }
            }
            if (!anyActive) t->_hasLoggedInitialScreenInSession = NO;
        }
    }
    [t->_lock unlock];
}

static void MPScheduleSettle(MPAutoScreenTracker *t, UIWindowScene * _Nullable scene, UIViewController * _Nullable rootHint) {
    uintptr_t key = MPSceneKey(scene);
    [t->_lock lock];
    uint64_t gen = t->_stateGeneration;
    MPAutoScreenSceneState *s = MPStateLocked(t, key);
    uint64_t token = ++s->_settleToken;
    s->_hasPendingSettle = YES;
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
                shouldRun = YES;
            }
        }
        [strongSelf->_lock unlock];
        if (!shouldRun) return;

        UIWindowScene *strongScene = weakScene;
        UIViewController *strongHint = weakHint;
        UIViewController *resolvedRoot = nil;
        if (strongScene) {
            if (!MPIsEligibleScene(strongScene)) return;
            resolvedRoot = MPPrimaryWindow(strongScene.windows).rootViewController;
        } else {
            NSArray<UIWindow *> *legacy = MPLegacyWindows(MPSharedApp());
            UIWindow *hintWindow = strongHint.viewIfLoaded.window;
            resolvedRoot = (legacy && hintWindow && MPWindowsContain(legacy, hintWindow))
                ? MPPrimaryWindow(legacy).rootViewController : strongHint;
        }
        if (resolvedRoot) [strongSelf evaluateVisibleScreenNowWithRoot:resolvedRoot scene:strongScene];
    });
}

static void MPEvaluateInitialIfNeeded(MPAutoScreenTracker * _Nullable t) {
    if (!t || ![NSThread isMainThread] || !MPCanTrackNow(t)) return;
    UIApplication *app = MPSharedApp();
    if (!app) return;
    [t->_lock lock];
    BOOL alreadyLogged = t->_hasLoggedInitialScreenInSession;
    [t->_lock unlock];
    if (alreadyLogged) return;

    BOOL hasWindowScene = NO;
    for (UIScene *raw in app.connectedScenes) {
        if ([raw isKindOfClass:[UIWindowScene class]]) { hasWindowScene = YES; break; }
    }
    UIWindowScene *targetScene = nil;
    UIViewController *targetRoot = nil;
    if (hasWindowScene) {
        targetScene = MPEligibleWindowScene(app);
        if (targetScene) targetRoot = MPPrimaryWindow(targetScene.windows).rootViewController;
    } else if (app.applicationState != UIApplicationStateBackground) {
        NSArray<UIWindow *> *legacy = MPLegacyWindows(app);
        if (!legacy) return;
        targetRoot = MPPrimaryWindow(legacy).rootViewController;
    } else {
        return;
    }
    if (!targetRoot) return;
    uintptr_t key = MPSceneKey(targetScene);
    [t->_lock lock];
    MPAutoScreenSceneState *st = MPFindStateLocked(t, key);
    BOOL hasPending = st ? st->_hasPendingSettle : NO;
    [t->_lock unlock];
    if (!hasPending) MPScheduleSettle(t, targetScene, targetRoot);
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
            if (isAppear) [[MPAutoScreenTracker shared] handleViewDidAppear:vc];
            else [[MPAutoScreenTracker shared] handleViewDidDisappear:vc];
        }
    });
    method_setImplementation(method, replacement);
}

static void MPInstallHooksOnce(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        MPSwizzleLifecycle(@selector(viewDidAppear:), YES);
        MPSwizzleLifecycle(@selector(viewDidDisappear:), NO);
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

- (instancetype)init {
    if ((self = [super init])) {
        _lock = [[NSLock alloc] init];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)attachStateMachine:(MPStateMachine_PRIVATE *)stateMachine {
    [_lock lock];
    _stateMachine = stateMachine;
    _hasStateMachine = YES;
    [_lock unlock];
}

- (void)configureCallbacksWithIsOptedOut:(nullable BOOL (^)(void))isOptedOut
                         isManualLatched:(nullable BOOL (^)(void))isManualLatched
                                    emit:(nullable void (^)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)))emit {
    [_lock lock];
    if (isOptedOut) _isOptedOutProvider = [isOptedOut copy];
    if (isManualLatched) _isManualLatchedProvider = [isManualLatched copy];
    if (emit) _emitAutomaticScreen = [emit copy];
    [_lock unlock];
}

- (BOOL)isEnabled {
    [_lock lock];
    BOOL v = _enabled;
    [_lock unlock];
    return v;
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
            NSNotificationName names[4] = {
                UISceneDidActivateNotification, UIApplicationDidBecomeActiveNotification,
                UIWindowDidBecomeKeyNotification, UIWindowDidBecomeHiddenNotification
            };
            for (int i = 0; i < 4; i++) {
                SEL sel = (i < 2) ? @selector(handleSceneDidActivate:) : @selector(handleWindowDidBecomeKey:);
                [nc addObserver:self selector:sel name:names[i] object:nil];
            }
        }
    }
    BOOL shouldEvaluateInitial = newEnabled && !wasEnabled && !_hasLoggedInitialScreenInSession;
    if (!newEnabled) {
        MPClearStateLocked(self);
        if (_observing) {
            _observing = NO;
            [[NSNotificationCenter defaultCenter] removeObserver:self];
        }
    }
    [_lock unlock];
    if (shouldEvaluateInitial) [self reEvaluateVisibleScreenIfEnabled];
}

- (void)reEvaluateVisibleScreenIfEnabled {
    if (!self.isEnabled) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{ MPEvaluateInitialIfNeeded(weakSelf); });
}

- (void)resetSessionState {
    [_lock lock];
    MPClearStateLocked(self);
    [_lock unlock];
}

- (void)claimSwiftUIScreenWithName:(NSString *)name
                        controller:(nullable UIViewController *)controller
                             scene:(nullable UIWindowScene *)scene {
    UIViewController *resolvedController = controller ?: [MPStateMachine_PRIVATE mp_resolveVisibleController];
    UIWindowScene *resolvedScene = scene ?: resolvedController.viewIfLoaded.window.windowScene;
    uintptr_t key = MPSceneKey(resolvedScene);

    [_lock lock];
    MPAutoScreenSceneState *s = MPStateLocked(self, key);
    s->_settleToken += 1;
    s->_hasPendingSettle = NO;
    s->_claimedController = resolvedController;
    if (resolvedController) {
        s->_activeController = resolvedController;
        s->_activeScreenName = [name copy];
        s->_emissionId = 0;
    }
    _hasLoggedInitialScreenInSession = YES;
    [_lock unlock];
}

- (void)handleViewDidAppear:(UIViewController *)viewController {
    if (!MPCanTrackNow(self)) return;
    UIWindow *window = viewController.viewIfLoaded.window;
    if (!window) return;
    UIWindowScene *scene = window.windowScene;
    if (scene && !MPIsEligibleScene(scene)) return;
    uintptr_t key = MPSceneKey(scene);
    if (MPShouldSkip(viewController)) {
        [_lock lock];
        MPAutoScreenSceneState *st = MPFindStateLocked(self, key);
        UIViewController *active = st ? st->_activeController : nil;
        [_lock unlock];
        if (MPShouldClearActive(viewController, active)) {
            [_lock lock];
            MPAutoScreenSceneState *cur = MPFindStateLocked(self, key);
            if (cur && cur->_activeController == active) MPStateClear(cur, YES);
            [_lock unlock];
        }
        UIViewController *fallbackHost = MPFallbackParentHost(viewController);
        if (fallbackHost && fallbackHost != active && MPIsResolvedPrimaryWindow(window)) {
            MPScheduleSettle(self, scene, window.rootViewController ?: fallbackHost);
        }
        return;
    }
    if (!MPIsResolvedPrimaryWindow(window)) return;
    MPScheduleSettle(self, scene, window.rootViewController ?: viewController);
}

- (void)handleViewDidDisappear:(UIViewController *)viewController {
    if (!MPCanTrackNow(self)) return;
    UIViewController *cursor = viewController;
    while (cursor && !cursor.isBeingDismissed) cursor = cursor.parentViewController;
    if (!cursor) return;
    UIViewController *presenter = viewController.presentingViewController;
    UIWindowScene *scene = viewController.viewIfLoaded.window.windowScene ?: presenter.viewIfLoaded.window.windowScene;
    uintptr_t key = MPSceneKey(scene);

    [_lock lock];
    MPAutoScreenSceneState *s = MPFindStateLocked(self, key);
    if (s && s->_activeController == viewController) {
        MPStateClear(s, s->_claimedController == viewController);
    }
    [_lock unlock];
    MPScheduleSettle(self, scene, presenter.viewIfLoaded.window.rootViewController ?: presenter);
}

- (void)evaluateVisibleScreenNowWithRoot:(UIViewController *)root scene:(nullable UIWindowScene *)scene {
    if (!MPCanTrackNow(self) || (scene && !MPIsEligibleScene(scene))) return;
    UIViewController *leaf = MPResolveLeaf(root, YES, 0);
    if (!leaf || MPShouldSkip(leaf)) return;
    NSString *name = MPScreenNameForVC(leaf);
    if (!name) return;
    UIWindowScene *resolvedScene = scene ?: leaf.viewIfLoaded.window.windowScene;
    if (resolvedScene && !MPIsEligibleScene(resolvedScene)) return;
    uintptr_t key = MPSceneKey(resolvedScene);

    [_lock lock];
    if (!_enabled) { [_lock unlock]; return; }
    MPAutoScreenSceneState *s = MPStateLocked(self, key);
    UIViewController *claimed = s->_claimedController;
    if (claimed) {
        s->_claimedController = nil;
        if (claimed == leaf || MPIsNonStandardDescendant(leaf, claimed)) {
            s->_activeController = leaf;
            s->_activeScreenName = [name copy];
            s->_emissionId = 0;
            [_lock unlock];
            return;
        }
    }
    if (s->_activeController == leaf && [s->_activeScreenName isEqualToString:name]) {
        [_lock unlock];
        return;
    }
    BOOL previousHasLogged = _hasLoggedInitialScreenInSession;
    if (++_emissionSequence == 0) _emissionSequence = 1;
    uint64_t emitId = _emissionSequence;
    uint64_t evalGen = _stateGeneration;
    s->_activeController = leaf;
    s->_activeScreenName = [name copy];
    s->_emissionId = emitId;
    _hasLoggedInitialScreenInSession = YES;
    void (^emit)(NSString *, NSDictionary<NSString *, id> *, UIViewController *, UIWindowScene * _Nullable, void (^)(BOOL)) = _emitAutomaticScreen;
    MPStateMachine_PRIVATE *sm = _stateMachine;
    BOOL hasSM = _hasStateMachine;
    [_lock unlock];

    if (!MPCanTrackNow(self)) {
        MPRollbackEmission(self, key, emitId, evalGen, previousHasLogged);
        return;
    }
    NSDictionary<NSString *, id> *attrs = @{ @"is_auto_page_view": @"true" };
    __weak typeof(self) weakSelf = self;
    void (^done)(BOOL) = ^(BOOL succeeded) {
        if (!succeeded) {
            MPAutoScreenTracker *strongSelf = weakSelf;
            if (strongSelf) MPRollbackEmission(strongSelf, key, emitId, evalGen, previousHasLogged);
        }
    };
    if (emit) {
        emit(name, attrs, leaf, resolvedScene, done);
    } else if (sm) {
        if (!sm.optOut && ![sm isManualScreenLoggingLatched]) {
            [MParticle.sharedInstance mp_logAutomaticScreen:name
                                                 attributes:attrs
                                                 controller:leaf
                                                      scene:resolvedScene
                                                 completion:done];
        } else {
            done(NO);
        }
    } else {
        done(!hasSM);
    }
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
    return MPShouldSkip(viewController);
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
    return MPResolveLeaf(viewController, NO, 0) == nil;
}

@end

NS_ASSUME_NONNULL_END
