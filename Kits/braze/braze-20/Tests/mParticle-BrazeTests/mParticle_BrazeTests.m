#if defined(__has_include) && __has_include(<mParticle_Apple_SDK/mParticle.h>)
@import mParticle_Apple_SDK;
#elif __has_feature(objc_modules)
@import mParticle_Apple_SDK_ObjC;
#else
#import <mParticle_Apple_SDK/mParticle.h>
#endif
@import mParticle_Braze;
@import XCTest;
@import OCMock;
#if TARGET_OS_IOS
    @import BrazeUI;
#endif

@interface MPKitBraze ()

- (Braze *)brazeInstanceLocal;
- (void)setBrazeInstanceLocal:(Braze *)instance;
- (NSMutableDictionary<NSString *, NSNumber *> *)optionsDictionary;
+ (id<BrazeInAppMessageUIDelegate>)inAppMessageControllerDelegate;
- (void)setEnableTypeDetection:(BOOL)enableTypeDetection;
+ (BOOL)shouldDisableNotificationHandling;
+ (Braze *)brazeInstance;
- (MPKitExecStatus *)updateUser:(FilteredMParticleUser *)user request:(NSDictionary<NSNumber *,NSString *> *)userIdentities;
- (MPKitExecStatus *)setUserAttribute:(NSString *)key value:(NSString *)value;

- (NSMutableDictionary *)getSubscriptionGroupIds:(id)value;
- (NSString *)mappedUserAttributeForKey:(NSString *)key hash:(NSString *)hash;

@end

// Keys matching MPKitBraze optionsDictionary
static NSString *const kMPBrazeConfigEndpoint = @"endpoint";
static NSString *const kMPBrazeConfigRequestPolicy = @"requestPolicy";
static NSString *const kMPBrazeConfigFlushInterval = @"flushInterval";
static NSString *const kMPBrazeConfigSessionTimeout = @"sessionTimeout";
static NSString *const kMPBrazeConfigTriggerMinimumTimeInterval = @"triggerMinimumTimeInterval";
static NSString *const kMPBrazeConfigAutomaticLocationCollection = @"automaticLocationCollection";

@interface mParticle_BrazeTests : XCTestCase

@end

@implementation mParticle_BrazeTests

- (void)setUp {
    [super setUp];
    // Put setup code here. This method is called before the invocation of each test method in the class.
    [MPKitBraze setBrazeInstance:nil];
    [MPKitBraze setURLDelegate:nil];
#if TARGET_OS_IOS
    [MPKitBraze setInAppMessageControllerDelegate:nil];
    [MPKitBraze setShouldDisableNotificationHandling:NO];
#endif
}

- (void)tearDown {
    [MPKitBraze setBrazeInstance:nil];
    [MPKitBraze setURLDelegate:nil];
#if TARGET_OS_IOS
    [MPKitBraze setInAppMessageControllerDelegate:nil];
    [MPKitBraze setShouldDisableNotificationHandling:NO];
#endif
    [super tearDown];
}

- (void)testStartwithSimpleConfig {
    MPKitBraze *braze = [[MPKitBraze alloc] init];
    
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42
                                       };
    
    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
    
    NSDictionary *testOptionsDictionary = @{kMPBrazeConfigAutomaticLocationCollection:@(YES)
                                       };
    
    NSDictionary *optionsDictionary = [braze optionsDictionary];
    XCTAssertEqualObjects(optionsDictionary, testOptionsDictionary);
}

- (void)testStartwithAdvancedConfig {
    MPKitBraze *braze = [[MPKitBraze alloc] init];
    
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"CustomerId"
                                       };
    
    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
    
    NSDictionary *testOptionsDictionary = @{kMPBrazeConfigAutomaticLocationCollection:@(YES),
                                            kMPBrazeConfigRequestPolicy: @(1),
                                            kMPBrazeConfigFlushInterval: @(2),
                                            kMPBrazeConfigSessionTimeout: @(3),
                                            kMPBrazeConfigTriggerMinimumTimeInterval: @(4)
                                            };
    
    NSDictionary *optionsDictionary = [braze optionsDictionary];
    XCTAssertEqualObjects(optionsDictionary, testOptionsDictionary);
}

- (void)testMpidForwardingOnStartUserIdZero {
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"MPID"
                                       };
    
    MPKitBraze *kitInstance = [[MPKitBraze alloc] init];
    
    [kitInstance didFinishLaunchingWithConfiguration:kitConfiguration];
    
    MParticleUser *testUser = [[MParticleUser alloc] init];
    [testUser setValue:@(0) forKey:@"userId"];
    
    FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:testUser kitConfiguration:kitConfiguration];
    id mockKitApi = OCMClassMock([MPKitAPI class]);
    OCMStub([mockKitApi getCurrentUserWithKit:kitInstance]).andReturn(filteredUser);
    kitInstance.kitApi = mockKitApi;

    id mockBraze = OCMClassMock([Braze class]);
    [kitInstance setBrazeInstanceLocal:mockBraze];
    id mockKitInstance = OCMPartialMock(kitInstance);
    [[mockKitInstance reject] updateUser:[OCMArg any] request:[OCMArg any]];
    [kitInstance start];
    [mockKitInstance verify];
}

- (void)testMpidForwardingOnStartUserIdPositive {
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"MPID"
                                       };
    
    MPKitBraze *kitInstance = [[MPKitBraze alloc] init];
    
    [kitInstance didFinishLaunchingWithConfiguration:kitConfiguration];
    
    MParticleUser *testUser = [[MParticleUser alloc] init];
    [testUser setValue:@(1) forKey:@"userId"];
    
    FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:testUser kitConfiguration:kitConfiguration];
    id mockKitApi = OCMClassMock([MPKitAPI class]);
    OCMStub([mockKitApi getCurrentUserWithKit:kitInstance]).andReturn(filteredUser);
    kitInstance.kitApi = mockKitApi;

    id mockBraze = OCMClassMock([Braze class]);
    [kitInstance setBrazeInstanceLocal:mockBraze];
    id mockKitInstance = OCMPartialMock(kitInstance);
    [[mockKitInstance expect] updateUser:[OCMArg any] request:[OCMArg any]];
    [kitInstance start];
    [mockKitInstance verify];
}

- (void)testMpidForwardingOnStartUserIdNegative {
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"MPID"
                                       };
    
    MPKitBraze *kitInstance = [[MPKitBraze alloc] init];
    
    [kitInstance didFinishLaunchingWithConfiguration:kitConfiguration];
    
    MParticleUser *testUser = [[MParticleUser alloc] init];
    [testUser setValue:@(-1) forKey:@"userId"];
    
    FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:testUser kitConfiguration:kitConfiguration];
    id mockKitApi = OCMClassMock([MPKitAPI class]);
    OCMStub([mockKitApi getCurrentUserWithKit:kitInstance]).andReturn(filteredUser);
    kitInstance.kitApi = mockKitApi;

    id mockBraze = OCMClassMock([Braze class]);
    [kitInstance setBrazeInstanceLocal:mockBraze];
    id mockKitInstance = OCMPartialMock(kitInstance);
    [[mockKitInstance expect] updateUser:[OCMArg any] request:[OCMArg any]];
    [kitInstance start];
    [mockKitInstance verify];
}

