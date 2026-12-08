//
//  mParticle_ApptentiveTests.m
//  mParticle-ApptentiveTests
//
//  Created by Alex Lementuev on 5/2/21.
//  Copyright © 2021 mParticle. All rights reserved.
//

#import <XCTest/XCTest.h>

#import "MPKitApptentive.h"
#import "MPKitApptentiveUtils.h"

#import <objc/runtime.h>

#if SWIFT_PACKAGE
    @import ApptentiveKit;
#else
#if __has_include(<ApptentiveKit/ApptentiveKit-Swift.h>)
    #import <ApptentiveKit/ApptentiveKit-Swift.h>
#else
    #import "ApptentiveKit-Swift.h"
#endif
#endif

@interface MPKitApptentive() 

- (NSDictionary *)parseEventInfoDictionary:(NSDictionary *)info;
- (NSString *)configurationStringForKey:(NSString *)key;
- (void)updateConfiguredSettings;
@property (assign, nonatomic) BOOL enableTypeDetection;

@end

@interface mParticle_ApptentiveTests : XCTestCase

@end

// Server configuration is parsed JSON, so any value can arrive as a number, boolean or container.
static NSArray *MPKitApptentiveTestNonStringValues(void) {
    return @[[NSNull null], @42, @YES, @[], @{}];
}

@interface MPKitApptentiveEngageSpy : NSObject
@property (nonatomic, strong) NSMutableArray<NSString *> *names;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *dataByName;
@end

@implementation MPKitApptentiveEngageSpy

- (instancetype)init {
    self = [super init];
    if (self) {
        _names = [NSMutableArray array];
        _dataByName = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)engage:(NSString *)name fromViewController:(UIViewController *)viewController {
    [self.names addObject:name];
}

- (void)engage:(NSString *)name withCustomData:(NSDictionary *)customData fromViewController:(UIViewController *)viewController {
    [self.names addObject:name];
    self.dataByName[name] = customData;
}

@end

static MPProduct *MPKitApptentiveTestProduct(void) {
    return [[MPProduct alloc] initWithName:@"Test mug" sku:@"test-mug" quantity:@1 price:@12.50];
}

@implementation mParticle_ApptentiveTests

// Replace only the vendor entry point, so the real routing and parsing run even against the base.
// Run on main so the v7 kit completes its engage call before restoring the getter.
- (void)withEngageSpy:(void (^)(MPKitApptentiveEngageSpy *))test {
    void (^run)(void) = ^{
        Method shared = class_getClassMethod([Apptentive class], @selector(shared));
        XCTAssertTrue(shared != NULL);
        if (!shared) {
            return;
        }

        MPKitApptentiveEngageSpy *spy = [MPKitApptentiveEngageSpy new];
        IMP replacement = imp_implementationWithBlock(^id(id receiver) {
            return spy;
        });
        IMP original = method_setImplementation(shared, replacement);
        @try {
            test(spy);
        } @finally {
            method_setImplementation(shared, original);
            imp_removeBlock(replacement);
        }
    };
    if ([NSThread isMainThread]) {
        run();
    } else {
        dispatch_sync(dispatch_get_main_queue(), run);
    }
}

- (void)testPurchaseEngagesTotalAndItemOnceEach {
    [self withEngageSpy:^(MPKitApptentiveEngageSpy *spy) {
        MPCommerceEvent *purchase = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase
                                                                    product:MPKitApptentiveTestProduct()];
        purchase.customAttributes = @{@"source": @"test", @"score": @"42"};
        MPKitApptentive *kit = [MPKitApptentive new];
        kit.enableTypeDetection = YES;
        MPKitExecStatus *status = [kit logBaseEvent:purchase];

        NSString *item = @"eCommerce - purchase - Item";
        NSString *total = @"eCommerce - purchase - Total";
        XCTAssertEqual(status.returnCode, MPKitReturnCodeSuccess);
        XCTAssertEqualObjects([spy.names sortedArrayUsingSelector:@selector(compare:)], (@[item, total]));
        XCTAssertEqualObjects(spy.dataByName[item][@"source"], @"test");
        NSDictionary *totalData = spy.dataByName[total];
        XCTAssertEqualObjects(totalData[@"source"], @"test");
        id productCount = totalData[@"Product Count"];
        XCTAssertTrue([productCount isKindOfClass:[NSNumber class]]);
        XCTAssertEqualObjects(productCount, @1);
        XCTAssertNil(totalData[@"Product Count_number"]);
        XCTAssertEqualObjects(totalData[@"score"], @"42");
        XCTAssertEqualObjects(totalData[@"score_number"], @42);
    }];
}

