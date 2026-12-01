#import "MPCommerceEvent.h"
#import "MPCommerceEvent+Dictionary.h"
#import "MPProduct.h"
#import "MPProduct+Dictionary.h"
#import "MPPromotion.h"
#import "MPPromotion+Dictionary.h"
#import "MPTransactionAttributes.h"
#import "MPTransactionAttributes+Dictionary.h"
#import "MPIConstants.h"
#import "MPEnums.h"
#import "MPEvent.h"
#import "MPCommerceEventInstruction.h"
#import "NSDictionary+MPCaseInsensitive.h"
#import "mParticle.h"
#import "MPILogger.h"

// Internal keys
NSString *const kMPCECheckoutOptions = @"co";
NSString *const kMPCECurrency = @"cu";
NSString *const kMPCEProducts = @"pl";
NSString *const kMPCEProductListName = @"pal";
NSString *const kMPCEProductListSource = @"pls";
NSString *const kMPCEAction = @"an";
NSString *const kMPCECheckoutStep = @"cs";
NSString *const kMPCEScreenName = @"sn";
NSString *const kMPCENonInteractive = @"ni";
NSString *const kMPCEPromotions = @"pm";
NSString *const kMPCEImpressions = @"pi";
NSString *const kMPCEImpressionList = @"pil";
NSString *const kMPCEProductAction = @"pd";
NSString *const kMPCEInstructionsKey = @"instructions";
NSString *const kMPExpCECheckoutOptions = @"Checkout Options";
NSString *const kMPExpCECurrency = @"Currency Code";
NSString *const kMPExpCEProductListName = @"Product Action List";
NSString *const kMPExpCEProductListSource = @"Product List Source";
NSString *const kMPExpCECheckoutStep = @"Checkout Step";
NSString *const kMPExpCEProductImpressionList = @"Product Impression List";
NSString *const kMPExpCEProductCount = @"Product Count";

const NSUInteger kMPNumberOfCommerceEventActions = 10;

static NSArray *actionNames;

@interface MPFilteredProductSet : NSSet<MPProduct *> {
    NSArray<MPProduct *> *_products;
}
- (instancetype)initWithProducts:(NSArray<MPProduct *> *)products;
@end

// A standard mutable set would merge impressions that became equal after filtering.
@interface MPMutableFilteredProductSet : NSMutableSet<MPProduct *> {
    NSMutableArray<MPProduct *> *_products;
}
- (instancetype)initWithProducts:(NSArray<MPProduct *> *)products;
@end

@implementation MPFilteredProductSet

- (instancetype)init {
    return [self initWithProducts:@[]];
}

- (instancetype)initWithObjects:(const id _Nonnull [_Nullable])objects count:(NSUInteger)cnt {
    NSArray<MPProduct *> *products = (objects && cnt > 0) ? [[NSArray alloc] initWithObjects:objects count:cnt] : @[];
    return [self initWithProducts:products];
}

- (instancetype)initWithProducts:(NSArray<MPProduct *> *)products {
    self = [super init];
    if (self) {
        _products = [products copy] ?: @[];
    }
    return self;
}

- (NSUInteger)count {
    return _products.count;
}

- (id)member:(id)object {
    for (MPProduct *product in _products) {
        if (product == object || [product isEqual:object]) {
            return product;
        }
    }
    return nil;
}

- (NSEnumerator<MPProduct *> *)objectEnumerator {
    return [_products objectEnumerator];
}

- (NSArray<MPProduct *> *)allObjects {
    return [_products copy];
}

- (NSSet<MPProduct *> *)setByAddingObject:(MPProduct *)product {
    if ([self member:product]) {
        return self;
    }

    // Do not rebuild the existing entries as a regular set: filtered products can compare equal.
    return [[MPFilteredProductSet alloc] initWithProducts:[_products arrayByAddingObject:product]];
}

- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained _Nullable [_Nonnull])buffer count:(NSUInteger)len {
    return [_products countByEnumeratingWithState:state objects:buffer count:len];
}

- (id)copyWithZone:(NSZone *)zone {
    return self;
}

- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[MPMutableFilteredProductSet allocWithZone:zone] initWithProducts:_products];
}

@end

@implementation MPMutableFilteredProductSet

- (instancetype)initWithCapacity:(NSUInteger)capacity {
    self = [super init];
    if (self) {
        _products = [[NSMutableArray alloc] initWithCapacity:capacity];
    }
    return self;
}

- (instancetype)initWithProducts:(NSArray<MPProduct *> *)products {
    self = [self initWithCapacity:products.count];
    if (self) {
        [_products addObjectsFromArray:products];
    }
    return self;
}

- (NSUInteger)count {
    return _products.count;
}

- (id)member:(id)object {
    NSUInteger index = [_products indexOfObject:object];
    return index == NSNotFound ? nil : _products[index];
}

- (NSEnumerator<MPProduct *> *)objectEnumerator {
    return [_products objectEnumerator];
}

- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained _Nullable [_Nonnull])buffer count:(NSUInteger)len {
    return [_products countByEnumeratingWithState:state objects:buffer count:len];
}

- (void)addObject:(MPProduct *)product {
    if (![self member:product]) {
        [_products addObject:product];
    }
}

- (void)removeObject:(MPProduct *)product {
    // Prefer the exact occurrence when more than one filtered entry compares equal.
    NSUInteger index = [_products indexOfObjectIdenticalTo:product];
    if (index == NSNotFound) {
        index = [_products indexOfObject:product];
    }
    if (index != NSNotFound) {
        [_products removeObjectAtIndex:index];
    }
}

- (id)copyWithZone:(NSZone *)zone {
    return [[MPFilteredProductSet allocWithZone:zone] initWithProducts:_products];
}

- (id)mutableCopyWithZone:(NSZone *)zone {
    return [[MPMutableFilteredProductSet allocWithZone:zone] initWithProducts:_products];
}

@end

@interface MPCommerceEvent() {
    MPCommerceEventKind commerceEventKind;
    BOOL _currencyWithheld;
}

@property (nonatomic, strong) NSMutableDictionary *productActionAttributes;
@property (nonatomic, strong) NSMutableDictionary *beautifiedAttributes;
@property (nonatomic, strong) NSMutableArray<MPProduct *> *latestAddedProducts;
@property (nonatomic, strong) NSMutableArray<MPProduct *> *latestRemovedProducts;
@property (nonatomic, strong) NSMutableDictionary<NSString *, __kindof NSSet<MPProduct *> *> *productImpressions;
@property (nonatomic, strong) NSMutableArray<MPProduct *> *productsList;
@end

@implementation MPCommerceEvent

@synthesize transactionAttributes = _transactionAttributes;
@synthesize beautifiedAttributes = _beautifiedAttributes;
@synthesize currency = _currency;
@synthesize screenName = _screenName;
@synthesize nonInteractive = _nonInteractive;
@synthesize messageType = _messageType;

+ (void)initialize {
    if (self == [MPCommerceEvent class]) {
        actionNames = @[@"add_to_cart", @"remove_from_cart", @"add_to_wishlist", @"remove_from_wishlist", @"checkout", @"checkout_option", @"click", @"view_detail", @"purchase", @"refund"];
    }
}

- (id)init {
    self = [super initWithEventType:MPEventTypeOther];
    if (!self) {
        return nil;
    }
    
    commerceEventKind = MPCommerceEventKindUnknown;
    _messageType = MPMessageTypeCommerceEvent;
    
    return self;
}

- (instancetype)initWithAction:(MPCommerceEventAction)action {
    return [self initWithAction:action product:nil];
}

- (instancetype)initWithAction:(MPCommerceEventAction)action product:(MPProduct *)product {
    self = [super init];
    if (!self) {
        return nil;
    }
    commerceEventKind = MPCommerceEventKindProduct;
    _messageType = MPMessageTypeCommerceEvent;

    self.action = action;
    [self setEventType];

    if (product) {
        [self addProduct:product];
    }
    
    return self;
}

- (instancetype)initWithImpressionName:(NSString *)listName product:(MPProduct *)product {
    self = [super init];
    if (!self) {
        return nil;
    }
    
    commerceEventKind = MPCommerceEventKindImpression;
    [self setEventType];

    if (listName && product) {
        [self addImpression:product listName:listName];
    }
    
    return self;
}

- (instancetype)initWithPromotionContainer:(MPPromotionContainer *)promotionContainer {
    self = [super init];
    if (!self) {
        return nil;
    }
    
    commerceEventKind = MPCommerceEventKindPromotion;
    self.messageType = MPMessageTypeCommerceEvent;

    if (!MPIsNull(promotionContainer)) {
        _promotionContainer = promotionContainer;
        [self setEventType];
    }
    
    return self;
}

- (NSString *)description {
    __block NSMutableString *description = [[NSMutableString alloc] initWithFormat:@"%@ {\n", [[self class] description]];
    
    if (_productActionAttributes.count > 0) {
        [description appendString:@" Action Attributes:{\n"];
        
        [_productActionAttributes enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
            [description appendFormat:@"    %@:%@\n", key, obj];
        }];
        
        [description appendString:@"  }\n"];
    }
    
    if (self.customAttributes.count > 0) {
        [description appendString:@"  User Defined Attributes:{\n"];
        
        [self.customAttributes enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
            [description appendFormat:@"    %@:%@\n", key, obj];
        }];
        
        [description appendString:@"  }\n"];
    }
    
    if (self.transactionAttributes) {
        [description appendFormat:@"%@", self.transactionAttributes];
    }
    
    if (_productImpressions.count > 0) {
        [description appendString:@"  Impressions:{\n"];
        
        [_productImpressions enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSMutableSet *products, BOOL *stop) {
            for (MPProduct *product in products) {
                [description appendFormat:@"    %@:%@\n", key, [product dictionaryRepresentation]];
            }
        }];
        
        [description appendString:@"  }\n"];
    }
    
    if (_promotionContainer) {
        [description appendFormat:@"%@", _promotionContainer];
    }
    
    [description appendString:@"}\n"];
    
    return (NSString *)description;
}

