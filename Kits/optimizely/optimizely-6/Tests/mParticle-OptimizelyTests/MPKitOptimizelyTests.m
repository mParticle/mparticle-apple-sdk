#import <XCTest/XCTest.h>
#import "MPKitOptimizely.h"
#import <OCMock/OCMock.h>
#if defined(__has_include) && __has_include(<Optimizely/Optimizely-Swift.h>)
#import <Optimizely/Optimizely-Swift.h>
#else
@import Optimizely;
#endif
#if defined(__has_include) && __has_include(<mParticle_Apple_SDK/mParticle.h>)
@import mParticle_Apple_SDK;
#elif __has_feature(objc_modules)
@import mParticle_Apple_SDK_ObjC;
#else
#import <mParticle_Apple_SDK/mParticle.h>
#endif

static NSString *const oiAPIKey = @"projectId";
static NSString *const oiEventInterval = @"eventInterval";
static NSString *const oiDataFileInterval = @"datafileInterval";
static NSString *const oiuserIdKey = @"userIdField";

static NSString *const oiuserIdCustomerIDValue = @"customerId";
static NSString *const oiuserIdEmailValue = @"email";
static NSString *const oiuserIdMPIDValue = @"mpid";
static NSString *const oiuserIdDeviceStampValue = @"deviceApplicationStamp";

@interface MPKitOptimizely ()
- (NSString *)userIdForOptimizely:(FilteredMParticleUser *)currentUser;
+ (void)resetOptimizelyClient;
- (OptimizelyClient *)createOptimizelyClientWithSDKKey:(NSString *)sdkKey;
- (void)startOptimizelyClient:(OptimizelyClient *)client
                   completion:(void (^)(NSData *data, NSError *error))completion;
- (NSTimeInterval)managedRebindRetryDelayForAttempt:(NSUInteger)attempt;
@end

@interface MPKitOptimizelyTests : XCTestCase
@end

@implementation MPKitOptimizelyTests

- (void)setUp {
    [super setUp];
    [MPKitOptimizely resetOptimizelyClient];
}

- (void)tearDown {
    [MPKitOptimizely resetOptimizelyClient];
    [super tearDown];
}

- (void)testStarted {
    MPKitOptimizely *exampleKit = [[MPKitOptimizely alloc] init];
    XCTestExpectation *notificationExpectation = [self expectationForNotification:mParticleKitDidBecomeActiveNotification object:nil handler:^BOOL(NSNotification * _Nonnull notification) {
        return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
    }];

    [exampleKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"12345", oiEventInterval:@12345}];
    [self waitForExpectations:@[notificationExpectation] timeout:1.0];
    XCTAssertTrue(exampleKit.started);
}

- (void)testLaunch {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
}

- (void)testLaunchWithoutAPIKey {
    NSDictionary *configuration = @{
        @"id":@42,
        oiEventInterval:@23,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeRequirementsNotMet);
}

- (void)testLaunchWithInvalidInterval {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@"scsc",
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
}

- (void)testuserIdForOptimizelyDefaultWithoutUser {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(nil);

    kitInstance.kitApi = mockKitAPI;

    NSString *deviceId = [[[MParticle sharedInstance] identity] deviceApplicationStamp];

    XCTAssertEqualObjects([kitInstance userIdForOptimizely:[mockKitAPI getCurrentUserWithKit:kitInstance]], deviceId);
}

- (void)testuserIdForOptimizelyDefaultWithUser {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    NSString *deviceId = [[[MParticle sharedInstance] identity] deviceApplicationStamp];

    XCTAssertEqualObjects([kitInstance userIdForOptimizely:[mockKitAPI getCurrentUserWithKit:kitInstance]], deviceId);
}

- (void)testuserIdForOptimizelyMPID {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    XCTAssertEqualObjects([kitInstance userIdForOptimizely:[mockKitAPI getCurrentUserWithKit:kitInstance]], @"4");
}

- (void)testuserIdForOptimizelyEmail {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdEmailValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userIdentities]).andReturn(@{
        @(MPUserIdentityEmail):@"test@example.com"
    });

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    XCTAssertEqualObjects([kitInstance userIdForOptimizely:[mockKitAPI getCurrentUserWithKit:kitInstance]], @"test@example.com");
}

- (void)testuserIdForOptimizelyCustomerID {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdCustomerIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userIdentities]).andReturn(@{
        @(MPUserIdentityCustomerId):@"user5560"
    });

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    XCTAssertEqualObjects([kitInstance userIdForOptimizely:[mockKitAPI getCurrentUserWithKit:kitInstance]], @"user5560");
}

