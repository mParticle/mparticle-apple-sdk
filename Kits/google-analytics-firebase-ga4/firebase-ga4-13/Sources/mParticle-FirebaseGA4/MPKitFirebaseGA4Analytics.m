#import "MPKitFirebaseGA4Analytics.h"
#if SWIFT_PACKAGE
    @import Firebase;
#else
    #if __has_include(<FirebaseAnalytics/FirebaseAnalytics.h>)
        #import <FirebaseCore/FirebaseCore.h>
        #import <FirebaseAnalytics/FIRAnalytics.h>
        #import <FirebaseAnalytics/FIRAnalytics+Consent.h>
    #else
        #import "FirebaseCore/FirebaseCore.h"
        #import "FirebaseAnalytics/FIRAnalytics.h"
        #import "FirebaseAnalytics/FIRAnalytics+Consent.h"
    #endif
#endif

static NSString* (^customNameStandardization)(NSString* name) = nil;
static Class firebaseAnalyticsClassOverride = nil;

// Resolve this additive core accessor at runtime so older supported cores still build.
@protocol MPFirebaseGA4FilteredConsentSource <NSObject>
@property (nonatomic, readonly, strong, nullable) MPConsentState *consentState;
@end

@interface MParticle (MPFirebaseGA4MessageQueue)
+ (void)executeOnMessage:(void (^)(void))block;
@end

@implementation NSString(MPFIRGA4PRIVATE)

- (NSNumber*)isGranted {
    if ([self isEqualToString:@"Granted"]) {
        return @(YES);
    } else if ([self isEqualToString:@"Denied"]) {
        return @(NO);
    }
    return nil;
}

@end

@interface MPKitFirebaseGA4Analytics () <MPKitProtocol> {
    BOOL forwardRequestsServerSide;
    BOOL analyticsStorageDenied;
    BOOL loadedLastIdentifiedUserId;
}

@property (nonatomic, strong, nullable) NSNumber *lastIdentifiedUserId;
@property (nonatomic, strong) NSMutableSet<NSString *> *activeUserPropertyKeys;

@end

static BOOL sFallbackEnqueuedInstanceID = NO;
static BOOL sForceFallbackIntegrationQueue = NO;

static dispatch_queue_t MPFirebaseGA4FallbackIntegrationQueue(void) {
    static dispatch_queue_t queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.mparticle.firebasega4.integrationAttributes", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

@implementation MPKitFirebaseGA4Analytics

static NSString *const kMPFIRUserIdValueCustomerID = @"CustomerId";
static NSString *const kMPFIRUserIdValueMPID = @"mpid";
static NSString *const kMPFIRUserIdValueOther = @"Other";
static NSString *const kMPFIRUserIdValueOther2 = @"Other2";
static NSString *const kMPFIRUserIdValueOther3 = @"Other3";
static NSString *const kMPFIRUserIdValueOther4 = @"Other4";
static NSString *const kMPFIRUserIdValueOther5 = @"Other5";
static NSString *const kMPFIRUserIdValueOther6 = @"Other6";
static NSString *const kMPFIRUserIdValueOther7 = @"Other7";
static NSString *const kMPFIRUserIdValueOther8 = @"Other8";
static NSString *const kMPFIRUserIdValueOther9 = @"Other9";
static NSString *const kMPFIRUserIdValueOther10 = @"Other10";

static NSString *const reservedPrefixOne = @"firebase_";
static NSString *const reservedPrefixTwo = @"google_";
static NSString *const reservedPrefixThree = @"ga_";
static NSString *const firebaseAllowedCharacters = @"_abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890";
static NSString *const aToZCharacters = @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
static NSString *const instanceIdIntegrationKey = @"app_instance_id";
static NSString *const invalidFirebaseKey = @"invalid_ga4_key";
static NSString *const kMPFIRGA4ActiveUserPropertyKeysDefaultsKey = @"mParticle.FirebaseGA4.activeUserPropertyKeys";
static NSString *const kMPFIRGA4LastIdentifiedUserIdDefaultsKey = @"mParticle.FirebaseGA4.lastIdentifiedUserId";
static NSString *const kMPFIRGA4HasManagedUserIdDefaultsKey = @"mParticle.FirebaseGA4.hasManagedUserId";

// Consent Mapping Keys
static NSString *const kMPFIRGA4AdStorageKey = @"ad_storage";
static NSString *const kMPFIRGA4AdUserDataKey = @"ad_user_data";
static NSString *const kMPFIRGA4AdPersonalizationKey = @"ad_personalization";
static NSString *const kMPFIRGA4AnalyticsStorageKey = @"analytics_storage";

// Default Consent Keys (from mParticle UI)
static NSString *const kMPFIRGA4DefaultAdStorageKey = @"defaultAdStorageConsentSDK";
static NSString *const kMPFIRGA4DefaultAdUserDataKey = @"defaultAdUserDataConsentSDK";
static NSString *const kMPFIRGA4DefaultAdPersonalizationKey = @"defaultAdPersonalizationConsentSDK";
static NSString *const kMPFIRGA4DefaultAnalyticsStorageKey = @"defaultAnalyticsStorageConsentSDK";

// Following limits are based off Google Analytics 360 limits, docs here "https://support.google.com/analytics/answer/11202874?sjid=14644072134282618832-NA#limits"
const NSInteger FIR_MAX_CHARACTERS_EVENT_NAME = 40;
const NSInteger FIR_MAX_CHARACTERS_IDENTITY_NAME = 24;
const NSInteger FIR_MAX_CHARACTERS_EVENT_ATTR_VALUE = 500;
const NSInteger FIR_MAX_CHARACTERS_IDENTITY_ATTR_VALUE = 36;
const NSInteger FIR_MAX_EVENT_PARAMETERS_PROPERTIES = 100;
const NSInteger FIR_MAX_ITEM_PARAMETERS = 25;

#pragma mark Static Methods

+ (NSNumber *)kitCode {
    return @(MPKitInstanceGoogleAnalyticsFirebaseGA4);
}

+ (void)load {
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"GA4 for Firebase" className:@"MPKitFirebaseGA4Analytics"];
    [MParticle registerExtension:kitRegister];
}

+ (void)setCustomNameStandardization:(NSString * _Nonnull (^_Nullable)(NSString * _Nonnull name))standardization {
    customNameStandardization = standardization;
}

+ (NSString * _Nonnull (^_Nullable)(NSString * _Nonnull name))customNameStandardization {
    return customNameStandardization;
}

- (MPKitExecStatus *)execStatus:(MPKitReturnCode)returnCode {
    return [[MPKitExecStatus alloc] initWithSDKCode:self.class.kitCode returnCode:returnCode];
}

#pragma mark MPKitInstanceProtocol methods
- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration {
    FilteredMParticleUser *currentUser = [self.kitApi getCurrentUserWithKit:self];
    MPConsentState *consentState = nil;
    if ([currentUser respondsToSelector:@selector(consentState)]) {
        consentState = [(id<MPFirebaseGA4FilteredConsentSource>)currentUser consentState];
    }
    // Missing or filtered-out consent keeps the existing configured-defaults behavior.
    return [self didFinishLaunchingWithConfiguration:configuration withConsentState:consentState];
}

- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration withConsentState:(MPConsentState *)consentState {
    _configuration = configuration;

    if ([FIRApp defaultApp] == nil) {
        NSAssert(NO, @"There is no instance of Firebase. Check the docs and review your code.");
        return [self execStatus:MPKitReturnCodeFail];
    } else {
        forwardRequestsServerSide = [self configurationBoolForKey:kMPFIRGA4ForwardRequestsServerSide];

        [self updateConsent:consentState];

        _started = YES;

        dispatch_async(dispatch_get_main_queue(), ^{
            NSDictionary *userInfo = @{mParticleKitInstanceKey:[[self class] kitCode]};

            [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeActiveNotification
                                                                object:nil
                                                              userInfo:userInfo];
        });
    }

    return [self execStatus:MPKitReturnCodeSuccess];
}

- (id const)providerKitInstance {
    return [self started] ? self : nil;
}

- (nonnull MPKitExecStatus *)logBaseEvent:(nonnull MPBaseEvent *)event {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    if ([event isKindOfClass:[MPEvent class]]) {
        return [self routeEvent:(MPEvent *)event];
    } else if ([event isKindOfClass:[MPCommerceEvent class]]) {
        return [self routeCommerceEvent:(MPCommerceEvent *)event];
    } else {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }
}

- (MPKitExecStatus *)routeCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSDictionary<NSString *, id> *parameters;
    NSString *eventName;
    if (commerceEvent.promotionContainer) {
        if (commerceEvent.promotionContainer.action == MPPromotionActionClick) {
            eventName = kFIREventSelectPromotion;
        } else if (commerceEvent.promotionContainer.action == MPPromotionActionView) {
            eventName = kFIREventViewPromotion;
        }
        for (MPPromotion *promotion in commerceEvent.promotionContainer.promotions) {
            parameters = [self getParameterForPromotion:promotion commerceEvent:commerceEvent];

            [FIRAnalytics logEventWithName:eventName parameters:parameters];
        }
    } else if (commerceEvent.impressions) {
        eventName = kFIREventViewItemList;
        for (NSString *impressionKey in commerceEvent.impressions) {
            parameters = [self getParameterForImpression:impressionKey commerceEvent:commerceEvent products:commerceEvent.impressions[impressionKey]];

            [FIRAnalytics logEventWithName:eventName parameters:parameters];
        }
    } else {
        parameters = [self getParameterForCommerceEvent:commerceEvent];
        eventName = [self getEventNameForCommerceEvent:commerceEvent parameters:parameters];
        if (!eventName) {
            return [self execStatus:MPKitReturnCodeFail];
        }

        [FIRAnalytics logEventWithName:eventName parameters:parameters];
    }

    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)logScreen:(MPEvent *)event {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    if (!event || !event.name) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    NSMutableDictionary *screenParameters = [self getParametersForScreen:event];
    [FIRAnalytics logEventWithName:kFIREventScreenView parameters:screenParameters];

    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)routeEvent:(MPEvent *)event {
    if (!event || !event.name) {
        return [self execStatus:MPKitReturnCodeFail];
    }

    NSString *standardizedFirebaseEventName = [self standardizeNameOrKey:event.name forEvent:YES];
    event.customAttributes = [self standardizeValues:event.customAttributes forEvent:YES];
    [FIRAnalytics logEventWithName:standardizedFirebaseEventName parameters:event.customAttributes];

    return [self execStatus:MPKitReturnCodeSuccess];
}

- (NSString *)standardizeNameOrKey:(NSString *)nameOrKey forEvent:(BOOL)forEvent {
    NSString *initialValue = [nameOrKey copy];
    if ([MPKitFirebaseGA4Analytics customNameStandardization]) {
        initialValue = [MPKitFirebaseGA4Analytics customNameStandardization](initialValue);
    }

    NSMutableCharacterSet *firebaseAllowedCharacterSet = [NSMutableCharacterSet characterSetWithCharactersInString:firebaseAllowedCharacters];
    NSCharacterSet *notAllowedChars = [firebaseAllowedCharacterSet invertedSet];
    NSString* truncatedString = initialValue;
    NSCharacterSet *aTozCharacterSet = [NSCharacterSet characterSetWithCharactersInString:aToZCharacters];

    // Remove any non-alphabetic characters from the beginning of the string
    NSString* standardizedString = truncatedString;
    if (forEvent) {
        while (truncatedString.length > 0 && ![aTozCharacterSet characterIsMember:[truncatedString characterAtIndex:0]]) {
            truncatedString = [truncatedString substringFromIndex:1];
        }

        // Replace all invalid characters with an underscore
        standardizedString = [[truncatedString componentsSeparatedByCharactersInSet:notAllowedChars] componentsJoinedByString:@"_"];
    }

    // Ensure no Firebase reserved prefix's are being used
    if (standardizedString.length > reservedPrefixOne.length && [standardizedString hasPrefix:reservedPrefixOne]) {
        standardizedString = [standardizedString substringFromIndex:reservedPrefixOne.length];
    } else if (standardizedString.length > reservedPrefixTwo.length && [standardizedString hasPrefix:reservedPrefixTwo]) {
        standardizedString = [standardizedString substringFromIndex:reservedPrefixTwo.length];
    } else if (standardizedString.length > reservedPrefixThree.length && [standardizedString hasPrefix:reservedPrefixThree]) {
        standardizedString = [standardizedString substringFromIndex:reservedPrefixThree.length];
    }

    // Truncate to max characters allowed by GA4
    if (forEvent) {
        if (standardizedString.length > FIR_MAX_CHARACTERS_EVENT_NAME) {
            standardizedString = [standardizedString substringToIndex:FIR_MAX_CHARACTERS_EVENT_NAME];
        }
    } else {
        if (standardizedString.length > FIR_MAX_CHARACTERS_IDENTITY_NAME) {
            standardizedString = [standardizedString substringToIndex:FIR_MAX_CHARACTERS_IDENTITY_NAME];
        }
    }

    // If empty set to invalid GA4 key constant
    if (standardizedString.length == 0) {
        standardizedString = invalidFirebaseKey;
    }

    return standardizedString;
}

- (NSString *)standardizeValue:(id)value forEvent:(BOOL)forEvent {
    NSString *finalValue = value;
    if ([value isKindOfClass:[NSString class]]) {
        if (forEvent) {
            if (((NSString *)value).length > FIR_MAX_CHARACTERS_EVENT_ATTR_VALUE) {
                finalValue = [(NSString *)value substringToIndex:FIR_MAX_CHARACTERS_EVENT_ATTR_VALUE];
            }
        } else {
            if (((NSString *)value).length > FIR_MAX_CHARACTERS_IDENTITY_ATTR_VALUE) {
                finalValue = [(NSString *)value substringToIndex:FIR_MAX_CHARACTERS_IDENTITY_ATTR_VALUE];
            }
        }
    }

    return finalValue;
}

- (NSMutableDictionary<NSString *, id> *)standardizeValues:(NSDictionary<NSString *, id> *)values forEvent:(BOOL)forEvent {
    return [self standardizeValues:values forEvent:forEvent primaryKeysOut:NULL];
}