- (void)testEmailSubscribtionUserAttribute {
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"MPID"
                                       };
    MPKitBraze *kitInstance = [[MPKitBraze alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:kitConfiguration];
    
    id mockClient = OCMClassMock([Braze class]);
    [kitInstance setBrazeInstanceLocal:mockClient];
    XCTAssertEqualObjects(mockClient, [kitInstance brazeInstanceLocal]);
    
    // Should succeed since opted_in is a valid value
    MPKitExecStatus *execStatus1 = [kitInstance setUserAttribute:@"email_subscribe" value:@"opted_in"];
    XCTAssertEqual(execStatus1.returnCode, MPKitReturnCodeSuccess);
    // Should fail since testValue is an invalid value
    MPKitExecStatus *execStatus2 = [kitInstance setUserAttribute:@"email_subscribe" value:@"testValue"];
    XCTAssertEqual(execStatus2.returnCode, MPKitReturnCodeFail);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testPushSubscribtionUserAttribute {
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"MPID"
                                       };
    MPKitBraze *kitInstance = [[MPKitBraze alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:kitConfiguration];
    
    id mockClient = OCMClassMock([Braze class]);
    [kitInstance setBrazeInstanceLocal:mockClient];
    XCTAssertEqualObjects(mockClient, [kitInstance brazeInstanceLocal]);
    
    // Should succeed since opted_in is a valid value
    MPKitExecStatus *execStatus1 = [kitInstance setUserAttribute:@"push_subscribe" value:@"opted_in"];
    XCTAssertEqual(execStatus1.returnCode, MPKitReturnCodeSuccess);
    // Should fail since testValue is an invalid value
    MPKitExecStatus *execStatus2 = [kitInstance setUserAttribute:@"push_subscribe" value:@"testValue"];
    XCTAssertEqual(execStatus2.returnCode, MPKitReturnCodeFail);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testSubscriptionGroupIdsMappedUserAttributes {
    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"MPID",
                                       @"subscriptionGroupMapping" : @"[{\"jsmap\":null,\"map\":\"testAttribute1\",\"maptype\":\"UserAttributeClass.Name\",\"value\":\"00000000-0000-0000-0000-00000000000\"},{\"jsmap\":null,\"map\":\"testAttribute2\",\"maptype\":\"UserAttributeClass.Name\",\"value\":\"00000000-0000-0000-0000-00000000001\"}]"
                                       };
    
    MPKitBraze *kitInstance = [[MPKitBraze alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:kitConfiguration];
    
    id mockClient = OCMClassMock([Braze class]);
    [kitInstance setBrazeInstanceLocal:mockClient];
    XCTAssertEqualObjects(mockClient, [kitInstance brazeInstanceLocal]);
    // subscriptionGroupMapping is applied in -start only; without -start mapped keys are handled as custom attributes (invalid subscription values would incorrectly return success).
    [kitInstance start];

    MPKitExecStatus *execStatus1 = [kitInstance setUserAttribute:@"testAttribute1" value:@NO];
    MPKitExecStatus *execStatus2 = [kitInstance setUserAttribute:@"testAttribute2" value:@YES];
    MPKitExecStatus *execStatus3 = [kitInstance setUserAttribute:@"testAttribute2" value:@"testValue"];

    XCTAssertEqual(execStatus1.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus2.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus3.returnCode, MPKitReturnCodeFail);

    [mockClient verify];

    [mockClient stopMocking];
}


//- (void)testEndpointOverride {
//    MPKitBraze *braze = [[MPKitBraze alloc] init];
//
//    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
//                                       @"host":@"https://foo.bar.com",
//                                       @"id":@42,
//                                       @"ABKCollectIDFA":@"true",
//                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
//                                       @"ABKFlushIntervalOptionKey":@"2",
//                                       @"ABKSessionTimeoutKey":@"3",
//                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
//                                       @"ABKCollectIDFA":@"true"
//                                       };
//
//    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
//
//    XCTAssertEqualObjects(@"https://foo.bar.com", [braze getApiEndpoint:@"https://original.com"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/param1", [braze getApiEndpoint:@"https://original.com/param1"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/param1/param2", [braze getApiEndpoint:@"https://original.com/param1/param2"]);
//
//    NSString *testEndpoint;
//    XCTAssertNil([braze getApiEndpoint:testEndpoint]);
//    XCTAssertEqualObjects(@"https://moo.far.com", [braze getApiEndpoint:@"moo.far.com"]);
//    XCTAssertEqualObjects(@"http://moo.far.com", [braze getApiEndpoint:@"http://moo.far.com"]);
//}
//
//- (void)testEndpointOverride2 {
//    MPKitBraze *braze = [[MPKitBraze alloc] init];
//
//    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
//                                       @"host":@"http://foo.bar.com",
//                                       @"id":@42,
//                                       @"ABKCollectIDFA":@"true",
//                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
//                                       @"ABKFlushIntervalOptionKey":@"2",
//                                       @"ABKSessionTimeoutKey":@"3",
//                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
//                                       @"ABKCollectIDFA":@"true"
//                                       };
//
//    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
//
//    XCTAssertEqualObjects(@"http://foo.bar.com", [braze getApiEndpoint:@"https://original.com"]);
//    XCTAssertEqualObjects(@"http://foo.bar.com/param1", [braze getApiEndpoint:@"https://original.com/param1"]);
//    XCTAssertEqualObjects(@"http://foo.bar.com/param1/param2", [braze getApiEndpoint:@"https://original.com/param1/param2"]);
//
//    NSString *testEndpoint;
//    XCTAssertNil([braze getApiEndpoint:testEndpoint]);
//    XCTAssertEqualObjects(@"https://moo.far.com", [braze getApiEndpoint:@"moo.far.com"]);
//    XCTAssertEqualObjects(@"http://moo.far.com", [braze getApiEndpoint:@"http://moo.far.com"]);
//}
//
//- (void)testEndpointOverride3 {
//    MPKitBraze *braze = [[MPKitBraze alloc] init];
//
//    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
//                                       @"host":@"foo.bar.com",
//                                       @"id":@42,
//                                       @"ABKCollectIDFA":@"true",
//                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
//                                       @"ABKFlushIntervalOptionKey":@"2",
//                                       @"ABKSessionTimeoutKey":@"3",
//                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
//                                       @"ABKCollectIDFA":@"true"
//                                       };
//
//    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
//
//    XCTAssertEqualObjects(@"https://foo.bar.com", [braze getApiEndpoint:@"https://original.com"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/param1", [braze getApiEndpoint:@"https://original.com/param1"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/param1/param2", [braze getApiEndpoint:@"https://original.com/param1/param2"]);
//
//
//    NSString *testEndpoint;
//    XCTAssertNil([braze getApiEndpoint:testEndpoint]);
//    XCTAssertEqualObjects(@"https://moo.far.com", [braze getApiEndpoint:@"moo.far.com"]);
//    XCTAssertEqualObjects(@"http://moo.far.com", [braze getApiEndpoint:@"http://moo.far.com"]);
//}
//
//- (void)testEndpointOverride4 {
//    MPKitBraze *braze = [[MPKitBraze alloc] init];
//
//    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
//                                       @"host":@"https://foo.bar.com/baz",
//                                       @"id":@42,
//                                       @"ABKCollectIDFA":@"true",
//                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
//                                       @"ABKFlushIntervalOptionKey":@"2",
//                                       @"ABKSessionTimeoutKey":@"3",
//                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
//                                       @"ABKCollectIDFA":@"true"
//                                       };
//
//    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
//
//    XCTAssertEqualObjects(@"https://foo.bar.com/baz", [braze getApiEndpoint:@"https://original.com"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/baz/param1", [braze getApiEndpoint:@"https://original.com/param1"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/baz/param1/param2", [braze getApiEndpoint:@"https://original.com/param1/param2"]);
//
//
//    NSString *testEndpoint;
//    XCTAssertNil([braze getApiEndpoint:testEndpoint]);
//    XCTAssertEqualObjects(@"https://moo.far.com", [braze getApiEndpoint:@"moo.far.com"]);
//    XCTAssertEqualObjects(@"http://moo.far.com", [braze getApiEndpoint:@"http://moo.far.com"]);
//}
//
//- (void)testEndpointOverride5 {
//    MPKitBraze *braze = [[MPKitBraze alloc] init];
//
//    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
//                                       @"host":@"https://foo.bar.com/baz/baz",
//                                       @"id":@42,
//                                       @"ABKCollectIDFA":@"true",
//                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
//                                       @"ABKFlushIntervalOptionKey":@"2",
//                                       @"ABKSessionTimeoutKey":@"3",
//                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
//                                       @"ABKCollectIDFA":@"true"
//                                       };
//
//    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
//
//    XCTAssertEqualObjects(@"https://foo.bar.com/baz/baz", [braze getApiEndpoint:@"https://original.com"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/baz/baz/param1", [braze getApiEndpoint:@"https://original.com/param1"]);
//    XCTAssertEqualObjects(@"https://foo.bar.com/baz/baz/param1/param2", [braze getApiEndpoint:@"https://original.com/param1/param2"]);
//
//
//    NSString *testEndpoint;
//    XCTAssertNil([braze getApiEndpoint:testEndpoint]);
//    XCTAssertEqualObjects(@"https://moo.far.com", [braze getApiEndpoint:@"moo.far.com"]);
//    XCTAssertEqualObjects(@"http://moo.far.com", [braze getApiEndpoint:@"http://moo.far.com"]);
//}
//
//- (void)testEndpointOverrideNilHost {
//    MPKitBraze *braze = [[MPKitBraze alloc] init];
//
//    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
//                                       @"id":@42,
//                                       @"ABKCollectIDFA":@"true",
//                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
//                                       @"ABKFlushIntervalOptionKey":@"2",
//                                       @"ABKSessionTimeoutKey":@"3",
//                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
//                                       @"ABKCollectIDFA":@"true"
//                                       };
//
//    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
//
//    XCTAssertEqualObjects(@"https://original.com", [braze getApiEndpoint:@"https://original.com"]);
//    XCTAssertEqualObjects(@"https://original.com/param1", [braze getApiEndpoint:@"https://original.com/param1"]);
//    XCTAssertEqualObjects(@"https://original.com/param1/param2", [braze getApiEndpoint:@"https://original.com/param1/param2"]);
//
//
//    NSString *testEndpoint;
//    XCTAssertNil([braze getApiEndpoint:testEndpoint]);
//    XCTAssertEqualObjects(@"moo.far.com", [braze getApiEndpoint:@"moo.far.com"]);
//    XCTAssertEqualObjects(@"http://moo.far.com", [braze getApiEndpoint:@"http://moo.far.com"]);
//}

- (void)testSetMessageDelegate {
    id<BrazeInAppMessageUIDelegate> delegate = (id)[NSObject new];
    
    XCTAssertNil([MPKitBraze inAppMessageControllerDelegate]);
    
    [MPKitBraze setInAppMessageControllerDelegate:delegate];
    
    XCTAssertEqualObjects([MPKitBraze inAppMessageControllerDelegate], delegate);
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    
    dispatch_async(dispatch_get_main_queue(), ^{
        XCTAssertEqualObjects([MPKitBraze inAppMessageControllerDelegate], delegate);
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testStrongMessageDelegate {
    id<BrazeInAppMessageUIDelegate> delegate = (id)[NSObject new];
    
    [MPKitBraze setInAppMessageControllerDelegate:delegate];
    
    delegate = nil;
    
    XCTestExpectation *expectation = [self expectationWithDescription:@"async work"];
    
    dispatch_async(dispatch_get_main_queue(), ^{
        XCTAssertNotNil([MPKitBraze inAppMessageControllerDelegate]);
        [expectation fulfill];
    });
    
    [self waitForExpectationsWithTimeout:1 handler:nil];
}

- (void)testSetDisableNotificationHandling {
    XCTAssertEqual([MPKitBraze shouldDisableNotificationHandling], NO);
    
    [MPKitBraze setShouldDisableNotificationHandling:YES];
    
    XCTAssertEqual([MPKitBraze shouldDisableNotificationHandling], YES);
    
    [MPKitBraze setShouldDisableNotificationHandling:NO];
    
    XCTAssertEqual([MPKitBraze shouldDisableNotificationHandling], NO);
}

- (void)testSetBrazeInstance {
    id testClient = OCMClassMock([Braze class]);

    XCTAssertEqualObjects([MPKitBraze brazeInstance], nil);

    [MPKitBraze setBrazeInstance:testClient];
    
    MPKitBraze *braze = [[MPKitBraze alloc] init];
    
    XCTAssertEqualObjects(braze.brazeInstanceLocal, nil);
    XCTAssertEqualObjects(braze.providerKitInstance, nil);
    XCTAssertEqualObjects([MPKitBraze brazeInstance], testClient);

    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"CustomerId"
                                       };

    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
    
    XCTAssertEqualObjects(braze.brazeInstanceLocal, testClient);
    XCTAssertEqualObjects(braze.providerKitInstance, testClient);
    XCTAssertEqualObjects([MPKitBraze brazeInstance], testClient);
}

- (void)testUserIdCustomerId {
    MPKitBraze *braze = [[MPKitBraze alloc] init];

    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"CustomerId"
                                       };

    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
    
    XCTAssertEqual(braze.configuration[@"userIdentificationType"], @"CustomerId");
}

- (void)testUserIdMPID {
    MPKitBraze *braze = [[MPKitBraze alloc] init];

    NSDictionary *kitConfiguration = @{@"apiKey":@"BrazeID",
                                       @"id":@42,
                                       @"ABKCollectIDFA":@"true",
                                       @"ABKRequestProcessingPolicyOptionKey": @"1",
                                       @"ABKFlushIntervalOptionKey":@"2",
                                       @"ABKSessionTimeoutKey":@"3",
                                       @"ABKMinimumTriggerTimeIntervalKey":@"4",
                                       @"userIdentificationType":@"MPID"
                                       };

    [braze didFinishLaunchingWithConfiguration:kitConfiguration];
    
    XCTAssertEqual(braze.configuration[@"userIdentificationType"], @"MPID");
}

- (void)testlogCommerceEvent {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionClick product:product];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};
    
    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @13.00;
    attributes.tax = @3;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    [[mockClient expect] logCustomEvent:@"eCommerce - click - Item"
                          properties:@{@"Id" : @"1131331343",
                                       @"Item Price" : @"13",
                                       @"Name" : @"product1",
                                       @"Quantity" : @"1",
                                       @"Total Product Amount" : @"13",
                                       @"testKey" : @"testCustomAttValue"
                       }];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogCommerceEventWithBundledProducts {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @1};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionClick product:product];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};

    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @13.00;
    attributes.tax = @3;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    [[mockClient expect] logCustomEvent:@"eCommerce - click"
                          properties:@{@"Attributes" : @{@"testKey" : @"testCustomAttValue"},
                                       @"products" : @[@{
                                           @"Id" : @"1131331343",
                                           @"Item Price" : @"13",
                                           @"Name" : @"product1",
                                           @"Quantity" : @"1",
                                           @"Total Product Amount" : @"13"
                                          }
                                       ]
                       }];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogPurchaseCommerceEvent {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    product.category = @"category1";

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};

    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @13.00;
    attributes.tax = @3;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    [[mockClient expect] logPurchase:@"1131331343"
                            currency:@"USD"
                               price:[@"13" doubleValue]
                            quantity:1
                          properties:@{@"Shipping Amount" : @3,
                                       @"Total Amount" : @13.00,
                                       @"Total Product Amount" : @"13",
                                       @"Tax Amount" : @3,
                                       @"Transaction Id" : @"foo-transaction-id",
                                       @"Name" : @"product1",
                                       @"Category" : @"category1",
                                       @"testKey" : @"testCustomAttValue"
                       }];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogPurchaseCommerceEventSendingProductName {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0,
                          @"replaceSkuWithProductName": @"True"};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    product.category = @"category1";

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};

    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @13.00;
    attributes.tax = @3;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    [[mockClient expect] logPurchase:@"product1"
                            currency:@"USD"
                               price:[@"13" doubleValue]
                            quantity:1
                          properties:@{@"Shipping Amount" : @3,
                                       @"Total Amount" : @13.00,
                                       @"Total Product Amount" : @"13",
                                       @"Tax Amount" : @3,
                                       @"Transaction Id" : @"foo-transaction-id",
                                       @"Name" : @"product1",
                                       @"Category" : @"category1",
                                       @"testKey" : @"testCustomAttValue"
                       }];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogPurchaseCommerceEventWithBundledProducts {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @1};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};

    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @13.00;
    attributes.tax = @3;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    NSDictionary *testResultDict = @{@"Attributes" : @{@"testKey" : @"testCustomAttValue"},
                                     @"Shipping Amount" : @3,
                                     @"Total Amount" : @13.00,
                                     @"Tax Amount" : @3,
                                     @"Transaction Id" : @"foo-transaction-id",
                                     @"products" : @[@{
                                         @"Id" : @"1131331343",
                                         @"Item Price" : @"13",
                                         @"Name" : @"product1",
                                         @"Quantity" : @"1",
                                         @"Total Product Amount" : @"13"
                                        }
                                     ]
    };
    BOOL (^testBlock)(id value) = ^BOOL(id value) {
        if ([value isKindOfClass:[NSDictionary class]]) {
            for (NSString *key in [(NSDictionary *)value allKeys]) {
                if ([key isEqualToString: @"products"]) {
                    NSArray *productArray = (NSArray *)((NSDictionary *)value[key]);
                    for (int i = 0; i < productArray.count; i++) {
                        NSDictionary *productDict = productArray[i];
                        for (NSString *productDictKey in [productDict allKeys]) {
                            if (![productDict[productDictKey] isEqual:testResultDict[key][i][productDictKey]]) {
                                NSLog(@"Invalid Object in Product: %@ Key: %@", productDict, productDictKey);
                                return false;
                            }
                        }
                    }
                }
                if (![(NSDictionary *)value[key] isEqual:testResultDict[key]]) {
                    NSLog(@"Invalid Object in Key: %@", key);
                    return false;
                }
            }
            return true;
        }
        return false;
    };
    
    OCMExpect(([mockClient logPurchase:@"eCommerce - purchase"
                              currency:@"USD"
                                 price:[@"13" doubleValue]
                            properties:[OCMArg checkWithBlock:testBlock]
               ]));
              
    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    OCMVerifyAll(mockClient);

    [mockClient stopMocking];
}

