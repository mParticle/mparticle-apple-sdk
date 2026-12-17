#import "MPProduct.h"
#import "MPIConstants.h"
#import "NSDictionary+MPCaseInsensitive.h"
#import "MPILogger.h"
#import "mParticle.h"

@import mParticle_Apple_SDK_Swift;

// Internal
NSString *const kMPProductBrand = @"br";
NSString *const kMPProductCouponCode = @"cc";
NSString *const kMPProductVariant = @"va";
NSString *const kMPProductPosition = @"ps";
NSString *const kMPProductAddedToCart = @"act";
NSString *const kMPProductName = @"nm";
NSString *const kMPProductSKU = @"id";
NSString *const kMPProductUnitPrice = @"pr";
NSString *const kMPProductQuantity = @"qt";
NSString *const kMPProductRevenue = @"tr";
NSString *const kMPProductCategory = @"ca";
NSString *const kMPProductTotalAmount = @"tpa";
NSString *const kMPProductTransactionId = @"ti";
NSString *const kMPProductAffiliation = @"ta";
NSString *const kMPProductCurrency = @"cu";
NSString *const kMPProductTax = @"tt";
NSString *const kMPProductShipping = @"ts";

// Expanded
NSString *const kMPExpProductBrand = @"Brand";
NSString *const kMPExpProductName = @"Name";
NSString *const kMPExpProductSKU = @"Id";
NSString *const kMPExpProductUnitPrice = @"Item Price";
NSString *const kMPExpProductQuantity = @"Quantity";
NSString *const kMPExpProductCategory = @"Category";
NSString *const kMPExpProductCouponCode = @"Coupon Code";
NSString *const kMPExpProductVariant = @"Variant";
NSString *const kMPExpProductPosition = @"Position";
NSString *const kMPExpProductTotalAmount = @"Total Product Amount";

@interface MPProduct()

@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *beautifiedAttributes;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *objectDictionary;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *userDefinedAttributes;
@property (nonatomic, strong) NSMutableSet<NSString *> *withheldBuiltInKeys;

@end

@implementation MPProduct

@synthesize beautifiedAttributes = _beautifiedAttributes;
@synthesize userDefinedAttributes = _userDefinedAttributes;

- (instancetype)initWithName:(NSString *)name sku:(NSString *)sku quantity:(NSNumber *)quantity price:(NSNumber *)price {
    Class stringClass = [NSString class];
    BOOL validName = !MPIsNull(name) && [name isKindOfClass:stringClass];
    NSAssert(validName, @"The 'name' variable not valid.");
    
    BOOL validSKU = !MPIsNull(sku) && [sku isKindOfClass:stringClass];
    NSAssert(validSKU, @"The 'sku' variable not valid.");
    
    BOOL validPrice = !MPIsNull(price) && [price isKindOfClass:[NSNumber class]];
    NSAssert(validPrice, @"The 'price' variable not valid.");
    
    self = [super init];
    if (!self || !validName || !validSKU || !validPrice) {
        return nil;
    }
    
    self.name = name;
    self.sku = sku;
    self.quantity = quantity ? : @1;
    self.price = price;

    return self;
}

- (NSString *)description {
    NSMutableString *description = [[NSMutableString alloc] init];
    [description appendString:@"MPProduct {\n"];
    
    [_objectDictionary enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
        [description appendFormat:@"  %@ : %@\n", key, obj];
    }];
    
    [_userDefinedAttributes enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
        [description appendFormat:@"  %@ : %@\n", key, obj];
    }];
    
    [description appendString:@"}\n"];

    return description;
}

- (BOOL)isEqual:(id)object {
    if (MPIsNull(object) || ![object isKindOfClass:[MPProduct class]]) {
        return NO;
    }
    
    return [_objectDictionary isEqualToDictionary:((MPProduct *)object)->_objectDictionary];
}

- (NSUInteger)hash {
    return [self.objectDictionary hash];
}

#pragma mark Private accessors
- (NSMutableDictionary<NSString *, id> *)beautifiedAttributes {
    if (_beautifiedAttributes) {
        return _beautifiedAttributes;
    }
    
    _beautifiedAttributes = [[NSMutableDictionary alloc] initWithCapacity:4];
    return _beautifiedAttributes;
}

- (NSMutableDictionary<NSString *, id> *)objectDictionary {
    if (_objectDictionary) {
        return _objectDictionary;
    }
    
    _objectDictionary = [[NSMutableDictionary alloc] initWithCapacity:4];
    return _objectDictionary;
}

