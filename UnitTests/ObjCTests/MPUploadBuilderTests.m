#import <XCTest/XCTest.h>
#import <OCMock/OCMock.h>
#import "MPIConstants.h"
@import mParticle_Apple_SDK_Swift;
#import "MPPersistenceUtilities.h"
#import "MPBaseTestCase.h"
#import "MPBackendController.h"
#import "mParticle.h"
#import "MPConsentState.h"
#import "MPCCPAConsent.h"
#import "MPUploadSettings.h"
#import "UploadSettingsUtils.h"

@interface MParticle ()

@property (nonatomic, strong) MPPersistenceAdapter *persistenceAdapter;
@property (nonatomic, strong) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong, nullable) NSString *dataPlanId;
@property (nonatomic, strong, nullable) NSNumber *dataPlanVersion;
@property (nonatomic, strong) MParticleOptions *options;
@property (nonatomic, strong) MPBackendController_PRIVATE *backendController;
@property (nonatomic, strong) MPPersistenceStorePRIVATE *persistenceStore;

@end

@interface MPConsentState ()
@property (nonatomic, strong) MPConsentStatePRIVATE *implementation;
@end

@interface MParticleUser ()
- (void)setIdentitySync:(NSString *)identityString identityType:(MPIdentity)identityType;
- (void)setUserId:(NSNumber *)userId;

@end

@interface MPUploadBuilderTests : MPBaseTestCase

@end

@implementation MPUploadBuilderTests

- (void)setUp {
    [super setUp];
    
    MPPersistenceAdapter *persistence = [MParticle sharedInstance].persistenceAdapter;
    
    NSNumber *integrationId = @(MPKitInstanceUrbanAirship);
    NSDictionary<NSString *, NSString *> *attributes = @{@"clientID":@"123abc",
                                                         @"key":@"value"};
    
    MPIntegrationAttributes *integrationAttributes = [[MPIntegrationAttributes alloc] initWithIntegrationId:integrationId attributes:attributes];
    [persistence saveIntegrationAttributes:integrationAttributes];

    integrationId = @(MPKitInstanceButton);
    attributes = @{@"keyB":@"valueB"};
    integrationAttributes = [[MPIntegrationAttributes alloc] initWithIntegrationId:integrationId attributes:attributes];
    [persistence saveIntegrationAttributes:integrationAttributes];
}

- (void)testFailedArchiveClearsThePreviousUploadSettings {
    MPUploadSettings *settings = [[MPUploadSettings alloc] init];
    settings.apiKey = @"new-key";
    id defaults = OCMClassMock([MPUserDefaults class]);
    OCMStub([defaults lastUploadSettingsData]).andReturn(nil);
    id archiver = OCMClassMock([NSKeyedArchiver class]);
    @try {
        OCMStub(ClassMethod([archiver archivedDataWithRootObject:settings
                                           requiringSecureCoding:YES
                                                           error:[OCMArg anyObjectRef]])).andReturn(nil);

        [UploadSettingsUtils setLastUploadSettings:settings userDefaults:defaults];

        OCMVerify([defaults removeLastUploadSettings]);
    } @finally {
        [archiver stopMocking];
    }
}

- (void)testFailedArchivePreservesExistingSettingsForSameWorkspace {
    MPUploadSettings *existing = [[MPUploadSettings alloc] init];
    existing.apiKey = @"same-key";
    MPUploadSettings *replacement = [[MPUploadSettings alloc] init];
    replacement.apiKey = @"same-key";
    NSData *existingData = [NSKeyedArchiver archivedDataWithRootObject:existing
                                                 requiringSecureCoding:YES
                                                                 error:nil];
    XCTAssertNotNil(existingData);
    id defaults = OCMClassMock([MPUserDefaults class]);
    OCMStub([defaults lastUploadSettingsData]).andReturn(existingData);
    [[defaults reject] removeLastUploadSettings];
    id archiver = OCMClassMock([NSKeyedArchiver class]);
    @try {
        OCMStub(ClassMethod([archiver archivedDataWithRootObject:replacement
                                           requiringSecureCoding:YES
                                                           error:[OCMArg anyObjectRef]])).andReturn(nil);

        [UploadSettingsUtils setLastUploadSettings:replacement userDefaults:defaults];

        [defaults verify];
    } @finally {
        [archiver stopMocking];
    }
}

