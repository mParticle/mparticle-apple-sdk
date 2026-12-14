#import "MPKitBraze.h"

#if TARGET_OS_IOS
    @import BrazeKit;
    @import BrazeUI;
#else
    @import BrazeKit;
#endif

static NSString *const eabAPIKey = @"apiKey";
static NSString *const eabOptions = @"options";
static NSString *const hostConfigKey = @"host";
static NSString *const userIdTypeKey = @"userIdentificationType";
static NSString *const emailIdTypeKey = @"emailIdentificationType";
static NSString *const enableTypeDetectionKey = @"enableTypeDetection";
static NSString *const bundleCommerceEventData = @"bundleCommerceEventData";
static NSString *const replaceSkuWithProductName = @"replaceSkuWithProductName";
static NSString *const subscriptionGroupMapping = @"subscriptionGroupMapping";
static NSString *const useEcommerceRecommendedEventsKey = @"useEcommerceRecommendedEvents";
static NSString *const mappingSubtotalValueKey = @"subtotalValueAttribute";
static NSString *const mappingCartIdKey = @"cartIdAttribute";
static NSString *const mappingCheckoutIdKey = @"checkoutIdAttribute";
static NSString *const mappingImageUrlKey = @"imageUrlAttribute";
static NSString *const mappingProductUrlKey = @"productUrlAttribute";
static NSString *const mappingSourceKey = @"source";

// Projection keys for Braze-only product fields supplied via MPProduct custom attributes
static NSString *const kMPBrazeProductImageURLKey = @"$braze_image_url";
static NSString *const kMPBrazeProductProductURLKey = @"$braze_product_url";
static NSString *const kMPBrazeEcommerceSource = @"iOS";
static NSString *const kMPBrazeEcommerceOrderRefundedEventName = @"ecommerce.order_refunded";

// The possible values for userIdentificationType
static NSString *const userIdValueOther = @"Other";
static NSString *const userIdValueOther2 = @"Other2";
static NSString *const userIdValueOther3 = @"Other3";
static NSString *const userIdValueOther4 = @"Other4";
static NSString *const userIdValueOther5 = @"Other5";
static NSString *const userIdValueOther6 = @"Other6";
static NSString *const userIdValueOther7 = @"Other7";
static NSString *const userIdValueOther8 = @"Other8";
static NSString *const userIdValueOther9 = @"Other9";
static NSString *const userIdValueOther10 = @"Other10";
static NSString *const userIdValueCustomerId = @"CustomerId";
static NSString *const userIdValueFacebook = @"Facebook";
static NSString *const userIdValueTwitter = @"Twitter";
static NSString *const userIdValueGoogle = @"Google";
static NSString *const userIdValueMicrosoft = @"Microsoft";
static NSString *const userIdValueYahoo = @"Yahoo";
static NSString *const userIdValueEmail = @"Email";
static NSString *const userIdValueAlias = @"Alias";
static NSString *const userIdValueMPID = @"MPID";

// User Attribute key with reserved functionality for Braze kit
static NSString *const brazeUserAttributeDob = @"dob";
static NSString *const brazeUserAttributeEmailSubscribe = @"email_subscribe";
static NSString *const brazeUserAttributePushSubscribe = @"push_subscribe";

// Strings used when sending enhanced commerce events
static NSString *const attributesKey = @"Attributes";
static NSString *const productKey = @"products";
static NSString *const promotionKey = @"promotions";
static NSString *const impressionKey = @"impressions";

// Strings used for Google Consent
static NSString *const MPMapKey = @"map";
static NSString *const MPValueKey = @"value";
static NSString *const MPConsentMappingSDKKey = @"consentMappingSDK";
static NSString *const MPGoogleAdUserDataKey = @"google_ad_user_data";
static NSString *const MPGoogleAdPersonalizationKey = @"google_ad_personalization";
static NSString *const BGoogleAdUserDataKey = @"$google_ad_user_data";
static NSString *const BGoogleAdPersonalizationKey = @"$google_ad_personalization";

// Braze configuration option keys used internally by the options dictionary
static NSString *const kMPBrazeConfigEndpoint = @"endpoint";
static NSString *const kMPBrazeConfigRequestPolicy = @"requestPolicy";
static NSString *const kMPBrazeConfigFlushInterval = @"flushInterval";
static NSString *const kMPBrazeConfigSessionTimeout = @"sessionTimeout";
static NSString *const kMPBrazeConfigTriggerMinimumTimeInterval = @"triggerMinimumTimeInterval";
static NSString *const kMPBrazeConfigAutomaticLocationCollection = @"automaticLocationCollection";

#if TARGET_OS_IOS
static id<BrazeInAppMessageUIDelegate> inAppMessageControllerDelegate = nil;
static BOOL shouldDisableNotificationHandling = NO;
#endif
static id<BrazeDelegate> urlDelegate = nil;
static Braze *brazeInstance = nil;
static id brazeLocationProvider = nil;
static NSSet<BRZTrackingProperty*> *brazeTrackingPropertyAllowList;

/*
 The core SDK applies this kit's app family attribute filters to a product's
 beautified attributes and leaves the dictionary behind the typed accessors
 untouched, so product.price still returns a price the customer disabled for this
 kit. Every read of a built-in product field goes through these accessors, which
 report a filtered field as nil.
 */
@interface MPProduct(MPKitBrazeFilteredAttributes)

@property (nonatomic, readonly) NSString *brazeFilteredSku;
@property (nonatomic, readonly) NSString *brazeFilteredName;
@property (nonatomic, readonly) NSString *brazeFilteredBrand;
@property (nonatomic, readonly) NSString *brazeFilteredCategory;
@property (nonatomic, readonly) NSString *brazeFilteredCouponCode;
@property (nonatomic, readonly) NSString *brazeFilteredVariant;
@property (nonatomic, readonly) NSNumber *brazeFilteredPrice;
@property (nonatomic, readonly) NSNumber *brazeFilteredQuantity;
@property (nonatomic, readonly) NSNumber *brazeFilteredPosition;

- (id)brazeFilteredAttributeValueForKey:(NSString *)attributeKey;

@end

@implementation MPProduct(MPKitBrazeFilteredAttributes)

- (id)brazeFilteredValue:(id)value forExpandedKey:(NSString *)expandedKey {
    return self.beautifiedAttributes[expandedKey] != nil ? value : nil;
}

- (NSString *)brazeFilteredSku {
    return [self brazeFilteredValue:self.sku forExpandedKey:kMPExpProductSKU];
}

- (NSString *)brazeFilteredName {
    return [self brazeFilteredValue:self.name forExpandedKey:kMPExpProductName];
}

- (NSString *)brazeFilteredBrand {
    return [self brazeFilteredValue:self.brand forExpandedKey:kMPExpProductBrand];
}

- (NSString *)brazeFilteredCategory {
    return [self brazeFilteredValue:self.category forExpandedKey:kMPExpProductCategory];
}

- (NSString *)brazeFilteredCouponCode {
    return [self brazeFilteredValue:self.couponCode forExpandedKey:kMPExpProductCouponCode];
}

- (NSString *)brazeFilteredVariant {
    return [self brazeFilteredValue:self.variant forExpandedKey:kMPExpProductVariant];
}

- (NSNumber *)brazeFilteredPrice {
    return [self brazeFilteredValue:self.price forExpandedKey:kMPExpProductUnitPrice];
}

- (NSNumber *)brazeFilteredQuantity {
    return [self brazeFilteredValue:self.quantity forExpandedKey:kMPExpProductQuantity];
}

- (NSNumber *)brazeFilteredPosition {
    return [self brazeFilteredValue:@(self.position) forExpandedKey:kMPExpProductPosition];
}

- (id)brazeFilteredAttributeValueForKey:(NSString *)attributeKey {
    if (!attributeKey.length) {
        return nil;
    }

    static NSDictionary<NSString *, NSString *> *shortToExpanded = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shortToExpanded = @{
            @"br": kMPExpProductBrand,
            kMPProductCategory: kMPExpProductCategory,
            @"cc": kMPExpProductCouponCode,
            kMPProductName: kMPExpProductName,
            kMPProductUnitPrice: kMPExpProductUnitPrice,
            kMPProductSKU: kMPExpProductSKU,
            @"va": kMPExpProductVariant,
            @"ps": kMPExpProductPosition,
            kMPProductQuantity: kMPExpProductQuantity,
            kMPProductTotalAmount: kMPExpProductTotalAmount
        };
    });

    id userDefinedValue = self.userDefinedAttributes[attributeKey];
    if (userDefinedValue != nil) {
        return userDefinedValue;
    }

    NSString *expandedKey = shortToExpanded[attributeKey] ?: attributeKey;
    if ([expandedKey isEqualToString:kMPExpProductTotalAmount]
        && (!self.brazeFilteredPrice || !self.brazeFilteredQuantity)) {
        return nil;
    }

    return self.beautifiedAttributes[expandedKey];
}

@end

@interface MPKitBraze() {
    Braze *brazeInstanceLocal;
    BOOL collectIDFA;
    BOOL forwardScreenViews;
    NSMutableDictionary *subscriptionGroupDictionary;
}

@property (nonatomic) NSString *host;
@property (nonatomic) BOOL enableTypeDetection;

@end


@implementation MPKitBraze

@synthesize configuration = _configuration;

+ (NSNumber *)kitCode {
    return @28;
}

+ (void)load {
    MPKitRegister *kitRegister = [[MPKitRegister alloc] initWithName:@"Braze" className:@"MPKitBraze"];
    [MParticle registerExtension:kitRegister];
}

#if TARGET_OS_IOS
+ (void)setInAppMessageControllerDelegate:(id)delegate {
    inAppMessageControllerDelegate = (id<BrazeInAppMessageUIDelegate>)delegate;
}