- (void)testlogCommerceEventWithMultipleBundledProducts {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @1};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPProduct *product1 = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    MPProduct *product2 = [[MPProduct alloc] initWithName:@"product2" sku:@"1131331888" quantity:@1 price:@13];
    product2.userDefinedAttributes[@"testKey"] = @"testCustomAttValue";

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase];
    [event addProducts:@[product1, product2]];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};

    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @26.00;
    attributes.tax = @3;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    NSDictionary *testResultDict = @{@"Attributes" : @{@"testKey" : @"testCustomAttValue"},
                                     @"Shipping Amount" : @3,
                                     @"Total Amount" : @26.00,
                                     @"Tax Amount" : @3,
                                     @"Transaction Id" : @"foo-transaction-id",
                                     @"products" : @[@{
                                                         @"Id" : @"1131331343",
                                                         @"Item Price" : @"13",
                                                         @"Name" : @"product1",
                                                         @"Quantity" : @"1",
                                                         @"Total Product Amount" : @"13"
                                                    },
                                                     @{
                                                         @"Id" : @"1131331888",
                                                         @"Item Price" : @"13",
                                                         @"Name" : @"product2",
                                                         @"Quantity" : @"1",
                                                         @"Total Product Amount" : @"13",
                                                         @"Attributes" : @{@"testKey" : @"testCustomAttValue"}
                                                     }
                                     ]
    };
    BOOL (^testBlock)(id value) = ^BOOL(id value) {
        if ([value isKindOfClass:[NSDictionary class]]) {
            for (NSString *key in [(NSDictionary *)value allKeys]) {
                if ([key isEqualToString: @"products"]) {
                    NSArray *productArray = (NSArray *)((NSDictionary *)value[key]);
                    for (int i = 0; i < productArray.count; i++) {
                        NSDictionary *productDict = productArray[i];
                        for (NSString *productDictKey in [productDict allKeys]) {
                            if (![productDict[productDictKey] isEqual:testResultDict[key][i][productDictKey]]) {
                                NSLog(@"Invalid Object in Product: %@ Key: %@", productDict, productDictKey);
                                return false;
                            }
                        }
                    }
                }
                if (![(NSDictionary *)value[key] isEqual:testResultDict[key]]) {
                    NSLog(@"Invalid Object in Key: %@", key);
                    return false;
                }
            }
            return true;
        }
        return false;
    };
    
    OCMExpect(([mockClient logPurchase:@"eCommerce - purchase"
                              currency:@"USD"
                                 price:[@"26" doubleValue]
                            properties:[OCMArg checkWithBlock:testBlock]
               ]));
              
    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    OCMVerifyAll(mockClient);

    [mockClient stopMocking];
}