- (void)testSettingsReturnedWithADecodeErrorAreRejected {
    NSData *data = [NSData data];
    MPUploadSettings *settings = [[MPUploadSettings alloc] init];
    NSError *decodeError = [NSError errorWithDomain:NSCocoaErrorDomain
                                              code:NSCoderReadCorruptError
                                          userInfo:nil];
    id defaults = OCMClassMock([MPUserDefaults class]);
    OCMStub([defaults lastUploadSettingsData]).andReturn(data);
    id unarchiver = OCMClassMock([NSKeyedUnarchiver class]);
    @try {
        OCMStub(ClassMethod([unarchiver unarchivedObjectOfClass:[MPUploadSettings class]
                                                     fromData:data
                                                        error:(NSError *__autoreleasing *)[OCMArg setTo:decodeError]])).andReturn(settings);

        XCTAssertNil([UploadSettingsUtils lastUploadSettingsWithUserDefaults:defaults]);
        OCMVerify(ClassMethod([unarchiver unarchivedObjectOfClass:[MPUploadSettings class]
                                                       fromData:data
                                                          error:[OCMArg anyObjectRef]]));
    } @finally {
        [unarchiver stopMocking];
    }
}

- (void)configureCustomModules {
    NSArray<NSDictionary *> *customModuleSettings = @[
                                                      @{
                                                          @"id":@11,
                                                          @"pr":@[
                                                                  @{
                                                                      @"f":@"NSUserDefaults",
                                                                      @"m":@0,
                                                                      @"ps":@[
                                                                              @{
                                                                                  @"k":@"APP_MEASUREMENT_VISITOR_ID",
                                                                                  @"t":@1,
                                                                                  @"n":@"vid",
                                                                                  @"d":@"%gn%"
                                                                                  },
                                                                              @{
                                                                                  @"k":@"ADOBEMOBILE_STOREDDEFAULTS_AID",
                                                                                  @"t":@1,
                                                                                  @"n":@"aid",
                                                                                  @"d":@"%oaid%"
                                                                                  },
                                                                              @{
                                                                                  @"k":@"GLSB",
                                                                                  @"t":@1,
                                                                                  @"n":@"aid",
                                                                                  @"d":@"%glsb%"
                                                                                  },
                                                                              @{
                                                                                  @"k":@"ADB_LIFETIME_VALUE",
                                                                                  @"t":@1,
                                                                                  @"n":@"ltv",
                                                                                  @"d":@"0"
                                                                                  },
                                                                              @{
                                                                                  @"k":@"OMCK1",
                                                                                  @"t":@1,
                                                                                  @"n":@"id",
                                                                                  @"d":@"%dt%"
                                                                                  },
                                                                              @{
                                                                                  @"k":@"OMCK6",
                                                                                  @"t":@2,
                                                                                  @"n":@"l",
                                                                                  @"d":@"0"
                                                                                  },
                                                                              @{
                                                                                  @"k":@"OMCK5",
                                                                                  @"t":@1,
                                                                                  @"n":@"lud",
                                                                                  @"d":@"%dt%"
                                                                                  }
                                                                              ]
                                                                      }
                                                                  ]
                                                          }];
    
    [[MParticle sharedInstance].stateMachine configureCustomModules:customModuleSettings];
}