#pragma mark Private accessors
- (NSMutableDictionary *)productActionAttributes {
    if (_productActionAttributes) {
        return _productActionAttributes;
    }
    
    _productActionAttributes = [[NSMutableDictionary alloc] initWithCapacity:3];
    return _productActionAttributes;
}

- (NSMutableDictionary *)beautifiedAttributes {
    if (_beautifiedAttributes) {
        return _beautifiedAttributes;
    }
    
    NSMutableDictionary *beautifiedAttributes = [NSMutableDictionary dictionary];
    NSDictionary *attributeNameMapping = @{
                                           kMPCECheckoutOptions: kMPExpCECheckoutOptions,
                                           kMPCEProductListName: kMPExpCEProductListName,
                                           kMPCEProductListSource: kMPExpCEProductListSource
                                           };
    
    [attributeNameMapping enumerateKeysAndObjectsUsingBlock:^(id  _Nonnull shortKey, id  _Nonnull longKey, BOOL * _Nonnull stop) {
        id value = self.productActionAttributes[shortKey];
        if (value) {
            beautifiedAttributes[longKey] = value;
        }
    }];
    
    if (_currency) {
        beautifiedAttributes[kMPExpCECurrency] = _currency;
    }
    
    NSDictionary *transactionDictionary = [self.transactionAttributes beautifiedDictionaryRepresentation];
    [beautifiedAttributes addEntriesFromDictionary:transactionDictionary];
    
    return beautifiedAttributes;
}

- (NSMutableArray<MPProduct *> *)latestAddedProducts {
    if (_latestAddedProducts) {
        return _latestAddedProducts;
    }
    
    _latestAddedProducts = [[NSMutableArray alloc] initWithCapacity:1];
    return _latestAddedProducts;
}

- (NSMutableArray<MPProduct *> *)latestRemovedProducts {
    if (_latestRemovedProducts) {
        return _latestRemovedProducts;
    }
    
    _latestRemovedProducts = [[NSMutableArray alloc] initWithCapacity:1];
    return _latestRemovedProducts;
}

- (NSMutableDictionary *)productImpressions {
    if (_productImpressions) {
        return _productImpressions;
    }
    
    _productImpressions = [[NSMutableDictionary alloc] initWithCapacity:1];
    return _productImpressions;
}

- (NSMutableArray *)productsList {
    if (_productsList) {
        return _productsList;
    }
    
    _productsList = [[NSMutableArray alloc] initWithCapacity:1];
    return _productsList;
}

#pragma mark Private methods
- (void)setEventType {
    MPEventType productActionEventType[] = {MPEventTypeAddToCart, MPEventTypeRemoveFromCart, MPEventTypeAddToWishlist, MPEventTypeRemoveFromWishlist, MPEventTypeCheckout, MPEventTypeCheckoutOption, MPEventTypeClick, MPEventTypeViewDetail, MPEventTypePurchase, MPEventTypeRefund};
    MPEventType promotionActionEventType[] = {MPEventTypePromotionClick, MPEventTypePromotionView};
    
    switch (commerceEventKind) {
        case MPCommerceEventKindProduct:
            self.type = productActionEventType[(NSUInteger)self.action];
            // Ensure we have a transactionAttributes object, as it is required for the product event type
            if (!_transactionAttributes) {
                _transactionAttributes = [[MPTransactionAttributes alloc] init];
            }
            break;
            
        case MPCommerceEventKindPromotion:
            self.type = _promotionContainer ? promotionActionEventType[(NSUInteger)self.promotionContainer.action]: MPEventTypeOther;
            break;
            
        case MPCommerceEventKindImpression:
            self.type = MPEventTypeImpression;
            break;

        default:
            self.type = MPEventTypeOther;
            break;
    }
}

#pragma mark NSObject
- (BOOL)isEqual:(MPCommerceEvent *)object {
    BOOL isEqual = [super isEqual:object] &&
    [_productActionAttributes isEqualToDictionary:object.productActionAttributes] &&
    [_beautifiedAttributes isEqualToDictionary:object.beautifiedAttributes] &&
    [_productsList isEqualToArray:object.productsList] &&
    [_productImpressions isEqualToDictionary:object.productImpressions] &&
    [self.promotionContainer isEqual:object.promotionContainer] &&
    [self.transactionAttributes isEqual:object.transactionAttributes] &&
    commerceEventKind == object->commerceEventKind &&
    [_currency isEqualToString:object.currency];
    
    return isEqual;
}

- (NSUInteger)hash {
    return [self.productActionAttributes hash] ^ [self.beautifiedAttributes hash] ^ [self.productsList hash] ^ [self.productImpressions hash] ^ [self.promotionContainer hash] ^ [self.transactionAttributes hash] ^ commerceEventKind ^ [self.currency hash];
}

