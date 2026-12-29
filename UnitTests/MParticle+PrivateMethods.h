#import "MPBackendController.h"
#import "SettingsProvider.h"
#import "MPDataPlanFilter.h"
@import mParticle_Apple_SDK_Swift;

@protocol MPUserDefaultsProtocol;

@interface MParticle (Tests)
@property (nonatomic, strong, nullable) NSArray<NSDictionary *> *deferredKitConfiguration_PRIVATE;
- (void)setOptOutCompletion:(MPExecStatus)execStatus optOut:(BOOL)optOut;
- (void)identifyNoDispatchCallback:(MPIdentityApiResult * _Nullable)apiResult
                             error:(NSError * _Nullable)error
                           options:(MParticleOptions * _Nonnull)options;
- (void)configureWithOptions:(MParticleOptions * _Nonnull)options;
- (void)startWithKeyCallback:(BOOL)firstRun options:(MParticleOptions * _Nonnull)options userDefaults:(id<MPUserDefaultsProtocol>)userDefaults;
- (void)beginTimedEventCompletionHandler:(MPEvent *)event execStatus:(MPExecStatus)execStatus;
- (void)logEventCallback:(MPEvent *)event execStatus:(MPExecStatus)execStatus;
- (void)logEvent:(MPBaseEvent *)event;
- (void)logCustomEvent:(MPEvent *)event;
- (void)logKitBatch:(NSString *)batch;
- (void)logScreenEvent:(MPEvent *)event;
- (void)mp_logAutomaticScreen:(NSString *)screenName
                   attributes:(nullable NSDictionary<NSString *, id> *)attributes
                   completion:(nullable void (^)(BOOL))completion;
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
- (void)mp_reportWrapperRoute:(nullable NSString *)screenName
                     routeKey:(nullable NSString *)routeKey
                   attributes:(nullable NSDictionary<NSString *, id> *)attributes
               hostController:(UIViewController *)hostController;
- (BOOL)mp_isAutoScreenTrackingActive;
- (nullable id)mp_addAutoScreenEnabledObserver:(void (^)(BOOL active))observer;
- (void)mp_removeAutoScreenEnabledObserver:(nullable id)token;
- (void)logScreen:(NSString *)screenName eventInfo:(NSDictionary<NSString *, id> *)eventInfo;
- (void)logScreen:(NSString *)screenName eventInfo:(NSDictionary<NSString *, id> *)eventInfo shouldUploadEvent:(BOOL)shouldUploadEvent;
- (void)logScreenCallback:(MPEvent *)event execStatus:(MPExecStatus)execStatus;
- (void)leaveBreadcrumbCallback:(MPEvent *)event execStatus:(MPExecStatus)execStatus;
- (void)logErrorCallback:(NSDictionary<NSString *,id> * _Nullable)eventInfo execStatus:(MPExecStatus)execStatus message:(NSString *)message;
- (void)logExceptionCallback:(NSException * _Nonnull)exception execStatus:(MPExecStatus)execStatus message:(NSString *)message topmostContext:(id _Nullable)topmostContext;
- (void)logCrashCallback:(MPExecStatus)execStatus message:(NSString * _Nullable)message;
- (void)logCommerceEventCallback:(MPCommerceEvent *)commerceEvent execStatus:(MPExecStatus)execStatus;
- (void)logCommerceEvent:(MPCommerceEvent *)commerceEvent;
- (void)logLTVIncreaseCallback:(MPEvent *)event increaseAmount:(double)increaseAmount execStatus:(MPExecStatus)execStatus;
- (void)logNetworkPerformanceCallback:(MPExecStatus)execStatus;
+ (void)setSharedInstance:(MParticle *)instance;
- (void)executeKitsInitializedBlocks;
- (BOOL)isValidBridgeName:(NSString *)bridgeName;
- (NSString *)webviewBridgeValueWithCustomerBridgeName:(NSString *)customerBridgeName;
#if TARGET_OS_IOS == 1
- (void)userContentController:(nonnull WKUserContentController *)userContentController didReceiveScriptMessage:(nonnull WKScriptMessage *)message;
#endif
- (void)handleWebviewCommand:(NSString *)command dictionary:(NSDictionary *)dictionary;
- (void)sessionDidBegin:(MPSession *)session;
- (void)sessionDidEnd:(nonnull MPSession *)session;
- (void)setExecutor: (id<ExecutorProtocol>)newExecutor;
- (void)setBackendController: (id<MPBackendControllerProtocol>)backendController;
- (void)setKitContainer:(id)kitContainer;
- (void)forwardLogInstall;
- (void)forwardLogUpdate;
- (void)setUploadInterval:(NSTimeInterval)uploadInterval;
- (NSTimeInterval)uploadInterval;
- (NSDictionary<NSString *, id> *)userAttributesForUserId:(NSNumber *)userId;

- (id)getLogger;

@property (nonatomic, strong, nonnull) id<MPBackendControllerProtocol> backendController;
@property (nonatomic, strong) id<MPAppNotificationHandlerProtocol> appNotificationHandler;
@property (nonatomic, strong) SceneDelegateHandler *sceneDelegateHandler;
@property (nonatomic, strong) id<SettingsProviderProtocol> settingsProvider;
@property (nonatomic, strong, nullable) id<MPDataPlanFilterProtocol> dataPlanFilter;
@property (nonatomic, strong) id<MPStateMachineProtocol> stateMachine;
@property (nonatomic, strong) MPPersistenceStorePRIVATE *persistenceStore;
@property (nonatomic, strong) id<MPPersistenceAdapting> persistenceAdapter;
@property (nonatomic, strong, nonnull) id<MPNotificationControllerProtocol> notificationController;
@property (nonatomic, strong, nonnull) id<AppEnvironmentProviderProtocol> appEnvironmentProvider;
@end
