#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class MPStateMachine_PRIVATE;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MPWrapperRouteScreenViewIdStatus) {
    MPWrapperRouteScreenViewIdStatusFallbackAllowed = 0,
    MPWrapperRouteScreenViewIdStatusResolved = 1,
    MPWrapperRouteScreenViewIdStatusUnknownRouteKey = 2,
    MPWrapperRouteScreenViewIdStatusOptedOut = 3,
};

@interface MPAutoScreenTracker : NSObject

@property (class, nonatomic, readonly, strong) MPAutoScreenTracker *shared;
@property (class, nonatomic, readonly, copy) NSString *autoPageViewAttributeKey;
@property (class, nonatomic, copy, nullable) BOOL (^isWindowSceneEligibleOverride)(UIWindowScene *scene);
@property (class, nonatomic, copy, nullable) NSArray<UIWindowScene *> * (^connectedWindowScenesOverride)(UIApplication *application);
@property (class, nonatomic) NSTimeInterval wrapperMissingRouteWarningDelayOverride;
@property (class, nonatomic) NSTimeInterval earlyPlacementAppearTimeoutOverride;

@property (nonatomic, readonly) BOOL isEnabled;
@property (nonatomic, readonly) BOOL isAutoScreenTrackingActive;
@property (nonatomic, readonly) BOOL areHooksInstalled;

- (instancetype)init;

- (void)attachStateMachine:(MPStateMachine_PRIVATE *)stateMachine
    NS_SWIFT_NAME(attach(stateMachine:));

- (void)configureCallbacksWithIsOptedOut:(nullable BOOL (^)(void))isOptedOut
                         isManualLatched:(nullable BOOL (^)(void))isManualLatched
                                    emit:(nullable void (^)(NSString *name,
                                                            NSDictionary<NSString *, id> *attributes,
                                                            UIViewController *controller,
                                                            UIWindowScene * _Nullable scene,
                                                            void (^completion)(BOOL succeeded)))emit
    NS_SWIFT_NAME(configureCallbacksRaw(isOptedOut:isManualLatched:emit:));

- (void)resetManualLatchedProvider;

- (void)configureWrapperEmitCallback:(nullable void (^)(NSString *name,
                                                        NSDictionary<NSString *, id> *attributes,
                                                        UIViewController * _Nullable controller,
                                                        UIWindowScene * _Nullable scene,
                                                        void (^completion)(BOOL succeeded)))emitWrapper
    NS_SWIFT_NAME(configureWrapperEmitCallback(_:));

- (void)setEnabled:(BOOL)newEnabled installSwizzles:(BOOL)installSwizzles
    NS_SWIFT_NAME(setEnabled(_:installSwizzles:));

- (nullable id)addAutoScreenEnabledObserver:(void (^)(BOOL active))observer
    NS_SWIFT_NAME(addAutoScreenEnabledObserver(_:));

- (void)removeAutoScreenEnabledObserver:(nullable id)token
    NS_SWIFT_NAME(removeAutoScreenEnabledObserver(_:));

- (void)notifyAutoScreenActiveStateDidChange;

+ (nullable NSDictionary<NSString *, id> *)sanitizedWrapperAttributes:(nullable NSDictionary<NSString *, id> *)attributes
    NS_SWIFT_NAME(sanitizedWrapperAttributes(_:));

- (void)reEvaluateVisibleScreenIfEnabled;
- (void)resetSessionState;
- (void)resetWorkspaceState;
- (void)resetAllState;

- (void)reportWrapperRouteWithName:(nullable NSString *)screenName
                          routeKey:(nullable NSString *)routeKey
                        attributes:(nullable NSDictionary<NSString *, id> *)attributes
                        controller:(UIViewController *)controller
                             scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(reportWrapperRoute(name:routeKey:attributes:controller:scene:));

- (void)reportWrapperRouteWithName:(nullable NSString *)screenName
                          routeKey:(nullable NSString *)routeKey
                        attributes:(nullable NSDictionary<NSString *, id> *)attributes
                        controller:(UIViewController *)controller
                             scene:(nullable UIWindowScene *)scene
                      stateMachine:(nullable MPStateMachine_PRIVATE *)expectedStateMachine
    NS_SWIFT_NAME(reportWrapperRoute(name:routeKey:attributes:controller:scene:stateMachine:));

- (nullable NSString *)screenViewIdForWrapperRouteKey:(nullable NSString *)routeKey
                                         stateMachine:(nullable MPStateMachine_PRIVATE *)expectedStateMachine
    NS_SWIFT_NAME(screenViewIdForWrapperRoute(routeKey:stateMachine:));

- (nullable NSString *)screenViewIdForWrapperRouteKey:(nullable NSString *)routeKey
                                         stateMachine:(nullable MPStateMachine_PRIVATE *)expectedStateMachine
                                               status:(MPWrapperRouteScreenViewIdStatus * _Nullable)statusOut;

- (uint64_t)claimSwiftUIScreenWithName:(NSString *)name
                               claimId:(nullable NSString *)claimId
                            attributes:(nullable NSDictionary<NSString *, id> *)attributes
                            controller:(nullable UIViewController *)controller
                                 scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(claimSwiftUIScreenRaw(name:claimId:attributes:controller:scene:));