- (void)testlogPromotionCommerceEventWithBundledProducts {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @1};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPPromotion *promotion = [[MPPromotion alloc] init];
    promotion.promotionId = @"my_promo_1";
    promotion.creative = @"sale_banner_1";
    promotion.name = @"App-wide 50% off sale";
    promotion.position = @"dashboard_bottom";

    MPPromotionContainer *container =
        [[MPPromotionContainer alloc] initWithAction:MPPromotionActionView
                                           promotion:promotion];
    
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithPromotionContainer:container];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};

    [[mockClient expect] logCustomEvent:@"eCommerce - view"
                          properties:@{@"Attributes" : @{@"testKey" : @"testCustomAttValue"},
                                       @"promotions" : @[@{
                                           @"Creative" : @"sale_banner_1",
                                           @"Name" : @"App-wide 50% off sale",
                                           @"Position" : @"dashboard_bottom",
                                           @"Id" : @"my_promo_1"
                                          }
                                       ]
                       }];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogImpressionCommerceEventWithBundledProducts {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @1};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    product.userDefinedAttributes = [@{@"productTestKey" : @"productTestCustomAttValue"} mutableCopy];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithImpressionName:@"Suggested Products List" product:product];
    event.customAttributes = @{@"testKey" : @"testCustomAttValue"};

    [[mockClient expect] logCustomEvent:@"eCommerce - impression"
                          properties:@{@"Attributes" : @{@"testKey" : @"testCustomAttValue"},
                                       @"impressions" : @[@{
                                           @"Product Impression List" : @"Suggested Products List",
                                           @"products" : @[@{
                                               @"Id" : @"1131331343",
                                               @"Item Price" : @"13",
                                               @"Name" : @"product1",
                                               @"Quantity" : @"1",
                                               @"Total Product Amount" : @"13",
                                               @"Attributes" : @{@"productTestKey" : @"productTestCustomAttValue"}
                                              }
                                           ]
                                          }
                                       ]
                       }];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

//- (void)testTypeDetection {
//    MPKitBraze *kit = [[MPKitBraze alloc] init];
//
//    BRZConfiguration *configuration = [[BRZConfiguration alloc] init];
//    Braze *testClient = [[Braze alloc] initWithConfiguration:configuration];
//    id mockClient = OCMPartialMock(testClient);
//    [kit setAppboyInstance:mockClient];
//
//    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);
//
//
//    MPEvent *event = [[MPEvent alloc] initWithName:@"test event" type:MPEventTypeNavigation];
//    event.customAttributes = @{@"foo":@"5.0", @"bar": @"true", @"baz": @"abc", @"qux": @"-3", @"quux": @"1970-01-01T00:00:00Z"};
//
//    [kit setEnableTypeDetection:YES];
//    [[mockClient expect] logCustomEvent:event.name withProperties:@{@"foo":@5.0, @"bar": @YES, @"baz":@"abc", @"qux": @-3, @"quux": [NSDate dateWithTimeIntervalSince1970:0]}];
//
//    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
//
//    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
//
//    [mockClient verify];
//
//    [mockClient stopMocking];
//}
//
//
//- (void)testTypeDetectionDisable {
//    MPKitBraze *kit = [[MPKitBraze alloc] init];
//
//    BRZConfiguration *configuration = [[BRZConfiguration alloc] init];
//    Braze *testClient = [[Braze alloc] initWithConfiguration:configuration];
//    id mockClient = OCMPartialMock(testClient);
//    [kit setAppboyInstance:mockClient];
//
//    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);
//
//
//    MPEvent *event = [[MPEvent alloc] initWithName:@"test event" type:MPEventTypeNavigation];
//    event.customAttributes = @{@"foo":@"5.0", @"bar": @"true", @"baz": @"abc", @"quz": @"-3", @"qux": @"1970-01-01T00:00:00Z"};
//
//    [kit setEnableTypeDetection:NO];
//    [[mockClient expect] logCustomEvent:event.name withProperties:event.customAttributes];
//
//    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
//
//    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
//
//    [mockClient verify];
//
//    [mockClient stopMocking];
//}