#pragma mark NSCopying
- (id)copyWithZone:(NSZone *)zone {
    MPCommerceEvent *copyObject = [super copyWithZone:zone];

    if (copyObject) {
        copyObject->_productActionAttributes = _productActionAttributes ? [[NSMutableDictionary alloc] initWithDictionary:[_productActionAttributes copy]] : nil;
        copyObject->_beautifiedAttributes = _beautifiedAttributes ? [[NSMutableDictionary alloc] initWithDictionary:[_beautifiedAttributes copy]] : nil;
        copyObject->_productsList = _productsList ? [[NSMutableArray alloc] initWithArray:[_productsList copy]] : nil;
        copyObject->_productImpressions = _productImpressions ? [[NSMutableDictionary alloc] initWithDictionary:[_productImpressions copy]] : nil;
        copyObject.promotionContainer = [_promotionContainer copy];
        copyObject.transactionAttributes = [_transactionAttributes copy];
        copyObject->commerceEventKind = commerceEventKind;
        copyObject->_currency = [_currency copy];
        copyObject->_currencyWithheld = _currencyWithheld;
    }
    
    return copyObject;
}

#pragma mark NSSecureCoding
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:self.type forKey:@"type"];
    [coder encodeInteger:commerceEventKind forKey:@"commerceEventKind"];
    
    if (_productActionAttributes) {
        [coder encodeObject:_productActionAttributes forKey:@"productActionAttributes"];
    }
    
    if (_beautifiedAttributes) {
        [coder encodeObject:_beautifiedAttributes forKey:@"beautifiedAttributes"];
    }
    
    if (_productsList) {
        [coder encodeObject:_productsList forKey:@"productsList"];
    }
    
    if (_productImpressions) {
        [coder encodeObject:_productImpressions forKey:@"productImpressions"];
    }
    
    if (_promotionContainer) {
        [coder encodeObject:_promotionContainer forKey:@"promotionContainer"];
    }
    
    if (_transactionAttributes) {
        [coder encodeObject:_transactionAttributes forKey:@"transactionAttributes"];
    }
    
    if (self.customAttributes) {
        [coder encodeObject:self.customAttributes forKey:@"attributes"];
    }
    
    if (self.timestamp) {
        [coder encodeObject:self.timestamp forKey:@"timestamp"];
    }
    
    if (_currency) {
        [coder encodeObject:_currency forKey:@"currency"];
    }
    if (_currencyWithheld) {
        [coder encodeBool:YES forKey:@"currencyWithheld"];
    }
    
    if (_screenName) {
        [coder encodeObject:_screenName forKey:@"screenName"];
    }
    
    if (_nonInteractive) {
        [coder encodeBool:_nonInteractive forKey:@"nonInteractive"];
    }
}