- (NSMutableDictionary<NSString *, id> *)standardizeValues:(NSDictionary<NSString *, id> *)values
                                                 forEvent:(BOOL)forEvent
                                           primaryKeysOut:(NSSet<NSString *> * _Nullable * _Nullable)primaryKeysOut {
    NSMutableDictionary<NSString *, id> *standardizedValue = [[NSMutableDictionary alloc] init];
    NSInteger maxKeyLength = forEvent ? FIR_MAX_CHARACTERS_EVENT_NAME : FIR_MAX_CHARACTERS_IDENTITY_NAME;

    NSArray<NSString *> *sortedKeys = [values.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray<NSString *> *exactKeys = [NSMutableArray array];
    NSMutableArray<NSString *> *transformedKeys = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSString *> *standardizedByOriginal = [NSMutableDictionary dictionaryWithCapacity:sortedKeys.count];

    for (NSString *key in sortedKeys) {
        NSString *standardizedKey = [self standardizeNameOrKey:key forEvent:forEvent];
        standardizedByOriginal[key] = standardizedKey;
        if ([key isEqualToString:standardizedKey]) {
            [exactKeys addObject:key];
        } else {
            [transformedKeys addObject:key];
        }
    }

    NSArray<NSString *> *orderedKeys = [exactKeys arrayByAddingObjectsFromArray:transformedKeys];
    NSSet<NSString *> *reservedBaseKeys = forEvent ? [NSSet setWithArray:standardizedByOriginal.allValues] : nil;
    NSMutableDictionary<NSString *, NSNumber *> *nextSuffixByBase = forEvent ? [NSMutableDictionary dictionary] : nil;
    NSMutableSet<NSString *> *primaryKeys = forEvent ? [NSMutableSet set] : nil;
    for (NSString *key in orderedKeys) {
        NSString *baseKey = standardizedByOriginal[key];
        NSString *targetKey = baseKey;
        if (forEvent) {
            if (standardizedValue[targetKey] != nil) {
                NSUInteger suffixIndex = nextSuffixByBase[baseKey] ? nextSuffixByBase[baseKey].unsignedIntegerValue : 1;
                while (standardizedValue[targetKey] != nil || [reservedBaseKeys containsObject:targetKey]) {
                    NSString *suffix = [NSString stringWithFormat:@"_%lu", (unsigned long)suffixIndex];
                    NSInteger maxBaseLength = MAX(0, maxKeyLength - (NSInteger)suffix.length);
                    NSString *truncatedBase = baseKey.length > (NSUInteger)maxBaseLength ? [baseKey substringToIndex:(NSUInteger)maxBaseLength] : baseKey;
                    targetKey = [truncatedBase stringByAppendingString:suffix];
                    suffixIndex++;
                }
                nextSuffixByBase[baseKey] = @(suffixIndex);
            } else {
                [primaryKeys addObject:targetKey];
            }
        } else if (standardizedValue[targetKey] != nil) {
            // For user properties, single-attribute updates/removals address the direct
            // standardized key, so keep the exact-match / first sorted key without suffixing.
            continue;
        }
        standardizedValue[targetKey] = [self standardizeValue:values[key] forEvent:forEvent];
    }

    [self limitDictionary:standardizedValue
                 maxCount:FIR_MAX_EVENT_PARAMETERS_PROPERTIES
            protectedKeys:primaryKeys];
    if (primaryKeysOut != NULL) {
        *primaryKeysOut = [primaryKeys copy];
    }
    return standardizedValue;
}

- (NSMutableDictionary<NSString *, id> *)getParametersForScreen:(MPEvent *)screenEvent {
    NSSet<NSString *> *primaryKeys = nil;
    NSMutableDictionary *standardizedScreenParameters = [self standardizeValues:screenEvent.customAttributes
                                                                       forEvent:YES
                                                                 primaryKeysOut:&primaryKeys];
    NSString *standardizedFirebaseEventName = [self standardizeNameOrKey:screenEvent.name forEvent:YES];
    standardizedScreenParameters[kFIRParameterScreenName] = standardizedFirebaseEventName;
    [self limitDictionary:standardizedScreenParameters
                 maxCount:FIR_MAX_EVENT_PARAMETERS_PROPERTIES
            protectedKeys:[NSSet setWithObject:kFIRParameterScreenName]
   secondaryProtectedKeys:primaryKeys];
    return standardizedScreenParameters;
}

- (NSMutableSet<NSString *> *)trackedUserPropertyKeys {
    if (!_activeUserPropertyKeys) {
        _activeUserPropertyKeys = [NSMutableSet set];
        NSArray *stored = [[NSUserDefaults standardUserDefaults] arrayForKey:kMPFIRGA4ActiveUserPropertyKeysDefaultsKey];
        if ([stored isKindOfClass:[NSArray class]]) {
            for (id item in stored) {
                if ([item isKindOfClass:[NSString class]]) {
                    [_activeUserPropertyKeys addObject:(NSString *)item];
                }
            }
        }
    }
    return _activeUserPropertyKeys;
}

- (void)persistTrackedUserPropertyKeys {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (_activeUserPropertyKeys.count == 0) {
        [defaults removeObjectForKey:kMPFIRGA4ActiveUserPropertyKeysDefaultsKey];
    } else {
        [defaults setObject:[_activeUserPropertyKeys allObjects] forKey:kMPFIRGA4ActiveUserPropertyKeysDefaultsKey];
    }
}

- (NSNumber * _Nullable)persistedLastIdentifiedUserId {
    if (!loadedLastIdentifiedUserId) {
        loadedLastIdentifiedUserId = YES;
        id stored = [[NSUserDefaults standardUserDefaults] objectForKey:kMPFIRGA4LastIdentifiedUserIdDefaultsKey];
        if ([stored isKindOfClass:[NSNumber class]]) {
            _lastIdentifiedUserId = (NSNumber *)stored;
        }
    }
    return _lastIdentifiedUserId;
}

- (void)updateLastIdentifiedUserId:(NSNumber * _Nullable)userId {
    loadedLastIdentifiedUserId = YES;
    _lastIdentifiedUserId = userId;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (userId != nil) {
        [defaults setObject:userId forKey:kMPFIRGA4LastIdentifiedUserIdDefaultsKey];
    } else {
        [defaults removeObjectForKey:kMPFIRGA4LastIdentifiedUserIdDefaultsKey];
    }
}

- (BOOL)persistedHasManagedFirebaseUserId {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kMPFIRGA4HasManagedUserIdDefaultsKey];
}

- (void)updateHasManagedFirebaseUserId:(BOOL)managed {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (managed) {
        [defaults setBool:YES forKey:kMPFIRGA4HasManagedUserIdDefaultsKey];
    } else {
        [defaults removeObjectForKey:kMPFIRGA4HasManagedUserIdDefaultsKey];
    }
}

- (void)applyFirebaseUserID:(NSString * _Nullable)userId {
    Class analyticsClass = [[self class] firebaseAnalyticsClass];
    @synchronized (self) {
        if (userId != nil) {
            [analyticsClass setUserID:userId];
            [self updateHasManagedFirebaseUserId:YES];
        } else if ([self persistedHasManagedFirebaseUserId]) {
            [analyticsClass setUserID:nil];
            [self updateHasManagedFirebaseUserId:NO];
        }
    }
}

+ (Class)firebaseAnalyticsClass {
    @synchronized ([MPKitFirebaseGA4Analytics class]) {
        return firebaseAnalyticsClassOverride ?: [FIRAnalytics class];
    }
}