- (void)testSetManualClient {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    [MPKitOptimizely setOptimizelyClient:testClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    XCTestExpectation *notificationExpectation = [self expectationForNotification:mParticleKitDidBecomeActiveNotification object:nil handler:^BOOL(NSNotification * _Nonnull notification) {
        return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
    }];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    [self waitForExpectations:@[notificationExpectation] timeout:1.0];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertTrue(kitInstance.started);
    XCTAssertEqualObjects(testClient, [MPKitOptimizely optimizelyClient]);
}

- (void)testSetManualClientFail {
    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    OptimizelyClient *testClient;
    [MPKitOptimizely setOptimizelyClient:testClient];

    XCTAssertNotEqualObjects(testClient, [MPKitOptimizely optimizelyClient]);
}

- (void)testlogEvent {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    MPEvent *event = [[MPEvent alloc] initWithName:@"test" type:MPEventTypeClick];

    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogEventFail {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    MPEvent *event;

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    [[mockClient reject] trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeFail);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogEventWithCustomName {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    MPEvent *event = [[MPEvent alloc] initWithName:@"test" type:MPEventTypeClick];
    [event addCustomFlag:@"testMapping" withKey:MPKitOptimizelyEventName];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogEventWithValue {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    MPEvent *event = [[MPEvent alloc] initWithName:@"test" type:MPEventTypeClick];
    [event addCustomFlag:@"4" withKey:MPKitOptimizelyEventKeyValue];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    NSNumber *testValue = [NSNumber numberWithInt:4];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:@{@"value": testValue} error:[OCMArg anyObjectRef]];

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogEventWithCustomId {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    MPEvent *event = [[MPEvent alloc] initWithName:@"test" type:MPEventTypeClick];
    [event addCustomFlag:@"3" withKey:MPKitOptimizelyEventKeyValue];
    [event addCustomFlag:@"User65656" withKey:MPKitOptimizelyCustomUserId];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    NSNumber *testValue = [NSNumber numberWithInt:3];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:OCMOCK_ANY userId:@"User65656" attributes:OCMOCK_ANY eventTags:@{@"value": testValue} error:[OCMArg anyObjectRef]];

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogCommerceEvent {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"eCommerce - purchase - Item" userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"eCommerce - purchase - Total" userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogCommerceEventWithCustomNameAndRevenue {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @13.00;
    attributes.tax = @3.00;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    [event addCustomFlag:@"testMapping" withKey:MPKitOptimizelyEventName];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary *value) {
        return value[@"revenue"] == nil;
    }] error:[OCMArg anyObjectRef]];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary *value) {
        return [value[@"revenue"] isEqual:@1300];
    }] error:[OCMArg anyObjectRef]];

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testlogCommerceEventWithCustomNameRevenueAndUserId {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"1131331343" quantity:@1 price:@13];

    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"foo-transaction-id";
    attributes.revenue = @13.00;
    attributes.tax = @3.00;
    attributes.shipping = @3;

    event.transactionAttributes = attributes;

    [event addCustomFlag:@"testMapping" withKey:MPKitOptimizelyEventName];
    [event addCustomFlag:@"User65656" withKey:MPKitOptimizelyCustomUserId];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:@"User65656" attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary *value) {
        return value[@"revenue"] == nil;
    }] error:[OCMArg anyObjectRef]];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:@"User65656" attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary *value) {
        return [value[@"revenue"] isEqual:@1300];
    }] error:[OCMArg anyObjectRef]];

    execStatus = [kitInstance logBaseEvent:event];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testVariation {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    [[mockClient expect] activateWithExperimentKey:@"variation" userId:@"4" attributes:OCMOCK_ANY error:nil];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    [kitInstance activateWithExperimentKey:@"variation" customUserId:nil];

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testVariationWithCustomId {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    NSDictionary *configuration = @{
        @"id":@42,
        oiAPIKey:@"274279246429244297",
        oiEventInterval:@23,
        oiuserIdKey:oiuserIdMPIDValue,
        @"as":@{
            @"appId":@"MyAppId"
        }
    };

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];

    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    XCTAssertEqualObjects(mockClient, [MPKitOptimizely optimizelyClient]);

    [[mockClient expect] activateWithExperimentKey:@"variation" userId:@"loser" attributes:OCMOCK_ANY error:nil];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    [kitInstance activateWithExperimentKey:@"variation" customUserId:@"loser"];

    [mockClient verify];

    [mockClient stopMocking];
}

#pragma mark Malformed server configuration

// Server configuration is parsed JSON, so any value can arrive as a number, boolean or container.

- (NSArray *)nonStringValues {
    return @[[NSNull null], @42, @YES, @[], @{}];
}

- (void)testLaunchWithNonStringSDKKeyReportsRequirementsNotMet {
    for (id value in [self nonStringValues]) {
        MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];

        MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:value}];

        XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeRequirementsNotMet, @"projectId of %@ should not start the kit", [value class]);
        XCTAssertFalse(kitInstance.started);
    }
}

- (void)testNonStringUserIdFieldFallsBackToDeviceApplicationStamp {
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);
    OCMStub([mockUser userIdentities]).andReturn(@{
        @(MPUserIdentityCustomerId):@"user5560"
    });

    NSString *deviceId = [[[MParticle sharedInstance] identity] deviceApplicationStamp];

    for (id value in [self nonStringValues]) {
        MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
        kitInstance.configuration = @{oiAPIKey:@"274279246429244297", oiuserIdKey:value};

        XCTAssertEqualObjects([kitInstance userIdForOptimizely:mockUser], deviceId, @"userIdField of %@ should be ignored", [value class]);
    }
}

- (void)testVariationWithNonStringUserIdFieldUsesDeviceApplicationStamp {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    kitInstance.configuration = @{oiAPIKey:@"274279246429244297", oiuserIdKey:@42};

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);

    OCMStub([mockUser userId]).andReturn(@4);

    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);

    kitInstance.kitApi = mockKitAPI;

    NSString *deviceId = [[[MParticle sharedInstance] identity] deviceApplicationStamp];
    [[mockClient expect] activateWithExperimentKey:@"variation" userId:deviceId attributes:OCMOCK_ANY error:nil];

    [kitInstance activateWithExperimentKey:@"variation" customUserId:nil];

    [mockClient verify];

    [mockClient stopMocking];
}