- (void)testEventWithEmptyProperties {
    MPKitBraze *kit = [[MPKitBraze alloc] init];

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    XCTAssertEqualObjects(mockClient, [kit brazeInstanceLocal]);


    MPEvent *event = [[MPEvent alloc] initWithName:@"test event" type:MPEventTypeNavigation];
    event.customAttributes = @{};

    [kit setEnableTypeDetection:NO];
    [[mockClient expect] logCustomEvent:event.name];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceAddToCart {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{
        @"useEcommerceRecommendedEvents": @YES,
        @"cartIdAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"EventAttributeClass.Name\",\"value\":\"cart_id\"}]"
    };

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@2 price:@13];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    event.currency = @"USD";
    event.customAttributes = @{@"cart_id": @"cart-123"};

    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return [payload.action isEqualToString:@"add"]
            && [payload.cartId isEqualToString:@"cart-123"]
            && [payload.currency isEqualToString:@"USD"]
            && [payload.source isEqualToString:@"iOS"]
            && payload.products.count == 1
            && [payload.products.firstObject.productId isEqualToString:@"1131331343"]
            && payload.products.firstObject.imageUrl == nil
            && payload.products.firstObject.productUrl == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 1);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommercePurchase {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{
        @"useEcommerceRecommendedEvents": @YES,
        @"subtotalValueAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"EventAttributeClass.Name\",\"value\":\"order_subtotal\"}]"
    };

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    event.currency = @"USD";
    event.customAttributes = @{
        @"total_discounts": @"10.50",
        @"order_subtotal": @"89.99"
    };
    event.transactionAttributes = [[MPTransactionAttributes alloc] init];
    event.transactionAttributes.transactionId = @"order-456";
    event.transactionAttributes.revenue = @13;

    [[mockClient expect] logEcommerceOrderPlaced:[OCMArg checkWithBlock:^BOOL(BRZEcommerceOrderPlacedEvent *payload) {
        return [payload.orderId isEqualToString:@"order-456"]
            && payload.totalValue == 13
            && payload.totalDiscounts.doubleValue == 10.50
            && payload.subtotalValue.doubleValue == 89.99
            && [payload.currency isEqualToString:@"USD"]
            && payload.products.count == 1
            && payload.metadata[@"order_subtotal"] == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 1);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceAddToCartIncludesSubtotalValue {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{
        @"useEcommerceRecommendedEvents": @YES,
        @"subtotalValueAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"EventAttributeClass.Name\",\"value\":\"cart_subtotal\"}]",
        @"cartIdAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"EventAttributeClass.Name\",\"value\":\"cart_id\"}]"
    };

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@2 price:@13];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    event.currency = @"USD";
    event.customAttributes = @{
        @"cart_id": @"cart-123",
        @"cart_subtotal": @"26.00"
    };

    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return [payload.action isEqualToString:@"add"]
            && [payload.cartId isEqualToString:@"cart-123"]
            && payload.subtotalValue.doubleValue == 26.00
            && payload.products.count == 1
            && payload.metadata[@"cart_id"] == nil
            && payload.metadata[@"cart_subtotal"] == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 1);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceMappedCustomAttributes {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{
        @"useEcommerceRecommendedEvents": @YES,
        @"cartIdAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"EventAttributeClass.Name\",\"value\":\"mapped_cart_id\"}]",
        @"checkoutIdAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"EventAttributeClass.Name\",\"value\":\"mapped_checkout_id\"}]",
        @"source": @"mobile_app",
        @"imageUrlAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"ProductAttributeSelector.Name\",\"value\":\"mapped_image_url\"}]",
        @"productUrlAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"ProductAttributeSelector.Name\",\"value\":\"mapped_product_url\"}]"
    };

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    product[@"mapped_image_url"] = @"https://example.com/mapped-image.png";
    product[@"mapped_product_url"] = @"https://example.com/mapped-product";
    product[@"image_url"] = @"https://example.com/unmapped-image.png";
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckout product:product];
    event.currency = @"USD";
    event.customAttributes = @{
        @"mapped_cart_id": @"mapped-cart-1",
        @"mapped_checkout_id": @"mapped-checkout-1"
    };

    [[mockClient expect] logEcommerceCheckoutStarted:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCheckoutStartedEvent *payload) {
        return [payload.cartId isEqualToString:@"mapped-cart-1"]
            && [payload.checkoutId isEqualToString:@"mapped-checkout-1"]
            && [payload.source isEqualToString:@"mobile_app"]
            && [payload.products.firstObject.imageUrl isEqualToString:@"https://example.com/mapped-image.png"]
            && [payload.products.firstObject.productUrl isEqualToString:@"https://example.com/mapped-product"]
            && payload.metadata[@"mapped_cart_id"] == nil
            && payload.metadata[@"mapped_checkout_id"] == nil
            && payload.products.firstObject.metadata[@"mapped_image_url"] == nil
            && payload.products.firstObject.metadata[@"mapped_product_url"] == nil
            && [payload.products.firstObject.metadata[@"image_url"] isEqualToString:@"https://example.com/unmapped-image.png"];
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 1);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceRefund {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"useEcommerceRecommendedEvents": @YES};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionRefund product:product];
    event.currency = @"USD";
    event.customAttributes = @{@"total_discounts": @"5.25"};
    event.transactionAttributes = [[MPTransactionAttributes alloc] init];
    event.transactionAttributes.transactionId = @"order-456";
    event.transactionAttributes.revenue = @13;

    [[mockClient expect] logCustomEvent:@"ecommerce.order_refunded" properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        return [properties[@"order_id"] isEqualToString:@"order-456"]
            && [properties[@"total_discounts"] doubleValue] == 5.25
            && [properties[@"currency"] isEqualToString:@"USD"]
            && [properties[@"source"] isEqualToString:@"iOS"]
            && [properties[@"products"] isKindOfClass:[NSArray class]];
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 1);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceViewDetail {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"useEcommerceRecommendedEvents": @YES};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    product.variant = @"variant-1";
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionViewDetail product:product];
    event.currency = @"EUR";

    [[mockClient expect] logEcommerceProductViewed:[OCMArg checkWithBlock:^BOOL(BRZEcommerceProductViewedEvent *payload) {
        return [payload.productId isEqualToString:@"1131331343"]
            && [payload.variantId isEqualToString:@"variant-1"]
            && [payload.currency isEqualToString:@"EUR"]
            && payload.price == 13;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 1);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceCheckoutUsesSessionIdFallback {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"useEcommerceRecommendedEvents": @YES};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    id mockMParticle = OCMClassMock([MParticle class]);
    id mockSession = OCMClassMock([MParticleSession class]);
    OCMStub([mockSession sessionID]).andReturn(@424242);
    OCMStub([mockMParticle currentSession]).andReturn(mockSession);
    OCMStub([mockMParticle sharedInstance]).andReturn(mockMParticle);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionCheckout product:product];
    event.currency = @"USD";
    event.transactionAttributes = [[MPTransactionAttributes alloc] init];
    event.transactionAttributes.revenue = @13;

    [[mockClient expect] logEcommerceCheckoutStarted:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCheckoutStartedEvent *payload) {
        return [payload.checkoutId isEqualToString:@"424242"]
            && [payload.cartId isEqualToString:@"424242"]
            && payload.products.count == 1;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 1);
    [mockClient verify];
    [mockClient stopMocking];
    [mockMParticle stopMocking];
}