- (NSMutableDictionary<NSString *, id> *)userDefinedAttributes {
    if (_userDefinedAttributes) {
        return _userDefinedAttributes;
    }
    
    _userDefinedAttributes = [[NSMutableDictionary alloc] initWithCapacity:1];
    return _userDefinedAttributes;
}

#pragma mark Private methods
- (void)calculateTotalAmount {
    double quantity = [self.quantity doubleValue] > 0 ? [self.quantity doubleValue] : 1;
    NSNumber *totalAmount = @(quantity * [self.price doubleValue]);
    
    self.objectDictionary[kMPProductTotalAmount] = totalAmount;
    self.beautifiedAttributes[kMPExpProductTotalAmount] = totalAmount;
}

static NSDictionary<NSString *, NSString *> *MPProductExpandedToShortKeyMap(void) {
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            kMPExpProductBrand: kMPProductBrand,
            kMPExpProductName: kMPProductName,
            kMPExpProductSKU: kMPProductSKU,
            kMPExpProductUnitPrice: kMPProductUnitPrice,
            kMPExpProductQuantity: kMPProductQuantity,
            kMPExpProductCategory: kMPProductCategory,
            kMPExpProductCouponCode: kMPProductCouponCode,
            kMPExpProductVariant: kMPProductVariant,
            kMPExpProductPosition: kMPProductPosition,
            kMPExpProductTotalAmount: kMPProductTotalAmount
        };
    });
    return map;
}

#pragma mark Subscripting
- (id)objectForKeyedSubscript:(NSString *const)key {
    NSAssert(key != nil, @"'key' cannot be nil.");

    if ([_withheldBuiltInKeys containsObject:key]) {
        return nil;
    }

    id object = [_objectDictionary objectForKey:key];

    if (!object) {
        object = [_userDefinedAttributes objectForKey:key];
    }

    return object;
}

- (void)setObject:(id)obj forKeyedSubscript:(NSString *)key {
    NSAssert(key != nil, @"'key' cannot be nil.");
    NSAssert(obj != nil, @"'obj' cannot be nil.");
    NSAssert([obj isKindOfClass:[NSString class]], @"'obj' for custom attributes must be a NSString");
    
    if (obj != nil) {
        [self.userDefinedAttributes setObject:obj forKey:key];
    }
}

- (NSArray *)allKeys {
    NSMutableArray *keys = [[NSMutableArray alloc] init];

    if (_objectDictionary) {
        for (NSString *key in [_objectDictionary allKeys]) {
            if (![_withheldBuiltInKeys containsObject:key]) {
                [keys addObject:key];
            }
        }
    }

    if (_userDefinedAttributes) {
        for (NSString *key in [_userDefinedAttributes allKeys]) {
            if (![_withheldBuiltInKeys containsObject:key] && ![keys containsObject:key]) {
                [keys addObject:key];
            }
        }
    }

    return (NSArray *)keys;
}

- (NSUInteger)count {
    return [self allKeys].count;
}

#pragma mark NSCopying
- (id)copyWithZone:(NSZone *)zone {
    MPProduct *copyObject = [[[self class] alloc] init];
    
    if (copyObject) {
        copyObject->_beautifiedAttributes = _beautifiedAttributes ? [[NSMutableDictionary alloc] initWithDictionary:[_beautifiedAttributes copy]] : nil;
        copyObject->_objectDictionary = _objectDictionary ? [[NSMutableDictionary alloc] initWithDictionary:[_objectDictionary copy]] : nil;
        copyObject->_userDefinedAttributes = _userDefinedAttributes ? [[NSMutableDictionary alloc] initWithDictionary:[_userDefinedAttributes copy]] : nil;
        copyObject->_withheldBuiltInKeys = _withheldBuiltInKeys ? [_withheldBuiltInKeys mutableCopy] : nil;
    }
    
    return copyObject;
}

#pragma mark NSSecureCoding
- (void)encodeWithCoder:(NSCoder *)coder {
    if (_beautifiedAttributes) {
        [coder encodeObject:_beautifiedAttributes forKey:@"beautifiedAttributes"];
    }
    
    if (_objectDictionary) {
        [coder encodeObject:_objectDictionary forKey:@"productDictionary"];
    }
    
    if (_userDefinedAttributes) {
        [coder encodeObject:_userDefinedAttributes forKey:@"userDefinedAttributes"];
    }

    if (_withheldBuiltInKeys.count > 0) {
        [coder encodeObject:_withheldBuiltInKeys forKey:@"withheldBuiltInKeys"];
    }
}