- (void)commitSwiftUIScreenClaimWithToken:(uint64_t)token
                               controller:(nullable UIViewController *)controller
                                    scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(commitSwiftUIScreenClaim(token:controller:scene:));

- (void)rollbackSwiftUIScreenClaimWithToken:(uint64_t)token
                                 controller:(nullable UIViewController *)controller
                                      scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(rollbackSwiftUIScreenClaim(token:controller:scene:));

- (void)releaseSwiftUIScreenClaimWithName:(nullable NSString *)name
                                  claimId:(nullable NSString *)claimId
                            forController:(UIViewController *)viewController
                                    scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(releaseSwiftUIScreenClaim(name:claimId:for:scene:));

- (void)setNoTrack:(BOOL)disabled
     forController:(UIViewController *)viewController
    NS_SWIFT_NAME(setNoTrack(_:for:));

- (void)handleViewDidAppear:(UIViewController *)viewController
    NS_SWIFT_NAME(handleViewDidAppear(_:));

- (void)handleViewDidDisappear:(UIViewController *)viewController
    NS_SWIFT_NAME(handleViewDidDisappear(_:));

- (void)evaluateVisibleScreenNowWithRoot:(UIViewController *)root
                                   scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(evaluateVisibleScreenNow(root:scene:));

- (void)handleSceneDidActivate:(NSNotification *)notification
    NS_SWIFT_NAME(handleSceneDidActivate(_:));

- (void)handleSceneDidEnterBackground:(NSNotification *)notification
    NS_SWIFT_NAME(handleSceneDidEnterBackground(_:));

- (void)handleSceneDidDisconnect:(NSNotification *)notification
    NS_SWIFT_NAME(handleSceneDidDisconnect(_:));

- (void)handleWindowDidBecomeKey:(NSNotification *)notification
    NS_SWIFT_NAME(handleWindowDidBecomeKey(_:));

- (BOOL)shouldSkipController:(UIViewController *)viewController
    NS_SWIFT_NAME(shouldSkipController(_:));

- (BOOL)isInPrimaryWindowAndCoversMostOfIt:(UIViewController *)viewController
    NS_SWIFT_NAME(isInPrimaryWindowAndCoversMostOfIt(_:));

+ (nullable UIWindowScene *)eligibleWindowSceneInApplication:(UIApplication *)application
    NS_SWIFT_NAME(eligibleWindowScene(in:));

+ (nullable NSString *)screenNameForViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(screenName(for:));

+ (nullable NSString *)extractHostingRootViewNameFromDescribedType:(NSString *)describedType
    NS_SWIFT_NAME(extractHostingRootViewName(from:));

+ (BOOL)isControllerSkippedForScreenId:(UIViewController *)viewController;

+ (void)installAppearanceHooksIfNeeded;
/// Marks that SwiftUI has built a `.mpScreen` page (`appeared` is `NO`) or that the page has appeared. Main thread only.
+ (void)swiftUIScreenIsOpening:(NSString *)claimId appeared:(BOOL)appeared;
/// Gives a claimed page's ID to the early lookups that wait for it. Main thread only.
+ (void)swiftUIScreenWasClaimed:(nullable NSString *)claimId
                     controller:(nullable UIViewController *)controller
                   screenViewId:(nullable NSString *)screenViewId;
/// Ends the wait for a page that will not be claimed. Main thread only.
+ (void)swiftUIScreenStoppedOpening:(nullable NSString *)claimId;
+ (void)seedAlreadyVisibleControllers;
+ (BOOL)hasViewControllerAppeared:(UIViewController *)viewController;
+ (void)waitForViewDidAppear:(UIViewController *)viewController
                     timeout:(NSTimeInterval)timeout
                  completion:(void (^)(BOOL appeared))completion;
+ (void)resolveEarlyPlacementScreenViewIdWithStateMachine:(id)stateMachine
                                       capturedGeneration:(uint64_t)capturedGeneration
                                               completion:(void (^)(NSString * _Nullable screenViewId))completion;
+ (void)resolveEarlyPlacementScreenViewIdWithStateMachine:(id)stateMachine
                                       capturedGeneration:(uint64_t)capturedGeneration
                                                 deadline:(CFTimeInterval)deadline
                                               completion:(void (^)(NSString * _Nullable screenViewId))completion;

@end

FOUNDATION_EXTERN const NSTimeInterval kMPEarlyPlacementAppearTimeout;
FOUNDATION_EXTERN void MPForwardQueueParametersSetWrapperRouteKey(id parameters, NSString * _Nullable routeKey);
FOUNDATION_EXTERN NSString * _Nullable MPForwardQueueParametersGetWrapperRouteKey(id parameters);
FOUNDATION_EXTERN void MPForwardQueueParametersSetScopedUserSwitchGeneration(id parameters, uint64_t generation);
FOUNDATION_EXTERN NSNumber * _Nullable MPForwardQueueParametersGetScopedUserSwitchGeneration(id parameters);

NS_ASSUME_NONNULL_END