- (void)testAddToCartEngagesOnlyItem {
    [self withEngageSpy:^(MPKitApptentiveEngageSpy *spy) {
        MPCommerceEvent *cart = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart
                                                                product:MPKitApptentiveTestProduct()];
        MPKitExecStatus *status = [[MPKitApptentive new] logBaseEvent:cart];
        XCTAssertEqual(status.returnCode, MPKitReturnCodeSuccess);
        XCTAssertEqualObjects(spy.names, (@[@"eCommerce - add_to_cart - Item"]));
    }];
}

- (void)testCommerceWithoutInstructionsIsUnavailable {
    [self withEngageSpy:^(MPKitApptentiveEngageSpy *spy) {
        MPCommerceEvent *emptyCart = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:nil];
        MPKitExecStatus *status = [[MPKitApptentive new] logBaseEvent:emptyCart];
        XCTAssertEqual(status.returnCode, MPKitReturnCodeUnavailable);
        XCTAssertEqual(spy.names.count, 0u);
    }];
}

- (void)testCustomEventAndScreenViewStillEngage {
    [self withEngageSpy:^(MPKitApptentiveEngageSpy *spy) {
        MPKitApptentive *kit = [MPKitApptentive new];
        MPEvent *custom = [[MPEvent alloc] initWithName:@"Test Custom Event" type:MPEventTypeOther];
        custom.customAttributes = @{@"source": @"test"};
        MPEvent *screen = [[MPEvent alloc] initWithName:@"Test Screen" type:MPEventTypeNavigation];
        XCTAssertEqual([kit logBaseEvent:custom].returnCode, MPKitReturnCodeSuccess);
        XCTAssertEqual([kit logScreen:screen].returnCode, MPKitReturnCodeSuccess);
        XCTAssertEqualObjects(spy.names, (@[@"Test Custom Event", @"Test Screen"]));
        XCTAssertEqualObjects(spy.dataByName[@"Test Custom Event"], (@{@"source": @"test"}));
        XCTAssertNil(spy.dataByName[@"Test Screen"]);
    }];
}

- (void)testMPKitApptentiveParseEventInfo {
    NSDictionary *data = @{
        // boolean
        @"key-1": @"true",
        @"key-2": @"True",
        @"key-3": @"false",
        @"key-4": @"False",

        // integer
        @"key-5": @"12345",
        @"key-6": @"-12345",

        // double
        @"key-7": @"3.14",
        @"key-8": @"-3.14",

        // string
        @"key-9": @"123test456"
        
    };
    
    NSDictionary *expected = @{
        @"key-1": @"true",
        @"key-2": @"True",
        @"key-3": @"false",
        @"key-4": @"False",
        @"key-1_flag": @YES,
        @"key-2_flag": @YES,
        @"key-3_flag": @NO,
        @"key-4_flag": @NO,
        @"key-5": @"12345",
        @"key-5_number": @12345,
        @"key-6": @"-12345",
        @"key-6_number": @(-12345),
        @"key-7": @"3.14",
        @"key-7_number": @3.14,
        @"key-8": @"-3.14",
        @"key-8_number": @(-3.14),
        @"key-9": @"123test456"
    };

    MPKitApptentive *kit = [MPKitApptentive new];
    kit.enableTypeDetection = YES;
    NSDictionary *actual = [kit parseEventInfoDictionary:data];
    XCTAssertEqualObjects(expected, actual);
}