- (id)initWithCoder:(NSCoder *)coder {
    self = [super init];
    
    NSSet<Class> *dictionaryClasses = [NSSet setWithObjects:[NSDictionary class], [NSString class], [NSNumber class], nil];
    NSDictionary *dictionary;
    
    dictionary = [coder decodeObjectOfClasses:dictionaryClasses forKey:@"beautifiedAttributes"];
    if ([dictionary isKindOfClass:[NSDictionary class]]) {
        self->_beautifiedAttributes = [[NSMutableDictionary alloc] initWithDictionary:dictionary];
    }
    
    dictionary = [coder decodeObjectOfClasses:dictionaryClasses forKey:@"productDictionary"];
    if ([dictionary isKindOfClass:[NSDictionary class]]) {
        self->_objectDictionary = [[NSMutableDictionary alloc] initWithDictionary:dictionary];
    }
    
    @try {
        dictionary = [coder decodeObjectOfClasses:dictionaryClasses forKey:@"userDefinedAttributes"];
    }
    
    @catch ( NSException *e) {
        dictionary = nil;
        MPILogError(@"Exception decoding MPProduct User Defined Attributes: %@", [e reason]);
    }
    
    @finally {
        if ([dictionary isKindOfClass:[NSDictionary class]] && dictionary.count > 0) {
            self->_userDefinedAttributes = [[NSMutableDictionary alloc] initWithDictionary:dictionary];
        }
    }

    @try {
        NSSet<Class> *withheldClasses = [NSSet setWithObjects:[NSSet class], [NSString class], nil];
        NSSet<NSString *> *withheld = [coder decodeObjectOfClasses:withheldClasses forKey:@"withheldBuiltInKeys"];
        if ([withheld isKindOfClass:[NSSet class]] && withheld.count > 0) {
            self->_withheldBuiltInKeys = [withheld mutableCopy];
        }
    } @catch (NSException *e) {
        MPILogError(@"Exception decoding MPProduct Withheld Built-In Keys: %@", [e reason]);
    }
    
    return self;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

#pragma mark MPProduct+Dictionary
- (NSDictionary<NSString *, id> *)commerceDictionaryRepresentation {
    NSMutableDictionary<NSString *, id> *commerceDictionary = [[NSMutableDictionary alloc] init];
    
    if (_userDefinedAttributes) {
        commerceDictionary[kMPAttributesKey] = [_userDefinedAttributes transformValuesToString];
    }
    
    if (_objectDictionary) {
        [[_objectDictionary transformValuesToString] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, __unused BOOL *stop) {
            if (![_withheldBuiltInKeys containsObject:key]) {
                commerceDictionary[key] = obj;
            }
        }];
    }
    
    return commerceDictionary.count > 0 ? (NSDictionary *)commerceDictionary : nil;
}

- (NSDictionary<NSString *, id> *)dictionaryRepresentation {
    NSMutableDictionary<NSString *, id> *dictionary = [[NSMutableDictionary alloc] init];
    
    if (_userDefinedAttributes) {
        [[_userDefinedAttributes transformValuesToString] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, __unused BOOL *stop) {
            if (![_withheldBuiltInKeys containsObject:key]) {
                dictionary[key] = obj;
            }
        }];
    }
    
    if (_objectDictionary) {
        [[_objectDictionary transformValuesToString] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, __unused BOOL *stop) {
            if (![_withheldBuiltInKeys containsObject:key]) {
                dictionary[key] = obj;
            }
        }];
    }
    
    if (dictionary.count > 0) {
        return (NSDictionary *)dictionary;
    }
    return _withheldBuiltInKeys.count > 0 ? @{} : nil;
}

- (NSDictionary<NSString *, id> *)beautifiedDictionaryRepresentation {
    NSMutableDictionary<NSString *, id> *dictionary = [[NSMutableDictionary alloc] init];
    
    if (_userDefinedAttributes) {
        NSDictionary<NSString *, NSString *> *expandedToShort = MPProductExpandedToShortKeyMap();
        [[_userDefinedAttributes transformValuesToString] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, __unused BOOL *stop) {
            NSString *shortKey = expandedToShort[key];
            if (!shortKey || ![_withheldBuiltInKeys containsObject:shortKey]) {
                dictionary[key] = obj;
            }
        }];
    }
    
    if (_beautifiedAttributes) {
        [dictionary addEntriesFromDictionary:[_beautifiedAttributes transformValuesToString]];
    }
    
    return dictionary.count > 0 ? (NSDictionary *)dictionary : nil;
}

