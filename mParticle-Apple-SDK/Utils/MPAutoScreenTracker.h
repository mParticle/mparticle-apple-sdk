#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class MPStateMachine_PRIVATE;

NS_ASSUME_NONNULL_BEGIN

@interface MPAutoScreenTracker : NSObject

@property (class, nonatomic, readonly, strong) MPAutoScreenTracker *shared;
@property (class, nonatomic, readonly, copy) NSString *autoPageViewAttributeKey;
@property (class, nonatomic, copy, nullable) BOOL (^isWindowSceneEligibleOverride)(UIWindowScene *scene);

@property (nonatomic, readonly) BOOL isEnabled;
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

- (void)setEnabled:(BOOL)newEnabled installSwizzles:(BOOL)installSwizzles
    NS_SWIFT_NAME(setEnabled(_:installSwizzles:));

- (void)reEvaluateVisibleScreenIfEnabled;
- (void)resetSessionState;

- (void)claimSwiftUIScreenWithName:(NSString *)name
                        controller:(nullable UIViewController *)controller
                             scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(claimSwiftUIScreen(name:controller:scene:));

- (void)handleViewDidAppear:(UIViewController *)viewController
    NS_SWIFT_NAME(handleViewDidAppear(_:));

- (void)handleViewDidDisappear:(UIViewController *)viewController
    NS_SWIFT_NAME(handleViewDidDisappear(_:));

- (void)evaluateVisibleScreenNowWithRoot:(UIViewController *)root
                                   scene:(nullable UIWindowScene *)scene
    NS_SWIFT_NAME(evaluateVisibleScreenNow(root:scene:));

- (void)handleSceneDidActivate:(NSNotification *)notification
    NS_SWIFT_NAME(handleSceneDidActivate(_:));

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

@end

NS_ASSUME_NONNULL_END