- (id)initWithCoder:(NSCoder *)coder {
    self = [self init];
    if (!self) {
        return nil;
    }
    
    NSDictionary *dictionary = [coder decodeObjectOfClass:[NSDictionary class] forKey:@"productActionAttributes"];
    if (dictionary.count > 0) {
        self->_productActionAttributes = [[NSMutableDictionary alloc] initWithDictionary:dictionary];
    }
    
    dictionary = [coder decodeObjectOfClass:[NSDictionary class] forKey:@"beautifiedAttributes"];
    if (dictionary) {
        self->_beautifiedAttributes = [[NSMutableDictionary alloc] initWithDictionary:dictionary];
    }
    
    dictionary = [coder decodeObjectOfClass:[NSDictionary class] forKey:@"productImpressions"];
    if (dictionary.count > 0) {
        self->_productImpressions = [[NSMutableDictionary alloc] initWithDictionary:dictionary];
    }
    
    @try {
        dictionary = [coder decodeObjectOfClass:[NSDictionary class] forKey:@"attributes"];
    }
    
    @catch ( NSException *e) {
        dictionary = nil;
        MPILogError(@"Exception decoding MPCommerceEvent User Defined Attributes: %@", [e reason]);
    }
    
    @finally {
        if (dictionary.count > 0) {
            self.customAttributes = [[NSMutableDictionary alloc] initWithDictionary:dictionary];
        }
    }
    
    NSArray *array = [coder decodeObjectOfClass:[NSArray class] forKey:@"productsList"];
    if (array.count > 0) {
        self->_productsList = [[NSMutableArray alloc] initWithArray:array];
    }
    
    self.timestamp = [coder decodeObjectOfClass:[NSDate class] forKey:@"timestamp"];
    self->_currency = [coder decodeObjectOfClass:[NSString class] forKey:@"currency"];
    self->_currencyWithheld = [coder decodeBoolForKey:@"currencyWithheld"];
    self->_screenName = [coder decodeObjectOfClass:[NSString class] forKey:@"screenName"];
    self->_nonInteractive = [coder decodeBoolForKey:@"nonInteractive"];
    
    self.promotionContainer = [coder decodeObjectOfClass:[MPPromotionContainer class] forKey:@"promotionContainer"];
    self.transactionAttributes = [coder decodeObjectOfClass:[MPTransactionAttributes class] forKey:@"transactionAttributes"];
    self.type = (MPEventType)[coder decodeIntegerForKey:@"type"];
    commerceEventKind = (MPCommerceEventKind)[coder decodeIntegerForKey:@"commerceEventKind"];
    
    return self;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

#pragma mark MPCommerceEvent+Dictionary
- (NSString *)actionNameForAction:(MPCommerceEventAction)action {
    if (action >= kMPNumberOfCommerceEventActions) {
        return nil;
    }
    
    return actionNames[(NSUInteger)action];
}

- (MPCommerceEventAction)actionWithName:(NSString *)actionName {
    return (MPCommerceEventAction)[actionNames indexOfObject:actionName];
}

- (void)addProducts:(nonnull NSArray<MPProduct *> *)products {
    for (MPProduct *product in products) {
        [self addProduct:product];
    }
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] initWithCapacity:2];
    
    if (self.customAttributes.count > 0) {
        dictionary[kMPAttributesKey] = [self.customAttributes transformValuesToString];
    }
    
    if (_currency) {
        dictionary[kMPCECurrency] = _currency;
    }

    if (_screenName) {
        dictionary[kMPCEScreenName] = _screenName;
    }
    
    if (_nonInteractive) {
        dictionary[kMPCENonInteractive] = @(_nonInteractive);
    }
    
    if (self.customFlags) {
        dictionary[kMPEventCustomFlags] = self.customFlags;
    }

    
    // Product/Promotion
    switch (commerceEventKind) {
        case MPCommerceEventKindProduct: {
            // Product Action
            NSMutableDictionary *productAction = [[NSMutableDictionary alloc] initWithCapacity:12];
            
            if (_productActionAttributes.count > 0) {
                [productAction addEntriesFromDictionary:[_productActionAttributes transformValuesToString]];
            }

            // Products
            __block double calculatedRevenue = 0;
            if (_productsList.count > 0) {
                __block NSMutableArray *products = [[NSMutableArray alloc] initWithCapacity:_productsList.count];
                
                [_productsList enumerateObjectsUsingBlock:^(MPProduct *product, NSUInteger idx, BOOL *stop) {
                    NSDictionary *productDictionary = [product commerceDictionaryRepresentation];
                    
                    if (productDictionary) {
                        [products addObject:productDictionary];
                        calculatedRevenue += [product.quantity doubleValue] * [product.price doubleValue];
                    }
                }];
                
                if (products.count > 0) {
                    productAction[kMPCEProducts] = products;
                }
            }
            
            if (productAction.count > 0) {
                dictionary[kMPCEProductAction] = productAction;
            }

            // Transaction attributes
            if (_transactionAttributes.revenue == nil) {
                calculatedRevenue += [_transactionAttributes.shipping doubleValue] + [_transactionAttributes.tax doubleValue];
                _transactionAttributes.revenue = @(calculatedRevenue);
            }
            
            NSDictionary *transactionAttributes = [_transactionAttributes dictionaryRepresentation];
            if (transactionAttributes) {
                [productAction addEntriesFromDictionary:transactionAttributes];
            }
        }
            break;
            
        case MPCommerceEventKindPromotion: {
            if (_promotionContainer) {
                NSDictionary *promotionDictionary = [_promotionContainer dictionaryRepresentation];
                
                if (promotionDictionary) {
                    dictionary[kMPCEPromotions] = promotionDictionary;
                }
            }
        }
            break;
            
        case MPCommerceEventKindImpression: {
            if (_productImpressions.count > 0) {
                __block NSMutableArray *impressions = [[NSMutableArray alloc] initWithCapacity:_productImpressions.count];
                
                [_productImpressions enumerateKeysAndObjectsUsingBlock:^(NSString *listName, NSMutableSet *listedProducts, BOOL *stop) {
                    if (listedProducts.count > 0) {
                        NSMutableArray *productRepresentations = [[NSMutableArray alloc] initWithCapacity:listedProducts.count];
                        for (MPProduct *product in listedProducts) {
                            NSDictionary *productDictionary = [product commerceDictionaryRepresentation];
                            
                            if (productDictionary) {
                                [productRepresentations addObject:productDictionary];
                            }
                        }
                        
                        NSDictionary *impressionDictionary = @{kMPCEImpressionList:listName,
                                                               kMPCEProducts:productRepresentations};
                        
                        [impressions addObject:impressionDictionary];
                    }
                }];
                
                if (impressions.count > 0) {
                    dictionary[kMPCEImpressions] = impressions;
                }
            }
        }
            break;
            
        case MPCommerceEventKindUnknown:
            return nil;
            break;
    }
    
    return dictionary.count > 0 ? (NSDictionary *)dictionary : nil;
}