+ (id<BrazeInAppMessageUIDelegate>)inAppMessageControllerDelegate {
    return inAppMessageControllerDelegate;
}

+ (void)setShouldDisableNotificationHandling:(BOOL)isDisabled {
    shouldDisableNotificationHandling = isDisabled;
}

+ (BOOL)shouldDisableNotificationHandling {
    return shouldDisableNotificationHandling;
}

#endif

+ (void)setURLDelegate:(id)delegate {
    urlDelegate = (id<BrazeDelegate>)delegate;
}

+ (id<BrazeDelegate>)urlDelegate {
    return urlDelegate;
}

+ (void)setBrazeInstance:(id)instance {
    if (instance == nil || [instance isKindOfClass:[Braze class]]) {
        brazeInstance = instance;
    }
}

+ (Braze *)brazeInstance {
    return brazeInstance;
}

+ (void)setBrazeLocationProvider:(nonnull id)instance {
    brazeLocationProvider = instance;
}

+ (void)setBrazeTrackingPropertyAllowList:(nonnull NSSet<BRZTrackingProperty*> *)allowList {
    for (id property in allowList) {
        if (![property isKindOfClass:[BRZTrackingProperty class]]) {
            return;
        }
    }
    brazeTrackingPropertyAllowList = allowList;
}

#pragma mark Private methods
- (id)configurationValueForKey:(NSString *)key {
    return [_configuration isKindOfClass:[NSDictionary class]] ? _configuration[key] : nil;
}

- (NSString *)configurationStringForKey:(NSString *)key {
    id value = [self configurationValueForKey:key];
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

- (BOOL)configurationBoolForKey:(NSString *)key {
    id value = [self configurationValueForKey:key];
    return ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]]) && [value boolValue];
}

- (BOOL)configurationTrueStringForKey:(NSString *)key {
    NSString *value = [self configurationStringForKey:key];
    return value != nil && [value caseInsensitiveCompare:@"true"] == NSOrderedSame;
}

- (NSString *)mappedUserAttributeForKey:(NSString *)key hash:(NSString *)hash {
    id mappings = [self configurationValueForKey:key];
    if (![mappings isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    id name = mappings[hash];
    return [name isKindOfClass:[NSString class]] && [name length] > 0 ? name : nil;
}

- (NSArray<NSDictionary<NSString *, NSString *> *> *)mappingEntries:(id)value {
    if (![value isKindOfClass:[NSString class]] || [value length] == 0) {
        return @[];
    }
    NSData *data = [value dataUsingEncoding:NSUTF8StringEncoding];
    id entries = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![entries isKindOfClass:[NSArray class]]) {
        return @[];
    }
    NSMutableArray *validEntries = [NSMutableArray array];
    for (id entry in entries) {
        if (![entry isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        id map = entry[MPMapKey];
        id mappedValue = entry[MPValueKey];
        if ([map isKindOfClass:[NSString class]] && [map length] > 0 &&
            [mappedValue isKindOfClass:[NSString class]] && [mappedValue length] > 0) {
            [validEntries addObject:entry];
        }
    }
    return validEntries;
}

- (void)setConfiguration:(NSDictionary *)configuration {
    _configuration = [configuration isKindOfClass:[NSDictionary class]] ? [configuration copy] : @{};
    _host = [self configurationStringForKey:hostConfigKey];
    _enableTypeDetection = [self configurationBoolForKey:enableTypeDetectionKey];
    forwardScreenViews = [self configurationTrueStringForKey:@"forwardScreenViews"];
    collectIDFA = [self configurationTrueStringForKey:@"ABKCollectIDFA"];
    subscriptionGroupDictionary = [self getSubscriptionGroupIds:[self configurationStringForKey:subscriptionGroupMapping]];
}

- (NSDate *)dateOfBirthFromString:(NSString *)value {
    if (value.length != 10 || [value characterAtIndex:4] != '-' || [value characterAtIndex:7] != '-') {
        return nil;
    }
    for (NSUInteger index = 0; index < value.length; index++) {
        if (index == 4 || index == 7) {
            continue;
        }
        unichar character = [value characterAtIndex:index];
        if (character < '0' || character > '9') {
            return nil;
        }
    }
    if ([[value substringToIndex:4] integerValue] == 0) {
        return nil;
    }
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    // Apply Gregorian leap-year rules before the historical 1582 cutover too.
    formatter.gregorianStartDate = [NSDate distantPast];
    formatter.dateFormat = @"yyyy-MM-dd";
    formatter.lenient = NO;
    NSDate *date = [formatter dateFromString:value];
    return date && [[formatter stringFromDate:date] isEqualToString:value] ? date : nil;
}

- (NSString *)stringRepresentation:(id)value {
    NSString *stringRepresentation = nil;
    
    if ([value isKindOfClass:[NSString class]]) {
        stringRepresentation = value;
    } else if ([value isKindOfClass:[NSNumber class]]) {
        stringRepresentation = [(NSNumber *)value stringValue];
    } else if ([value isKindOfClass:[NSDate class]]) {
        stringRepresentation = [MPKitAPI stringFromDateRFC3339:value];
    } else if ([value isKindOfClass:[NSData class]]) {
        stringRepresentation = [[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding];
    } else {
        return nil;
    }
    
    return stringRepresentation;
}

- (Braze *)brazeInstanceLocal {
    return self->brazeInstanceLocal;
}

- (void)setBrazeInstanceLocal:(Braze *)instance {
    self->brazeInstanceLocal = instance;
}

- (NSString *)stripCharacter:(NSString *)character fromString:(NSString *)originalString {
    NSRange range = [originalString rangeOfString:character];
    
    if (range.location == 0) {
        NSMutableString *strippedString = [originalString mutableCopy];
        [strippedString replaceOccurrencesOfString:character withString:@"" options:NSCaseInsensitiveSearch range:range];
        return [strippedString copy];
    } else {
        return originalString;
    }
}

- (NSMutableDictionary *)getSubscriptionGroupIds:(NSString *)subscriptionGroupMap {
    NSMutableDictionary *mappings = [NSMutableDictionary dictionary];
    for (NSDictionary *entry in [self mappingEntries:subscriptionGroupMap]) {
        mappings[entry[MPMapKey]] = entry[MPValueKey];
    }
    return mappings;
}

- (MPKitExecStatus *)logBrazeCustomEvent:(MPEvent *)event eventType:(NSUInteger)eventType {
    void (^logCustomEvent)(void) = ^{
        NSDictionary *transformedEventInfo = [event.customAttributes transformValuesToString];
        
        NSMutableDictionary *eventInfo = [[NSMutableDictionary alloc] initWithCapacity:event.customAttributes.count];
        [transformedEventInfo enumerateKeysAndObjectsUsingBlock:^(NSString * _Nonnull key, id _Nonnull obj, BOOL * _Nonnull stop) {
            NSString *strippedKey = [self stripCharacter:@"$" fromString:key];
            eventInfo[strippedKey] = obj;
        }];
        
        NSDictionary *detectedEventInfo = eventInfo;
        if (self->_enableTypeDetection) {
            detectedEventInfo = [self simplifiedDictionary:eventInfo];
        }
        
        // Braze expects that the properties are non empty when present.
        if (detectedEventInfo && detectedEventInfo.count > 0) {
            [self->brazeInstanceLocal logCustomEvent:event.name properties:detectedEventInfo];
        } else {
            [self->brazeInstanceLocal logCustomEvent:event.name];
        }
        
        NSString *eventTypeString = [@(eventType) stringValue];
        
        for (NSString *key in eventInfo) {
            NSString *eventTypePlusNamePlusKey = [[NSString stringWithFormat:@"%@%@%@", eventTypeString, event.name, key] lowercaseString];
            NSString *hashValue = [MPKitAPI hashString:eventTypePlusNamePlusKey];
            
            NSString *forwardUserAttribute;
            
            // Delete from array
            forwardUserAttribute = [self mappedUserAttributeForKey:@"ear" hash:hashValue];
            if (forwardUserAttribute) {
                [self->brazeInstanceLocal.user removeFromCustomAttributeStringArrayWithKey:forwardUserAttribute value:eventInfo[key]];
            }
            
            // Add to array
            forwardUserAttribute = [self mappedUserAttributeForKey:@"eaa" hash:hashValue];
            if (forwardUserAttribute) {
                [self->brazeInstanceLocal.user addToCustomAttributeStringArrayWithKey:forwardUserAttribute value:eventInfo[key]];
            }
            
            // Add key/value pair
            forwardUserAttribute = [self mappedUserAttributeForKey:@"eas" hash:hashValue];
            if (forwardUserAttribute) {
                [self setUserAttribute:forwardUserAttribute value:eventInfo[key]];
            }
        }
    };
    
    if ([NSThread isMainThread]) {
        logCustomEvent();
    } else {
        dispatch_async(dispatch_get_main_queue(), logCustomEvent);
    }
    
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
    return execStatus;
}

- (BOOL)isAdvertisingTrackingEnabled {
    BOOL advertisingTrackingEnabled = NO;
    Class MPIdentifierManager = NSClassFromString(@"ASIdentifierManager");
    
    if (MPIdentifierManager) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        SEL selector = NSSelectorFromString(@"sharedManager");
        id<NSObject> adIdentityManager = [MPIdentifierManager performSelector:selector];
        selector = NSSelectorFromString(@"isAdvertisingTrackingEnabled");
        advertisingTrackingEnabled = (BOOL)[adIdentityManager performSelector:selector];
#pragma clang diagnostic pop
#pragma clang diagnostic pop
    }
    
    return advertisingTrackingEnabled && collectIDFA;
}

- (NSString *)advertisingIdentifierString {
    NSString *_advertiserId = nil;
    Class MPIdentifierManager = NSClassFromString(@"ASIdentifierManager");
    
    if (MPIdentifierManager) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        SEL selector = NSSelectorFromString(@"sharedManager");
        id<NSObject> adIdentityManager = [MPIdentifierManager performSelector:selector];
        
        selector = NSSelectorFromString(@"isAdvertisingTrackingEnabled");
        BOOL advertisingTrackingEnabled = (BOOL)[adIdentityManager performSelector:selector];
        if (advertisingTrackingEnabled) {
            selector = NSSelectorFromString(@"advertisingIdentifier");
            _advertiserId = [[adIdentityManager performSelector:selector] UUIDString];
        }
#pragma clang diagnostic pop
#pragma clang diagnostic pop
    }
    
    return _advertiserId;
}

- (BOOL)isAppTrackingEnabled {
    BOOL appTrackingEnabled = NO;
    Class ATTrackingManager = NSClassFromString(@"ATTrackingManager");
    
    if (ATTrackingManager) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        SEL selector = NSSelectorFromString(@"trackingAuthorizationStatus");
        NSUInteger trackingAuthorizationStatus = (NSUInteger)[ATTrackingManager performSelector:selector];
        appTrackingEnabled = (trackingAuthorizationStatus == 3); // ATTrackingManagerAuthorizationStatusAuthorized
#pragma clang diagnostic pop
#pragma clang diagnostic pop
    }
    
    return appTrackingEnabled;
}

#pragma mark MPKitInstanceProtocol methods
- (MPKitExecStatus *)didFinishLaunchingWithConfiguration:(NSDictionary *)configuration {
    
    // Use the static braze instance if set
    [self setBrazeInstanceLocal:brazeInstance];
    
    MPKitExecStatus *execStatus = nil;
    
    self.configuration = configuration;
    _started = NO;
    if ([self configurationStringForKey:eabAPIKey].length == 0) {
        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeRequirementsNotMet];
        return execStatus;
    }
    
    
    //If Braze is already initialized, immediately "start" the kit, this
    //is here for:
    // 1. Apps that initialize Braze prior to mParticle, and/or
    // 2. Apps that initialize mParticle too late, causing the SDK to miss
    //    the launch notification which would otherwise trigger start().
    if (self->brazeInstanceLocal) {
        NSLog(@"mParticle -> Warning: Braze SDK initialized outside of mParticle kit, this will mean Braze settings within the mParticle dashboard such as API key, endpoint URL, flush interval and others will not be respected.");
        [self start];
    } else {
        _started = NO;
    }
    
    execStatus = [[MPKitExecStatus alloc] initWithSDKCode:[[self class] kitCode] returnCode:MPKitReturnCodeSuccess];
    return execStatus;
}