+ (void)setFirebaseAnalyticsClass:(Class _Nullable)analyticsClass {
    @synchronized ([MPKitFirebaseGA4Analytics class]) {
        firebaseAnalyticsClassOverride = analyticsClass;
    }
}

- (void)syncUserIdentityAndAttributes:(FilteredMParticleUser *)user clearPriorProperties:(BOOL)clearPrior {
    Class analyticsClass = [[self class] firebaseAnalyticsClass];
    NSDictionary<NSString *, id> *standardizedAttributes = user.userAttributes.count > 0
        ? [self standardizeValues:user.userAttributes forEvent:NO]
        : @{};

    BOOL trackedChanged = NO;
    if (clearPrior) {
        NSMutableSet<NSString *> *tracked = [self trackedUserPropertyKeys];
        NSSet<NSString *> *newKeys = [NSSet setWithArray:standardizedAttributes.allKeys];
        for (NSString *staleKey in [tracked copy]) {
            if (![newKeys containsObject:staleKey]) {
                [analyticsClass setUserPropertyString:nil forName:staleKey];
                [tracked removeObject:staleKey];
                trackedChanged = YES;
            }
        }
    }

    [self updateLastIdentifiedUserId:user.userId];
    NSString *userId = [self userIdForFirebase:user];
    [self applyFirebaseUserID:userId];
    if (standardizedAttributes.count > 0) {
        NSMutableSet<NSString *> *tracked = [self trackedUserPropertyKeys];
        for (NSString *attributeKey in standardizedAttributes.allKeys) {
            NSString *standardizedValue = [self standardizedUserPropertyValue:standardizedAttributes[attributeKey]];
            [analyticsClass setUserPropertyString:standardizedValue forName:attributeKey];
            if (standardizedValue != nil) {
                [tracked addObject:attributeKey];
            } else {
                [tracked removeObject:attributeKey];
            }
            trackedChanged = YES;
        }
    }
    if (trackedChanged) {
        [self persistTrackedUserPropertyKeys];
    }
}

- (BOOL)hasUserChangedForUser:(FilteredMParticleUser *)user {
    NSNumber *previousUserId = [self persistedLastIdentifiedUserId];
    NSNumber *nextUserId = user.userId;
    if (previousUserId == nil || nextUserId == nil) {
        return YES;
    }
    return ![previousUserId isEqualToNumber:nextUserId];
}

- (MPKitExecStatus *)onLoginComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    BOOL userChanged = [self hasUserChangedForUser:user];
    [self syncUserIdentityAndAttributes:user clearPriorProperties:userChanged];
    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)onIdentifyComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    BOOL userChanged = [self hasUserChangedForUser:user];
    [self syncUserIdentityAndAttributes:user clearPriorProperties:userChanged];
    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)onModifyComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    [self syncUserIdentityAndAttributes:user clearPriorProperties:NO];
    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)onLogoutComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    [self syncUserIdentityAndAttributes:user clearPriorProperties:YES];
    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)removeUserAttribute:(NSString *)key {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    Class analyticsClass = [[self class] firebaseAnalyticsClass];
    NSString *standardizedKey = [self standardizeNameOrKey:key forEvent:NO];
    NSDictionary<NSString *, id> *currentAttributes = [self.kitApi getCurrentUserWithKit:self].userAttributes;
    if (currentAttributes.count > 0) {
        NSMutableDictionary<NSString *, id> *remainingAttributes = [currentAttributes mutableCopy];
        [remainingAttributes removeObjectForKey:key];
        NSDictionary<NSString *, id> *standardizedRemaining = [self standardizeValues:remainingAttributes forEvent:NO];
        if (standardizedRemaining[standardizedKey] != nil) {
            NSString *fallbackValue = [self standardizedUserPropertyValue:standardizedRemaining[standardizedKey]];
            [analyticsClass setUserPropertyString:fallbackValue forName:standardizedKey];
            if (fallbackValue != nil) {
                [[self trackedUserPropertyKeys] addObject:standardizedKey];
            } else {
                [[self trackedUserPropertyKeys] removeObject:standardizedKey];
            }
            [self persistTrackedUserPropertyKeys];
            return [self execStatus:MPKitReturnCodeSuccess];
        }
    }

    [analyticsClass setUserPropertyString:nil forName:standardizedKey];
    [[self trackedUserPropertyKeys] removeObject:standardizedKey];
    [self persistTrackedUserPropertyKeys];
    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)setUserAttribute:(NSString *)key value:(id)value {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    Class analyticsClass = [[self class] firebaseAnalyticsClass];
    NSString *standardizedKey = [self standardizeNameOrKey:key forEvent:NO];
    NSDictionary<NSString *, id> *currentAttributes = [self.kitApi getCurrentUserWithKit:self].userAttributes;
    if (currentAttributes.count > 0) {
        NSMutableDictionary<NSString *, id> *mergedAttributes = [currentAttributes mutableCopy];
        if (value != nil) {
            mergedAttributes[key] = value;
        }
        NSDictionary<NSString *, id> *standardizedAll = [self standardizeValues:mergedAttributes forEvent:NO];
        if (standardizedAll[standardizedKey] != nil) {
            NSString *winningValue = [self standardizedUserPropertyValue:standardizedAll[standardizedKey]];
            [analyticsClass setUserPropertyString:winningValue forName:standardizedKey];
            if (winningValue != nil) {
                [[self trackedUserPropertyKeys] addObject:standardizedKey];
            } else {
                [[self trackedUserPropertyKeys] removeObject:standardizedKey];
            }
            [self persistTrackedUserPropertyKeys];
            return [self execStatus:MPKitReturnCodeSuccess];
        }
    }

    NSString *standardizedValue = [self standardizedUserPropertyValue:value];
    [analyticsClass setUserPropertyString:standardizedValue forName:standardizedKey];
    if (standardizedValue != nil) {
        [[self trackedUserPropertyKeys] addObject:standardizedKey];
    } else {
        [[self trackedUserPropertyKeys] removeObject:standardizedKey];
    }
    [self persistTrackedUserPropertyKeys];
    return [self execStatus:MPKitReturnCodeSuccess];
}

- (MPKitExecStatus *)setUserIdentity:(NSString *)identityString identityType:(MPUserIdentity)identityType {
    if (forwardRequestsServerSide) {
        return [self execStatus:MPKitReturnCodeUnavailable];
    }

    NSString *userId = [self userIdForFirebase:[self.kitApi getCurrentUserWithKit:self]];
    [self applyFirebaseUserID:userId];
    return [self execStatus:MPKitReturnCodeSuccess];
}

- (void)logUserAttributes:(NSDictionary<NSString *, id> *)userAttributes {
    Class analyticsClass = [[self class] firebaseAnalyticsClass];
    NSDictionary<NSString *, id> *standardizedUserAttributes = [self standardizeValues:userAttributes forEvent:NO];
    NSArray *userAttributesKeys = standardizedUserAttributes.allKeys;
    NSMutableSet<NSString *> *tracked = [self trackedUserPropertyKeys];
    for (NSString *attributeKey in userAttributesKeys) {
        NSString *standardizedValue = [self standardizedUserPropertyValue:standardizedUserAttributes[attributeKey]];
        [analyticsClass setUserPropertyString:standardizedValue forName:attributeKey];
        if (standardizedValue != nil) {
            [tracked addObject:attributeKey];
        } else {
            [tracked removeObject:attributeKey];
        }
    }
    if (userAttributesKeys.count > 0) {
        [self persistTrackedUserPropertyKeys];
    }
}