- (void)testRecommendedEcommerceUnsupportedActionFallsBackToLegacy {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"useEcommerceRecommendedEvents": @YES, @"bundleCommerceEventData": @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionClick product:product];

    [[mockClient expect] logCustomEvent:@"eCommerce - click - Item" properties:[OCMArg any]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}


- (void)testMalformedConfigurationAcrossLaunchAndIdentityCallbacks {
    NSArray *keys = @[@"enableTypeDetection", @"forwardScreenViews", @"ABKCollectIDFA",
        @"ABKDisableAutomaticLocationCollectionKey", @"userIdentificationType", @"emailIdentificationType",
        @"subscriptionGroupMapping", @"consentMappingSDK", @"ABKFlushIntervalOptionKey",
        @"ABKRequestProcessingPolicyOptionKey", @"ABKSessionTimeoutKey", @"ABKMinimumTriggerTimeIntervalKey",
        @"bundleCommerceEventData", @"replaceSkuWithProductName", @"useEcommerceRecommendedEvents",
        @"ear", @"eaa", @"eas"];
    NSArray *values = @[[NSNull null], @42, @YES, @[], @{}];
    id client = OCMClassMock([Braze class]);
    id request = OCMClassMock([FilteredMPIdentityApiRequest class]);
    NSDictionary *identities = @{@(MPUserIdentityCustomerId): @"customer", @(MPUserIdentityEmail): @"test@example.com"};
    OCMStub([request userIdentities]).andReturn(identities);
    id user = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([user userId]).andReturn(@42);
    OCMStub([user userIdentities]).andReturn(identities);
    id api = OCMClassMock([MPKitAPI class]);
    OCMStub([api getCurrentUserWithKit:[OCMArg any]]).andReturn(user);

    for (NSNumber *preinitialized in @[@NO, @YES]) {
        [MPKitBraze setBrazeInstance:preinitialized.boolValue ? client : nil];
        for (NSString *key in keys) {
            for (id value in values) {
                MPKitBraze *kit = [[MPKitBraze alloc] init];
                kit.kitApi = api;
                NSDictionary *configuration = @{@"apiKey": @"test-key", key: value};
                XCTAssertNoThrow([kit didFinishLaunchingWithConfiguration:configuration], @"%@ = %@", key, value);
                [kit setBrazeInstanceLocal:client];
                XCTAssertNoThrow([kit start]);
                XCTAssertTrue(kit.started);
                // Exercise the setter used when a running kit receives new configuration.
                kit.configuration = configuration;
                XCTAssertNoThrow([kit onIdentifyComplete:user request:request]);
                XCTAssertNoThrow([kit onLoginComplete:user request:request]);
                XCTAssertNoThrow([kit onLogoutComplete:user request:request]);
                XCTAssertNoThrow([kit onModifyComplete:user request:request]);
                XCTAssertNoThrow([kit setConsentState:nil]);
                XCTAssertNoThrow([kit optionsDictionary]);
                MPEvent *event = [[MPEvent alloc] initWithName:@"test" type:MPEventTypeOther];
                event.customAttributes = @{@"attribute": @"value"};
                XCTAssertNoThrow([kit logBaseEvent:event]);
            }
        }
    }
    [MPKitBraze setBrazeInstance:nil];
}

- (void)testInvalidRequiredConfigurationDoesNotStartBraze {
    for (id value in @[[NSNull null], @42, @YES, @[], @{}, @""]) {
        MPKitBraze *kit = [[MPKitBraze alloc] init];
        MPKitExecStatus *status = [kit didFinishLaunchingWithConfiguration:@{@"apiKey": value}];
        XCTAssertEqual(status.returnCode, MPKitReturnCodeRequirementsNotMet);
        XCTAssertNoThrow([kit start]);
        XCTAssertFalse(kit.started);
        [kit didFinishLaunchingWithConfiguration:@{@"apiKey": @"test-key", @"host": value}];
        XCTAssertNoThrow([kit start]);
        XCTAssertFalse(kit.started);
    }
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    XCTAssertEqual([kit didFinishLaunchingWithConfiguration:@{}].returnCode, MPKitReturnCodeRequirementsNotMet);
    XCTAssertNoThrow([kit didFinishLaunchingWithConfiguration:(id)@[]]);
    XCTAssertFalse(kit.started);
}

- (void)testMalformedIdentitySelectorsDoNotFallBackToCustomerId {
    id client = OCMClassMock([Braze class]);
    BRZUser *brazeUser = OCMClassMock([BRZUser class]);
    OCMStub([client user]).andReturn(brazeUser);
    OCMReject([client changeUser:[OCMArg any]]);
    OCMReject([brazeUser setEmail:[OCMArg any]]);
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    [kit setBrazeInstanceLocal:client];
    for (id value in @[[NSNull null], @42, @YES, @[], @{}, @"", @"unknown"]) {
        kit.configuration = @{@"userIdentificationType": value, @"emailIdentificationType": value};
        NSDictionary *identities = @{@(MPUserIdentityCustomerId): @"customer", @(MPUserIdentityEmail): @"test@example.com"};
        XCTAssertNoThrow([kit updateUser:nil request:identities]);
    }
}

- (void)testMappingValidationRetainsOnlyValidEntries {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    for (id value in @[[NSNull null], @42, @YES, @[], @{}, @"", @"invalid", @"{}", @"[1]", @"[{\"value\":\"x\"}]"]) {
        XCTAssertEqualObjects([kit getSubscriptionGroupIds:value], @{});
    }
    NSString *mapping = @"[null,1,{}, {\"map\":1,\"value\":\"x\"}, {\"map\":\"bad\",\"value\":false}, {\"map\":\"\",\"value\":\"x\"}, {\"map\":\"group\",\"value\":\"group-id\"}]";
    XCTAssertEqualObjects([kit getSubscriptionGroupIds:mapping], (@{@"group": @"group-id"}));
    kit.configuration = @{@"ear": @{@"valid": @"name", @"empty": @"", @"invalid": @42}};
    XCTAssertEqualObjects([kit mappedUserAttributeForKey:@"ear" hash:@"valid"], @"name");
    XCTAssertNil([kit mappedUserAttributeForKey:@"ear" hash:@"empty"]);
    XCTAssertNil([kit mappedUserAttributeForKey:@"ear" hash:@"invalid"]);
}

- (void)testInvalidDateOfBirthDoesNotWriteToBraze {
    id client = OCMClassMock([Braze class]);
    BRZUser *user = OCMClassMock([BRZUser class]);
    OCMStub([client user]).andReturn(user);
    OCMReject([user setDateOfBirth:[OCMArg any]]);
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    [kit setBrazeInstanceLocal:client];
    for (id value in @[@"", @"1", @"null", @"2020-1", @1, @[], @{}, [NSNull null],
        @"2020/01/01", @"2020-01-01extra", @"abcdefghij", @"2023-02-29", @"1500-02-29", @"1900-02-29", @"2020-13-01", @"2020-04-31", @"0000-01-01"]) {
        MPKitExecStatus *status;
        XCTAssertNoThrow(status = [kit setUserAttribute:@"dob" value:value]);
        XCTAssertEqual(status.returnCode, MPKitReturnCodeFail, @"%@", value);
    }
}

- (void)testValidDateOfBirthAndRemoval {
    id client = OCMClassMock([Braze class]);
    BRZUser *user = OCMClassMock([BRZUser class]);
    OCMStub([client user]).andReturn(user);
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    [kit setBrazeInstanceLocal:client];
    for (NSString *value in @[@"0001-01-01", @"1582-10-10", @"2000-02-29", @"2020-02-29", @"2400-02-29"]) {
        OCMExpect([user setDateOfBirth:[OCMArg checkWithBlock:^BOOL(NSDate *date) {
            NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
            formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
            formatter.gregorianStartDate = [NSDate distantPast];
            formatter.dateFormat = @"yyyy-MM-dd";
            return [[formatter stringFromDate:date] isEqualToString:value];
        }]]);
        XCTAssertEqual([kit setUserAttribute:@"dob" value:value].returnCode, MPKitReturnCodeSuccess);
    }
    OCMExpect([user unsetCustomAttributeWithKey:@"dob"]);
    XCTAssertEqual([kit setUserAttribute:@"dob" value:nil].returnCode, MPKitReturnCodeSuccess);
    OCMVerifyAll(user);
}