- (void)setTimeAddedToCart:(NSDate *)date {
    if (date) {
        self.objectDictionary[kMPProductAddedToCart] = MPMilliseconds([date timeIntervalSince1970]);
    } else {
        [self.objectDictionary removeObjectForKey:kMPProductAddedToCart];
    }
}

// Withholds a built-in field from the typed accessors and the dictionary representations.
// Name, sku, and quantity are nonnull in MPProduct.h, so their typed accessors keep the
// nonnull fallback while _withheldBuiltInKeys omits them from dictionary representations
// and keyed subscript reads so kits can distinguish withheld fields.
- (void)withholdBuiltInFieldWithKey:(NSString *)shortKey {
    if (!_withheldBuiltInKeys) {
        _withheldBuiltInKeys = [[NSMutableSet alloc] init];
    }
    [_withheldBuiltInKeys addObject:shortKey];

    if ([shortKey isEqualToString:kMPProductName] || [shortKey isEqualToString:kMPProductSKU]) {
        _objectDictionary[shortKey] = @"";
    } else if ([shortKey isEqualToString:kMPProductQuantity]) {
        _objectDictionary[shortKey] = @1;
    } else {
        [_objectDictionary removeObjectForKey:shortKey];
    }

    if ([shortKey isEqualToString:kMPProductUnitPrice] || [shortKey isEqualToString:kMPProductQuantity]) {
        // The total is price times quantity, so it would give a withheld factor away.
        [_withheldBuiltInKeys addObject:kMPProductTotalAmount];
        [_objectDictionary removeObjectForKey:kMPProductTotalAmount];
        [_beautifiedAttributes removeObjectForKey:kMPExpProductTotalAmount];
    }
}

- (MPProduct *)copyMatchingHashedProperties:(NSDictionary *)hashedMap {
    __block MPProduct *copyProduct = [self copy];
    __block NSString *hashedKey;
    __block id hashedValue;
    NSNumber *const zero = @0;
    NSDictionary<NSString *, NSString *> *builtInKeys = @{
        kMPExpProductBrand: kMPProductBrand,
        kMPExpProductName: kMPProductName,
        kMPExpProductSKU: kMPProductSKU,
        kMPExpProductUnitPrice: kMPProductUnitPrice,
        kMPExpProductQuantity: kMPProductQuantity,
        kMPExpProductCategory: kMPProductCategory,
        kMPExpProductCouponCode: kMPProductCouponCode,
        kMPExpProductVariant: kMPProductVariant,
        kMPExpProductPosition: kMPProductPosition,
        kMPExpProductTotalAmount: kMPProductTotalAmount
    };
    
    MParticle* mparticle = MParticle.sharedInstance;
    MPLog* logger = [[MPLog alloc] initWithLogLevel:[MPLog fromRawValue:mparticle.logLevel]];
    logger.customLogger = mparticle.customLogger;
    MPIHasher* hasher = [[MPIHasher alloc] initWithLogger:logger];
    
    // hashedMap comes from kit configuration, so its values can be of any type. isEqual: rather
    // than isEqualToNumber:, which only NSNumber answers.
    [_beautifiedAttributes enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, BOOL *stop) {
        hashedKey = [hasher hashString:key];
        hashedValue = hashedMap[hashedKey];
        
        if ([hashedValue isEqual:zero]) {
            [copyProduct->_beautifiedAttributes removeObjectForKey:key];

            NSString *shortKey = builtInKeys[key];
            if (shortKey) {
                [copyProduct withholdBuiltInFieldWithKey:shortKey];
            }
        }
    }];
    
    [_userDefinedAttributes enumerateKeysAndObjectsUsingBlock:^(NSString *key, id obj, BOOL *stop) {
        hashedKey = [hasher hashString:key];
        hashedValue = hashedMap[hashedKey];
        
        if ([hashedValue isEqual:zero]) {
            [copyProduct->_userDefinedAttributes removeObjectForKey:key];
        }
    }];
    
    return copyProduct;
}

#pragma mark Public accessors
- (NSString *)brand {
    return self.objectDictionary[kMPProductBrand];
}

- (void)setBrand:(NSString *)brand {
    [_withheldBuiltInKeys removeObject:kMPProductBrand];
    if (brand) {
        self.objectDictionary[kMPProductBrand] = brand;
        self.beautifiedAttributes[kMPExpProductBrand] = brand;
    } else {
        [self.objectDictionary removeObjectForKey:kMPProductBrand];
        [self.beautifiedAttributes removeObjectForKey:kMPExpProductBrand];
    }
}