- (BOOL)supportsConsentStateReplay {
    return YES;
}

- (MPKitExecStatus *)setConsentState:(nullable MPConsentState *)state {
    [self updateConsent: state];

    return [self execStatus:MPKitReturnCodeSuccess];
}

- (NSDictionary<FIRConsentType, FIRConsentStatus> *)consentParametersForState:(nullable MPConsentState *)consentState
                                                           analyticsDeniedOut:(BOOL * _Nullable)analyticsDeniedOut {
    id rawMapping = self.configuration[@"consentMappingSDK"];
    BOOL mappingMalformed = NO;
    NSDictionary<NSString *, NSString *> *mappingsConfig = nil;

    if (rawMapping != nil && rawMapping != [NSNull null]) {
        NSArray<NSDictionary *> *mappings = nil;
        BOOL hasNonEmptyMapping = NO;

        if ([rawMapping isKindOfClass:[NSString class]]) {
            NSString *trimmed = [(NSString *)rawMapping stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length > 0) {
                hasNonEmptyMapping = YES;
                mappings = [self mappingForKey:@"consentMappingSDK"];
            }
        } else if ([rawMapping isKindOfClass:[NSArray class]]) {
            NSArray *rawArray = (NSArray *)rawMapping;
            if (rawArray.count > 0) {
                hasNonEmptyMapping = YES;
                mappings = rawArray;
            }
        } else {
            hasNonEmptyMapping = YES;
            NSLog(@"Ignoring consent mapping for consentMappingSDK: expected a string or array, got %@", [rawMapping class]);
        }

        if (hasNonEmptyMapping) {
            if (mappings == nil) {
                mappingMalformed = YES;
            } else if (mappings.count > 0) {
                for (id entry in mappings) {
                    if (![entry isKindOfClass:[NSDictionary class]] ||
                        ![entry[@"value"] isKindOfClass:[NSString class]] ||
                        ![entry[@"map"] isKindOfClass:[NSString class]]) {
                        mappingMalformed = YES;
                        break;
                    }
                    NSString *entryValue = [(NSString *)entry[@"value"] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    NSString *entryMap = [(NSString *)entry[@"map"] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                    if (entryValue.length == 0 || entryMap.length == 0) {
                        mappingMalformed = YES;
                        break;
                    }
                }
                if (!mappingMalformed) {
                    mappingsConfig = [self convertToKeyValuePairs:mappings];
                }
            }
        }
    }

    NSDictionary<NSString *, MPGDPRConsent *> *gdprConsents = consentState.gdprConsentState;
    BOOL allowGrantedDefault = !mappingMalformed;

    NSNumber *adStorage = [self resolvedConsentForMappingKey:kMPFIRGA4AdStorageKey
                                                  defaultKey:kMPFIRGA4DefaultAdStorageKey
                                                gdprConsents:gdprConsents
                                                     mapping:mappingsConfig
                                         allowGrantedDefault:allowGrantedDefault];

    NSNumber *adUserData = [self resolvedConsentForMappingKey:kMPFIRGA4AdUserDataKey
                                                   defaultKey:kMPFIRGA4DefaultAdUserDataKey
                                                 gdprConsents:gdprConsents
                                                      mapping:mappingsConfig
                                          allowGrantedDefault:allowGrantedDefault];

    NSNumber *analyticsStorage = [self resolvedConsentForMappingKey:kMPFIRGA4AnalyticsStorageKey
                                                         defaultKey:kMPFIRGA4DefaultAnalyticsStorageKey
                                                       gdprConsents:gdprConsents
                                                            mapping:mappingsConfig
                                                allowGrantedDefault:allowGrantedDefault];

    NSNumber *adPersonalization = [self resolvedConsentForMappingKey:kMPFIRGA4AdPersonalizationKey
                                                          defaultKey:kMPFIRGA4DefaultAdPersonalizationKey
                                                        gdprConsents:gdprConsents
                                                             mapping:mappingsConfig
                                                 allowGrantedDefault:allowGrantedDefault];

    NSMutableDictionary<FIRConsentType, FIRConsentStatus> *uploadDict = [NSMutableDictionary dictionary];

    if (adStorage != nil) {
        uploadDict[FIRConsentTypeAdStorage] = adStorage.boolValue ? FIRConsentStatusGranted : FIRConsentStatusDenied;
    }
    if (adUserData != nil) {
        uploadDict[FIRConsentTypeAdUserData] = adUserData.boolValue ? FIRConsentStatusGranted : FIRConsentStatusDenied;
    }
    if (analyticsStorage != nil) {
        uploadDict[FIRConsentTypeAnalyticsStorage] = analyticsStorage.boolValue ? FIRConsentStatusGranted : FIRConsentStatusDenied;
    }
    if (adPersonalization != nil) {
        uploadDict[FIRConsentTypeAdPersonalization] = adPersonalization.boolValue ? FIRConsentStatusGranted : FIRConsentStatusDenied;
    }

    if (analyticsDeniedOut != NULL) {
        *analyticsDeniedOut = (analyticsStorage != nil && !analyticsStorage.boolValue);
    }

    return uploadDict;
}

- (void)updateConsent:(MPConsentState *)consentState {
    BOOL isAnalyticsDenied = NO;
    NSDictionary<FIRConsentType, FIRConsentStatus> *uploadDict = [self consentParametersForState:consentState
                                                                              analyticsDeniedOut:&isAnalyticsDenied];

    // Update consent state with FIRAnalytics
    if (uploadDict.count > 0) {
        [FIRAnalytics setConsent:uploadDict];
    }

    analyticsStorageDenied = isAnalyticsDenied;
    [self refreshInstanceIDIntegrationForCurrentConsent];
}

- (NSString *)getEventNameForCommerceEvent:(MPCommerceEvent *)commerceEvent parameters:(NSDictionary<NSString *, id> *)parameters {
    switch (commerceEvent.action) {
        case MPCommerceEventActionAddToCart:
            return kFIREventAddToCart;
        case MPCommerceEventActionRemoveFromCart:
            return kFIREventRemoveFromCart;
        case MPCommerceEventActionAddToWishList:
            return kFIREventAddToWishlist;
        case MPCommerceEventActionCheckout:
            return kFIREventBeginCheckout;
        case MPCommerceEventActionCheckoutOptions: {
            NSArray *ga4CommerceEventType = commerceEvent.customFlags[kMPFIRGA4CommerceEventType];
            if (ga4CommerceEventType) {
                if ([ga4CommerceEventType containsObject:kFIREventAddShippingInfo]) {
                    return kFIREventAddShippingInfo;
                } else if ([ga4CommerceEventType containsObject:kFIREventAddPaymentInfo]) {
                    return kFIREventAddPaymentInfo;
                }
            }
            // Intentional fallthrough for parity with firebase-ga4-12.
        }
        case MPCommerceEventActionClick:
            return kFIREventSelectItem;
        case MPCommerceEventActionViewDetail:
            return kFIREventViewItem;
        case MPCommerceEventActionPurchase:
            return kFIREventPurchase;
        case MPCommerceEventActionRefund:
            return kFIREventRefund;
        default:
            return nil;
    }
}

- (NSDictionary<NSString *, id> *)getParameterForPromotion:(MPPromotion *)promotion commerceEvent:(MPCommerceEvent *)commerceEvent {
    NSSet<NSString *> *primaryKeys = nil;
    NSMutableDictionary<NSString *, id> *parameters = [[self standardizeValues:commerceEvent.customAttributes
                                                                      forEvent:YES
                                                                primaryKeysOut:&primaryKeys] mutableCopy];
    NSMutableSet<NSString *> *protectedKeys = [NSMutableSet set];

    if (promotion.promotionId) {
        [parameters setObject:promotion.promotionId forKey:kFIRParameterPromotionID];
        [protectedKeys addObject:kFIRParameterPromotionID];
    }
    if (promotion.creative) {
        [parameters setObject:promotion.creative forKey:kFIRParameterCreativeName];
        [protectedKeys addObject:kFIRParameterCreativeName];
    }
    if (promotion.name) {
        [parameters setObject:promotion.name forKey:kFIRParameterPromotionName];
        [protectedKeys addObject:kFIRParameterPromotionName];
    }
    if (promotion.position) {
        [parameters setObject:promotion.position forKey:kFIRParameterCreativeSlot];
        [protectedKeys addObject:kFIRParameterCreativeSlot];
    }

    [self limitDictionary:parameters
                 maxCount:FIR_MAX_EVENT_PARAMETERS_PROPERTIES
            protectedKeys:protectedKeys
   secondaryProtectedKeys:primaryKeys];
    return parameters;
}

- (NSMutableArray *)getParametersForProducts:(id)products {
    NSMutableArray *itemArray = [[NSMutableArray alloc] init];
    for (MPProduct *product in products) {
        NSMutableDictionary<NSString *, id> *productParameters = [[NSMutableDictionary alloc] init];
        NSMutableSet<NSString *> *protectedKeys = [NSMutableSet set];

        if (product.userDefinedAttributes) {
            for (NSString *productCustomAttribute in product.userDefinedAttributes) {
                [productParameters setObject:product.userDefinedAttributes[productCustomAttribute] forKey:productCustomAttribute];
            }
        }
        if (product.quantity) {
            [productParameters setObject:product.quantity forKey:kFIRParameterQuantity];
            [protectedKeys addObject:kFIRParameterQuantity];
        }
        if (product.sku) {
            [productParameters setObject:product.sku forKey:kFIRParameterItemID];
            [protectedKeys addObject:kFIRParameterItemID];
        }
        if (product.name) {
            [productParameters setObject:product.name forKey:kFIRParameterItemName];
            [protectedKeys addObject:kFIRParameterItemName];
        }
        if (product.category) {
            [productParameters setObject:product.category forKey:kFIRParameterItemCategory];
            [protectedKeys addObject:kFIRParameterItemCategory];
        }
        if (product.brand) {
            [productParameters setObject:product.brand forKey:kFIRParameterItemBrand];
            [protectedKeys addObject:kFIRParameterItemBrand];
        }
        if (product.price) {
            [productParameters setObject:product.price forKey:kFIRParameterPrice];
            [protectedKeys addObject:kFIRParameterPrice];
        }
        if (product.position >= 0) {
            id indexParameter = @(product.position);
            [productParameters setObject:indexParameter forKey:kFIRParameterIndex];
            [protectedKeys addObject:kFIRParameterIndex];
        }

        [self limitDictionary:productParameters maxCount:FIR_MAX_ITEM_PARAMETERS protectedKeys:protectedKeys];
        [itemArray addObject:productParameters];
    }

    return itemArray;
}

- (NSDictionary<NSString *, id> *)getParameterForImpression:(NSString *)impressionKey commerceEvent:(MPCommerceEvent *)commerceEvent products:(NSSet<MPProduct *> *)products {
    NSSet<NSString *> *primaryKeys = nil;
    NSMutableDictionary<NSString *, id> *parameters = [[self standardizeValues:commerceEvent.customAttributes
                                                                      forEvent:YES
                                                                primaryKeysOut:&primaryKeys] mutableCopy];
    NSMutableSet<NSString *> *protectedKeys = [NSMutableSet setWithObjects:kFIRParameterItemListID, kFIRParameterItemListName, nil];

    [parameters setObject:impressionKey forKey:kFIRParameterItemListID];
    [parameters setObject:impressionKey forKey:kFIRParameterItemListName];

    if (products.count > 0) {
        NSMutableArray *itemArray = [self getParametersForProducts:products];

        if (itemArray.count > 0) {
            [parameters setObject:itemArray forKey:kFIRParameterItems];
            [protectedKeys addObject:kFIRParameterItems];
        }
    }

    [self limitDictionary:parameters
                 maxCount:FIR_MAX_EVENT_PARAMETERS_PROPERTIES
            protectedKeys:protectedKeys
   secondaryProtectedKeys:primaryKeys];
    return parameters;
}

- (NSDictionary<NSString *, id> *)getParameterForCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSSet<NSString *> *primaryKeys = nil;
    NSMutableDictionary<NSString *, id> *parameters = [[self standardizeValues:commerceEvent.customAttributes
                                                                      forEvent:YES
                                                                primaryKeysOut:&primaryKeys] mutableCopy];
    NSMutableSet<NSString *> *protectedKeys = [NSMutableSet set];

    NSMutableArray *itemArray = [self getParametersForProducts:commerceEvent.products];

    if (itemArray.count > 0) {
        [parameters setObject:itemArray forKey:kFIRParameterItems];
        [protectedKeys addObject:kFIRParameterItems];
    }

    NSString *currency = commerceEvent.currency;
    if (currency.length == 0) {
        NSLog(@"Warning: Currency field required by Firebase was not set, defaulting to 'USD'");
        currency = @"USD";
    }
    [parameters setObject:currency forKey:kFIRParameterCurrency];
    [protectedKeys addObject:kFIRParameterCurrency];

    if (commerceEvent.transactionAttributes.revenue) {
        [parameters setObject:commerceEvent.transactionAttributes.revenue forKey:kFIRParameterValue];
        [protectedKeys addObject:kFIRParameterValue];
    }
    if (commerceEvent.transactionAttributes.transactionId) {
        [parameters setObject:commerceEvent.transactionAttributes.transactionId forKey:kFIRParameterTransactionID];
        [protectedKeys addObject:kFIRParameterTransactionID];
    }
    if (commerceEvent.transactionAttributes.tax) {
        [parameters setObject:commerceEvent.transactionAttributes.tax forKey:kFIRParameterTax];
        [protectedKeys addObject:kFIRParameterTax];
    }
    if (commerceEvent.transactionAttributes.shipping) {
        [parameters setObject:commerceEvent.transactionAttributes.shipping forKey:kFIRParameterShipping];
        [protectedKeys addObject:kFIRParameterShipping];
    }
    if (commerceEvent.transactionAttributes.couponCode) {
        [parameters setObject:commerceEvent.transactionAttributes.couponCode forKey:kFIRParameterCoupon];
        [protectedKeys addObject:kFIRParameterCoupon];
    }

    if (commerceEvent.action == MPCommerceEventActionClick) {
        [parameters setObject:@"product" forKey:kFIRParameterContentType];
        [protectedKeys addObject:kFIRParameterContentType];
    }

    NSArray *ga4CommerceEventType = commerceEvent.customFlags[kMPFIRGA4CommerceEventType];
    if (ga4CommerceEventType) {
        if ([ga4CommerceEventType containsObject:kFIREventAddShippingInfo]) {
            NSArray *shippingTier = commerceEvent.customFlags[kMPFIRGA4ShippingTier];
            if (shippingTier.count > 0) {
                [parameters setObject:shippingTier[0] forKey:kFIRParameterShippingTier];
                [protectedKeys addObject:kFIRParameterShippingTier];
            }
        }
        if ([ga4CommerceEventType containsObject:kFIREventAddPaymentInfo]) {
            NSArray *paymentInfo = commerceEvent.customFlags[kMPFIRGA4PaymentType];
            if (paymentInfo.count > 0) {
                [parameters setObject:paymentInfo[0] forKey:kFIRParameterPaymentType];
                [protectedKeys addObject:kFIRParameterPaymentType];
            }
        }
    }

    [self limitDictionary:parameters
                 maxCount:FIR_MAX_EVENT_PARAMETERS_PROPERTIES
            protectedKeys:protectedKeys
   secondaryProtectedKeys:primaryKeys];
    return parameters;
}

- (NSString * _Nullable)userIdForFirebase:(FilteredMParticleUser *)currentUser {
    NSString *userId;
    NSString *externalUserIdentityType = [self configurationStringForKey:kMPFIRGA4ExternalUserIdentityType];
    if (currentUser != nil && externalUserIdentityType != nil) {
        if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueCustomerID] && currentUser.userIdentities[@(MPUserIdentityCustomerId)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityCustomerId)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueMPID] && currentUser.userId != nil) {
            userId = currentUser.userId.longLongValue != 0 ? [currentUser.userId stringValue] : nil;
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther] && currentUser.userIdentities[@(MPUserIdentityOther)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther2] && currentUser.userIdentities[@(MPUserIdentityOther2)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther2)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther3] && currentUser.userIdentities[@(MPUserIdentityOther3)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther3)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther4] && currentUser.userIdentities[@(MPUserIdentityOther4)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther4)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther5] && currentUser.userIdentities[@(MPUserIdentityOther5)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther5)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther6] && currentUser.userIdentities[@(MPUserIdentityOther6)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther6)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther7] && currentUser.userIdentities[@(MPUserIdentityOther7)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther7)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther8] && currentUser.userIdentities[@(MPUserIdentityOther8)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther8)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther9] && currentUser.userIdentities[@(MPUserIdentityOther9)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther9)];
        } else if ([externalUserIdentityType isEqualToString: kMPFIRUserIdValueOther10] && currentUser.userIdentities[@(MPUserIdentityOther10)] != nil) {
            userId = currentUser.userIdentities[@(MPUserIdentityOther10)];
        }
    }

    if (userId) {
        if ([self configurationBoolForKey:kMPFIRGA4ShouldHashUserId]) {
            userId = [MPKitAPI hashString:[userId lowercaseString]];
        }
    } else {
        NSLog(@"External identity type of %@ not set on the user", externalUserIdentityType);
    }
    return userId;
}

