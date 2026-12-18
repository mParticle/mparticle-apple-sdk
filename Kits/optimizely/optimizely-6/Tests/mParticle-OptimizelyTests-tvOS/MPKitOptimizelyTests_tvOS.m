#import <XCTest/XCTest.h>
#import "MPKitOptimizely.h"
#import <OCMock/OCMock.h>

#if defined(__has_include) && __has_include(<Optimizely/Optimizely-Swift.h>)
#import <Optimizely/Optimizely-Swift.h>
#elif defined(__has_include) && __has_include(<Optimizely-Swift.h>)
#import "Optimizely-Swift.h"
#elif defined(__has_include) && __has_include(<Optimizely/Optimizely.h>)
#import <Optimizely/Optimizely.h>
#elif defined(__has_include) && __has_include(<Optimizely.h>)
#import "Optimizely.h"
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

@end

@interface MPKitOptimizelyTests_tvOS : XCTestCase

@end

@implementation MPKitOptimizelyTests_tvOS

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
    
    MPKitExecStatus *execStatus = [kitInstance didFinishLaunchingWithConfiguration:configuration];
    
    XCTAssertEqual(execStatus.returnCode, MPKitReturnCodeSuccess);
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
    [event addCustomFlag:@"3" withKey:MPKitOptimizelyEventKeyValue];
    
    MPKitAPI *kitAPI = [[MPKitAPI alloc] init];
    id mockKitAPI = OCMPartialMock(kitAPI);
    id mockUser = OCMClassMock([FilteredMParticleUser class]);
    
    OCMStub([mockUser userId]).andReturn(@4);
    
    OCMStub([mockKitAPI getCurrentUserWithKit:OCMOCK_ANY]).andReturn(mockUser);
    
    kitInstance.kitApi = mockKitAPI;
    
    NSNumber *testValue = [NSNumber numberWithInt:3];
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
    
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary<NSString *, NSString *> *value) {
        return value[@"revenue"] == nil;
    }] error:[OCMArg anyObjectRef]];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary<NSString *, NSString *> *value) {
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
    
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:@"User65656" attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary<NSString *, NSString *> *value)
    {
        return value[@"revenue"] == nil;
    }] error:[OCMArg anyObjectRef]];
    [[[mockClient expect] andReturnValue:OCMOCK_VALUE(YES)] trackWithEventKey:@"testMapping" userId:@"User65656" attributes:OCMOCK_ANY eventTags:[OCMArg checkWithBlock:^BOOL(NSDictionary<NSString *, NSString *> *value)
    {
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
    OptimizelyClient *clientB = [[OptimizelyClient alloc] initWithSdkKey:@"project-b"];
    OptimizelyClient *clientC = [[OptimizelyClient alloc] initWithSdkKey:@"project-c"];
    id mockClientA = OCMPartialMock(clientA);
    id mockKit = OCMPartialMock(kitInstance);
    OCMStub([mockKit createOptimizelyClientWithSDKKey:@"project-a"]).andReturn(mockClientA);
    OCMStub([mockKit createOptimizelyClientWithSDKKey:@"project-b"]).andReturn(clientB);

    NSData *datafileB = [self validOptimizelyDatafileForProjectId:@"1002" eventKey:@"reboundEvent"];
    NSData *datafileC = [self validOptimizelyDatafileForProjectId:@"1003" eventKey:@"replacementEvent"];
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

        // Queue an event and a purchase on the main queue before switching projectId, mirroring
        // MPKitContainerExecutionAdapter's main-queue delivery dispatch. Neither client may receive them.
        [[mockClientA reject] trackWithEventKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY eventTags:OCMOCK_ANY error:[OCMArg anyObjectRef]];
        [[mockClientA reject] activateWithExperimentKey:OCMOCK_ANY userId:OCMOCK_ANY attributes:OCMOCK_ANY error:nil];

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
        // once queued main-queue deliveries have drained.
        XCTestExpectation *reboundNotification = [self expectationForNotification:mParticleKitDidBecomeActiveNotification
                                                                           object:nil
                                                                          handler:^BOOL(NSNotification *notification) {
            return [notification.userInfo[mParticleKitInstanceKey] isEqual:[MPKitOptimizely kitCode]];
        }];

        kitInstance.configuration = @{oiAPIKey:@"project-b", oiuserIdKey:oiuserIdMPIDValue};
        XCTAssertNil([MPKitOptimizely optimizelyClient]);
        XCTAssertFalse(kitInstance.started);

        [self waitForExpectations:@[reboundNotification] timeout:2.0];

        XCTAssertEqual(queuedEventStatus.returnCode, MPKitReturnCodeFail);
        XCTAssertEqual(queuedEventStatus.forwardCount, 0);
        XCTAssertEqual(queuedCommerceStatus.returnCode, MPKitReturnCodeFail);
        XCTAssertEqual(queuedCommerceStatus.forwardCount, 0);

        XCTAssertEqual([MPKitOptimizely optimizelyClient], clientB);
        XCTAssertTrue(kitInstance.started);

        // Real OptimizelyClient tracking succeeds without stubbing trackWithEventKey:.
        MPEvent *reboundEvent = [[MPEvent alloc] initWithName:@"reboundEvent" type:MPEventTypeClick];
        MPKitExecStatus *eventStatus = [kitInstance logBaseEvent:reboundEvent];
        XCTAssertEqual(eventStatus.returnCode, MPKitReturnCodeSuccess);

        // A new kit instance launching with a new projectId starts and binds cleanly.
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

        [mockClientA verify];
    } @finally {
        [mockReplacementKit stopMocking];
        [mockKitAPI stopMocking];
        [mockKit stopMocking];
        [mockClientA stopMocking];
    }
}

- (void)testCompetingInstancesRefreshBeforeLaunchAndOlderTeardownPreserveActiveOwner {
    // 1. Refresh arriving before queued launch keeps the newer configuration and client.
    MPKitOptimizely *refreshFirst = [[MPKitOptimizely alloc] init];
    refreshFirst.configuration = @{oiAPIKey:@"project-new", oiuserIdKey:oiuserIdMPIDValue};
    OptimizelyClient *newProjectClient = [MPKitOptimizely optimizelyClient];
    XCTAssertNotNil(newProjectClient);

    MPKitExecStatus *queuedLaunchStatus = [refreshFirst didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-stale"}];
    XCTAssertNotNil(queuedLaunchStatus);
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

        MPKitExecStatus *olderLaunchStatus = [olderKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-active", oiuserIdKey:oiuserIdEmailValue}];
        XCTAssertNotNil(olderLaunchStatus);
        XCTAssertEqual(olderLaunchStatus.returnCode, MPKitReturnCodeSuccess);
        MPKitExecStatus *newerLaunchStatus = [newerKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-active", oiuserIdKey:oiuserIdMPIDValue}];
        XCTAssertNotNil(newerLaunchStatus);
        XCTAssertEqual(newerLaunchStatus.returnCode, MPKitReturnCodeSuccess);
        survivingClient = [MPKitOptimizely optimizelyClient];
        XCTAssertNotNil(survivingClient);

        // Stale launch and stale refresh on olderKit must be rejected.
        MPKitExecStatus *staleStatus = [olderKit didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-active", oiuserIdKey:oiuserIdCustomerIDValue}];
        XCTAssertNotNil(staleStatus);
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
        XCTAssertNotNil(relaunchStatus);
        XCTAssertEqual(relaunchStatus.returnCode, MPKitReturnCodeSuccess);
        XCTAssertEqual([MPKitOptimizely optimizelyClient], survivingClient);
    }
    XCTAssertEqual([MPKitOptimizely optimizelyClient], survivingClient);
}

- (void)testTransientFilterInactiveDoesNotClearSharedClient {
    MPKitOptimizely *kitInstance = [[MPKitOptimizely alloc] init];
    MPKitExecStatus *launchStatus = [kitInstance didFinishLaunchingWithConfiguration:@{oiAPIKey:@"project-filter", oiuserIdKey:oiuserIdMPIDValue}];
    XCTAssertNotNil(launchStatus);
    XCTAssertEqual(launchStatus.returnCode, MPKitReturnCodeSuccess);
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
        XCTAssertNotNil(resumedStatus);
        XCTAssertEqual(resumedStatus.returnCode, MPKitReturnCodeSuccess);
        [mockClient verify];
    } @finally {
        [mockClient stopMocking];
        [mockMParticle stopMocking];
        [mockKitAPI stopMocking];
    }
}

@end