- (id const)providerKitInstance {
    return [self started] ? brazeInstanceLocal : nil;
}

- (void)start {
    if ([self configurationStringForKey:eabAPIKey].length == 0 || (!self->brazeInstanceLocal && self.host.length == 0)) {
        _started = NO;
        return;
    }
    if (!self->brazeInstanceLocal) {
        NSDictionary *optionsDict = [self optionsDictionary];
        BRZConfiguration *configuration = [[BRZConfiguration alloc] initWithApiKey:[self configurationStringForKey:eabAPIKey] endpoint:optionsDict[kMPBrazeConfigEndpoint]];

        [configuration.api addSDKMetadata:@[BRZSDKMetadata.mparticle]];
        configuration.api.sdkFlavor = BRZSDKFlavorMparticle;
        configuration.api.requestPolicy = ((NSNumber *)optionsDict[kMPBrazeConfigRequestPolicy]).intValue;
        NSNumber *flushIntervalOption = (NSNumber *)optionsDict[kMPBrazeConfigFlushInterval] ?: @10; // If not set, use the default 10 seconds specified in Braze SDK header
        configuration.api.flushInterval = flushIntervalOption.doubleValue < 1.0 ? 1.0 : flushIntervalOption.doubleValue; // Ensure value is above the minimum of 1.0 per run time warning from Braze SDK
        configuration.api.trackingPropertyAllowList = brazeTrackingPropertyAllowList;

        configuration.sessionTimeout = ((NSNumber *)optionsDict[kMPBrazeConfigSessionTimeout]).doubleValue;

        configuration.triggerMinimumTimeInterval = ((NSNumber *)optionsDict[kMPBrazeConfigTriggerMinimumTimeInterval]).doubleValue;

        NSNumber *automaticLocationTrackingOption = (NSNumber *)optionsDict[kMPBrazeConfigAutomaticLocationCollection];
        if (automaticLocationTrackingOption != nil && automaticLocationTrackingOption.boolValue && brazeLocationProvider) {
            configuration.location.automaticLocationCollection = YES;
            configuration.location.brazeLocationProvider = brazeLocationProvider;
        }
        
        self->brazeInstanceLocal = [[Braze alloc] initWithConfiguration:configuration];
    }
    
    if (!self->brazeInstanceLocal) {
        return;
    }
    
    if (self->collectIDFA) {
        [self->brazeInstanceLocal setIdentifierForAdvertiser:[self advertisingIdentifierString]];
    }
    [self->brazeInstanceLocal setAdTrackingEnabled:[self isAppTrackingEnabled]];
    
    if ([MPKitBraze urlDelegate]) {
        self->brazeInstanceLocal.delegate = [MPKitBraze urlDelegate];
    }
    
#if TARGET_OS_IOS
    BrazeInAppMessageUI *inAppMessageUI = [[BrazeInAppMessageUI alloc] init];
    inAppMessageUI.delegate = [MPKitBraze inAppMessageControllerDelegate];
    [self->brazeInstanceLocal setInAppMessagePresenter:inAppMessageUI];
#endif
    
    FilteredMParticleUser *currentUser = [[self kitApi] getCurrentUserWithKit:self];
    if (currentUser.userId.integerValue != 0) {
        [self updateUser:currentUser request:currentUser.userIdentities];
    }
    
    self->_started = YES;
    
    // The core delivers effective, kit-filtered consent after activation.
    
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDictionary *userInfo = @{mParticleKitInstanceKey:[[self class] kitCode]};
        
        [[NSNotificationCenter defaultCenter] postNotificationName:mParticleKitDidBecomeActiveNotification
                                                            object:nil
                                                          userInfo:userInfo];
    });
}

- (void)stop {
    self->brazeInstanceLocal = nil;
    _started = NO;
    _configuration = nil;
}

// This maps the mParticle keys (prefixed with ABK) to the Braze Swift SDK configuration keys (prefixed with kMPBrazeConfig).
- (NSMutableDictionary<NSString *, NSObject *> *)optionsDictionary {
    NSArray <NSString *> *serverKeys = @[@"ABKRequestProcessingPolicyOptionKey", @"ABKFlushIntervalOptionKey", @"ABKSessionTimeoutKey", @"ABKMinimumTriggerTimeIntervalKey"];
    NSArray <NSString *> *configKeys = @[kMPBrazeConfigRequestPolicy, kMPBrazeConfigFlushInterval, kMPBrazeConfigSessionTimeout, kMPBrazeConfigTriggerMinimumTimeInterval];
    NSMutableDictionary<NSString *, NSObject *> *optionsDictionary = [[NSMutableDictionary alloc] initWithCapacity:serverKeys.count];
    NSNumberFormatter *numberFormatter = [[NSNumberFormatter alloc] init];
    numberFormatter.numberStyle = NSNumberFormatterNoStyle;
    
    [serverKeys enumerateObjectsUsingBlock:^(NSString * _Nonnull serverKey, NSUInteger idx, BOOL * _Nonnull stop) {
        NSString *optionValue = [self configurationStringForKey:serverKey];
        
        if (optionValue != nil && (NSNull *)optionValue != [NSNull null]) {
            NSNumber *numberValue = nil;
            @try {
                numberValue = [numberFormatter numberFromString:optionValue];
            } @catch (NSException *exception) {
                numberValue = nil;
            }
            if (numberValue != nil) {
                optionsDictionary[configKeys[idx]] = numberValue;
            }
        }
    }];
    
    if (self.host.length) {
        optionsDictionary[kMPBrazeConfigEndpoint] = self.host;
    }

    if (optionsDictionary.count == 0) {
        optionsDictionary = [[NSMutableDictionary alloc] initWithCapacity:serverKeys.count];
    }

#if TARGET_OS_IOS
    optionsDictionary[kMPBrazeConfigAutomaticLocationCollection] = @(YES);
    if ([self configurationStringForKey:@"ABKDisableAutomaticLocationCollectionKey"]) {
        if ([self configurationTrueStringForKey:@"ABKDisableAutomaticLocationCollectionKey"]) {
            optionsDictionary[kMPBrazeConfigAutomaticLocationCollection] = @(NO);
        }
    }
#endif
    
    return optionsDictionary;
}

- (MPKitExecStatus *)incrementUserAttribute:(NSString *)key byValue:(NSNumber *)value {
    [brazeInstanceLocal.user incrementCustomUserAttribute:key by:[value integerValue]];
    
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
    return execStatus;
}

- (nonnull MPKitExecStatus *)logBaseEvent:(nonnull MPBaseEvent *)event {
    if ([event isKindOfClass:[MPEvent class]]) {
        return [self routeEvent:(MPEvent *)event];
    } else if ([event isKindOfClass:[MPCommerceEvent class]]) {
        return [self routeCommerceEvent:(MPCommerceEvent *)event];
    } else {
        return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeUnavailable];
    }
}