+ (BOOL)shouldUseMessageQueueForIntegrationAttributes {
    @synchronized ([MPKitFirebaseGA4Analytics class]) {
        return !sForceFallbackIntegrationQueue && [MParticle respondsToSelector:@selector(executeOnMessage:)];
    }
}

+ (void)setForceFallbackIntegrationQueue:(BOOL)forceFallback {
    @synchronized ([MPKitFirebaseGA4Analytics class]) {
        sForceFallbackIntegrationQueue = forceFallback;
    }
}

+ (void)drainFallbackIntegrationQueueForTesting {
    dispatch_sync(MPFirebaseGA4FallbackIntegrationQueue(), ^{});
}

- (void)applyInstanceIDIntegrationValue:(nullable NSString *)appInstanceID {
    NSNumber *kitCode = [[self class] kitCode];
    NSString *normalizedValue = appInstanceID.length > 0 ? [appInstanceID copy] : nil;
    // Ensure MParticle's singleton (and its static message-queue executor) is initialized before scheduling.
    MParticle *sharedInstance = [MParticle sharedInstance];

    if ([[self class] shouldUseMessageQueueForIntegrationAttributes]) {
        // Serialize the read-modify-write on MParticle's message queue so SQLite is never read on
        // the main thread and rapid grant-then-denial or concurrent attribute updates stay ordered.
        [MParticle executeOnMessage:^{
            NSDictionary *existing = [sharedInstance integrationAttributesForKit:kitCode];
            NSMutableDictionary<NSString *, NSString *> *updated = existing ? [existing mutableCopy] : [NSMutableDictionary dictionary];
            if (normalizedValue != nil) {
                updated[instanceIdIntegrationKey] = normalizedValue;
            } else {
                if (updated[instanceIdIntegrationKey] == nil) {
                    return;
                }
                [updated removeObjectForKey:instanceIdIntegrationKey];
            }
            if (updated.count == 0) {
                [sharedInstance clearIntegrationAttributesForKit:kitCode];
            } else {
                [sharedInstance setIntegrationAttributes:updated forKit:kitCode];
            }
        }];
        return;
    }

    // Fallback when +[MParticle executeOnMessage:] is unavailable: keep SQLite off the main thread
    // and never skip a denial when a grant write was enqueued on this queue.
    dispatch_async(MPFirebaseGA4FallbackIntegrationQueue(), ^{
        NSDictionary *existing = [sharedInstance integrationAttributesForKit:kitCode];
        NSMutableDictionary<NSString *, NSString *> *updated = existing ? [existing mutableCopy] : [NSMutableDictionary dictionary];
        if (normalizedValue != nil) {
            updated[instanceIdIntegrationKey] = normalizedValue;
            sFallbackEnqueuedInstanceID = YES;
            [sharedInstance setIntegrationAttributes:updated forKit:kitCode];
            return;
        }
        if (updated[instanceIdIntegrationKey] == nil && !sFallbackEnqueuedInstanceID) {
            return;
        }
        [updated removeObjectForKey:instanceIdIntegrationKey];
        sFallbackEnqueuedInstanceID = NO;
        if (updated.count == 0) {
            [sharedInstance clearIntegrationAttributesForKit:kitCode];
        } else {
            [sharedInstance setIntegrationAttributes:updated forKit:kitCode];
        }
    });
}