- (void)testLaunchWithEmptySDKKeyReportsRequirementsNotMet {
    for (NSString *emptyKey in @[@"", @"   "]) {
        MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
        MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:emptyKey}];
        XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeRequirementsNotMet);
        XCTAssertFalse(kitInstance.started);
    }
}

- (NSData *)validOptimizelyDatafileForProjectId:(NSString *)projectId eventKey:(NSString *)eventKey {
    NSDictionary *datafile = @{
        @"version": @"4",
        @"projectId": projectId,
        @"accountId": @"1001",
        @"revision": @"1",
        @"anonymizeIP": @YES,
        @"experiments": @[],
        @"audiences": @[],
        @"groups": @[],
        @"attributes": @[],
        @"rollouts": @[],
        @"featureFlags": @[],
        @"events": @[
            @{
                @"id": @"2001",
                @"key": eventKey,
                @"experimentIds": @[]
            }
        ]
    };
    NSError *jsonError = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:datafile options:0 error:&jsonError];
    XCTAssertNil(jsonError);
    XCTAssertNotNil(data);
    return data;
}

- (void)testConfigRefreshRebindsManagedClientOnProjectIdChange {
    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    OptimizelyClient *clientA = [[OptimizelyClient alloc] initWithSdkKey:@"project-a"];
    OptimizelyClient *clientARecovered = [[OptimizelyClient alloc] initWithSdkKey:@"project-a"];
    OptimizelyClient *clientB = [[OptimizelyClient alloc] initWithSdkKey:@"project-b"];
    OptimizelyClient *clientC = [[OptimizelyClient alloc] initWithSdkKey:@"project-c"];
    id mockClientA = OCMPartialMock(clientA);
    id mockClientARecovered = OCMPartialMock(clientARecovered);
    id mockKit = OCMPartialMock(kitInstance);
    __block NSInteger createProjectACalls = 0;
    OCMStub([mockKit createOptimizelyClientWithSDKKey:@"project-a"]).andDo(^(NSInvocation *invocation) {
        createProjectACalls += 1;
        __unsafe_unretained OptimizelyClient *created = (createProjectACalls == 1) ? mockClientA : mockClientARecovered;
        [invocation setReturnValue:&created];
    });
    OCMStub([mockKit createOptimizelyClientWithSDKKey:@"project-b"]).andReturn(clientB);

    NSData *datafileA = [self validOptimizelyDatafileForProjectId:@"1001" eventKey:@"reboundEvent"];
    NSData *datafileB = [self validOptimizelyDatafileForProjectId:@"1002" eventKey:@"reboundEvent"];
    NSData *datafileC = [self validOptimizelyDatafileForProjectId:@"1003" eventKey:@"replacementEvent"];

    __block NSInteger kitStartCalls = 0;
    __block void (^pendingClientBCompletion)(NSData *, NSError *) = nil;
    __block OptimizelyClient *pendingClientB = nil;
    XCTestExpectation *clientBStartInvoked = [self expectationWithDescription:@"clientB start invoked"];
    OCMStub([mockKit startOptimizelyClient:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        kitStartCalls += 1;
        __unsafe_unretained OptimizelyClient *client = nil;
        __unsafe_unretained void (^completion)(NSData *, NSError *) = nil;
        [invocation getArgument:&client atIndex:2];
        [invocation getArgument:&completion atIndex:3];
        if (client == clientB) {
            pendingClientB = client;
            pendingClientBCompletion = [completion copy];
            [clientBStartInvoked fulfill];
            return;
        }
        NSError *startError = nil;
        BOOL loaded = [client startWithDatafile:datafileA doFetchDatafileBackground:NO error:&startError];
        XCTAssertTrue(loaded);
        XCTAssertNil(startError);
        if (completion) {
            completion(datafileA, startError);
        }
    });

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([mockUser userId]).andReturn(@4);
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    kitInstance.kitApi = mockKitAPI;

    MPKitOptimizely *replacementKit = [[MPKitOptimizely alloc] init];
    replacementKit.kitApi = mockKitAPI;
    id mockReplacementKit = OCMPartialMock(replacementKit);
    OCMStub([mockReplacementKit createOptimizelyClientWithSDKKey:@"project-c"]).andReturn(clientC);
    OCMStub([mockReplacementKit startOptimizelyClient:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained OptimizelyClient *client = nil;
        __unsafe_unretained void (^completion)(NSData *, NSError *) = nil;
        [invocation getArgument:&client atIndex:2];
        [invocation getArgument:&completion atIndex:3];
        NSError *startError = nil;
        BOOL loaded = [client startWithDatafile:datafileC doFetchDatafileBackground:NO error:&startError];
        XCTAssertTrue(loaded);
        XCTAssertNil(startError);
        if (completion) {
            completion(datafileC, startError);
        }
    });

    @try {
        [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-a"}];
        XCTAssertEqual([MPKitOptimizely optimizelyClient], mockClientA);
        XCTAssertTrue(kitInstance.started);

        // Refreshing the same projectId preserves the managed client and updates other settings.
        kitInstance.configuration = @{oiAPIKey:@"project-a", oiuserIdKey:oiuserIdMPIDValue};
        XCTAssertEqual([MPKitOptimizely optimizelyClient], mockClientA);
        XCTAssertTrue(kitInstance.started);
        XCTAssertEqual(kitStartCalls, 0);

        // Empty projectId clears the managed client; restoring the same projectId starts and publishes a replacement.
        kitInstance.configuration = @{oiAPIKey:@""};
        XCTAssertNil([MPKitOptimizely optimizelyClient]);
        XCTAssertFalse(kitInstance.started);

        XCTestExpectation *sameProjectRecovery = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                                           object:nil
                                                                          handler:^BOOL(NSNotification *notification) {
            return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
        }];
        kitInstance.configuration = @{oiAPIKey:@"project-a", oiuserIdKey:oiuserIdMPIDValue};
        [self waitForExpectations:@[sameProjectRecovery] timeout:2.0];
        XCTAssertEqual([MPKitOptimizely optimizelyClient], mockClientARecovered);
        XCTAssertNotEqual([MPKitOptimizely optimizelyClient], mockClientA);
        XCTAssertTrue(kitInstance.started);
        XCTAssertEqual(kitStartCalls, 1);

        // Queue an event and a purchase on the main queue before switching projectId, mirroring
        // MPKitContainerExecutionAdapter's main-queue delivery dispatch. Neither client may receive them.
        [[mockClientARecovered reject] trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];
        [[mockClientARecovered reject] activateWithExperimentKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY error:nil];

        __block MPKitExecStatus *queuedEventStatus = nil;
        __block MPKitExecStatus *queuedCommerceStatus = nil;
        MPEvent *queuedEvent = [[MPEvent alloc] initWithName:@"queuedOldProjectEvent" type:MPEventTypeClick];
        MPProduct *product = [[MPProduct alloc] initWithName:@"p1" sku:@"s1" quantity:@1 price:@1.00];
        MPCommerceEvent *queuedCommerce = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
        dispatch_async(dispatch_get_main_queue(), ^{
            queuedEventStatus = [kitInstance logBaseEvent:queuedEvent];
            queuedCommerceStatus = [kitInstance logBaseEvent:queuedCommerce];
        });

        // Switching to a different projectId stops forwarding immediately and starts the replacement
        // once queued main-queue deliveries have drained, staying unready until startup completes.
        kitInstance.configuration = @{oiAPIKey:@"project-b", oiuserIdKey:oiuserIdMPIDValue};
        XCTAssertNil([MPKitOptimizely optimizelyClient]);
        XCTAssertFalse(kitInstance.started);

        [self waitForExpectations:@[clientBStartInvoked] timeout:2.0];

        XCTAssertEqual(queuedEventStatus.returnCode, MPKitReturnCodeFail);
        XCTAssertEqual(queuedEventStatus.forwardCount, 0);
        XCTAssertEqual(queuedCommerceStatus.returnCode, MPKitReturnCodeFail);
        XCTAssertEqual(queuedCommerceStatus.forwardCount, 0);

        // Before startup finishes, the replacement is not published and tracking fails rather than hitting an unstarted client.
        XCTAssertNil([MPKitOptimizely optimizelyClient]);
        XCTAssertFalse(kitInstance.started);
        MPEvent *inFlightEvent = [[MPEvent alloc] initWithName:@"reboundEvent" type:MPEventTypeClick];
        XCTAssertEqual([kitInstance logBaseEvent:inFlightEvent].returnCode, MPKitReturnCodeFail);

        // Complete real OptimizelyClient startup with a valid v4 datafile and verify real tracking succeeds without stubbing trackWithEventKey:.
        XCTestExpectation *reboundNotification = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                                           object:nil
                                                                          handler:^BOOL(NSNotification *notification) {
            return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
        }];
        NSError *clientBStartError = nil;
        BOOL clientBLoaded = [pendingClientB startWithDatafile:datafileB doFetchDatafileBackground:NO error:&clientBStartError];
        XCTAssertTrue(clientBLoaded);
        XCTAssertNil(clientBStartError);
        XCTAssertNotNil(pendingClientBCompletion);
        if (pendingClientBCompletion) {
            pendingClientBCompletion(datafileB, clientBStartError);
        }

        [self waitForExpectations:@[reboundNotification] timeout:2.0];

        XCTAssertEqual([MPKitOptimizely optimizelyClient], clientB);
        XCTAssertTrue(kitInstance.started);

        MPEvent *reboundEvent = [[MPEvent alloc] initWithName:@"reboundEvent" type:MPEventTypeClick];
        MPKitExecStatus *eventStatus = [kitInstance logBaseEvent:reboundEvent];
        XCTAssertEqual(eventStatus.returnCode, MPKitReturnCodeSuccess);

        // A new kit instance launching with a new projectId (e.g. after consent re-grant) starts and binds cleanly.
        XCTestExpectation *replacementNotification = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                                               object:nil
                                                                              handler:^BOOL(NSNotification *notification) {
            return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
        }];
        MPKitExecStatus *replacementStatus = [replacementKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-c", oiuserIdKey:oiuserIdMPIDValue}];
        XCTAssertEqual(replacementStatus.returnCode, MPKitReturnCodeSuccess);
        [self waitForExpectations:@[replacementNotification] timeout:2.0];

        XCTAssertTrue(replacementKit.started);
        XCTAssertEqual([MPKitOptimizely optimizelyClient], clientC);
        MPEvent *replacementEvent = [[MPEvent alloc] initWithName:@"replacementEvent" type:MPEventTypeClick];
        XCTAssertEqual([replacementKit logBaseEvent:replacementEvent].returnCode, MPKitReturnCodeSuccess);

        [mockClientARecovered verify];
    } @finally {
        [mockReplacementKit stopMocking];
        [mockKitAPI stopMocking];
        [mockKit stopMocking];
        [mockClientARecovered stopMocking];
        [mockClientA stopMocking];
    }
}