- (MPKitExecStatus *)routeCommerceEvent:(MPCommerceEvent *)commerceEvent {
    if ([self useEcommerceRecommendedEventsEnabled]) {
        MPKitExecStatus *recommendedStatus = [self routeRecommendedCommerceEvent:commerceEvent];
        if (recommendedStatus.returnCode != MPKitReturnCodeCannotExecute) {
            return recommendedStatus;
        }
    }

    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess forwardCount:0];
    
    if (commerceEvent.action == MPCommerceEventActionPurchase) {
        NSMutableDictionary *baseProductAttributes = [[NSMutableDictionary alloc] init];
        NSDictionary *transactionAttributes = [self simplifiedDictionary:[commerceEvent.transactionAttributes beautifiedDictionaryRepresentation]];
        
        if (transactionAttributes) {
            [baseProductAttributes addEntriesFromDictionary:transactionAttributes];
        }
        
        NSDictionary *commerceEventAttributes = [commerceEvent beautifiedAttributes];
        NSArray *keys = @[kMPExpCECheckoutOptions, kMPExpCECheckoutStep, kMPExpCEProductListName, kMPExpCEProductListSource];
        
        for (NSString *key in keys) {
            if (commerceEventAttributes[key]) {
                baseProductAttributes[key] = commerceEventAttributes[key];
            }
        }
        
        NSDictionary *commerceCustomAttribues = [commerceEvent.customAttributes transformValuesToString];
        for (NSString *key in commerceCustomAttribues) {
            baseProductAttributes[key] = commerceCustomAttribues[key];
        }
        
        NSArray *products = commerceEvent.products;
        NSString *currency = commerceEvent.currency ? : @"USD";
        
        if ([self configurationBoolForKey:bundleCommerceEventData]) {
            NSMutableDictionary *properties = [baseProductAttributes mutableCopy];
            if (commerceEvent.customAttributes.count > 0) {
                [properties removeObjectsForKeys:[commerceEvent.customAttributes allKeys]];
                [properties setValue:commerceEvent.customAttributes forKey:attributesKey];
            }
            NSArray *productArray = [self getProductListParameters:products];
            if (productArray.count > 0) {
                [properties setValue:productArray forKey:productKey];
            }
            NSArray *promotionArray = [self getPromotionListParameters:commerceEvent.promotionContainer.promotions];
            if (promotionArray.count > 0) {
                [properties setValue:promotionArray forKey:promotionKey];
            }
            NSArray *impressionArray = [self getImpressionListParameters:commerceEvent.impressions];
            if (impressionArray.count > 0) {
                [properties setValue:impressionArray forKey:impressionKey];
            }
            
            NSString *eventName = [NSString stringWithFormat:@"eCommerce - %@", [self eventNameForAction:commerceEvent.action]];
            
            [brazeInstanceLocal logPurchase:eventName
                               currency:currency
                                  price:[commerceEvent.transactionAttributes.revenue doubleValue]
                             properties:properties];
            
            [execStatus incrementForwardCount];
        } else {
            for (MPProduct *product in products) {
                NSString *sanitizedProductName = product.brazeFilteredSku;
                if ([@"True" isEqualToString:[self configurationStringForKey:replaceSkuWithProductName]]) {
                    sanitizedProductName = product.brazeFilteredName;
                }

                // Braze identifies the purchase by this value, so a product whose
                // identifier the customer filtered cannot be forwarded at all.
                if (!sanitizedProductName) {
                    continue;
                }

                // Copy event-level attributes per item so one product's fields do not leak into the next.
                NSMutableDictionary *itemProperties = [baseProductAttributes mutableCopy];
                NSMutableDictionary *productDictionary = [[product beautifiedDictionaryRepresentation] mutableCopy];
                if (productDictionary) {
                    if (!product.brazeFilteredPrice || !product.brazeFilteredQuantity) {
                        [productDictionary removeObjectForKey:kMPExpProductTotalAmount];
                    }
                    [itemProperties addEntriesFromDictionary:productDictionary];
                }
                
                // Strips key/values already being passed to Braze, plus key/values initialized to default values
                keys = @[kMPExpProductSKU, kMPProductCurrency, kMPExpProductUnitPrice, kMPExpProductQuantity];
                [itemProperties removeObjectsForKeys:keys];
                
                [brazeInstanceLocal logPurchase:sanitizedProductName
                                   currency:currency
                                      price:[product.brazeFilteredPrice doubleValue]
                                   quantity:[product.brazeFilteredQuantity integerValue]
                                 properties:itemProperties];
                
                [execStatus incrementForwardCount];
            }
        }
    } else {
        if ([self configurationBoolForKey:bundleCommerceEventData]) {
            NSDictionary *transformedEventInfo = [commerceEvent.customAttributes transformValuesToString];
            
            NSMutableDictionary *eventInfo = [[NSMutableDictionary alloc] initWithCapacity:commerceEvent.customAttributes.count];
            [transformedEventInfo enumerateKeysAndObjectsUsingBlock:^(NSString * _Nonnull key, id _Nonnull obj, BOOL * _Nonnull stop) {
                NSString *strippedKey = [self stripCharacter:@"$" fromString:key];
                eventInfo[strippedKey] = obj;
            }];
            
            if (self->_enableTypeDetection) {
                eventInfo = [[self simplifiedDictionary:eventInfo] mutableCopy];
            }
            
            if (commerceEvent.customAttributes.count > 0) {
                [eventInfo removeObjectsForKeys:[commerceEvent.customAttributes allKeys]];
                [eventInfo setValue:commerceEvent.customAttributes forKey:attributesKey];
            }
            NSArray *productArray = [self getProductListParameters:commerceEvent.products];
            if (productArray.count > 0) {
                [eventInfo setValue:productArray forKey:productKey];
            }
            NSArray *promotionArray = [self getPromotionListParameters:commerceEvent.promotionContainer.promotions];
            if (promotionArray.count > 0) {
                [eventInfo setValue:promotionArray forKey:promotionKey];
            }
            NSArray *impressionArray = [self getImpressionListParameters:commerceEvent.impressions];
            if (impressionArray.count > 0) {
                [eventInfo setValue:impressionArray forKey:impressionKey];
            }
            
            NSString *eventName = [NSString stringWithFormat:@"eCommerce - %@", [self eventNameForAction:commerceEvent.action]];
            if ([eventName isEqualToString:@"eCommerce - unknown"]) {
                if (commerceEvent.impressions) {
                    eventName = @"eCommerce - impression";
                } else if (commerceEvent.promotionContainer.action) {
                    eventName = [NSString stringWithFormat:@"eCommerce - %@", [self eventNameForPromotionAction:commerceEvent.promotionContainer.action]];
                }
            }
            
            // Braze expects that the properties are non empty when present.
            if (eventInfo.count > 0) {
                [self->brazeInstanceLocal logCustomEvent:eventName properties:eventInfo];
            } else {
                [self->brazeInstanceLocal logCustomEvent:eventName];
            }
            [execStatus incrementForwardCount];
        } else {
            NSArray *expandedInstructions = [commerceEvent expandedInstructions];
            
            for (MPCommerceEventInstruction *commerceEventInstruction in expandedInstructions) {
                MPProduct *instructionProduct = commerceEventInstruction.product;
                if (instructionProduct && (!instructionProduct.brazeFilteredPrice || !instructionProduct.brazeFilteredQuantity)) {
                    MPEvent *instructionEvent = commerceEventInstruction.event;
                    if (instructionEvent.customAttributes[kMPExpProductTotalAmount] && !commerceEvent.customAttributes[kMPExpProductTotalAmount]) {
                        NSMutableDictionary *filteredAttributes = [instructionEvent.customAttributes mutableCopy];
                        [filteredAttributes removeObjectForKey:kMPExpProductTotalAmount];
                        instructionEvent.customAttributes = filteredAttributes;
                    }
                }
                [self logBaseEvent:commerceEventInstruction.event];
                [execStatus incrementForwardCount];
            }
        }
    }
    
    return execStatus;
}

- (MPKitExecStatus *)routeEvent:(MPEvent *)event {
    return [self logBrazeCustomEvent:event eventType:event.type];
}

- (MPKitExecStatus *)logScreen:(MPEvent *)event {
    MPKitExecStatus *execStatus = nil;
    
    if (forwardScreenViews) {
        execStatus = [self logBrazeCustomEvent:event eventType:0];
    } else {
        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeCannotExecute];
    }
    
    return execStatus;
}

- (MPKitExecStatus *)receivedUserNotification:(NSDictionary *)userInfo {
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];

#if TARGET_OS_IOS
    if (shouldDisableNotificationHandling) {
        return execStatus;
    }
    
    if (![brazeInstanceLocal.notifications handleBackgroundNotificationWithUserInfo:userInfo fetchCompletionHandler:^(UIBackgroundFetchResult fetchResult) {}]) {
        NSLog(@"mParticle -> Invalid Braze remote notification");
    }
#endif
    
    return execStatus;
}

- (MPKitExecStatus *)removeUserAttribute:(NSString *)key {
    [brazeInstanceLocal.user unsetCustomAttributeWithKey:key];
    
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
    return execStatus;
}

- (MPKitExecStatus *)setDeviceToken:(NSData *)deviceToken {
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
    
#if TARGET_OS_IOS
    if (shouldDisableNotificationHandling) {
        return execStatus;
    }
    
    [brazeInstanceLocal.notifications registerDeviceToken:deviceToken];
#endif
    
    return execStatus;
}

- (MPKitExecStatus *)setOptOut:(BOOL)optOut {
    MPKitReturnCode returnCode;
    
    if (optOut) {
        [brazeInstanceLocal.user setEmailSubscriptionState:BRZUserSubscriptionStateUnsubscribed];
        returnCode = MPKitReturnCodeSuccess;
    } else {
        returnCode = MPKitReturnCodeCannotExecute;
    }
    
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:returnCode];
    return execStatus;
}