- (void)testInstanceWithSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (session)"];
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];

    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:[NSNumber numberWithLong:session.sessionId]
                                                                  messages:@[message]
                                                            sessionTimeout:DEFAULT_SESSION_TIMEOUT
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion  
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    
    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[@{
                                    @"n":@7,
                                    @"i":@"trex@shortarmsdinosaurs.com",
                                    @"dfs":MPCurrentEpochInMilliseconds,
                                    @"f":@NO
                                    }
                                ];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);

        NSDictionary *referenceUserDictionary = @{@"Dinosaur":@"T-Rex",
                                                  @"Arm length":@"Short",
                                                  @"Height":@"20",
                                                  @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};

        XCTAssertEqualObjects(uploadDictionary[kMPUserAttributeKey], referenceUserDictionary);
        
        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testInstanceWithoutSession {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (no session)"];
    
    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:nil
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:nil
                                                                  messages:@[message]
                                                            sessionTimeout:0
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion 
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    
    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[@{
                                    @"n":@7,
                                    @"i":@"trex@shortarmsdinosaurs.com",
                                    @"dfs":MPCurrentEpochInMilliseconds,
                                    @"f":@NO
                                    }
                                ];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);
        
        NSDictionary *referenceUserAttributes = @{@"Dinosaur":@"T-Rex",
                                                  @"Arm length":@"Short",
                                                  @"Height":@"20",
                                                  @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
        
        XCTAssertEqualObjects(uploadDictionary[@"ua"], referenceUserAttributes);
        XCTAssertNil(upload.dataPlanId);
        XCTAssertNil(upload.dataPlanVersion);
        
        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testInstanceWithDataPlanId {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (dataPlanId)"];
    
    [MParticle sharedInstance].dataPlanId = @"test";
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];

    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:[NSNumber numberWithLong:session.sessionId]
                                                                  messages:@[message]
                                                            sessionTimeout:DEFAULT_SESSION_TIMEOUT
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];

    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[@{
                                    @"n":@7,
                                    @"i":@"trex@shortarmsdinosaurs.com",
                                    @"dfs":MPCurrentEpochInMilliseconds,
                                    @"f":@NO
                                    }
                                ];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);

        NSDictionary *referenceUserDictionary = @{@"Dinosaur":@"T-Rex",
                                                  @"Arm length":@"Short",
                                                  @"Height":@"20",
                                                  @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};

        XCTAssertEqualObjects(uploadDictionary[kMPUserAttributeKey], referenceUserDictionary);
        
        XCTAssertEqualObjects(upload.dataPlanId, @"test");
        XCTAssertNil(upload.dataPlanVersion);

        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testInstanceWithDataPlanVersion {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (dataPlanId)"];
    
    [MParticle sharedInstance].dataPlanId = @"test";
    [MParticle sharedInstance].dataPlanVersion = @1;
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];

    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:[NSNumber numberWithLong:session.sessionId]
                                                                  messages:@[message]
                                                            sessionTimeout:DEFAULT_SESSION_TIMEOUT
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion 
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    
    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[@{
                                    @"n":@7,
                                    @"i":@"trex@shortarmsdinosaurs.com",
                                    @"dfs":MPCurrentEpochInMilliseconds,
                                    @"f":@NO
                                    }
                                ];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);

        NSDictionary *referenceUserDictionary = @{@"Dinosaur":@"T-Rex",
                                                  @"Arm length":@"Short",
                                                  @"Height":@"20",
                                                  @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};

        XCTAssertEqualObjects(uploadDictionary[kMPUserAttributeKey], referenceUserDictionary);
        
        XCTAssertEqualObjects(upload.dataPlanId, @"test");
        XCTAssertEqualObjects(upload.dataPlanVersion, @1);

        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testInstanceWithAdvertiserIdInSessionNoAttStatus {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (session)"];
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:[NSNumber numberWithLong:session.sessionId]
                                                                  messages:@[message]
                                                            sessionTimeout:DEFAULT_SESSION_TIMEOUT
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion 
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    
    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[@{
        @"n":@7,
        @"i":@"trex@shortarmsdinosaurs.com",
        @"dfs":MPCurrentEpochInMilliseconds,
        @"f":@NO
    },
                                @{
                                    @"n":@22,
                                    @"i":@"C56A4180-65AA-42EC-A945-5FD21DEC0538"
                                }
    ];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);
        
        NSDictionary *referenceUserDictionary = @{@"Dinosaur":@"T-Rex",
                                                  @"Arm length":@"Short",
                                                  @"Height":@"20",
                                                  @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
        
        XCTAssertEqualObjects(uploadDictionary[kMPUserAttributeKey], referenceUserDictionary);
        
        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testInstanceWithAdvertiserIdInSessionAuthorizedAttStatus {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (session)"];
    
    [[MParticle sharedInstance] setATTStatus:MPATTAuthorizationStatusAuthorized withATTStatusTimestampMillis:nil];
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:[NSNumber numberWithLong:session.sessionId]
                                                                  messages:@[message]
                                                            sessionTimeout:DEFAULT_SESSION_TIMEOUT
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    
    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[@{
        @"n":@7,
        @"i":@"trex@shortarmsdinosaurs.com",
        @"dfs":MPCurrentEpochInMilliseconds,
        @"f":@NO
    },
                                @{
                                    @"n":@22,
                                    @"i":@"C56A4180-65AA-42EC-A945-5FD21DEC0538"
                                }
    ];
    
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"C56A4180-65AA-42EC-A945-5FD21DEC0538" identityType:MPIdentityIOSAdvertiserId];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);
        
        NSDictionary *referenceUserDictionary = @{@"Dinosaur":@"T-Rex",
                                                  @"Arm length":@"Short",
                                                  @"Height":@"20",
                                                  @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
        
        XCTAssertEqualObjects(uploadDictionary[kMPUserAttributeKey], referenceUserDictionary);
        
        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertEqualObjects(deviceInfoDictionary[kMPDeviceAdvertiserIdKey], @"C56A4180-65AA-42EC-A945-5FD21DEC0538");
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testInstanceWithAdvertiserIdInSessionDeniedAttStatus {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (session)"];
    
    [[MParticle sharedInstance] setATTStatus:MPATTAuthorizationStatusDenied withATTStatusTimestampMillis:nil];
    
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:[NSNumber numberWithLong:session.sessionId]
                                                                  messages:@[message]
                                                            sessionTimeout:DEFAULT_SESSION_TIMEOUT
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    
    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[@{
        @"n":@7,
        @"i":@"trex@shortarmsdinosaurs.com",
        @"dfs":MPCurrentEpochInMilliseconds,
        @"f":@NO
    },
                                @{
                                    @"n":@22,
                                    @"i":@"C56A4180-65AA-42EC-A945-5FD21DEC0538"
                                }
    ];
    
    MParticleUser *currentUser = [[[MParticle sharedInstance] identity] currentUser];
    [currentUser setIdentitySync:@"C56A4180-65AA-42EC-A945-5FD21DEC0538" identityType:MPIdentityIOSAdvertiserId];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);
        
        NSDictionary *referenceUserDictionary = @{@"Dinosaur":@"T-Rex",
                                                  @"Arm length":@"Short",
                                                  @"Height":@"20",
                                                  @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
        
        XCTAssertEqualObjects(uploadDictionary[kMPUserAttributeKey], referenceUserDictionary);
        
        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (MPUploadBuilder *)createTestUploadBuilder {
    MPSession *session = [[MPSession alloc] initWithStartTime:[[NSDate date] timeIntervalSince1970] userId:[MPPersistenceUtilities mpId]];
    
    NSDictionary *messageInfo = @{@"key1":@"value1",
                                  @"key2":@"value2",
                                  @"key3":@"value3"};
    
    [self configureCustomModules];
    
    MPMessageBuilder *messageBuilder = [[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
                                                                             session:session
                                                                         messageInfo:messageInfo context:self.messageBuilderContext];
    
    [messageBuilder timestamp:[[NSDate date] timeIntervalSince1970]];
    MPMessage *message = [messageBuilder build];
    
    MPUploadBuilder *uploadBuilder = [[MPUploadBuilder alloc] initWithMpid:[MPPersistenceUtilities mpId]
                                                                 sessionId:[NSNumber numberWithLong:session.sessionId]
                                                                  messages:@[message]
                                                            sessionTimeout:DEFAULT_SESSION_TIMEOUT
                                                            uploadInterval:DEFAULT_UPLOAD_INTERVAL
                                                                dataPlanId:message.dataPlanId
                                                           dataPlanVersion:message.dataPlanVersion
                                                            uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions] context:self.uploadBuilderContext];
    
    XCTAssertNotNil(uploadBuilder);
    
    NSDictionary *userAttributes = @{@"Dinosaur":@"T-Rex",
                                     @"Arm length":@"Short",
                                     @"Height":@20,
                                     @"Keywords":@[@"Omnivore", @"Loud", @"Pre-historic"]};
    
    NSSet *deletedUserAttributes = [NSSet setWithObjects:@"Push ups", nil];
    
    [uploadBuilder withUserAttributes:userAttributes deletedUserAttributes:deletedUserAttributes];
    
    NSArray *userIdentities = @[
        @{
            @"n":@7,
            @"i":@"trex@shortarmsdinosaurs.com",
            @"dfs":MPCurrentEpochInMilliseconds,
            @"f":@NO
        },
        @{
            @"n":@22,
            @"i":@"C56A4180-65AA-42EC-A945-5FD21DEC0538"
        }
    ];
    
    [uploadBuilder withUserIdentities:userIdentities];
    
    NSString *description = [uploadBuilder description];
    XCTAssertNotNil(description);
    return uploadBuilder;
}

- (void)testBatchMutation {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (session)"];
    MParticleOptions *options = [[MParticleOptions alloc] init];
    options.onCreateBatch = ^NSDictionary * _Nullable(NSDictionary * _Nonnull batch) {
        NSMutableDictionary *mutableBatch = [batch mutableCopy];
        mutableBatch[@"Test key"] = @"Test value";
        return mutableBatch;
    };
    MParticle.sharedInstance.options = options;
    
    MPUploadBuilder *uploadBuilder = [self createTestUploadBuilder];
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);
        
        XCTAssertEqualObjects(uploadDictionary[@"Test key"], @"Test value");
        XCTAssertEqual(uploadDictionary[@"mb"], @YES);
        
        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testNoBatchMutation {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload builder instance (session)"];
    MParticleOptions *options = [[MParticleOptions alloc] init];
    options.onCreateBatch = ^NSDictionary * _Nullable(NSDictionary * _Nonnull batch) {
        return [NSDictionary dictionaryWithDictionary:batch];
    };
    MParticle.sharedInstance.options = options;
    
    MPUploadBuilder *uploadBuilder = [self createTestUploadBuilder];
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        Class uploadClass = [MPUpload class];
        XCTAssertEqualObjects([upload class], uploadClass);
        
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        XCTAssertNotNil(uploadDictionary);
        
        XCTAssertNil(uploadDictionary[@"Test key"]);
        XCTAssertNil(uploadDictionary[@"mb"]);
        
        NSDictionary *deviceInfoDictionary = uploadDictionary[kMPDeviceInformationKey];
        XCTAssertNotNil(deviceInfoDictionary);
        XCTAssertNil(deviceInfoDictionary[kMPDeviceAdvertiserIdKey]);
        
        [expectation fulfill];
    }];
    
    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}