- (void)testConfigRefreshStartupFailureKeepsKitStoppedAndRetriesAutomatically {
    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    id mockKit = OCMPartialMock(kitInstance);
    OCMStub([mockKit managedRebindRetryDelayForAttempt:0]).andReturn(0.01);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([mockUser userId]).andReturn(@4);
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    kitInstance.kitApi = mockKitAPI;

    NSData *datafileB = [self validOptimizelyDatafileForProjectId:@"1002" eventKey:@"retryEvent"];
    __block NSInteger startAttempts = 0;
    XCTestExpectation *firstAttemptFailed = [self expectationWithDescription:@"first startup attempt failed"];
    OCMStub([mockKit startOptimizelyClient:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        startAttempts += 1;
        __unsafe_unretained OptimizelyClient *client = nil;
        __unsafe_unretained void (^completion)(NSData *, NSError *) = nil;
        [invocation getArgument:&client atIndex:2];
        [invocation getArgument:&completion atIndex:3];
        if (startAttempts == 1) {
            NSError *startError = [NSError errorWithDomain:@"OptimizelyError" code:503 userInfo:nil];
            if (completion) {
                completion(nil, startError);
            }
            // Verify kit remains stopped and unready immediately after the transient failure.
            XCTAssertNil([MPKitOptimizely optimizelyClient]);
            XCTAssertFalse(kitInstance.started);
            MPEvent *failedEvent = [[MPEvent alloc] initWithName:@"retryEvent" type:MPEventTypeClick];
            XCTAssertEqual([kitInstance logBaseEvent:failedEvent].returnCode, MPKitReturnCodeFail);
            [firstAttemptFailed fulfill];
            return;
        }
        NSError *startError = nil;
        BOOL loaded = [client startWithDatafile:datafileB doFetchDatafileBackground:NO error:&startError];
        XCTAssertTrue(loaded);
        XCTAssertNil(startError);
        if (completion) {
            completion(datafileB, startError);
        }
    });

    @try {
        [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-a", oiuserIdKey:oiuserIdMPIDValue}];
        XCTAssertTrue(kitInstance.started);

        // First startup attempt fails transiently; the kit retries automatically without another
        // setConfiguration: call and publishes readiness once startup succeeds.
        XCTestExpectation *retryNotification = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                                         object:nil
                                                                        handler:^BOOL(NSNotification *notification) {
            return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
        }];
        kitInstance.configuration = @{oiAPIKey:@"project-b", oiuserIdKey:oiuserIdMPIDValue};
        [self waitForExpectations:@[firstAttemptFailed, retryNotification] timeout:2.0];

        XCTAssertEqual(startAttempts, 2);
        XCTAssertNotNil([MPKitOptimizely optimizelyClient]);
        XCTAssertTrue(kitInstance.started);
        MPEvent *retryEvent = [[MPEvent alloc] initWithName:@"retryEvent" type:MPEventTypeClick];
        XCTAssertEqual([kitInstance logBaseEvent:retryEvent].returnCode, MPKitReturnCodeSuccess);
    } @finally {
        [mockKitAPI stopMocking];
        [mockKit stopMocking];
    }
}