- (NSArray<MPCommerceEventInstruction *> *)expandedInstructions {
    NSMutableArray<MPCommerceEventInstruction *> *expansionInstructions = [NSMutableArray array];
    NSString *eventName;
    __block MPEvent *event;
    __block NSMutableDictionary *eventInfo;
    __block MPProduct *product;
    __block NSDictionary *productDictionary;
    __block MPCommerceEventInstruction *commerceEventInstruction;
    
    switch (commerceEventKind) {
        case MPCommerceEventKindProduct: {
            MPCommerceEventAction action = self.action;
            BOOL purchaseOrRefund = action == MPCommerceEventActionPurchase || action == MPCommerceEventActionRefund;
            MPCommerceInstruction instruction = purchaseOrRefund ? MPCommerceInstructionTransaction : MPCommerceInstructionEvent;
            NSString *actionName = [self actionNameForAction:action];
            NSUInteger productCount = _productsList.count;
            
            // Expanding n products
            if (productCount > 0) {
                eventName = [NSString stringWithFormat:@"eCommerce - %@ - Item", actionName];
                
                for (product in _productsList) {
                    event = [[MPEvent alloc] initWithName:eventName type:MPEventTypeTransaction];
                    event.shouldUploadEvent = self.shouldUploadEvent;
                    eventInfo = [[NSMutableDictionary alloc] initWithCapacity:4];

                    productDictionary = [product beautifiedDictionaryRepresentation];
                    if (productDictionary) {
                        [eventInfo addEntriesFromDictionary:productDictionary];
                    }

                    if (purchaseOrRefund && self.transactionAttributes.transactionId) {
                        eventInfo[kMPExpTATransactionId] = self.transactionAttributes.transactionId;
                    }

                    if (self.customAttributes.count > 0) {
                        [eventInfo addEntriesFromDictionary:self.customAttributes];
                    }

                    if (eventInfo.count > 0) {
                        event.customAttributes = eventInfo;
                    }

                    commerceEventInstruction = [[MPCommerceEventInstruction alloc] initWithInstruction:instruction event:event product:product];
                    [expansionInstructions addObject:commerceEventInstruction];
                }
            }

            // Expanding the transaction summary (+1)
            if (purchaseOrRefund) {
                eventName = [NSString stringWithFormat:@"eCommerce - %@ - Total", actionName];
                event = [[MPEvent alloc] initWithName:eventName type:MPEventTypeTransaction];
                event.shouldUploadEvent = self.shouldUploadEvent;
                
                eventInfo = [[NSMutableDictionary alloc] initWithCapacity:4];
                if (!self->_currencyWithheld) {
                    eventInfo[kMPExpCECurrency] = self.currency ? : @"USD";
                }
                eventInfo[kMPExpCEProductCount] = @(productCount);
                
                NSDictionary *transactionDictionary = [_transactionAttributes beautifiedDictionaryRepresentation];
                if (transactionDictionary) {
                    [eventInfo addEntriesFromDictionary:transactionDictionary];
                }
                
                if (self.productListName) {
                    eventInfo[kMPExpCEProductListName] = self.productListName;
                }
                
                if (self.productListSource) {
                    eventInfo[kMPExpCEProductListSource] = self.productListSource;
                }
                
                if (self.checkoutOptions) {
                    eventInfo[kMPExpCECheckoutOptions] = self.checkoutOptions;
                }
                
                if (self.checkoutStep != NSNotFound) {
                    eventInfo[kMPExpCECheckoutStep] = [@(self.checkoutStep) stringValue];
                }
                
                if (self.customAttributes.count > 0) {
                    [eventInfo addEntriesFromDictionary:self.customAttributes];
                }

                if (eventInfo.count > 0) {
                    event.customAttributes = eventInfo;
                }

                commerceEventInstruction = [[MPCommerceEventInstruction alloc] initWithInstruction:MPCommerceInstructionEvent event:event];
                [expansionInstructions addObject:commerceEventInstruction];
            }
        }
            break;
            
        case MPCommerceEventKindPromotion: {
            eventName = [NSString stringWithFormat:@"eCommerce - %@ - Item", [self.promotionContainer actionNameForAction:self.promotionContainer.action]];
            event = [[MPEvent alloc] initWithName:eventName type:MPEventTypeTransaction];
            event.shouldUploadEvent = self.shouldUploadEvent;
            eventInfo = [[NSMutableDictionary alloc] initWithCapacity:4];

            NSDictionary *promotionDictionary = [self.promotionContainer beautifiedDictionaryRepresentation];
            if (promotionDictionary) {
                [eventInfo addEntriesFromDictionary:promotionDictionary];
            }

            if (self.customAttributes.count > 0) {
                [eventInfo addEntriesFromDictionary:self.customAttributes];
            }

            if (eventInfo.count > 0) {
                event.customAttributes = eventInfo;
            }

            commerceEventInstruction = [[MPCommerceEventInstruction alloc] initWithInstruction:MPCommerceInstructionEvent event:event];
            [expansionInstructions addObject:commerceEventInstruction];
        }
            break;
            
        case MPCommerceEventKindImpression: {
            if (_productImpressions.count > 0) {
                eventName = @"eCommerce - Impression - Item";
                
                [_productImpressions enumerateKeysAndObjectsUsingBlock:^(NSString *listName, NSMutableSet *listedProducts, BOOL *stop) {
                    if (listedProducts.count > 0) {
                        for (product in listedProducts) {
                            event = [[MPEvent alloc] initWithName:eventName type:MPEventTypeTransaction];
                            event.shouldUploadEvent = self.shouldUploadEvent;
                            eventInfo = [[NSMutableDictionary alloc] initWithCapacity:4];
                            eventInfo[kMPExpCEProductImpressionList] = listName;

                            productDictionary = [product beautifiedDictionaryRepresentation];
                            if (productDictionary) {
                                [eventInfo addEntriesFromDictionary:productDictionary];
                            }
                            
                            if (self.customAttributes.count > 0) {
                                [eventInfo addEntriesFromDictionary:self.customAttributes];
                            }

                            if (eventInfo.count > 0) {
                                event.customAttributes = eventInfo;
                            }

                            commerceEventInstruction = [[MPCommerceEventInstruction alloc] initWithInstruction:MPCommerceInstructionEvent event:event];
                            [expansionInstructions addObject:commerceEventInstruction];
                        }
                    }
                }];
            }
        }
            break;
            
        case MPCommerceEventKindUnknown:
            return nil;
            break;
    }
    
    return [expansionInstructions copy];
}