- (MPKitExecStatus *)setUserAttribute:(NSString *)key value:(NSString *)value {
    MPKitExecStatus *execStatus;
    
    if (!value) {
        [brazeInstanceLocal.user unsetCustomAttributeWithKey:key];
        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
        return execStatus;
    }
    
    value = [self stringRepresentation:value];
    
    if (!value) {
        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeFail];
        return execStatus;
    }
    
    if ([key isEqualToString:mParticleUserAttributeFirstName]) {
        [brazeInstanceLocal.user setFirstName:value];
    } else if ([key isEqualToString:mParticleUserAttributeLastName]) {
        [brazeInstanceLocal.user setLastName:value];
    } else if ([key isEqualToString:mParticleUserAttributeAge]) {
        NSDate *now = [NSDate date];
        NSCalendar *calendar = [NSCalendar currentCalendar];
        NSDateComponents *dateComponents = [calendar components:NSCalendarUnitYear fromDate:now];
        NSInteger age = 0;
        
        @try {
            age = [value integerValue];
        } @catch (NSException *exception) {
            NSLog(@"mParticle -> Invalid age: %@", value);
            execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeFail];
            return execStatus;
        }
        
        NSDateComponents *birthComponents = [[NSDateComponents alloc] init];
        birthComponents.year = dateComponents.year - age;
        birthComponents.month = 01;
        birthComponents.day = 01;
        
        [brazeInstanceLocal.user setDateOfBirth:[calendar dateFromComponents:birthComponents]];
    } else if ([key isEqualToString:brazeUserAttributeDob]) {
        NSDate *date = [self dateOfBirthFromString:value];
        if (!date) {
            return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeFail];
        }
        [brazeInstanceLocal.user setDateOfBirth:date];
   } else if ([key isEqualToString:mParticleUserAttributeCountry]) {
    [brazeInstanceLocal.user setCountry:value];
    } else if ([key isEqualToString:mParticleUserAttributeCity]) {
        [brazeInstanceLocal.user setHomeCity:value];
    } else if ([key isEqualToString:mParticleUserAttributeGender]) {
        [brazeInstanceLocal.user setGender:BRZUserGender.other];
        if ([value isEqualToString:mParticleGenderMale]) {
            [brazeInstanceLocal.user setGender:BRZUserGender.male];
        } else if ([value isEqualToString:mParticleGenderFemale]) {
            [brazeInstanceLocal.user setGender:BRZUserGender.female];
        } else if ([value isEqualToString:mParticleGenderNotAvailable]) {
            [brazeInstanceLocal.user setGender:BRZUserGender.notApplicable];
        }
    } else if ([key isEqualToString:mParticleUserAttributeMobileNumber] || [key isEqualToString:@"$MPUserMobile"]) {
        [brazeInstanceLocal.user setPhoneNumber:value];
    } else if ([key isEqualToString:mParticleUserAttributeZip]){
        [brazeInstanceLocal.user setCustomAttributeWithKey:@"Zip" stringValue:value];
    } else if ([key isEqualToString:brazeUserAttributeEmailSubscribe]) {
        if([value isEqualToString:@"opted_in"]) {
            [brazeInstanceLocal.user setEmailSubscriptionState:BRZUserSubscriptionStateOptedIn];
        } else if ([value isEqualToString:@"unsubscribed"]) {
            [brazeInstanceLocal.user setEmailSubscriptionState:BRZUserSubscriptionStateUnsubscribed];
        } else if ([value isEqualToString:@"subscribed"]) {
            [brazeInstanceLocal.user setEmailSubscriptionState:BRZUserSubscriptionStateSubscribed];
        } else {
            NSLog(@"mParticle -> Invalid email_subscribe value: %@", value);
            execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeFail];
            return execStatus;
        }
    } else if ([key isEqualToString:brazeUserAttributePushSubscribe]) {
        if([value isEqualToString:@"opted_in"]) {
            [brazeInstanceLocal.user setPushNotificationSubscriptionState:BRZUserSubscriptionStateOptedIn];
        } else if ([value isEqualToString:@"unsubscribed"]) {
            [brazeInstanceLocal.user setPushNotificationSubscriptionState:BRZUserSubscriptionStateUnsubscribed];
        } else if ([value isEqualToString:@"subscribed"]) {
            [brazeInstanceLocal.user setPushNotificationSubscriptionState:BRZUserSubscriptionStateSubscribed];
        } else {
            NSLog(@"mParticle -> Invalid push_subscribe value: %@", value);
            execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeFail];
            return execStatus;
        }
    } else if (subscriptionGroupDictionary[key]){
        NSString *subscriptionGroupId = subscriptionGroupDictionary[key];
        if ([value isEqualToString:@"1"]) {
            [brazeInstanceLocal.user addToSubscriptionGroupWithGroupId:subscriptionGroupId];
        } else if ([value isEqualToString:@"0"]) {
            [brazeInstanceLocal.user removeFromSubscriptionGroupWithGroupId:subscriptionGroupId];
        } else {
            NSLog(@"mParticle -> Invalid value type for subscriptionGroupId mapped user attribute key: %@, expected value should be of type BOOL", key);
            execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeFail];
            return execStatus;
        }
    } else {
        key = [self stripCharacter:@"$" fromString:key];
        
        if (!_enableTypeDetection) {
            [brazeInstanceLocal.user setCustomAttributeWithKey:key stringValue:value];
        } else {
            NSDictionary *tempConversionDictionary = @{key: value};
            tempConversionDictionary = [self simplifiedDictionary:tempConversionDictionary];
            id obj = tempConversionDictionary[key];
            if ([obj isKindOfClass:[NSString class]]) {
                [brazeInstanceLocal.user setCustomAttributeWithKey:key stringValue:obj];
            } else if ([obj isKindOfClass:[NSNumber class]]) {
                if ([self isBoolNumber:obj]) {
                    [brazeInstanceLocal.user setCustomAttributeWithKey:key boolValue:((NSNumber *)obj).boolValue];
                } else if ([self isInteger:value]) {
                    [brazeInstanceLocal.user setCustomAttributeWithKey:key intValue:((NSNumber *)obj).intValue];
                } else if ([self isFloat:value]) {
                    [brazeInstanceLocal.user setCustomAttributeWithKey:key doubleValue:((NSNumber *)obj).doubleValue];
                }
            } else if ([obj isKindOfClass:[NSDate class]]) {
                [brazeInstanceLocal.user setCustomAttributeWithKey:key dateValue:obj];
            }
        }
    }
    
    execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
    return execStatus;
}

- (nonnull MPKitExecStatus *)setUserAttribute:(nonnull NSString *)key values:(nonnull NSArray<NSString *> *)values {
    MPKitExecStatus *execStatus;
    
    if (!values) {
        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeFail];
    } else {
        [brazeInstanceLocal.user setCustomAttributeArrayWithKey:key array:values];
        execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
    }
    
    return execStatus;
}

- (nonnull MPKitExecStatus *)onIdentifyComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    return [self updateUser:user request:request.userIdentities];
}

- (nonnull MPKitExecStatus *)onLoginComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    return [self updateUser:user request:request.userIdentities];
}

- (nonnull MPKitExecStatus *)onLogoutComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    return [self updateUser:user request:request.userIdentities];
}

- (nonnull MPKitExecStatus *)onModifyComplete:(FilteredMParticleUser *)user request:(FilteredMPIdentityApiRequest *)request {
    return [self updateUser:user request:request.userIdentities];
}