- (void)testEmptyConfigRefreshFollowedByDifferentProjectIdRecovers {
    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    id mockKit = OCMPartialMock(kitInstance);
    NSData *datafileB = [self validOptimizelyDatafileForProjectId:@"1002" eventKey:@"recoveredEvent"];
    OCMStub([mockKit startOptimizelyClient:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained OptimizelyClient *client = nil;
        __unsafe_unretained void (^completion)(NSData *, NSError *) = nil;
        [invocation getArgument:&client atIndex:2];
        [invocation getArgument:&completion atIndex:3];
        NSError *startError = nil;
        BOOL loaded = [client startWithDatafile:datafileB doFetchDatafileBackground:NO error:&startError];
        XCTAssertTrue(loaded);
        XCTAssertNil(startError);
        if (completion) {
            completion(datafileB, startError);
        }
    });

    @try {
        [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-a"}];
        OptimizelyClient *firstClient = [MPKitOptimizely optimizelyClient];
        XCTAssertNotNil(firstClient);
        XCTAssertTrue(kitInstance.started);

        kitInstance.configuration = @{oiAPIKey:@""};
        XCTAssertNil([MPKitOptimizely optimizelyClient]);
        XCTAssertFalse(kitInstance.started);

        XCTestExpectation *reboundNotification = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                                           object:nil
                                                                          handler:^BOOL(NSNotification *notification) {
            return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
        }];
        kitInstance.configuration = @{oiAPIKey:@"project-b"};
        [self waitForExpectations:@[reboundNotification] timeout:2.0];

        OptimizelyClient *reboundClient = [MPKitOptimizely optimizelyClient];
        XCTAssertNotNil(reboundClient);
        XCTAssertNotEqual(reboundClient, firstClient);
        XCTAssertTrue(kitInstance.started);
    } @finally {
        [mockKit stopMocking];
    }
}