- (NSString *)category {
    return self.objectDictionary[kMPProductCategory];
}

- (void)setCategory:(NSString *)category {
    [_withheldBuiltInKeys removeObject:kMPProductCategory];
    if (category) {
        self.objectDictionary[kMPProductCategory] = category;
        self.beautifiedAttributes[kMPExpProductCategory] = category;
    } else {
        [self.objectDictionary removeObjectForKey:kMPProductCategory];
        [self.beautifiedAttributes removeObjectForKey:kMPExpProductCategory];
    }
}

- (NSString *)couponCode {
    return self.objectDictionary[kMPProductCouponCode];
}

- (void)setCouponCode:(NSString *)couponCode {
    [_withheldBuiltInKeys removeObject:kMPProductCouponCode];
    if (couponCode) {
        self.objectDictionary[kMPProductCouponCode] = couponCode;
        self.beautifiedAttributes[kMPExpProductCouponCode] = couponCode;
    } else {
        [self.objectDictionary removeObjectForKey:kMPProductCouponCode];
        [self.beautifiedAttributes removeObjectForKey:kMPExpProductCouponCode];
    }
}

- (NSString *)name {
    return self.objectDictionary[kMPProductName];
}

- (void)setName:(NSString *)name {
    NSAssert(!MPIsNull(name), @"'name' is a required property.");
    
    if (name) {
        [_withheldBuiltInKeys removeObject:kMPProductName];
        self.objectDictionary[kMPProductName] = name;
        self.beautifiedAttributes[kMPExpProductName] = name;
    }
}

- (NSNumber *)price {
    return self.objectDictionary[kMPProductUnitPrice];
}

- (void)setPrice:(NSNumber *)price {
    BOOL validPrice = !MPIsNull(price) && [price isKindOfClass:[NSNumber class]];
    NSAssert(validPrice, @"'price' is a required property. Use @0 if the product does not have a price.");

    if (validPrice) {
        [_withheldBuiltInKeys removeObject:kMPProductUnitPrice];
        [_withheldBuiltInKeys removeObject:kMPProductTotalAmount];
        NSNumber *formattedPrice = [price formatWithNonScientificNotation];
        self.objectDictionary[kMPProductUnitPrice] = formattedPrice;
        self.beautifiedAttributes[kMPExpProductUnitPrice] = formattedPrice;
        [self calculateTotalAmount];
    }
}

- (NSString *)sku {
    return self.objectDictionary[kMPProductSKU];
}

- (void)setSku:(NSString *)sku {
    NSAssert(!MPIsNull(sku), @"'sku' is a required property.");
    
    if (sku) {
        [_withheldBuiltInKeys removeObject:kMPProductSKU];
        self.objectDictionary[kMPProductSKU] = sku;
        self.beautifiedAttributes[kMPExpProductSKU] = sku;
    }
}

- (NSString *)variant {
    return self.objectDictionary[kMPProductVariant];
}

- (void)setVariant:(NSString *)variant {
    if (variant) {
        [_withheldBuiltInKeys removeObject:kMPProductVariant];
        self.objectDictionary[kMPProductVariant] = variant;
        self.beautifiedAttributes[kMPExpProductVariant] = variant;
    }
}

- (NSUInteger)position {
    return [self.objectDictionary[kMPProductPosition] integerValue];
}

- (void)setPosition:(NSUInteger)position {
    [_withheldBuiltInKeys removeObject:kMPProductPosition];
    NSNumber *positionNumber = @(position);
    self.objectDictionary[kMPProductPosition] = positionNumber;
    self.beautifiedAttributes[kMPExpProductPosition] = positionNumber;
}

- (NSNumber *)quantity {
    return self.objectDictionary[kMPProductQuantity];
}

- (void)setQuantity:(NSNumber *)quantity {
    BOOL validQuantity = !MPIsNull(quantity) && [quantity isKindOfClass:[NSNumber class]];
    NSAssert(validQuantity, @"The 'quantity' variable is not valid.");

    if (validQuantity) {
        [_withheldBuiltInKeys removeObject:kMPProductQuantity];
        [_withheldBuiltInKeys removeObject:kMPProductTotalAmount];
        self.objectDictionary[kMPProductQuantity] = quantity;
        self.beautifiedAttributes[kMPExpProductQuantity] = quantity;
        [self calculateTotalAmount];
        
        if (self.objectDictionary[kMPProductAddedToCart]) {
            [self setTimeAddedToCart:[NSDate date]];
        }
    }
}

@end