- (nonnull MPKitExecStatus *)updateUser:(FilteredMParticleUser *)user request:(NSDictionary<NSNumber *,NSString *> *)userIdentities {
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeCannotExecute];
    
    if (userIdentities) {
        NSMutableDictionary *userIDsCopy = [userIdentities copy];
        NSString *userId;
        
        NSString *userIdKey = [self configurationStringForKey:userIdTypeKey];
        if (userIdKey.length > 0) {
            if ([userIdKey isEqualToString:userIdValueOther]) {
                if (userIDsCopy[@(MPUserIdentityOther)]) {
                    userId = userIDsCopy[@(MPUserIdentityOther)];
                }
            } else if ([userIdKey isEqualToString:userIdValueOther2]) {
                    if (userIDsCopy[@(MPUserIdentityOther2)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther2)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther3]) {
                    if (userIDsCopy[@(MPUserIdentityOther3)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther3)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther4]) {
                    if (userIDsCopy[@(MPUserIdentityOther4)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther4)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther5]) {
                    if (userIDsCopy[@(MPUserIdentityOther5)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther5)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther6]) {
                    if (userIDsCopy[@(MPUserIdentityOther6)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther6)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther7]) {
                    if (userIDsCopy[@(MPUserIdentityOther7)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther7)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther8]) {
                    if (userIDsCopy[@(MPUserIdentityOther8)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther8)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther9]) {
                    if (userIDsCopy[@(MPUserIdentityOther9)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther9)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueOther10]) {
                    if (userIDsCopy[@(MPUserIdentityOther10)]) {
                        userId = userIDsCopy[@(MPUserIdentityOther10)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueCustomerId]) {
                    if (userIDsCopy[@(MPUserIdentityCustomerId)]) {
                        userId = userIDsCopy[@(MPUserIdentityCustomerId)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueFacebook]) {
                    if (userIDsCopy[@(MPUserIdentityFacebook)]) {
                        userId = userIDsCopy[@(MPUserIdentityFacebook)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueTwitter]) {
                    if (userIDsCopy[@(MPUserIdentityTwitter)]) {
                        userId = userIDsCopy[@(MPUserIdentityTwitter)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueGoogle]) {
                    if (userIDsCopy[@(MPUserIdentityGoogle)]) {
                        userId = userIDsCopy[@(MPUserIdentityGoogle)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueMicrosoft]) {
                    if (userIDsCopy[@(MPUserIdentityMicrosoft)]) {
                        userId = userIDsCopy[@(MPUserIdentityMicrosoft)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueYahoo]) {
                    if (userIDsCopy[@(MPUserIdentityYahoo)]) {
                        userId = userIDsCopy[@(MPUserIdentityYahoo)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueEmail]) {
                    if (userIDsCopy[@(MPUserIdentityEmail)]) {
                        userId = userIDsCopy[@(MPUserIdentityEmail)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueAlias]) {
                    if (userIDsCopy[@(MPUserIdentityAlias)]) {
                        userId = userIDsCopy[@(MPUserIdentityAlias)];
                    }
            } else if ([userIdKey isEqualToString:userIdValueMPID]) {
                    if (user != nil) {
                        userId = user.userId.stringValue;
                    }
            }
        }
        
        if (userId && ![userId isKindOfClass: [NSNull class]]) {
            void (^changeUser)(void) = ^ {
                [self->brazeInstanceLocal changeUser:userId];
            };
            
            if ([NSThread isMainThread]) {
                changeUser();
            } else {
                dispatch_async(dispatch_get_main_queue(), changeUser);
            }
            execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
        }
        
        NSString *userEmail;
        
        NSString *emailIdKey = [self configurationStringForKey:emailIdTypeKey];
        if (emailIdKey.length > 0) {
            if ([emailIdKey isEqualToString:userIdValueOther]) {
                if (userIDsCopy[@(MPUserIdentityOther)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther2]) {
                if (userIDsCopy[@(MPUserIdentityOther2)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther2)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther3]) {
                if (userIDsCopy[@(MPUserIdentityOther3)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther3)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther4]) {
                if (userIDsCopy[@(MPUserIdentityOther4)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther4)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther5]) {
                if (userIDsCopy[@(MPUserIdentityOther5)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther5)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther6]) {
                if (userIDsCopy[@(MPUserIdentityOther6)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther6)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther7]) {
                if (userIDsCopy[@(MPUserIdentityOther7)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther7)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther8]) {
                if (userIDsCopy[@(MPUserIdentityOther8)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther8)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther9]) {
                if (userIDsCopy[@(MPUserIdentityOther9)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther9)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueOther10]) {
                if (userIDsCopy[@(MPUserIdentityOther10)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityOther10)];
                }
            } else if ([emailIdKey isEqualToString:userIdValueEmail]) {
                if (userIDsCopy[@(MPUserIdentityEmail)]) {
                    userEmail = userIDsCopy[@(MPUserIdentityEmail)];
                }
            }
        }
        
        if (userEmail && ![userEmail isKindOfClass: [NSNull class]]) {
            [brazeInstanceLocal.user setEmail:userEmail];
            execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
        }
    }
    
    return execStatus;
}

- (MPKitExecStatus *)setUserIdentity:(NSString *)identityString identityType:(MPUserIdentity)identityType {
    return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
}

#if TARGET_OS_IOS
- (nonnull MPKitExecStatus *)userNotificationCenter:(nonnull UNUserNotificationCenter *)center willPresentNotification:(nonnull UNNotification *)notification {
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
        
    if (shouldDisableNotificationHandling) {
        return execStatus;
    }

    if (![brazeInstanceLocal.notifications handleBackgroundNotificationWithUserInfo:notification.request.content.userInfo fetchCompletionHandler:^(UIBackgroundFetchResult fetchResult) {}]) {
        NSLog(@"mParticle -> Invalid Braze remote notification");
    }
    
    return execStatus;
}

- (nonnull MPKitExecStatus *)userNotificationCenter:(nonnull UNUserNotificationCenter *)center didReceiveNotificationResponse:(nonnull UNNotificationResponse *)response API_AVAILABLE(ios(10.0)) {
    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
    
    if (shouldDisableNotificationHandling) {
        return execStatus;
    }

    if (![brazeInstanceLocal.notifications handleUserNotificationWithResponse:response withCompletionHandler:^{}]) {
        NSLog(@"mParticle -> Notification Response rejected by Braze");
    }
    
    return execStatus;
}
#endif

- (MPKitExecStatus *)setATTStatus:(MPATTAuthorizationStatus)status withATTStatusTimestampMillis:(NSNumber *)attStatusTimestampMillis {
    BOOL isEnabled = status == MPATTAuthorizationStatusAuthorized;
    [brazeInstanceLocal setAdTrackingEnabled:isEnabled];
    return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
}

- (BOOL)supportsConsentStateReplay {
    return YES;
}

- (MPKitExecStatus *)setConsentState:(nullable MPConsentState *)state {
    NSDictionary<NSString *, MPGDPRConsent *> *userConsentMap = state.gdprConsentState;
    for (NSDictionary *mapping in [self mappingEntries:[self configurationStringForKey:MPConsentMappingSDKKey]]) {
        NSString *purpose = [mapping[MPMapKey] lowercaseString];
        MPGDPRConsent *consent = userConsentMap[purpose];
        if (!consent) {
            continue;
        }
        NSString *brazeConsentName = mapping[MPValueKey];
        if ([brazeConsentName isEqualToString:MPGoogleAdUserDataKey]) {
            [brazeInstanceLocal.user setCustomAttributeWithKey:BGoogleAdUserDataKey boolValue:consent.consented];
        } else if ([brazeConsentName isEqualToString:MPGoogleAdPersonalizationKey]) {
            [brazeInstanceLocal.user setCustomAttributeWithKey:BGoogleAdPersonalizationKey boolValue:consent.consented];
        }
    }
    return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess];
}

#pragma mark Configuration Dictionary

- (NSMutableDictionary *)simplifiedDictionary:(NSDictionary *)originalDictionary {
    __block NSMutableDictionary *transformedDictionary = [[NSMutableDictionary alloc] init];
    
    [originalDictionary enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
        if ([value isKindOfClass:[NSString class]]) {
            NSString *stringValue = (NSString *)value;
            NSDate *dateValue = [MPKitAPI dateFromStringRFC3339:stringValue];
            if (dateValue) {
                transformedDictionary[key] = dateValue;
            } else if ([self isInteger:stringValue]) {
                transformedDictionary[key] = [NSNumber numberWithInteger:[stringValue integerValue]];
            } else if ([self isFloat:stringValue]) {
                transformedDictionary[key] = [NSNumber numberWithFloat:[stringValue floatValue]];
            } else if ([stringValue caseInsensitiveCompare:@"true"] == NSOrderedSame) {
                transformedDictionary[key] = @YES;
            } else if ([stringValue caseInsensitiveCompare:@"false"] == NSOrderedSame) {
                transformedDictionary[key] = @NO;
            }
            else {
                transformedDictionary[key] = stringValue;
            }
        } else if ([value isKindOfClass:[NSNumber class]]) {
            transformedDictionary[key] = (NSNumber *)value;
        } else if ([value isKindOfClass:[NSDate class]]) {
            transformedDictionary[key] = (NSDate *)value;
        }
    }];
    
    return transformedDictionary;
}

- (BOOL) isInteger:(NSString *)string {
    NSCharacterSet* nonNumbers = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];

    if([string hasPrefix:@"-"]) {
        NSString *absoluteString = [string stringByReplacingOccurrencesOfString:@"-" withString:@""];
        NSRange r = [absoluteString rangeOfCharacterFromSet: nonNumbers];
        
        return r.location == NSNotFound && absoluteString.length > 0;
    } else {
        NSRange r = [string rangeOfCharacterFromSet: nonNumbers];
        
        return r.location == NSNotFound && string.length > 0;
    }
}

- (BOOL) isFloat:(NSString *)string {
    NSArray *numList = [string componentsSeparatedByString:@"."];
    
    if (numList.count == 2) {
        if ([self isInteger:numList[0]] && [self isInteger:numList[1]]) {
            return true;
        }
    }
    
    return false;
}

- (BOOL) isBoolNumber:(NSNumber *)num {
   CFTypeID boolID = CFBooleanGetTypeID();
   CFTypeID numID = CFGetTypeID((__bridge CFTypeRef)(num));
   return numID == boolID;
}

- (void)setEnableTypeDetection:(BOOL)enableTypeDetection {
    _enableTypeDetection = enableTypeDetection;
}

- (NSArray *)getProductListParameters:(NSArray<MPProduct *> *)products {
    NSMutableArray *productArray = [[NSMutableArray alloc] init];
    for (MPProduct *product in products) {
        // Add attributes from the products themselves
        NSMutableDictionary *productDictionary = [[product beautifiedDictionaryRepresentation] mutableCopy];
        if (!product.brazeFilteredPrice || !product.brazeFilteredQuantity) {
            [productDictionary removeObjectForKey:kMPExpProductTotalAmount];
        }
        
        if (product.userDefinedAttributes.count > 0) {
            [productDictionary removeObjectsForKeys:[product.userDefinedAttributes allKeys]];
            [productDictionary setValue:product.userDefinedAttributes forKey:attributesKey];
        }
                        
        // Adds the product dictionary to the product array being supplied to Braze
        if (productDictionary) {
            [productArray addObject:productDictionary];
        }
    }
    return productArray;
}

- (NSArray *)getPromotionListParameters:(NSArray<MPPromotion *> *)promotions {
    NSMutableArray *promotionArray = [[NSMutableArray alloc] init];
    for (MPPromotion *promotion in promotions) {
        // Add attributes from the promotions themselves
        NSMutableDictionary *promotionDictionary = [[NSMutableDictionary alloc] init];
        promotionDictionary[@"Creative"] = promotion.creative;
        promotionDictionary[@"Name"] = promotion.name;
        promotionDictionary[@"Position"] = promotion.position;
        promotionDictionary[@"Id"] = promotion.promotionId;
                        
        // Adds the promotion dictionary to the promotion array being supplied to Braze
        [promotionArray addObject:promotionDictionary];
    }
    return promotionArray;
}

- (NSArray *)getImpressionListParameters:(NSDictionary<NSString *, __kindof NSSet<MPProduct *> *> *)impressions {
    NSMutableArray *impressionArray = [[NSMutableArray alloc] init];
    for (NSString *impressionName in impressions.allKeys) {
        // Add attributes from the products themselves
        NSMutableDictionary *impressionDictionary = [[NSMutableDictionary alloc] init];
        impressionDictionary[@"Product Impression List"] = impressionName;
        NSArray<MPProduct *> *impressionProducts = [[impressions[impressionName] allObjects] copy];
        impressionDictionary[productKey] = [self getProductListParameters:impressionProducts];

        // Adds the impression dictionary to the impression array being supplied to Braze
        [impressionArray addObject:impressionDictionary];
    }
    return impressionArray;
}

- (NSString *)eventNameForAction:(MPCommerceEventAction)action {
    NSArray *actionNames = @[@"add_to_cart", @"remove_from_cart", @"add_to_wishlist", @"remove_from_wishlist", @"checkout", @"checkout_option", @"click", @"view_detail", @"purchase", @"refund"];
    
    if (action >= actionNames.count) {
        return @"unknown";
    }
    
    return actionNames[(NSUInteger)action];
}

- (NSString *)eventNameForPromotionAction:(MPPromotionAction)action {
    NSArray *actionNames = @[@"click", @"view"];
    
    if (action >= actionNames.count) {
        return @"unknown";
    }
    
    return actionNames[(NSUInteger)action];
}

#pragma mark Braze recommended eCommerce events

- (BOOL)useEcommerceRecommendedEventsEnabled {
    return [self configurationBoolForKey:useEcommerceRecommendedEventsKey];
}

- (NSString *)brazeCurrencyForCommerceEvent:(MPCommerceEvent *)commerceEvent {
    return commerceEvent.currency.length ? commerceEvent.currency : @"USD";
}

- (NSString *)brazeSessionIdString {
    MParticleSession *session = [MParticle sharedInstance].currentSession;
    if (session.sessionID) {
        return session.sessionID.stringValue;
    }
    if (session.UUID.length) {
        return session.UUID;
    }
    return nil;
}

- (NSString *)mappedAttributeNameForConfigKey:(NSString *)mappingConfigKey {
    NSString *configString = [self stringRepresentation:[self configurationValueForKey:mappingConfigKey]];
    if (!configString.length) {
        return nil;
    }

    NSData *configData = [configString dataUsingEncoding:NSUTF8StringEncoding];
    if (!configData) {
        return nil;
    }

    id jsonObject = [NSJSONSerialization JSONObjectWithData:configData options:0 error:nil];
    if ([jsonObject isKindOfClass:[NSArray class]]) {
        id firstMapping = [(NSArray *)jsonObject firstObject];
        if ([firstMapping isKindOfClass:[NSDictionary class]]) {
            NSString *attributeName = [self stringRepresentation:firstMapping[MPValueKey]];
            return attributeName.length ? attributeName : nil;
        }
        return nil;
    }

    // Allow a plain attribute name string for simpler local/test configs.
    return configString;
}

- (NSString *)mappedCustomAttributeValueForConfigKey:(NSString *)mappingConfigKey
                                 fromCustomAttributes:(NSDictionary *)customAttributes {
    NSString *attributeKey = [self mappedAttributeNameForConfigKey:mappingConfigKey];
    if (!attributeKey.length) {
        return nil;
    }
    NSString *value = [self stringRepresentation:customAttributes[attributeKey]];
    return value.length ? value : nil;
}

- (NSString *)brazeCartIdForCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSString *mappedCartId = [self mappedCustomAttributeValueForConfigKey:mappingCartIdKey
                                                     fromCustomAttributes:commerceEvent.customAttributes];
    if (mappedCartId.length) {
        return mappedCartId;
    }
    return [self brazeSessionIdString];
}

- (NSString *)brazeCheckoutIdForCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSString *mappedCheckoutId = [self mappedCustomAttributeValueForConfigKey:mappingCheckoutIdKey
                                                         fromCustomAttributes:commerceEvent.customAttributes];
    if (mappedCheckoutId.length) {
        return mappedCheckoutId;
    }
    return [self brazeSessionIdString];
}

- (NSString *)brazeOrderIdForCommerceEvent:(MPCommerceEvent *)commerceEvent {
    if (commerceEvent.transactionAttributes.transactionId.length) {
        return commerceEvent.transactionAttributes.transactionId;
    }
    NSString *sessionId = [self brazeSessionIdString];
    if (sessionId.length) {
        return sessionId;
    }
    return [[NSUUID UUID] UUIDString];
}

- (NSString *)brazeVariantIdForProduct:(MPProduct *)product {
    NSString *variant = product.brazeFilteredVariant;
    if (variant.length) {
        return variant;
    }
    return product.brazeFilteredSku;
}

- (NSString *)brazeProductImageURLForProduct:(MPProduct *)product {
    NSString *attributeKey = [self mappedAttributeNameForConfigKey:mappingImageUrlKey];
    if (!attributeKey.length) {
        return nil;
    }
    NSString *mappedImageURL = [self stringRepresentation:[product brazeFilteredAttributeValueForKey:attributeKey]];
    return mappedImageURL.length ? mappedImageURL : nil;
}

- (NSString *)brazeProductURLForProduct:(MPProduct *)product {
    NSString *attributeKey = [self mappedAttributeNameForConfigKey:mappingProductUrlKey];
    if (!attributeKey.length) {
        return nil;
    }
    NSString *mappedProductURL = [self stringRepresentation:[product brazeFilteredAttributeValueForKey:attributeKey]];
    return mappedProductURL.length ? mappedProductURL : nil;
}

- (NSString *)brazeSource {
    NSString *configuredSource = [self stringRepresentation:[self configurationValueForKey:mappingSourceKey]];
    if (configuredSource.length) {
        return configuredSource;
    }
    return kMPBrazeEcommerceSource;
}

- (NSDictionary<NSString *, id> *)brazeProductMetadataFromProduct:(MPProduct *)product {
    NSMutableDictionary<NSString *, id> *metadata = [[NSMutableDictionary alloc] init];
    if (product.brazeFilteredBrand.length) {
        metadata[@"brand"] = product.brazeFilteredBrand;
    }
    if (product.brazeFilteredCategory.length) {
        metadata[@"category"] = product.brazeFilteredCategory;
    }
    if (product.brazeFilteredCouponCode.length) {
        metadata[@"coupon_code"] = product.brazeFilteredCouponCode;
    }
    if (product.brazeFilteredPosition.integerValue > 0) {
        metadata[@"position"] = product.brazeFilteredPosition;
    }
    metadata[@"sku"] = product.brazeFilteredSku;

    NSString *mappedImageURLKey = [self mappedAttributeNameForConfigKey:mappingImageUrlKey];
    NSString *mappedProductURLKey = [self mappedAttributeNameForConfigKey:mappingProductUrlKey];
    [product.userDefinedAttributes enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, BOOL *stop) {
        if ([key isEqualToString:kMPBrazeProductImageURLKey]
            || [key isEqualToString:kMPBrazeProductProductURLKey]
            || (mappedImageURLKey.length && [key isEqualToString:mappedImageURLKey])
            || (mappedProductURLKey.length && [key isEqualToString:mappedProductURLKey])) {
            return;
        }
        NSString *value = [self stringRepresentation:obj];
        if (value.length) {
            metadata[key] = value;
        }
    }];

    return metadata.count > 0 ? metadata : nil;
}

- (NSDictionary<NSString *, id> *)brazeEventMetadataFromCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSMutableDictionary<NSString *, id> *metadata = [[NSMutableDictionary alloc] init];
    NSDictionary *customAttributes = [commerceEvent.customAttributes transformValuesToString];
    if (customAttributes.count > 0) {
        [metadata addEntriesFromDictionary:customAttributes];
    }
    NSDictionary *commerceEventAttributes = [commerceEvent beautifiedAttributes];
    NSArray *eventLevelKeys = @[kMPExpCECheckoutOptions, kMPExpCECheckoutStep, kMPExpCEProductListName, kMPExpCEProductListSource];
    for (NSString *key in eventLevelKeys) {
        id value = commerceEventAttributes[key];
        if (value) {
            metadata[key] = value;
        }
    }
    MPTransactionAttributes *transactionAttributes = commerceEvent.transactionAttributes;
    if (transactionAttributes.affiliation.length) {
        metadata[@"affiliation"] = transactionAttributes.affiliation;
    }
    if (transactionAttributes.couponCode.length) {
        metadata[@"coupon_code"] = transactionAttributes.couponCode;
    }

    NSArray<NSString *> *promotedMappingKeys = @[mappingCartIdKey, mappingCheckoutIdKey, mappingSubtotalValueKey];
    for (NSString *mappingConfigKey in promotedMappingKeys) {
        NSString *attributeName = [self mappedAttributeNameForConfigKey:mappingConfigKey];
        if (attributeName.length) {
            [metadata removeObjectForKey:attributeName];
        }
    }

    return metadata.count > 0 ? metadata : nil;
}