- (void)testBatchBlocking {
    MParticleOptions *options = [[MParticleOptions alloc] init];
    options.onCreateBatch = ^NSDictionary * _Nullable(NSDictionary * _Nonnull batch) {
        return nil;
    };
    MParticle.sharedInstance.options = options;
    
    MPUploadBuilder *uploadBuilder = [self createTestUploadBuilder];
    
    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssert(NO, @"Builder completion should not have been called since batch was blocked by customer");
    }];
}

- (void)testUploadUsesDeviceConsent {
    XCTestExpectation *expectation = [self expectationWithDescription:@"Upload uses device consent"];

    // The current user has no consent of its own; only the device-level consent is set.
    [MPPersistenceUtilities setConsentState:nil forMpid:[MPPersistenceUtilities mpId]];

    MPConsentState *deviceState = [[MPConsentState alloc] init];
    MPCCPAConsent *ccpaConsent = [[MPCCPAConsent alloc] init];
    ccpaConsent.consented = YES;
    ccpaConsent.document = @"device-ccpa-document";
    [deviceState setCCPAConsentState:ccpaConsent];
    [MPPersistenceUtilities setDeviceConsentState:deviceState];

    MPUploadBuilder *uploadBuilder = [self createTestUploadBuilder];

    [uploadBuilder build:^(MPUpload * _Nullable upload) {
        XCTAssertNotNil(upload);
        NSDictionary *uploadDictionary = [(MPUpload *)upload dictionaryRepresentation];
        NSDictionary *expectedConsent = [MPConsentSerializationPRIVATE serverDictionaryFromConsentState:deviceState.implementation];
        XCTAssertNotNil(uploadDictionary[kMPConsentState]);
        XCTAssertEqualObjects(uploadDictionary[kMPConsentState], expectedConsent);
        [MPPersistenceUtilities setDeviceConsentState:nil];
        [expectation fulfill];
    }];

    [self waitForExpectationsWithTimeout:DEFAULT_TIMEOUT handler:nil];
}



