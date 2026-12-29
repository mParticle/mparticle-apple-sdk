#import <Foundation/Foundation.h>
#import "MPExtensionProtocol.h"
#import "MPKitProtocol.h"

@import mParticle_Apple_SDK_Swift;

@class MPAttributionResult;
@class MPBaseEvent;
@class MPCommerceEvent;
@class MPConsentState;
@class MPForwardQueueParameters;
@class MPKitConfiguration;
@class MPSideloadedKit;

@interface MPKitContainer_PRIVATE (MParticlePrivate)

@property (nonatomic, copy) void (^ _Nonnull attributionCompletionHandler)(MPAttributionResult *_Nullable attributionResult, NSError * _Nullable error);
@property (nonatomic, strong, nonnull) NSMutableDictionary<NSNumber *, MPAttributionResult *> *attributionInfo;
@property (nonatomic, strong, nonnull) NSArray<NSDictionary *> *originalConfig;
@property (nonatomic, strong, nonnull) NSArray<MPSideloadedKit *> *sideloadedKits;
@property (nonatomic, strong, readwrite, nullable) NSArray<NSNumber *> *disabledKits;
@property (nonatomic) BOOL kitsInitialized;

- (void)flushSerializedKits;
- (void)removeAllSideloadedKits;
- (void)removeKitsFromRegistryInvalidForWorkspaceSwitch;
- (nullable NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistry;
/// Like `activeKitsRegistry`, but returns nil instead of waiting while the registry is locked,
/// including by the calling thread.
- (nullable NSArray<id<MPExtensionKitProtocol>> *)activeKitsRegistryWithoutWaiting;
/// Whether a call queued before kits initialized has not yet been handed on by the replay.
- (BOOL)hasUnreplayedForwards;
- (nullable NSArray<NSNumber *> *)configuredKitsRegistry;
- (nullable NSArray *)prepareKitConfigurations:(nullable NSArray<NSDictionary *> *)kitsConfiguration;
- (void)configureKits:(nullable NSArray<NSDictionary *> *)kitsConfiguration;
- (void)configureKits:(nullable NSArray<NSDictionary *> *)kitsConfiguration
preparedConfigurations:(nullable NSArray *)preparedConfigurations;
- (nullable NSArray<NSNumber *> *)supportedKits;
- (void)initializeKits;
- (void)forwardCommerceEventCall:(nonnull MPCommerceEvent *)commerceEvent;
- (void)forwardSDKCall:(nonnull SEL)selector
                 event:(nullable MPBaseEvent *)event
            parameters:(nullable MPForwardQueueParameters *)parameters
           messageType:(MPMessageType)messageType
              userInfo:(nullable NSDictionary *)userInfo;
- (void)forwardSDKCall:(nonnull SEL)selector
      userAttributeKey:(nonnull NSString *)key
                 value:(nullable id)value
            kitHandler:(void (^ _Nonnull)(id<MPKitProtocol> _Nonnull kit, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler;
- (void)forwardSDKCall:(nonnull SEL)selector
        userAttributes:(nonnull NSDictionary *)userAttributes
            kitHandler:(void (^ _Nonnull)(id<MPKitProtocol> _Nonnull kit, NSDictionary * _Nullable forwardAttributes, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler;
- (void)forwardSDKCall:(nonnull SEL)selector
          userIdentity:(nullable NSString *)identityString
          identityType:(MPUserIdentity)identityType
            kitHandler:(void (^ _Nonnull)(id<MPKitProtocol> _Nonnull kit, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler;
- (void)forwardSDKCall:(nonnull SEL)selector
          consentState:(nullable MPConsentState *)state
            kitHandler:(void (^ _Nonnull)(id<MPKitProtocol> _Nonnull kit, MPConsentState * _Nullable filteredConsentState, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler;
- (void)forwardSDKCall:(nonnull SEL)selector
                 batch:(nonnull NSDictionary *)batch
            kitHandler:(void (^ _Nonnull)(id<MPKitProtocol> _Nonnull kit, NSDictionary * _Nonnull batch, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler;
- (void)forwardIdentitySDKCall:(nonnull SEL)selector
                    kitHandler:(void (^ _Nonnull)(id<MPKitProtocol> _Nonnull kit, MPKitConfiguration * _Nonnull kitConfiguration))kitHandler;
- (nullable NSDictionary<NSString *, NSString *> *)integrationAttributesForKit:(nonnull NSNumber *)integrationId;
- (BOOL)shouldDelayUpload:(NSTimeInterval)maxWaitTime;
- (BOOL)hasKitBatchingKits;
- (nullable NSDictionary *)launchConfigurationForKitCode:(nonnull NSNumber *)kitCode;
- (void)reconfigureKits;
- (void)startKitsHeldBackForAnonymousUser;
- (void)replayQueuedItemsIfNeeded;
- (nullable MPConsentState *)filteredConsentState:(nullable MPConsentState *)state
                                    configuration:(nullable MPKitConfiguration *)configuration;

@end

@interface MPKitContainer_PRIVATE (MParticleRegistryPrivate)
+ (BOOL)registerKit:(nonnull id<MPExtensionKitProtocol>)kitRegister;
+ (nullable NSSet<id<MPExtensionKitProtocol>> *)registeredKits;
+ (void)enterKitTeardownGroup;
+ (void)leaveKitTeardownGroup;
+ (void)notifyWhenKitTeardownComplete:(nonnull dispatch_queue_t)queue block:(nonnull void (^)(void))block;
@end

/// Marks the cold-start wait guard attached to a queued Rokt placement call as finished.
/// Must be called on the main queue right before invoking a responding kit.
/// Returns YES when the call may proceed (no guard attached, or not yet finished),
/// or NO if the guard already timed out or finished.
FOUNDATION_EXTERN BOOL MPForwardQueueParametersConsumeColdStartWait(id _Nullable parameters);