- (void)testCommerceEventRevenueRoundingAndSingleCustomConversion {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"274279246429244297", oiuserIdKey:oiuserIdMPIDValue}];

    MPProduct *product = [[MPProduct alloc] initWithName:@"product1" sku:@"sku1" quantity:@1 price:@0.53];
    MPCommerceEvent *event = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    MPTransactionAttributes *attributes = [[MPTransactionAttributes alloc] init];
    attributes.transactionId = @"tx-53";
    attributes.revenue = @0.53;
    event.transactionAttributes = attributes;
    [event addCustomFlag:@"purchaseConversion" withKey:MPKitOptimizelyEventName];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([mockUser userId]).andReturn(@4);
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    kitInstance.kitApi = mockKitAPI;

    __block NSUInteger trackCount = 0;
    __block BOOL sawRevenue53 = NO;
    OCMStub([mockClient trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]]).andDo(^(NSInvocation *invocation) {
        trackCount += 1;
        __unsafe_unretained NSString *eventKey = nil;
        __unsafe_unretained NSDictionary *tags = nil;
        [invocation getArgument:&eventKey atIndex:2];
        [invocation getArgument:&tags atIndex:5];
        XCTAssertEqualObjects(eventKey, @"purchaseConversion");
        if (tags[@"revenue"] != nil) {
            XCTAssertEqualObjects(tags[@"revenue"], @53);
            sawRevenue53 = YES;
        }
    }).andReturn(YES);

    MPKitExecStatus *execStatus = [kitInstance logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual(execStatus.forwardCount, trackCount);
    XCTAssertTrue(sawRevenue53);
    XCTAssertGreaterThanOrEqual(trackCount, 2);

    [mockClient stopMocking];
}

- (void)testTrackErrorReturnsFailAndDoesNotIncrementForwardCount {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"274279246429244297", oiuserIdKey:oiuserIdMPIDValue}];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([mockUser userId]).andReturn(@4);
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    kitInstance.kitApi = mockKitAPI;

    NSError *trackError = [NSError errorWithDomain:@"OptimizelyError" code:42 userInfo:nil];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(NO)] trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg setTo:trackError]];

    MPEvent *event = [[MPEvent alloc] initWithName:@"failingEvent" type:MPEventTypeClick];
    MPKitExecStatus *eventStatus = [kitInstance logBaseEvent:event];
    XCTAssertEqual(eventStatus.returnCode, MPKitReturnCodeFail);

    MPProduct *product = [[MPProduct alloc] initWithName:@"p1" sku:@"s1" quantity:@1 price:@1.00];
    MPCommerceEvent *commerce = [[MPCommerceEvent alloc] initWithAction:MPCommerceEventActionPurchase product:product];
    [commerce addCustomFlag:@"purchaseConversion" withKey:MPKitOptimizelyEventName];
    OCMStub([mockClient trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg setTo:trackError]]).andReturn(NO);

    MPKitExecStatus *commerceStatus = [kitInstance logBaseEvent:commerce];
    XCTAssertEqual(commerceStatus.returnCode, MPKitReturnCodeFail);
    XCTAssertEqual(commerceStatus.forwardCount, 0);

    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testEventValueFlagTakesPrecedenceOverCustomValueAttributeAndEmptyUserIdList {
    OptimizelyClient *testClient = [[OptimizelyClient alloc] initWithSdkKey:@"test"];
    id mockClient = OCMPartialMock(testClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"274279246429244297", oiuserIdKey:oiuserIdMPIDValue}];

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([mockUser userId]).andReturn(@4);
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    kitInstance.kitApi = mockKitAPI;

    MPEvent *event = [[MPEvent alloc] initWithName:@"metricEvent" type:MPEventTypeClick];
    event.customAttributes = @{@"value": @"override-attempt", @"extra": @"kept"};
    [event addCustomFlag:@"12.5" withKey:MPKitOptimizelyEventKeyValue];
    [event addCustomFlags:@[] withKey:MPKitOptimizelyCustomUserId];

    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"metricEvent" userId:@"4" attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary *tags) {
        return [tags[@"value"] isEqualToString:@"override-attempt"] && [tags[@"extra"] isEqualToString:@"kept"];
    }] error:[OCMArg anyObjectRef]];

    MPKitExecStatus *execStatus = [kitInstance logBaseEvent:event];
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testManualClientRecoversStoppedKitAndPostsActivationNotification {
    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-a"}];
    XCTAssertTrue(kitInstance.started);

    // Invalid configuration stops the managed kit.
    kitInstance.configuration = @{oiAPIKey:@""};
    XCTAssertFalse(kitInstance.started);
    XCTAssertNil([MPKitOptimizely optimizelyClient]);

    // Install a manual client and refresh valid configuration: kit must recover started=YES and notify.
    OptimizelyClient *manualClient = [[OptimizelyClient alloc] initWithSdkKey:@"manual-key"];
    id mockClient = OCMPartialMock(manualClient);
    [MPKitOptimizely setOptimizelyClient:mockClient];

    XCTestExpectation *activated = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                             object:nil
                                                            handler:^BOOL(NSNotification *notification) {
        return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
    }];

    kitInstance.configuration = @{oiAPIKey:@"project-b", oiuserIdKey:oiuserIdMPIDValue};
    [self waitForExpectations:@[activated] timeout:2.0];

    XCTAssertTrue(kitInstance.started);
    XCTAssertEqual([MPKitOptimizely optimizelyClient], mockClient);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([mockUser userId]).andReturn(@7);
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    kitInstance.kitApi = mockKitAPI;

    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"recoveredEvent" userId:@"7" attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];
    MPEvent *event = [[MPEvent alloc] initWithName:@"recoveredEvent" type:MPEventTypeClick];
    XCTAssertEqual([kitInstance logBaseEvent:event].returnCode, MPKitReturnCodeSuccess);

    [mockClient verify];
    [mockClient stopMocking];
}