- (void)testOptOutUnsubscribesWithoutAutomaticResubscription {
    id client = OCMClassMock([Braze class]);
    BRZUser *user = OCMClassMock([BRZUser class]);
    OCMStub([client user]).andReturn(user);
    OCMReject([user setEmailSubscriptionState:BRZUserSubscriptionStateSubscribed]);
    OCMReject([user setEmailSubscriptionState:BRZUserSubscriptionStateOptedIn]);
    OCMExpect([user setEmailSubscriptionState:BRZUserSubscriptionStateUnsubscribed]);
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    [kit setBrazeInstanceLocal:client];
    XCTAssertEqual([kit setOptOut:YES].returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual([kit setOptOut:NO].returnCode, MPKitReturnCodeCannotExecute);
    OCMVerifyAll(user);
    OCMVerify(times(1), [user setEmailSubscriptionState:BRZUserSubscriptionStateUnsubscribed]);
}

- (void)testConsentUsesOnlySuppliedStateAndValidMappings {
    id client = OCMClassMock([Braze class]);
    BRZUser *user = OCMClassMock([BRZUser class]);
    OCMStub([client user]).andReturn(user);
    OCMReject([user setCustomAttributeWithKey:@"$google_ad_user_data" boolValue:YES]);
    OCMExpect([user setCustomAttributeWithKey:@"$google_ad_user_data" boolValue:NO]);
    OCMExpect([user setCustomAttributeWithKey:@"$google_ad_personalization" boolValue:NO]);
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"consentMappingSDK": @"[null,1,{\"map\":true,\"value\":\"google_ad_user_data\"},{\"map\":\"Marketing\",\"value\":\"google_ad_user_data\"},{\"map\":\"marketing\",\"value\":\"google_ad_personalization\"}]"};
    [kit setBrazeInstanceLocal:client];
    MPGDPRConsent *denial = [[MPGDPRConsent alloc] init];
    denial.consented = NO;
    MPConsentState *state = [[MPConsentState alloc] init];
    [state addGDPRConsentState:denial purpose:@"marketing"];
    XCTAssertNoThrow([kit setConsentState:state]);
    OCMVerifyAll(user);
    [kit setConsentState:nil];
    [kit setConsentState:[[MPConsentState alloc] init]];
    OCMVerify(times(1), [user setCustomAttributeWithKey:@"$google_ad_user_data" boolValue:NO]);
    OCMVerify(times(1), [user setCustomAttributeWithKey:@"$google_ad_personalization" boolValue:NO]);
}

- (void)testOptsIntoFilteredConsentReplay {
    XCTAssertTrue([[[MPKitBraze alloc] init] supportsConsentStateReplay]);
}

- (void)testSetUserAttributeArrayCallsSetCustomAttributeArrayWithKeyArray {
    id client = OCMClassMock([Braze class]);
    BRZUser *user = OCMClassMock([BRZUser class]);
    OCMStub([client user]).andReturn(user);
    NSArray<NSString *> *values = @[@"alpha", @"beta"];
    OCMExpect([user setCustomAttributeArrayWithKey:@"tags" array:values]);
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    [kit setBrazeInstanceLocal:client];
    XCTAssertEqual([kit setUserAttribute:@"tags" values:values].returnCode, MPKitReturnCodeSuccess);
    OCMVerifyAll(user);

    id nilClient = OCMClassMock([Braze class]);
    BRZUser *nilUser = OCMClassMock([BRZUser class]);
    OCMStub([nilClient user]).andReturn(nilUser);
    OCMReject([nilUser setCustomAttributeArrayWithKey:OCMOCK_ANY array:OCMOCK_ANY]);
    [kit setBrazeInstanceLocal:nilClient];
    NSArray<NSString *> *nilValues = nil;
    XCTAssertEqual([kit setUserAttribute:@"tags" values:nilValues].returnCode, MPKitReturnCodeFail);
    OCMVerifyAll(nilUser);
}

#pragma mark - App family attribute filtering

/*
 MPIHasher renders the Java String.hashCode polynomial over the lowercased
 attribute name as a signed 32-bit decimal, and the core SDK filters a product's
 built-in fields under the expanded names below. Filtering a real product through
 copyMatchingHashedProperties: leaves the typed accessors returning the value, so
 these cover the kit reading the field rather than the core removing it.
 */
static NSString *const kBrazeTestItemPriceHash = @"536503804";
static NSString *const kBrazeTestIdHash = @"3355";

- (MPProduct *)filteredProductWithHashes:(NSArray<NSString *> *)hashes {
    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    NSMutableDictionary *hashedMap = [[NSMutableDictionary alloc] init];
    for (NSString *hash in hashes) {
        hashedMap[hash] = @0;
    }
    return [product copyMatchingHashedProperties:hashedMap];
}