- (BRZEcommerceLineItem *)brazeLineItemFromProduct:(MPProduct *)product {
    // Braze requires an identifier, so a product whose identifier the customer
    // filtered has no line item. The other required fields take an empty string.
    NSString *productId = product.brazeFilteredSku;
    if (!productId) {
        return nil;
    }
    BRZEcommerceLineItem *lineItem = [[BRZEcommerceLineItem alloc] initWithProductId:productId
                                                                         productName:product.brazeFilteredName ? : @""
                                                                           variantId:[self brazeVariantIdForProduct:product] ? : @""
                                                                            imageUrl:[self brazeProductImageURLForProduct:product]
                                                                           productUrl:[self brazeProductURLForProduct:product]
                                                                             quantity:MAX([product.brazeFilteredQuantity integerValue], 1)
                                                                                price:[product.brazeFilteredPrice doubleValue]
                                                                             metadata:[self brazeProductMetadataFromProduct:product]];
    return lineItem;
}

- (NSArray<BRZEcommerceLineItem *> *)brazeLineItemsFromProducts:(NSArray<MPProduct *> *)products {
    NSMutableArray<BRZEcommerceLineItem *> *lineItems = [[NSMutableArray alloc] initWithCapacity:products.count];
    for (MPProduct *product in products) {
        BRZEcommerceLineItem *lineItem = [self brazeLineItemFromProduct:product];
        if (lineItem) {
            [lineItems addObject:lineItem];
        }
    }
    return lineItems;
}