- (void)testBuildReadsCurrentHookAndCredentials {
    MParticle.sharedInstance.options = [[MParticleOptions alloc] init];
    MPUploadBuilder *builder = [self createTestUploadBuilder];
    MParticle *mparticle = MParticle.sharedInstance;
    NSString *originalKey = mparticle.stateMachine.apiKey;
    mparticle.stateMachine.apiKey = @"changed-after-construction";
    mparticle.options.onCreateBatch = ^NSDictionary *(NSDictionary *batch) {
        XCTAssertEqualObjects(batch[kMPApplicationKey], @"changed-after-construction");
        return nil;
    };
    __block BOOL called = NO;
    [builder build:^(MPUpload *upload) { called = YES; }];
    XCTAssertFalse(called);
    mparticle.stateMachine.apiKey = originalKey;
    mparticle.options.onCreateBatch = nil;
}

- (void)testUploadBuilderContextDoesNotCreateBackendObservers {
    MParticle *mparticle = MParticle.sharedInstance;
    XCTAssertNil(mparticle.backendController);
    id notificationCenter = OCMPartialMock(NSNotificationCenter.defaultCenter);
    OCMReject([notificationCenter addObserver:OCMOCK_ANY
                                    selector:NSSelectorFromString(@"handleApplicationDidBecomeActive:")
                                        name:UIApplicationDidBecomeActiveNotification
                                      object:nil]);

    MPUploadBuilderContext *context = self.uploadBuilderContext;

    XCTAssertNotNil(context);
    XCTAssertEqual(context.persistence(), mparticle.persistenceStore);
    XCTAssertNil(mparticle.backendController);
    [notificationCenter stopMocking];
}