- (NSArray<MPProduct *> *const)addedProducts {
    return commerceEventKind == MPCommerceEventKindProduct ? (NSArray *)_latestAddedProducts : nil;
}

- (MPCommerceEventKind)kind {
    return commerceEventKind;
}

- (void)removeProducts:(NSArray<MPProduct *> *)products {
    for (MPProduct *product in products) {
        [self removeProduct:product];
    }
}

- (NSArray<MPProduct *> *const)removedProducts {
    return commerceEventKind == MPCommerceEventKindProduct ? (NSArray *)_latestRemovedProducts : nil;
}

- (void)resetLatestProducts {
    _latestAddedProducts = nil;
    _latestRemovedProducts = nil;
}

- (void)setImpressions:(NSDictionary *)impressions {
    self.productImpressions = impressions ? [[NSMutableDictionary alloc] initWithDictionary:impressions] : nil;
}

- (void)setProducts:(NSArray<MPProduct *> *)products {
    self.productsList = products ? [[NSMutableArray alloc] initWithArray:products] : nil;
}

- (NSMutableDictionary<NSString *, __kindof NSSet<MPProduct *> *> *)copyImpressionsMatchingHashedProperties:(NSDictionary *)hashedMap {
    __block NSMutableDictionary<NSString *, __kindof NSSet<MPProduct *> *> *copyProductImpressions = [[NSMutableDictionary alloc] init];
    
    [_productImpressions enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSMutableSet *listedProducts, BOOL *stop) {
        __block NSMutableArray<MPProduct *> *filteredProducts = [[NSMutableArray alloc] initWithCapacity:listedProducts.count];
        
        [listedProducts enumerateObjectsUsingBlock:^(MPProduct *product, BOOL *stop) {
            MPProduct *filteredProduct = [product copyMatchingHashedProperties:hashedMap];
            
            if (filteredProduct) {
                [filteredProducts addObject:filteredProduct];
            }
        }];
        
        // Preserve distinct source impression products even when withheld fields make their
        // filtered dictionaries equal.
        copyProductImpressions[key] = [[MPFilteredProductSet alloc] initWithProducts:filteredProducts];
    }];
    
    return copyProductImpressions;
}

- (NSString *)checkoutOptions {
    return self.productActionAttributes[kMPCECheckoutOptions];
}

- (void)setCheckoutOptions:(NSString *)checkoutOptions {
    if (checkoutOptions) {
        self.productActionAttributes[kMPCECheckoutOptions] = checkoutOptions;
    } else {
        [self.productActionAttributes removeObjectForKey:kMPCECheckoutOptions];
    }
}

- (NSString *)currency {
    return _currency;
}

- (void)setCurrency:(NSString *)currency {
    _currency = currency;
    if (currency != nil) {
        _currencyWithheld = NO;
    }
}

- (void)mp_setCurrencyWithheld:(BOOL)withheld {
    _currencyWithheld = withheld;
}

- (NSDictionary<NSString *, __kindof NSSet<MPProduct *> *> *)impressions {
    return _productImpressions.count > 0 ? (NSDictionary *)_productImpressions : nil;
}

- (NSArray<MPProduct *> *)products {
    return _productsList.count > 0 ? (NSArray *)_productsList : nil;
}