// Summed over the line items rather than the products they came from, so that a
// product dropped for a filtered identifier cannot still count towards the total.
- (double)brazeTotalValueForLineItems:(NSArray<BRZEcommerceLineItem *> *)lineItems transactionAttributes:(MPTransactionAttributes *)transactionAttributes {
    if (transactionAttributes.revenue != nil) {
        return transactionAttributes.revenue.doubleValue;
    }
    double total = 0;
    for (BRZEcommerceLineItem *lineItem in lineItems) {
        total += lineItem.price * lineItem.quantity;
    }
    return total;
}

- (NSNumber *)brazeSubtotalValueForCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSString *subtotalString = [self mappedCustomAttributeValueForConfigKey:mappingSubtotalValueKey
                                                       fromCustomAttributes:commerceEvent.customAttributes];
    if (!subtotalString.length) {
        return nil;
    }
    return @(subtotalString.doubleValue);
}

- (NSArray<NSDictionary *> *)brazeProductDictionariesFromProducts:(NSArray<MPProduct *> *)products {
    NSMutableArray<NSDictionary *> *productDictionaries = [[NSMutableArray alloc] initWithCapacity:products.count];
    for (MPProduct *product in products) {
        NSString *productId = product.brazeFilteredSku;
        if (!productId) {
            continue;
        }
        NSMutableDictionary *productDictionary = [@{
            @"product_id": productId,
            @"product_name": product.brazeFilteredName ? : @"",
            @"variant_id": [self brazeVariantIdForProduct:product] ? : @"",
            @"quantity": @(MAX([product.brazeFilteredQuantity integerValue], 1)),
            @"price": @([product.brazeFilteredPrice doubleValue])
        } mutableCopy];
        NSString *imageURL = [self brazeProductImageURLForProduct:product];
        if (imageURL.length) {
            productDictionary[@"image_url"] = imageURL;
        }
        NSString *productURL = [self brazeProductURLForProduct:product];
        if (productURL.length) {
            productDictionary[@"product_url"] = productURL;
        }
        NSDictionary *metadata = [self brazeProductMetadataFromProduct:product];
        if (metadata.count > 0) {
            productDictionary[@"metadata"] = metadata;
        }
        [productDictionaries addObject:productDictionary];
    }
    return productDictionaries;
}

- (MPKitExecStatus *)routeRecommendedCommerceEvent:(MPCommerceEvent *)commerceEvent {
    NSArray<MPProduct *> *products = commerceEvent.products;
    if (products.count == 0) {
        return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeCannotExecute];
    }

    // Products whose identifier the customer filtered have no line item, so an
    // event left with none of them has nothing for Braze to record. This reports
    // success with nothing forwarded rather than MPKitReturnCodeCannotExecute,
    // which the caller treats as "try the legacy path" and would send the event
    // through logCustomEvent: instead.
    NSArray<BRZEcommerceLineItem *> *lineItems = [self brazeLineItemsFromProducts:products];
    if (lineItems.count == 0) {
        return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess forwardCount:0];
    }

    MPKitExecStatus *execStatus = [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeSuccess forwardCount:0];
    NSString *currency = [self brazeCurrencyForCommerceEvent:commerceEvent];
    NSString *source = [self brazeSource];
    MPTransactionAttributes *transactionAttributes = commerceEvent.transactionAttributes;
    NSDictionary *eventMetadata = [self brazeEventMetadataFromCommerceEvent:commerceEvent];
    NSNumber *subtotalValue = [self brazeSubtotalValueForCommerceEvent:commerceEvent];

    switch (commerceEvent.action) {
        case MPCommerceEventActionAddToCart:
        case MPCommerceEventActionRemoveFromCart: {
            BRZEcommerceCartUpdatedEvent *payload = [[BRZEcommerceCartUpdatedEvent alloc] init];
            payload.cartId = [self brazeCartIdForCommerceEvent:commerceEvent];
            payload.action = commerceEvent.action == MPCommerceEventActionAddToCart ? @"add" : @"remove";
            payload.currency = currency;
            payload.source = source;
            payload.products = lineItems;
            payload.totalValue = @([self brazeTotalValueForLineItems:lineItems transactionAttributes:transactionAttributes]);
            if (subtotalValue != nil) {
                payload.subtotalValue = subtotalValue;
            }
            if (transactionAttributes.tax != nil) {
                payload.tax = transactionAttributes.tax;
            }
            if (transactionAttributes.shipping != nil) {
                payload.shipping = transactionAttributes.shipping;
            }
            payload.metadata = eventMetadata;
            [brazeInstanceLocal logEcommerceCartUpdated:payload];
            [execStatus incrementForwardCount];
            break;
        }
        case MPCommerceEventActionCheckout: {
            BRZEcommerceCheckoutStartedEvent *payload = [[BRZEcommerceCheckoutStartedEvent alloc] init];
            payload.checkoutId = [self brazeCheckoutIdForCommerceEvent:commerceEvent];
            payload.cartId = [self brazeCartIdForCommerceEvent:commerceEvent];
            payload.currency = currency;
            payload.source = source;
            payload.products = lineItems;
            payload.totalValue = [self brazeTotalValueForLineItems:lineItems transactionAttributes:transactionAttributes];
            if (subtotalValue != nil) {
                payload.subtotalValue = subtotalValue;
            }
            if (transactionAttributes.tax != nil) {
                payload.tax = transactionAttributes.tax;
            }
            if (transactionAttributes.shipping != nil) {
                payload.shipping = transactionAttributes.shipping;
            }
            payload.metadata = eventMetadata;
            [brazeInstanceLocal logEcommerceCheckoutStarted:payload];
            [execStatus incrementForwardCount];
            break;
        }
        case MPCommerceEventActionViewDetail: {
            for (MPProduct *product in products) {
                NSString *productId = product.brazeFilteredSku;
                if (!productId) {
                    continue;
                }
                BRZEcommerceProductViewedEvent *payload = [[BRZEcommerceProductViewedEvent alloc] init];
                payload.productId = productId;
                payload.productName = product.brazeFilteredName ? : @"";
                payload.variantId = [self brazeVariantIdForProduct:product] ? : @"";
                payload.imageUrl = [self brazeProductImageURLForProduct:product];
                payload.productUrl = [self brazeProductURLForProduct:product];
                payload.price = [product.brazeFilteredPrice doubleValue];
                payload.currency = currency;
                payload.source = source;
                NSMutableDictionary *metadata = [[self brazeProductMetadataFromProduct:product] mutableCopy] ?: [NSMutableDictionary dictionary];
                if (eventMetadata.count > 0) {
                    [metadata addEntriesFromDictionary:eventMetadata];
                }
                payload.metadata = metadata.count > 0 ? metadata : nil;

                [brazeInstanceLocal logEcommerceProductViewed:payload];
                [execStatus incrementForwardCount];
            }
            break;
        }
        case MPCommerceEventActionPurchase: {
            BRZEcommerceOrderPlacedEvent *payload = [[BRZEcommerceOrderPlacedEvent alloc] init];
            payload.orderId = [self brazeOrderIdForCommerceEvent:commerceEvent];
            payload.cartId = [self brazeCartIdForCommerceEvent:commerceEvent];
            payload.currency = currency;
            payload.source = source;
            payload.products = lineItems;
            payload.totalValue = [self brazeTotalValueForLineItems:lineItems transactionAttributes:transactionAttributes];
            if (subtotalValue != nil) {
                payload.subtotalValue = subtotalValue;
            }
            if (transactionAttributes.tax != nil) {
                payload.tax = transactionAttributes.tax;
            }
            if (transactionAttributes.shipping != nil) {
                payload.shipping = transactionAttributes.shipping;
            }
            NSString *totalDiscountsString = [self stringRepresentation:commerceEvent.customAttributes[@"total_discounts"]];
            if (totalDiscountsString.length) {
                payload.totalDiscounts = @(totalDiscountsString.doubleValue);
            }
            payload.metadata = eventMetadata;
            [brazeInstanceLocal logEcommerceOrderPlaced:payload];
            [execStatus incrementForwardCount];
            break;
        }
        case MPCommerceEventActionRefund: {
            NSMutableDictionary *properties = [@{
                @"order_id": [self brazeOrderIdForCommerceEvent:commerceEvent],
                @"total_value": @([self brazeTotalValueForLineItems:lineItems transactionAttributes:transactionAttributes]),
                @"currency": currency,
                @"source": source,
                @"products": [self brazeProductDictionariesFromProducts:products]
            } mutableCopy];
            if (subtotalValue != nil) {
                properties[@"subtotal_value"] = subtotalValue;
            }
            NSString *totalDiscountsString = [self stringRepresentation:commerceEvent.customAttributes[@"total_discounts"]];
            if (totalDiscountsString.length) {
                properties[@"total_discounts"] = @(totalDiscountsString.doubleValue);
            }
            if (eventMetadata.count > 0) {
                properties[@"metadata"] = eventMetadata;
            }
            [brazeInstanceLocal logCustomEvent:kMPBrazeEcommerceOrderRefundedEventName properties:properties];
            [execStatus incrementForwardCount];
            break;
        }
        default:
            return [[MPKitExecStatus alloc] initWithSDKCode:@(MPKitInstanceAppboy) returnCode:MPKitReturnCodeCannotExecute];
    }

    return execStatus;
}

@end
