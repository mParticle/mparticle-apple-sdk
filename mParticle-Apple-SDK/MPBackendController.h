#import "MPEnums.h"
#import "MPUploadSettings.h"
@import mParticle_Apple_SDK_Swift;

#if TARGET_OS_IOS == 1
    @class MParticleUserNotification;
#endif

@class MPSession;
@class MPMessage;
@class MPNetworkPerformance;
@class MPBaseEvent;
@class MPEvent;
@class MPCommerceEvent;
@class MPConsentState;
@class MParticleSession;
@class MPNetworkOptions;
@class MPNetworkCommunication_PRIVATE;

@protocol MPBackendControllerProtocol
- (void)setOptOut:(BOOL)optOutStatus completionHandler:(void (^ _Nonnull)(BOOL optOut, MPExecStatus execStatus))completionHandler;
- (nonnull NSMutableDictionary<NSString *, id> *)userAttributesForUserId:(nonnull NSNumber *)userId;
- (void)moveDeletedUserAttributesFromMpidZeroToMpid:(nonnull NSNumber *)mpid NS_SWIFT_NAME(moveDeletedUserAttributesFromMpidZero(to:));
- (void)startWithKey:(nonnull NSString *)apiKey secret:(nonnull NSString *)secret networkOptions:(nullable MPNetworkOptions *)networkOptions firstRun:(BOOL)firstRun installationType:(MPInstallationType)installationType startKitsAsync:(BOOL)startKitsAsync consentState:(MPConsentState *_Nullable)consentState completionHandler:(dispatch_block_t _Nonnull)completionHandler;
- (void)prepareBatchesForUpload:(nonnull MPUploadSettings *)uploadSettings NS_SWIFT_NAME(prepareBatches(forUpload:));
- (MParticleSession* _Nullable)tempSession;
- (void)endSession;
- (void)beginTimedEvent:(nonnull MPEvent *)event completionHandler:(void (^ _Nonnull)(MPEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (void)logEvent:(nonnull MPEvent *)event completionHandler:(void (^ _Nonnull)(MPEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (nullable MPEvent *)eventWithName:(nonnull NSString *)eventName;
- (void)logBaseEvent:(nonnull MPBaseEvent *)event completionHandler:(void (^ _Nonnull)(MPBaseEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (void)logCommerceEvent:(nonnull MPCommerceEvent *)commerceEvent completionHandler:(void (^ _Nonnull)(MPCommerceEvent * _Nonnull commerceEvent, MPExecStatus execStatus))completionHandler;
- (void)logNetworkPerformanceMeasurement:(nonnull MPNetworkPerformance *)networkPerformance completionHandler:(void (^ _Nullable)(MPNetworkPerformance * _Nonnull networkPerformance, MPExecStatus execStatus))completionHandler;
- (void)logScreen:(nonnull MPEvent *)event completionHandler:(void (^ _Nonnull)(MPEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (void)logScreen:(nonnull MPEvent *)event screenViewId:(nullable NSString *)screenViewId completionHandler:(void (^ _Nonnull)(MPEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (void)leaveBreadcrumb:(nonnull MPEvent *)event completionHandler:(void (^ _Nonnull)(MPEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (void)logError:(nullable NSString *)message exception:(nullable NSException *)exception topmostContext:(nullable id)topmostContext eventInfo:(nullable NSDictionary *)eventInfo completionHandler:(void (^ _Nonnull)(NSString * _Nullable message, MPExecStatus execStatus))completionHandler;
- (void)logCrash:(nullable NSString *)message stackTrace:(nullable NSString *)stackTrace plCrashReport:(nonnull NSString *)plCrashReport completionHandler:(void (^ _Nonnull)(NSString * _Nullable message, MPExecStatus execStatus)) completionHandler;
- (MPExecStatus)setSessionAttribute:(nonnull MPSession *)session key:(nonnull NSString *)key value:(nonnull id)value;
- (nullable NSNumber *)incrementSessionAttribute:(nonnull MPSession *)session key:(nonnull NSString *)key byValue:(nonnull NSNumber *)value;
- (void)createTempSession;
- (void)beginSessionWithIsManual:(BOOL)isManual date:(nonnull NSDate *)date;
- (void)endSessionWithIsManual:(BOOL)isManual;
- (MPExecStatus)waitForKitsAndUploadWithCompletionHandler:(void (^ _Nullable)(void))completionHandler;

#if TARGET_OS_IOS == 1
- (void)logUserNotification:(nonnull MParticleUserNotification *)userNotification;
#endif

@property (nonatomic, readwrite) NSTimeInterval sessionTimeout;
@property (nonatomic) NSTimeInterval uploadInterval;
@property (nonatomic, strong, nullable) NSMutableSet<MPEvent *> *eventSet;
@property (strong, nullable) MPSession *session;
@end

/// The controller's initialisers, which build the SDK's host from a class the Swift module cannot see,
/// and its entry points that take or return Objective-C types it cannot see.
@interface MPBackendController_PRIVATE (ObjCBoundary) <MPBackendControllerProtocol>

- (nonnull instancetype)initWithDelegate:(nullable id<MPBackendControllerDelegate>)delegate;
- (nonnull instancetype)initWithDelegate:(nullable id<MPBackendControllerDelegate>)delegate persistence:(nullable id<MPBackendPersistence>)persistence;

@property (nonatomic, strong, nullable) MPNetworkCommunication_PRIVATE *networkCommunication;

+ (BOOL)checkAttribute:(nonnull NSDictionary *)attributesDictionary key:(nonnull NSString *)key value:(nonnull id)value error:(out NSError *__autoreleasing _Nullable * _Nullable)error;
+ (nonnull MPUploadBuilderContext *)uploadBuilderContextWithPersistence:(id<MPUploadEnrichmentPersistence> _Nonnull (^ _Nonnull)(void))persistence;
- (void)startWithKey:(nonnull NSString *)apiKey secret:(nonnull NSString *)secret networkOptions:(nullable MPNetworkOptions *)networkOptions firstRun:(BOOL)firstRun installationType:(MPInstallationType)installationType startKitsAsync:(BOOL)startKitsAsync consentState:(MPConsentState *_Nullable)consentState completionHandler:(dispatch_block_t _Nonnull)completionHandler;
- (void)prepareBatchesForUpload:(nonnull MPUploadSettings *)uploadSettings NS_SWIFT_NAME(prepareBatches(forUpload:));
- (void)prepareBatchesForUploadSettings:(nullable NSObject *)settings;
- (nonnull MParticleSession *)tempSession;
- (nonnull MPUploadBuilderContext *)uploadBuilderContext;
- (void)createPendingSessionWithUUID:(nonnull NSString *)uuid;
- (void)setPendingSessionStartTime:(double)timestamp;
- (void)clearPendingSession;
- (void)setUserIdentity:(nullable NSString *)identityString identityType:(MPUserIdentity)identityType timestamp:(nonnull NSDate *)timestamp completionHandler:(void (^ _Nonnull)(NSString * _Nullable identityString, MPUserIdentity identityType, MPExecStatus execStatus))completionHandler;
- (void)beginTimedEvent:(nonnull MPEvent *)event completionHandler:(void (^ _Nonnull)(MPEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (nullable MPEvent *)eventWithName:(nonnull NSString *)eventName;
- (void)leaveBreadcrumb:(nonnull MPEvent *)event completionHandler:(void (^ _Nonnull)(MPEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (void)logBaseEvent:(nonnull MPBaseEvent *)event completionHandler:(void (^ _Nonnull)(MPBaseEvent * _Nonnull event, MPExecStatus execStatus))completionHandler;
- (void)logCommerceEvent:(nonnull MPCommerceEvent *)commerceEvent completionHandler:(void (^ _Nonnull)(MPCommerceEvent * _Nonnull commerceEvent, MPExecStatus execStatus))completionHandler;

@end