- (void)testSharedContextGeneratesFreshHeadersForEachBatch {
    MPUploadBuilderContext *context = self.uploadBuilderContext;
    __block NSUInteger timestampCalls = 0;
    context.timestamp = ^{ return @(++timestampCalls); };
    MPMessage *message = [[[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
        session:nil messageInfo:@{@"key":@"value"} context:self.messageBuilderContext] build];
    NSMutableSet<NSString *> *batchIDs = [NSMutableSet set];
    for (NSUInteger index = 0; index < 2; index++) {
        MPUploadBuilder *builder = [[MPUploadBuilder alloc] initWithMpid:@1 sessionId:nil
            messages:@[message] sessionTimeout:60 uploadInterval:30 dataPlanId:nil dataPlanVersion:nil
            uploadSettings:[[MPUploadSettings alloc] init] context:context];
        [builder build:^(MPUpload *upload) {
            [batchIDs addObject:upload.uuid];
            XCTAssertEqualObjects([upload dictionaryRepresentation][kMPTimestampKey], @(index + 1));
        }];
    }
    XCTAssertEqual(batchIDs.count, 2);
    XCTAssertEqual(timestampCalls, 2);
}

- (void)testBuildUsesInjectedHeaderValues {
    MPUploadBuilderContext *context = self.uploadBuilderContext;
    context.messageID = ^{ return @"injected-batch-id"; };
    context.timestamp = ^{ return @12345; };
    MPMessage *message = [[[MPMessageBuilder alloc] initWithMessageType:MPMessageTypeEvent
        session:nil messageInfo:@{@"key":@"value"} context:self.messageBuilderContext] build];
    MPUploadBuilder *builder = [[MPUploadBuilder alloc] initWithMpid:@1 sessionId:nil
        messages:@[message] sessionTimeout:60 uploadInterval:30 dataPlanId:nil dataPlanVersion:nil
        uploadSettings:[[MPUploadSettings alloc] init] context:context];
    __block BOOL called = NO;
    [builder build:^(MPUpload *upload) {
        called = YES;
        XCTAssertEqualObjects(upload.uuid, @"injected-batch-id");
        XCTAssertEqualObjects([upload dictionaryRepresentation][kMPTimestampKey], @12345);
    }];
    XCTAssertTrue(called);
}

@end