- (void)testPurchaseOmitsFilteredProductPrice {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [self filteredProductWithHashes:@[kBrazeTestItemPriceHash]];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];

    [[mockClient expect] logPurchase:@"1131331343"
                            currency:@"USD"
                               price:0
                            quantity:1
                          properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        return properties[kMPExpProductUnitPrice] == nil
            && properties[kMPExpProductTotalAmount] == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testBundledPurchaseOmitsDerivedAmountWhenPriceFiltered {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @1};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [self filteredProductWithHashes:@[kBrazeTestItemPriceHash]];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];

    [[mockClient expect] logPurchase:@"eCommerce - purchase"
                            currency:@"USD"
                               price:0
                          properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        NSArray<NSDictionary *> *products = properties[@"products"];
        NSDictionary *productDict = products.firstObject;
        return products.count == 1
            && productDict[kMPExpProductUnitPrice] == nil
            && productDict[kMPExpProductTotalAmount] == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testPurchaseOmitsDerivedAmountWhenQuantityFiltered {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    NSString *quantityHash = [MPKitAPI hashString:kMPExpProductQuantity];
    XCTAssertNotNil(quantityHash);
    MPProduct *product = [self filteredProductWithHashes:@[quantityHash]];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];

    [[mockClient expect] logPurchase:@"1131331343"
                            currency:@"USD"
                               price:13
                            quantity:0
                          properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        return properties[kMPExpProductQuantity] == nil
            && properties[kMPExpProductTotalAmount] == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testUnbundledNonPurchaseOmitsDerivedAmountWhenPriceFiltered {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [self filteredProductWithHashes:@[kBrazeTestItemPriceHash]];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionClick product:product];

    [[mockClient expect] logCustomEvent:@"eCommerce - click - Item"
                             properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        return properties[kMPExpProductUnitPrice] == nil
            && properties[kMPExpProductTotalAmount] == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testUnbundledPurchaseIsolatesPerProductProperties {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *firstProduct = [[MPProduct alloc] initWithName:@"product1" sku:@"sku-1" quantity:@1 price:@10];
    firstProduct.couponCode = @"SAVE10";
    firstProduct[@"item_only"] = @"first-item-value";

    MPProduct *secondProduct = [[MPProduct alloc] initWithName:@"product2" sku:@"sku-2" quantity:@1 price:@20];
    secondProduct.category = @"books";

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase];
    [event addProducts:@[firstProduct, secondProduct]];
    event.customAttributes = @{@"order_source": @"app"};

    [[mockClient expect] logPurchase:@"sku-1"
                            currency:@"USD"
                               price:10
                            quantity:1
                          properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        return [properties[kMPExpProductCouponCode] isEqualToString:@"SAVE10"]
            && [properties[@"item_only"] isEqualToString:@"first-item-value"]
            && [properties[@"order_source"] isEqualToString:@"app"]
            && [properties[kMPExpProductTotalAmount] isEqualToString:@"10"];
    }]];

    [[mockClient expect] logPurchase:@"sku-2"
                            currency:@"USD"
                               price:20
                            quantity:1
                          properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        return properties[kMPExpProductCouponCode] == nil
            && properties[@"item_only"] == nil
            && [properties[kMPExpProductCategory] isEqualToString:@"books"]
            && [properties[@"order_source"] isEqualToString:@"app"]
            && [properties[kMPExpProductTotalAmount] isEqualToString:@"20"];
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, 2);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testPurchaseDropsProductWithFilteredIdentifier {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"bundleCommerceEventData" : @0};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [self filteredProductWithHashes:@[kBrazeTestIdHash]];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.forwardCount, 0);
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceOmitsFilteredProductPrice {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"useEcommerceRecommendedEvents": @YES};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [self filteredProductWithHashes:@[kBrazeTestItemPriceHash]];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    event.currency = @"USD";

    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return payload.products.count == 1
            && payload.products.firstObject.price == 0
            && [payload.totalValue doubleValue] == 0;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceDropsProductWithFilteredIdentifier {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"useEcommerceRecommendedEvents": @YES};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *product = [self filteredProductWithHashes:@[kBrazeTestIdHash]];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    event.currency = @"USD";

    // Rejecting the legacy calls as well, because returning CannotExecute here
    // would send the event through logCustomEvent: instead of dropping it.
    [[mockClient reject] logEcommerceCartUpdated:OCMOCK_ANY];
    [[mockClient reject] logCustomEvent:OCMOCK_ANY properties:OCMOCK_ANY];
    [[mockClient reject] logCustomEvent:OCMOCK_ANY];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.forwardCount, 0);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceTotalExcludesDroppedProducts {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{@"useEcommerceRecommendedEvents": @YES};

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *dropped = [self filteredProductWithHashes:@[kBrazeTestIdHash]];
    MPProduct *forwarded = [[MPProduct alloc] initWithName:@"product2" sku:@"2242442454" quantity:@2 price:@10];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:dropped];
    [event addProduct:forwarded];
    event.currency = @"USD";

    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return payload.products.count == 1
            && [payload.products.firstObject.productId isEqualToString:@"2242442454"]
            && [payload.totalValue doubleValue] == 20;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceURLMappingsRespectBuiltInProductFilters {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{
        @"useEcommerceRecommendedEvents": @YES,
        @"imageUrlAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"ProductAttributeSelector.Name\",\"value\":\"br\"}]",
        @"productUrlAttribute": [NSString stringWithFormat:@"[{\"jsmap\":null,\"map\":null,\"maptype\":\"ProductAttributeSelector.Name\",\"value\":\"%@\"}]", kMPProductCategory]
    };

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *rawProduct = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    rawProduct.brand = @"https://example.com/filtered-brand.png";
    rawProduct.category = @"https://example.com/filtered-category";

    NSString *brandHash = [MPKitAPI hashString:kMPExpProductBrand];
    NSString *categoryHash = [MPKitAPI hashString:kMPExpProductCategory];
    XCTAssertNotNil(brandHash);
    XCTAssertNotNil(categoryHash);
    MPProduct *product = [rawProduct copyMatchingHashedProperties:@{brandHash: @0, categoryHash: @0}];

    MPCommerceEvent *cartEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    cartEvent.currency = @"USD";
    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return payload.products.count == 1
            && payload.products.firstObject.imageUrl == nil
            && payload.products.firstObject.productUrl == nil;
    }]];
    XCTAssertEqual([kit logBaseEvent:cartEvent].returnCode, MPKitReturnCodeSuccess);

    MPCommerceEvent *viewEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionViewDetail product:product];
    viewEvent.currency = @"USD";
    [[mockClient expect] logEcommerceProductViewed:[OCMArg checkWithBlock:^BOOL(BRZEcommerceProductViewedEvent *payload) {
        return payload.imageUrl == nil && payload.productUrl == nil;
    }]];
    XCTAssertEqual([kit logBaseEvent:viewEvent].returnCode, MPKitReturnCodeSuccess);

    MPCommerceEvent *refundEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionRefund product:product];
    refundEvent.currency = @"USD";
    [[mockClient expect] logCustomEvent:@"ecommerce.order_refunded" properties:[OCMArg checkWithBlock:^BOOL(NSDictionary *properties) {
        NSArray<NSDictionary *> *products = properties[@"products"];
        NSDictionary *productDict = products.firstObject;
        return products.count == 1
            && productDict[@"image_url"] == nil
            && productDict[@"product_url"] == nil;
    }]];
    XCTAssertEqual([kit logBaseEvent:refundEvent].returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceURLMappingsRespectCustomAttributeFilters {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{
        @"useEcommerceRecommendedEvents": @YES,
        @"imageUrlAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"ProductAttributeSelector.Name\",\"value\":\"mapped_image_url\"}]",
        @"productUrlAttribute": @"[{\"jsmap\":null,\"map\":null,\"maptype\":\"ProductAttributeSelector.Name\",\"value\":\"mapped_product_url\"}]"
    };

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *rawProduct = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    rawProduct[@"mapped_image_url"] = @"https://example.com/filtered-image.png";
    rawProduct[@"mapped_product_url"] = @"https://example.com/filtered-product";

    NSString *imageHash = [MPKitAPI hashString:@"mapped_image_url"];
    NSString *productURLHash = [MPKitAPI hashString:@"mapped_product_url"];
    XCTAssertNotNil(imageHash);
    XCTAssertNotNil(productURLHash);
    MPProduct *product = [rawProduct copyMatchingHashedProperties:@{imageHash: @0, productURLHash: @0}];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:product];
    event.currency = @"USD";

    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return payload.products.count == 1
            && payload.products.firstObject.imageUrl == nil
            && payload.products.firstObject.productUrl == nil;
    }]];

    MPKitExecStatus *execStatus = [kit logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testRecommendedEcommerceURLMappingsSupportExpandedAndDerivedFilterChecks {
    MPKitBraze *kit = [[MPKitBraze alloc] init];
    kit.configuration = @{
        @"useEcommerceRecommendedEvents": @YES,
        @"imageUrlAttribute": kMPExpProductBrand,
        @"productUrlAttribute": kMPExpProductTotalAmount
    };

    id mockClient = OCMClassMock([Braze class]);
    [kit setBrazeInstanceLocal:mockClient];

    MPProduct *unfilteredProduct = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];
    unfilteredProduct.brand = @"https://example.com/unfiltered-brand.png";

    MPCommerceEvent *unfilteredEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:unfilteredProduct];
    unfilteredEvent.currency = @"USD";
    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return [payload.products.firstObject.imageUrl isEqualToString:@"https://example.com/unfiltered-brand.png"]
            && [payload.products.firstObject.productUrl isEqualToString:@"13"];
    }]];
    XCTAssertEqual([kit logBaseEvent:unfilteredEvent].returnCode, MPKitReturnCodeSuccess);

    NSString *brandHash = [MPKitAPI hashString:kMPExpProductBrand];
    XCTAssertNotNil(brandHash);
    MPProduct *filteredProduct = [unfilteredProduct copyMatchingHashedProperties:@{brandHash: @0, kBrazeTestItemPriceHash: @0}];
    MPCommerceEvent *filteredEvent = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionAddToCart product:filteredProduct];
    filteredEvent.currency = @"USD";
    [[mockClient expect] logEcommerceCartUpdated:[OCMArg checkWithBlock:^BOOL(BRZEcommerceCartUpdatedEvent *payload) {
        return payload.products.firstObject.imageUrl == nil
            && payload.products.firstObject.productUrl == nil;
    }]];
    XCTAssertEqual([kit logBaseEvent:filteredEvent].returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];
    [mockClient stopMocking];
}

@end