- (void)testCompetingInstancesRefreshBeforeLaunchAndOlderTeardownPreserveActiveOwner {
    // 1. Refresh arriving before queued launch keeps the newer configuration and client.
    MPKitOptimizely *refreshFirst = [[MPKitOptimizely alloc] init];
    refreshFirst.configuration = @{oiAPIKey:@"project-new", oiuserIdKey:oiuserIdMPIDValue};
    OptimizelyClient *newProjectClient = [MPKitOptimizely optimizelyClient];
    XCTAssertNotNil(newProjectClient);

    MPKitExecStatus *queuedLaunchStatus = [refreshFirst didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-stale"}];
    XCTAssertEqual(queuedLaunchStatus.returnCode, MPKitReturnCodeSuccess);
    XCTAssertEqual([MPKitOptimizely optimizelyClient], newProjectClient);
    XCTAssertEqualObjects(refreshFirst.configuration[oiAPIKey], @"project-new");

    [MPKitOptimizely resetOptimizelyClient];

    // 2. Competing newer instance supersedes older instance; older launch/refresh/dealloc cannot overwrite or erase it.
    OptimizelyClient *survivingClient = nil;
    MPKitOptimizely *newerKit = nil;
    @autoreleasepool {
        MPKitOptimizely *olderKit = [[MPKitOptimizely alloc] init];
        newerKit = [[MPKitOptimizely alloc] init];

        [olderKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-active", oiuserIdKey:oiuserIdEmailValue}];
        [newerKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-active", oiuserIdKey:oiuserIdMPIDValue}];
        survivingClient = [MPKitOptimizely optimizelyClient];
        XCTAssertNotNil(survivingClient);

        // Stale launch and stale refresh on olderKit must be rejected.
        MPKitExecStatus *staleStatus = [olderKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-active", oiuserIdKey:oiuserIdCustomerIDValue}];
        XCTAssertEqual(staleStatus.returnCode, MPKitReturnCodeUnavailable);
        XCTAssertFalse(olderKit.started);

        olderKit.configuration = @{oiAPIKey:@"project-active", oiuserIdKey:oiuserIdCustomerIDValue};
        XCTAssertFalse(olderKit.started);
        XCTAssertEqual([MPKitOptimizely optimizelyClient], survivingClient);
        XCTAssertEqualObjects(newerKit.configuration[oiuserIdKey], oiuserIdMPIDValue);
    }
    // olderKit deallocated above; active client and newerKit remain intact.
    XCTAssertEqual([MPKitOptimizely optimizelyClient], survivingClient);
    XCTAssertTrue(newerKit.started);

    // 3. Re-creation after container drops wrapperInstance (e.g. consent revoke + re-grant) reuses the existing client for the same SDK key.
    @autoreleasepool {
        MPKitOptimizely *recreated = [[MPKitOptimizely alloc] init];
        MPKitExecStatus *relaunchStatus = [recreated didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-active"}];
        XCTAssertEqual(relaunchStatus.returnCode, MPKitReturnCodeSuccess);
        XCTAssertEqual([MPKitOptimizely optimizelyClient], survivingClient);
    }
    XCTAssertEqual([MPKitOptimizely optimizelyClient], survivingClient);
}

- (void)testTransientFilterInactiveDoesNotClearSharedClient {
    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-filter", oiuserIdKey:oiuserIdMPIDValue}];
    OptimizelyClient *initialClient = [MPKitOptimizely optimizelyClient];
    XCTAssertNotNil(initialClient);
    XCTAssertTrue(kitInstance.started);

    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    OCMStub([mockUser userId]).andReturn(@9);
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    kitInstance.kitApi = mockKitAPI;

    __block BOOL kitActive = YES;
    id mockMParticle = OCMPartialMock([MParticle sharedInstance]);
    [[[mockMParticle stub] andDo:^(NSInvocation *invocation) {
        BOOL active = kitActive;
        [invocation setReturnValue:&active];
    }] isKitActive:[MPKitOptimizely kitCode]];

    id mockClient = OCMPartialMock(initialClient);
    __block NSInteger activateCallCount = 0;
    [[[mockClient stub] andDo:^(NSInvocation *invocation) {
        activateCallCount += 1;
        __unsafe_unretained NSString *variation = @"variation-a";
        [invocation setReturnValue:&variation];
    }] activateWithExperimentKey:@"exp-filter" userId:@"9" attributes:OCMOCK_ANY error:nil];

    @try {
        // Register the wrapper while eligible.
        XCTAssertEqual([kitInstance providerKitInstance], kitInstance);

        // Transient filter makes isKitActive: return NO: suppress activation without clearing state.
        kitActive = NO;
        XCTAssertNil([kitInstance providerKitInstance]);
        XCTAssertNil([kitInstance activateWithExperimentKey:@"exp-filter" customUserId:nil]);
        XCTAssertEqual(activateCallCount, 0);
        XCTAssertEqual([MPKitOptimizely optimizelyClient], initialClient);
        XCTAssertTrue(kitInstance.started);

        // Restoring eligibility resumes activation and event forwarding on the surviving client.
        kitActive = YES;
        XCTAssertEqual([kitInstance providerKitInstance], kitInstance);
        XCTAssertEqualObjects([kitInstance activateWithExperimentKey:@"exp-filter" customUserId:nil], @"variation-a");
        XCTAssertEqual(activateCallCount, 1);

        [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"resumedEvent" userId:@"9" attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];
        MPEvent *resumedEvent = [[MPEvent alloc] initWithName:@"resumedEvent" type:MPEventTypeClick];
        MPKitExecStatus *resumedStatus = [kitInstance logBaseEvent:resumedEvent];
        XCTAssertEqual(resumedStatus.returnCode, MPKitReturnCodeSuccess);
        [mockClient verify];
    } @finally {
        [mockClient stopMocking];
        [mockMParticle stopMocking];
        [mockKitAPI stopMocking];
    }
}

- (void)testSetConfigurationRestartDoesNotCallIsKitActiveSynchronously {
    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    id mockKit = OCMPartialMock(kitInstance);
    NSData *datafile = [self validOptimizelyDatafileForProjectId:@"1001" eventKey:@"reenterEvent"];
    OCMStub([mockKit startOptimizelyClient:OCMOCK_ANY completion:OCMOCK_ANY]).andDo(^(NSInvocation *invocation) {
        __unsafe_unretained OptimizelyClient *client = nil;
        __unsafe_unretained void (^completion)(NSData *, NSError *) = nil;
        [invocation getArgument:&client atIndex:2];
        [invocation getArgument:&completion atIndex:3];
        NSError *startError = nil;
        BOOL loaded = [client startWithDatafile:datafile doFetchDatafileBackground:NO error:&startError];
        XCTAssertTrue(loaded);
        XCTAssertNil(startError);
        if (completion) {
            completion(datafile, startError);
        }
    });

    [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-reenter", oiuserIdKey:oiuserIdMPIDValue}];
    XCTAssertTrue(kitInstance.started);

    __block BOOL kitActive = YES;
    __block BOOL inSetConfiguration = NO;
    __block NSInteger isKitActiveCallsDuringSetConfig = 0;
    __block NSInteger isKitActiveCallsAfterSetConfig = 0;
    id mockMParticle = OCMPartialMock([MParticle sharedInstance]);
    [[[mockMParticle stub] andDo:^(NSInvocation *invocation) {
        if (inSetConfiguration) {
            isKitActiveCallsDuringSetConfig += 1;
        } else {
            isKitActiveCallsAfterSetConfig += 1;
        }
        BOOL active = kitActive;
        [invocation setReturnValue:&active];
    }] isKitActive:[MPKitOptimizely kitCode]];

    @try {
        // Register the wrapper via providerKitInstance so _registeredInContainer is YES.
        XCTAssertEqual([kitInstance providerKitInstance], kitInstance);

        // Stop the kit with an invalid configuration.
        kitInstance.configuration = @{oiAPIKey:@""};
        XCTAssertFalse(kitInstance.started);

        // Restarting while filtered out must neither call isKitActive: synchronously nor notify.
        kitActive = NO;
        __block NSInteger filteredNotifications = 0;
        id observer = [[NSNotificationCenter defaultCenter] addObserverForName:mParticleKitDidBecomeActiveNotification
                                                                        object:nil
                                                                         queue:nil
                                                                    usingBlock:^(NSNotification *notification) {
            if ([notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]]) {
                filteredNotifications += 1;
            }
        }];
        @try {
            isKitActiveCallsAfterSetConfig = 0;
            inSetConfiguration = YES;
            kitInstance.configuration = @{oiAPIKey:@"project-reenter", oiuserIdKey:oiuserIdMPIDValue};
            inSetConfiguration = NO;
            XCTAssertEqual(isKitActiveCallsDuringSetConfig, 0);

            XCTestExpectation *drain = [self expectationWithDescription:@"drain main queue while filtered"];
            dispatch_async(dispatch_get_main_queue(), ^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    [drain fulfill];
                });
            });
            [self waitForExpectations:@[drain] timeout:2.0];
            XCTAssertEqual(filteredNotifications, 0);
            XCTAssertEqual(isKitActiveCallsAfterSetConfig, 1);
        } @finally {
            [[NSNotificationCenter defaultCenter] removeObserver:observer];
        }

        // Stop again, restore eligibility, and verify restart defers isKitActive: off setConfiguration: and notifies.
        kitInstance.configuration = @{oiAPIKey:@""};
        XCTAssertFalse(kitInstance.started);

        kitActive = YES;
        isKitActiveCallsAfterSetConfig = 0;
        XCTestExpectation *activated = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                                 object:nil
                                                                handler:^BOOL(NSNotification *notification) {
            return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
        }];

        inSetConfiguration = YES;
        kitInstance.configuration = @{oiAPIKey:@"project-reenter", oiuserIdKey:oiuserIdMPIDValue};
        inSetConfiguration = NO;
        XCTAssertEqual(isKitActiveCallsDuringSetConfig, 0);

        [self waitForExpectations:@[activated] timeout:2.0];
        XCTAssertTrue(kitInstance.started);
        XCTAssertEqual(isKitActiveCallsDuringSetConfig, 0);
        XCTAssertEqual(isKitActiveCallsAfterSetConfig, 1);
    } @finally {
        [mockMParticle stopMocking];
        [mockKit stopMocking];
    }
}

@end