- (NSString *)productListName {
    return self.productActionAttributes[kMPCEProductListName];
}

- (void)setProductListName:(NSString *)productListName {
    if (productListName) {
        self.productActionAttributes[kMPCEProductListName] = productListName;
    } else {
        [self.productActionAttributes removeObjectForKey:kMPCEProductListName];
    }
}

- (NSString *)productListSource {
    return self.productActionAttributes[kMPCEProductListSource];
}

- (void)setProductListSource:(NSString *)productListSource {
    if (productListSource) {
        self.productActionAttributes[kMPCEProductListSource] = productListSource;
    } else {
        [self.productActionAttributes removeObjectForKey:kMPCEProductListSource];
    }
}

- (void)setPromotionContainer:(MPPromotionContainer *)promotionContainer {
    if (commerceEventKind == MPCommerceEventKindUnknown) {
        commerceEventKind = MPCommerceEventKindPromotion;
    }
    
    NSAssert(commerceEventKind == MPCommerceEventKindPromotion, @"Promotions and Products cannot be mixed in the same commerce event.");

    _promotionContainer = promotionContainer;
}

- (MPCommerceEventAction)action {
    return [self actionWithName:self.productActionAttributes[kMPCEAction]];
}

- (void)setAction:(MPCommerceEventAction)action {
    self.productActionAttributes[kMPCEAction] = [self actionNameForAction:action];
}

- (NSInteger)checkoutStep {
    NSInteger checkoutStep = self.productActionAttributes[kMPCECheckoutStep] ? [self.productActionAttributes[kMPCECheckoutStep] integerValue] : NSNotFound;
    return checkoutStep;
}

- (void)setCheckoutStep:(NSInteger)checkoutStep {
    NSNumber *checkoutStepNumber = @(checkoutStep);
    self.productActionAttributes[kMPCECheckoutStep] = checkoutStepNumber;
}

#pragma mark Public methods
- (void)addImpression:(MPProduct *)product listName:(NSString *)listName {
    NSAssert(!MPIsNull(listName), @"'listName' cannot be nil/null.");
    NSAssert(listName.length > 0, @"'listName' length cannot be 0.");
    NSAssert(product != nil, @"'product' cannot be nil.");
    NSAssert([product isKindOfClass:[MPProduct class]], @"'product' is not an instance of MPProduct.");
    
    if (commerceEventKind == MPCommerceEventKindUnknown) {
        commerceEventKind = MPCommerceEventKindImpression;
    }
    
    NSAssert(commerceEventKind == MPCommerceEventKindImpression, @"Impressions, Products and Promotions cannot be mixed in the same commerce event.");

    if (MPIsNull(listName) || listName.length == 0 || MPIsNull(product) || ![product isKindOfClass:[MPProduct class]]) {
        return;
    }

    NSSet<MPProduct *> *listedProducts = self.productImpressions[listName];
    if ([listedProducts isKindOfClass:[NSMutableSet class]]) {
        [(NSMutableSet<MPProduct *> *)listedProducts addObject:product];
    } else if (listedProducts) {
        self.productImpressions[listName] = [listedProducts setByAddingObject:product];
    } else {
        self.productImpressions[listName] = [NSMutableSet setWithObject:product];
    }
}

- (void)addProduct:(MPProduct *)product {
    NSAssert(!MPIsNull(product), @"'product' cannot be nil/null.");
    NSAssert([product isKindOfClass:[MPProduct class]], @"'product' is not an instance of MPProduct.");

    if (commerceEventKind == MPCommerceEventKindUnknown) {
        commerceEventKind = MPCommerceEventKindProduct;
    }
    
    NSAssert(commerceEventKind == MPCommerceEventKindProduct, @"Products, Impressions, and Promotions cannot be mixed in the same commerce event.");

    if (MPIsNull(product) || ![product isKindOfClass:[MPProduct class]]) {
        return;
    }

    [self.productsList addObject:product];
    [self.latestAddedProducts addObject:product];
}

- (void)removeProduct:(MPProduct *)product {
    NSAssert(!MPIsNull(product), @"'product' cannot be nil/null.");
    NSAssert([product isKindOfClass:[MPProduct class]], @"'product' is not an instance of MPProduct.");
    
    if (commerceEventKind == MPCommerceEventKindUnknown) {
        commerceEventKind = MPCommerceEventKindProduct;
    }
    
    NSAssert(commerceEventKind == MPCommerceEventKindProduct, @"Products, Impressions, and Promotions cannot be mixed in the same commerce event.");
    
    if (MPIsNull(product) || ![product isKindOfClass:[MPProduct class]]) {
        return;
    }

    NSUInteger productIndex = [self.productsList indexOfObject:product];
    if (productIndex == NSNotFound) {
        [self.productsList addObject:product];
        [self.latestRemovedProducts addObject:product];
    } else {
        [self.latestRemovedProducts addObject:_productsList[productIndex]];
        [_productsList removeObjectAtIndex:productIndex];
    }
}

@end