- (void)clearInstanceIDIntegrationAttribute {
    [self applyInstanceIDIntegrationValue:nil];
}

- (void)updateInstanceIDIntegration {
    NSString *appInstanceID = [[[self class] firebaseAnalyticsClass] appInstanceID];
    [self applyInstanceIDIntegrationValue:appInstanceID];
}

- (void)limitDictionary:(NSMutableDictionary *)dictionary maxCount:(int)maxCount {
    [self limitDictionary:dictionary maxCount:maxCount protectedKeys:nil secondaryProtectedKeys:nil];
}

- (void)limitDictionary:(NSMutableDictionary *)dictionary
               maxCount:(int)maxCount
          protectedKeys:(NSSet<NSString *> * _Nullable)protectedKeys {
    [self limitDictionary:dictionary maxCount:maxCount protectedKeys:protectedKeys secondaryProtectedKeys:nil];
}

- (void)limitDictionary:(NSMutableDictionary *)dictionary
               maxCount:(int)maxCount
          protectedKeys:(NSSet<NSString *> * _Nullable)protectedKeys
 secondaryProtectedKeys:(NSSet<NSString *> * _Nullable)secondaryProtectedKeys {
    if ((NSInteger)[dictionary count] <= maxCount) {
        return;
    }

    // Evict lowest-priority keys first (e.g. collision suffixes), then secondary keys
    // (primary custom attributes), and only lastly canonical protected keys.
    NSArray<NSSet<NSString *> *> *exclusionTiers = @[
        secondaryProtectedKeys ? [secondaryProtectedKeys setByAddingObjectsFromSet:(protectedKeys ?: [NSSet set])] : (protectedKeys ?: [NSSet set]),
        protectedKeys ?: [NSSet set]
    ];

    for (NSSet<NSString *> *keepSet in exclusionTiers) {
        if ((NSInteger)[dictionary count] <= maxCount) {
            return;
        }
        NSMutableArray<NSString *> *removableKeys = [NSMutableArray array];
        for (NSString *key in dictionary.allKeys) {
            if (![keepSet containsObject:key]) {
                [removableKeys addObject:key];
            }
        }
        [removableKeys sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        NSInteger protectedCount = (NSInteger)dictionary.count - (NSInteger)removableKeys.count;
        NSInteger allowedRemovable = MAX(0, maxCount - protectedCount);
        for (NSInteger i = allowedRemovable; i < (NSInteger)removableKeys.count; i++) {
            [dictionary removeObjectForKey:removableKeys[i]];
        }
    }

    if ((NSInteger)[dictionary count] > maxCount) {
        NSMutableArray<NSString *> *remainingKeys = [dictionary.allKeys mutableCopy];
        [remainingKeys sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        for (NSInteger i = maxCount; i < (NSInteger)remainingKeys.count; i++) {
            [dictionary removeObjectForKey:remainingKeys[i]];
        }
    }
}

#pragma mark - Helpers

- (void)refreshInstanceIDIntegrationForCurrentConsent {
    if (analyticsStorageDenied) {
        [self clearInstanceIDIntegrationAttribute];
    } else {
        [self updateInstanceIDIntegration];
    }
}

- (NSString * _Nullable)standardizedUserPropertyValue:(id _Nullable)value {
    if (value == nil || value == [NSNull null]) {
        return nil;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray<NSString *> *stringEntries = [NSMutableArray array];
        for (id entry in (NSArray *)value) {
            if ([entry isKindOfClass:[NSString class]]) {
                [stringEntries addObject:(NSString *)entry];
            }
        }
        if (stringEntries.count == 0) {
            return nil;
        }
        return [self standardizeValue:[stringEntries componentsJoinedByString:@","] forEvent:NO];
    }
    NSString *stringValue = [value isKindOfClass:[NSString class]] ? (NSString *)value : [NSString stringWithFormat:@"%@", value];
    return [self standardizeValue:stringValue forEvent:NO];
}

// Server configuration values arrive as parsed JSON, so a value the mParticle UI describes as a
// string may reach the kit as a number, boolean or container. Read them through this accessor so a
// malformed value is ignored rather than sent a selector it does not respond to.
- (NSString * _Nullable)configurationStringForKey:(NSString *)key {
    id value = self.configuration[key];
    if (value != nil && ![value isKindOfClass:[NSString class]]) {
        NSLog(@"Ignoring configuration value for %@: expected a string, got %@", key, [value class]);
        return nil;
    }
    return value;
}

- (BOOL)configurationBoolForKey:(NSString *)key {
    id value = self.configuration[key];
    if ([value isKindOfClass:[NSNumber class]] &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) {
        return [(NSNumber *)value boolValue];
    }
    if ([value isKindOfClass:[NSString class]]) {
        return [(NSString *)value caseInsensitiveCompare:@"true"] == NSOrderedSame;
    }
    if (value != nil) {
        NSLog(@"Ignoring configuration value for %@: expected a boolean or string, got %@", key, [value class]);
    }
    return NO;
}

- (NSNumber * _Nullable)resolvedConsentForMappingKey:(NSString *)mappingKey
                                          defaultKey:(NSString *)defaultKey
                                        gdprConsents:(NSDictionary<NSString *, MPGDPRConsent *> *)gdprConsents
                                             mapping:(NSDictionary<NSString *, NSString *> *)mapping {
    return [self resolvedConsentForMappingKey:mappingKey
                                   defaultKey:defaultKey
                                 gdprConsents:gdprConsents
                                      mapping:mapping
                          allowGrantedDefault:YES];
}

- (NSNumber * _Nullable)resolvedConsentForMappingKey:(NSString *)mappingKey
                                          defaultKey:(NSString *)defaultKey
                                        gdprConsents:(NSDictionary<NSString *, MPGDPRConsent *> *)gdprConsents
                                             mapping:(NSDictionary<NSString *, NSString *> *)mapping
                                 allowGrantedDefault:(BOOL)allowGrantedDefault {
    // When consentMappingSDK is malformed, fail closed to Denied for every consent type
    // so a prior Firebase grant is revoked and instance ID is cleared.
    if (!allowGrantedDefault) {
        return @(NO);
    }

    // Prefer mParticle Consent if available
    NSString *purpose = mapping[mappingKey];
    if (purpose) {
        MPGDPRConsent *consent = gdprConsents[purpose];
        if (consent) {
            return @(consent.consented);
        }
    }

    // Fallback to configuration defaults
    NSString *value = [self configurationStringForKey:defaultKey];
    return [value isGranted];
}

- (NSArray<NSDictionary *>*)mappingForKey:(NSString*)key {
    NSString *mappingJson = [self configurationStringForKey:key];
    if (mappingJson == nil) {
        return nil;
    }

    NSData *jsonData = [mappingJson dataUsingEncoding:NSUTF8StringEncoding];
    NSError *error;
    id result = [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:&error];

    if (error) {
        NSLog(@"Failed to parse consent mapping JSON: %@", error.localizedDescription);
        return nil;
    }

    if (![result isKindOfClass:[NSArray class]]) {
        NSLog(@"Ignoring consent mapping for %@: expected an array, got %@", key, [result class]);
        return nil;
    }

    return result;
}

- (NSDictionary*)convertToKeyValuePairs:(NSArray<NSDictionary *>*)mappings {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    for (id entry in mappings) {
        if (![entry isKindOfClass:[NSDictionary class]]) {
            NSLog(@"Ignoring consent mapping entry: expected a dictionary, got %@", [entry class]);
            continue;
        }

        id value = entry[@"value"];
        id purpose = entry[@"map"];
        if (![value isKindOfClass:[NSString class]] || ![purpose isKindOfClass:[NSString class]]) {
            NSLog(@"Ignoring consent mapping entry: expected string value and map");
            continue;
        }

        NSString *trimmedValue = [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *trimmedPurpose = [(NSString *)purpose stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmedValue.length == 0 || trimmedPurpose.length == 0) {
            NSLog(@"Ignoring consent mapping entry: empty value or map");
            continue;
        }

        dict[trimmedValue] = [trimmedPurpose lowercaseString];
    }
    return dict;
}

@end