- (void)testNormalizeServiceRegionDefaultsToUS {
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(nil));
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(@""));
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(@"   "));
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(@"US"));
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(@"us"));
}

- (void)testNormalizeServiceRegionMapsSupportedRegions {
    XCTAssertEqualObjects(@"eu", MPKitApptentiveNormalizeServiceRegion(@"EU"));
    XCTAssertEqualObjects(@"eu", MPKitApptentiveNormalizeServiceRegion(@"eu"));
    XCTAssertEqualObjects(@"au", MPKitApptentiveNormalizeServiceRegion(@"AU"));
    XCTAssertEqualObjects(@"au", MPKitApptentiveNormalizeServiceRegion(@"au"));
}

- (void)testNormalizeServiceRegionFallsBackForUnsupportedValues {
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(@"CA"));
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(@"ca"));
    XCTAssertEqualObjects(@"us", MPKitApptentiveNormalizeServiceRegion(@"APAC"));
}

#pragma mark - Malformed server configuration

// None of these launches with valid credentials: that starts the real Apptentive SDK, once per process.

- (void)testLaunchWithNonStringCredentialsReportsRequirementsNotMet {
    for (id value in MPKitApptentiveTestNonStringValues()) {
        for (NSString *key in @[@"apptentiveAppKey", @"apptentiveAppSignature"]) {
            NSMutableDictionary *configuration = [@{@"apptentiveAppKey": @"key", @"apptentiveAppSignature": @"signature"} mutableCopy];
            configuration[key] = value;

            MPKitExecStatus *status = [[MPKitApptentive new] didFinishLaunchingWithConfiguration:configuration];

            XCTAssertEqual(status.returnCode, MPKitReturnCodeRequirementsNotMet, @"%@ of %@ should not start the kit", key, [value class]);
        }
    }
}

- (void)testNonStringSettingsAreTreatedAsUnset {
    for (id value in MPKitApptentiveTestNonStringValues()) {
        MPKitApptentive *kit = [MPKitApptentive new];
        kit.configuration = @{@"apptentiveAppKey": value, @"apptentiveAppSignature": value, @"serviceRegion": value};

        for (NSString *key in kit.configuration) {
            XCTAssertNil([kit configurationStringForKey:key], @"%@ of %@ should be ignored", key, [value class]);
        }
    }

    MPKitApptentive *kit = [MPKitApptentive new];
    kit.configuration = @{@"serviceRegion": @"EU"};

    XCTAssertEqualObjects([kit configurationStringForKey:@"serviceRegion"], @"EU");
}

- (void)testNonScalarEnableTypeDetectionKeepsTheDefault {
    for (id value in @[[NSNull null], @[], @{}]) {
        MPKitApptentive *kit = [MPKitApptentive new];
        kit.configuration = @{@"enableTypeDetection": value};
        [kit updateConfiguredSettings];

        XCTAssertTrue(kit.enableTypeDetection, @"enableTypeDetection of %@ should be ignored", [value class]);
    }

    MPKitApptentive *kit = [MPKitApptentive new];
    kit.configuration = @{@"enableTypeDetection": @"false"};
    [kit updateConfiguredSettings];

    XCTAssertFalse(kit.enableTypeDetection);
}

// The core calls -start even after a launch reports RequirementsNotMet. Without usable credentials
// it must return before the once-per-launch registration, so a later configuration can still start it.
- (void)testStartWithoutStringCredentialsLeavesTheKitStopped {
    for (NSDictionary *configuration in @[@{}, @{@"apptentiveAppKey": @42, @"apptentiveAppSignature": @"signature"}]) {
        MPKitApptentive *kit = [MPKitApptentive new];
        kit.configuration = configuration;

        [kit start];

        XCTAssertFalse(kit.started, @"-start with configuration %@ should not start the kit", configuration);
    }
}

@end
