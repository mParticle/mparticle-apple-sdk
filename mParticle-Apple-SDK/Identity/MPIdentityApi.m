//
//  MPIdentityApi.m
//

#import "MPIdentityApi.h"
#import "mParticle.h"
#import "MPBackendController.h"
#import "MPPersistenceUtilities.h"
#import "MPIConstants.h"
#import "MPEnums.h"
#import "MPILogger.h"
#import "../Kits/MPKitContainer+MParticlePrivate.h"
#import "MPUserDefaultsConnector.h"
#import "../MPRokt+MParticlePrivate.h"
@import mParticle_Apple_SDK_Swift;

typedef NS_ENUM(NSUInteger, MPIdentityRequestType) {
    MPIdentityRequestIdentify = 0,
    MPIdentityRequestLogin = 1,
    MPIdentityRequestLogout = 2,
    MPIdentityRequestModify = 3
};

@interface MParticle ()

@property (nonatomic, strong, readonly) MPPersistenceAdapter *persistenceAdapter;
@property (nonatomic, strong, readonly) MPStateMachine_PRIVATE *stateMachine;
@property (nonatomic, strong) MPKitContainer_PRIVATE *kitContainer_PRIVATE;

@end

@interface MPIdentityApi ()<MPIdentityApiMPDeviceProtocol>

@property(strong, readwrite, nonnull) MParticleUser *currentUser;

@end

// Implemented further down this file, but used above it.
@interface MPIdentityHTTPErrorResponse ()

- (instancetype)initWithCode:(MPIdentityErrorResponseCode)code message:(NSString *)message error:(NSError *)error;

@end

@interface MParticle ()

+ (dispatch_queue_t)messageQueue;
+ (void)executeOnMessage:(void(^)(void))block;
@property (nonatomic, strong, nonnull) MPBackendController_PRIVATE *backendController;
@property (nonatomic, strong, nullable) NSString *dataPlanId;
@property (nonatomic, strong, nullable) NSNumber *dataPlanVersion;

@end

@interface MParticleUser ()

- (void)setIdentitySync:(NSString *)identityString identityType:(MPIdentity)identityType;
- (void)setUserId:(NSNumber *)userId;
- (void)setIsLoggedIn:(BOOL)isLoggedIn;
@end

@interface MPKitContainer_PRIVATE ()

@property (nonatomic, strong) NSMutableDictionary<NSNumber *, MPKitConfiguration *> *kitConfigurations;

@end

@interface MPAliasRequest ()

@property (nonatomic, strong, readwrite) NSDate *startTime;
@property (nonatomic, strong, readwrite) NSDate *endTime;

@end

// Identify, login, logout and modify requests made but not yet answered, including the time they
// wait on the message queue. Read from any thread, so guarded by the class.
static NSInteger MPIdentityRequestsInFlight = 0;

@implementation MPIdentityApi {
    uint64_t _nonZeroUserSwitchGeneration;
}

+ (void)markRequestStarted {
    @synchronized ([MPIdentityApi class]) {
        MPIdentityRequestsInFlight++;
    }
}

+ (void)markRequestFinished {
    @synchronized ([MPIdentityApi class]) {
        MPIdentityRequestsInFlight = MAX(0, MPIdentityRequestsInFlight - 1);
    }
}

+ (BOOL)hasRequestInFlight {
    @synchronized ([MPIdentityApi class]) {
        return MPIdentityRequestsInFlight > 0;
    }
}

@synthesize currentUser = _currentUser;

// Read at call time, so a reset or workspace switch that replaces the SDK instance is picked up
// by the next request.
- (MPNetworkCommunication_PRIVATE *)networkCommunication {
    return [MParticle sharedInstance].backendController.networkCommunication;
}

- (void)onModifyRequestComplete:(MPIdentityApiRequest *)request httpResponse:(MPIdentityHTTPModifySuccessResponse *) httpResponse completion:(MPModifyApiResultCallback)completion error: (NSError *) error {
    if (error) {
        if (completion) {
            completion(nil, error);
        }
        return;
    }
    if (request.identities) {
        NSMutableDictionary *userIDsCopy = [request.identities mutableCopy];
        
        if (userIDsCopy[@(MPIdentityCustomerId)]) {
            [self.currentUser setIdentitySync:userIDsCopy[@(MPIdentityCustomerId)] identityType:MPIdentityCustomerId];
            [userIDsCopy removeObjectForKey:@(MPIdentityCustomerId)];
        }
        
        if (userIDsCopy[@(MPIdentityEmail)]) {
            [self.currentUser setIdentitySync:userIDsCopy[@(MPIdentityEmail)] identityType:MPIdentityEmail];
            [userIDsCopy removeObjectForKey:@(MPIdentityEmail)];
        }
        
        [userIDsCopy enumerateKeysAndObjectsUsingBlock:^(NSNumber * _Nonnull key, id identityValue, BOOL * _Nonnull stop) {
            MPIdentity identityType = (MPIdentity)key.intValue;
            if ((NSNull *)identityValue == [NSNull null]) {
                identityValue = nil;
            }
            [self.currentUser setIdentitySync:identityValue identityType:identityType];
        }];
    }
    
    [self forwardCallToKits:request identityRequestType:MPIdentityRequestModify user:self.currentUser];
    
    if (completion) {
        MPModifyApiResult *apiResult = [[MPModifyApiResult alloc] init];
        apiResult.user = self.currentUser;
        NSMutableArray<MPIdentityChange *> *changes = [[NSMutableArray alloc] init];

        for (NSDictionary *userChange in [MPIdentityApiLogicPRIVATE parsedModifyChanges:httpResponse.changeResults]) {
            NSNumber *identityNumber = userChange[@"identity_type_number"];
            if (identityNumber != nil) {
                MPIdentityChange *change = [[MPIdentityChange alloc] init];
                MParticleUser *changedUser = [[MParticleUser alloc] init];
                changedUser.userId = userChange[@"modified_mpid"];
                change.changedUser = changedUser;
                change.changedIdentity = (MPIdentity)identityNumber.intValue;
                [changes addObject:change];
            } else {
                MPILogError(@"Invalid identity type received: %@", userChange[@"identity_type"]);
            }
        }
        apiResult.identityChanges = changes;

        completion(apiResult, nil);
    }
}

- (void)onIdentityRequestComplete:(MPIdentityApiRequest *)request identityRequestType:(MPIdentityRequestType)identityRequestType httpResponse:(MPIdentityHTTPSuccessResponse *)httpResponse completion:(MPIdentityApiResultCallback)completion error: (NSError *) error {
    if (error) {
        if (completion) {
            completion(nil, error);
        }
        return;
    }
    // Every identity response the server is entitled to send carries an mpid. Without one there is
    // no user to install, and the assignment below would take the whole path apart rather than
    // leaving it alone: setMpid: is declared nonnull, and passing nil removes the stored key, so
    // the mpid falls back to 0, the new user gets a nil userId despite its nonnull declaration,
    // and that nil is handed on to the mpid-change bookkeeping. Refusing the response keeps the
    // user who was already signed in.
    if (httpResponse.mpid == nil || httpResponse.mpid.longLongValue == 0) {
        MPILogError(@"Identity response carried no usable mpid - keeping the current user");
        if (completion) {
            MPIdentityHTTPErrorResponse *errorResponse = [[MPIdentityHTTPErrorResponse alloc] initWithCode:MPIdentityErrorResponseCodeUnknown
                                                                                                   message:@"Identity response carried no usable mpid."
                                                                                                     error:nil];
            completion(nil, [NSError errorWithDomain:mParticleIdentityErrorDomain
                                                code:errorResponse.code
                                            userInfo:@{mParticleIdentityErrorKey: errorResponse}]);
        }
        return;
    }

    NSNumber *previousMPID = [MPPersistenceUtilities mpId];
    [MPPersistenceUtilities setMpid:httpResponse.mpid];
    MPIdentityApiResult *apiResult = [[MPIdentityApiResult alloc] init];
    MParticleUser *previousUser = self.currentUser;
    MParticleUser *user = [[MParticleUser alloc] init];
    user.userId = httpResponse.mpid;
    user.isLoggedIn = httpResponse.isLoggedIn;
    apiResult.user = user;
    apiResult.previousUser = previousUser;
    [self setCurrentUser:user forceSwitchGenerationBump:(identityRequestType == MPIdentityRequestLogout)];
    MPSession *session = [MParticle sharedInstance].backendController.session;
    session.userId = httpResponse.mpid;
    NSString *userIdsString = session.sessionUserIds;
    NSMutableArray *userIds = [[userIdsString componentsSeparatedByString:@","] mutableCopy];
    
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;

    if (user.userId.longLongValue != 0) {
        [userDefaults setMPObject:[NSDate date] forKey:kMPLastIdentifiedDate userId:user.userId];
        // Kept per user so the next launch knows the login state before any identity response.
        [userDefaults setMPObject:@(user.isLoggedIn) forKey:kMPIsLoggedInKey userId:user.userId];
        [userDefaults synchronize];
    }
    
    if (httpResponse.mpid.longLongValue != 0 &&
        ([userIds lastObject] && ![[userIds lastObject] isEqualToString:httpResponse.mpid.stringValue])) {
        [userIds addObject:httpResponse.mpid];
    }
    
    session.sessionUserIds = userIds.count > 0 ? [userIds componentsJoinedByString:@","] : @"";
    [[MParticle sharedInstance].persistenceAdapter updateSession:session];
    
    if (request.identities) {
        NSMutableDictionary *userIDsCopy = [request.identities mutableCopy];
        
        if (userIDsCopy[@(MPIdentityCustomerId)]) {
            [self.currentUser setIdentitySync:userIDsCopy[@(MPIdentityCustomerId)] identityType:MPIdentityCustomerId];
            [userIDsCopy removeObjectForKey:@(MPIdentityCustomerId)];
        }
        
        if (userIDsCopy[@(MPIdentityEmail)]) {
            [self.currentUser setIdentitySync:userIDsCopy[@(MPIdentityEmail)] identityType:MPIdentityEmail];
            [userIDsCopy removeObjectForKey:@(MPIdentityEmail)];
        }
        
        [userIDsCopy enumerateKeysAndObjectsUsingBlock:^(NSNumber * _Nonnull key, id  _Nonnull identityValue, BOOL * _Nonnull stop) {
            MPIdentity identityType = (MPIdentity)key.intValue;
            [self.currentUser setIdentitySync:identityValue identityType:identityType];
        }];
    }
    
    if (httpResponse.mpid.intValue != previousMPID.intValue) {
        [self onMPIDChange:request httpResponse:httpResponse previousUser:previousUser newUser:user];
    } else if (!previousUser.isLoggedIn && user.isLoggedIn) {
        // A kit that excludes anonymous users is not started while the user is logged out, and a login
        // that keeps the same user id runs no change of user, so the held-back kits start here. A
        // logout that keeps the user id replays nothing.
        [[MParticle sharedInstance].kitContainer_PRIVATE startKitsHeldBackForAnonymousUser];
    }
    
    [self forwardCallToKits:request identityRequestType:identityRequestType user:user];
    
    if (completion) {
        completion(apiResult, nil);
    }
}

- (void)onMPIDChange:(MPIdentityApiRequest *)request httpResponse:(MPIdentityHTTPSuccessResponse *)httpResponse previousUser:(MParticleUser *)previousUser newUser:(MParticleUser *)newUser {
    
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;

    NSDate *date = [NSDate date];
    NSNumber *dateMs = @([date timeIntervalSince1970] * 1000.0);
    if (previousUser != nil) {
        [userDefaults setMPObject:dateMs forKey:kMPLastSeenUser userId:previousUser.userId];
    }
    if ([userDefaults mpObjectForKey:kMPFirstSeenUser userId:newUser.userId] == nil) {
        [userDefaults setMPObject:dateMs forKey:kMPFirstSeenUser userId:newUser.userId];
    }
    
    [userDefaults setMPObject:@(httpResponse.isEphemeral) forKey:kMPIsEphemeralKey userId:httpResponse.mpid];
    [userDefaults synchronize];
    
    [[MParticle sharedInstance].persistenceAdapter moveContentFromMpidZeroToMpid:httpResponse.mpid];
    // User-attribute deletions recorded while the user id was 0 belong to the user that content
    // moved to. No batch is ever built for user 0, so they would otherwise never be sent.
    NSNumber *newMpid = httpResponse.mpid;
    [MParticle executeOnMessage:^{
        [[MParticle sharedInstance].backendController moveDeletedUserAttributesFromMpidZeroToMpid:newMpid];
    }];
    
    if (newUser) {
        NSDictionary *userInfo = nil;
        if (previousUser != nil) {
            userInfo = @{mParticleUserKey:newUser, mParticlePreviousUserKey:previousUser};
        } else {
            userInfo = @{mParticleUserKey:newUser};
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:mParticleIdentityStateChangeListenerNotification object:nil userInfo:userInfo];
        });
    }
    
    [[MParticle sharedInstance].kitContainer_PRIVATE reconfigureKits];
}

- (void)forwardCallToKits:(MPIdentityApiRequest *)request identityRequestType:(MPIdentityRequestType)identityRequestType user:(MParticleUser *)user{
    dispatch_async(dispatch_get_main_queue(), ^{
        switch (identityRequestType) {
            case MPIdentityRequestIdentify: {
                [[MParticle sharedInstance].kitContainer_PRIVATE forwardIdentitySDKCall:@selector(onIdentifyComplete: request:)
                                                                     kitHandler:^(id<MPKitProtocol> kit, MPKitConfiguration *kitConfig) {
                                                                         FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:user kitConfiguration:kitConfig];
                                                                         FilteredMPIdentityApiRequest *filteredRequest = [[FilteredMPIdentityApiRequest alloc] initWithIdentityRequest:request kitConfiguration:kitConfig];
                                                                         [kit onIdentifyComplete:filteredUser request:filteredRequest];
                                                                     }];
                break;
            }
            case MPIdentityRequestLogin: {
                [[MParticle sharedInstance].kitContainer_PRIVATE forwardIdentitySDKCall:@selector(onLoginComplete: request:)
                                                                     kitHandler:^(id<MPKitProtocol> kit, MPKitConfiguration *kitConfig) {
                                                                         FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:user kitConfiguration:kitConfig];
                                                                         FilteredMPIdentityApiRequest *filteredRequest = [[FilteredMPIdentityApiRequest alloc] initWithIdentityRequest:request kitConfiguration:kitConfig];
                                                                         [kit onLoginComplete:filteredUser request:filteredRequest];
                                                                     }];
                break;
            }
            case MPIdentityRequestLogout: {
                [[MParticle sharedInstance].kitContainer_PRIVATE forwardIdentitySDKCall:@selector(onLogoutComplete: request:)
                                                                     kitHandler:^(id<MPKitProtocol> kit, MPKitConfiguration *kitConfig) {
                                                                         FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:user kitConfiguration:kitConfig];
                                                                         FilteredMPIdentityApiRequest *filteredRequest = [[FilteredMPIdentityApiRequest alloc] initWithIdentityRequest:request kitConfiguration:kitConfig];
                                                                         [kit onLogoutComplete:filteredUser request:filteredRequest];
                                                                     }];
                break;
            }
            case MPIdentityRequestModify: {
                [[MParticle sharedInstance].kitContainer_PRIVATE forwardIdentitySDKCall:@selector(onModifyComplete: request:)
                                                                     kitHandler:^(id<MPKitProtocol> kit, MPKitConfiguration *kitConfig) {
                                                                         FilteredMParticleUser *filteredUser = [[FilteredMParticleUser alloc] initWithMParticleUser:user kitConfiguration:kitConfig];
                                                                         FilteredMPIdentityApiRequest *filteredRequest = [[FilteredMPIdentityApiRequest alloc] initWithIdentityRequest:request kitConfiguration:kitConfig];
                                                                         [kit onModifyComplete:filteredUser request:filteredRequest];
                                                                     }];
                break;
            }
            default: {
                MPILogError(@"Unknown identity request type: %@", @(identityRequestType));
                break;
            }
        }
    });
}

- (MParticleUser *)currentUser {
    @synchronized(self) {
        if (_currentUser) {
            return _currentUser;
        }

        NSNumber *mpid = [MPPersistenceUtilities mpId];
        MParticleUser *user = [[MParticleUser alloc] init];
        user.userId = mpid;
        // Restore the login state the last identity response gave this user, so a returning
        // logged-in user is not treated as anonymous (by kits that exclude anonymous users among
        // others) until the first identity response of the session, or for the whole session when
        // that request fails.
        if (mpid.longLongValue != 0) {
            id isLoggedIn = [MPUserDefaultsConnector.userDefaults mpObjectForKey:kMPIsLoggedInKey userId:mpid];
            user.isLoggedIn = [isLoggedIn isKindOfClass:[NSNumber class]] && [isLoggedIn boolValue];
        }
        _currentUser = user;
        return _currentUser;
    }
}

- (void)setCurrentUser:(MParticleUser *)currentUser {
    [self setCurrentUser:currentUser forceSwitchGenerationBump:NO];
}

- (void)setCurrentUser:(MParticleUser *)currentUser forceSwitchGenerationBump:(BOOL)forceBump {
    @synchronized(self) {
        NSNumber *previousUserId = _currentUser.userId;
        NSNumber *newUserId = currentUser.userId;
        if (forceBump ||
            (previousUserId != nil && previousUserId.longLongValue != 0 &&
             (newUserId == nil || ![previousUserId isEqual:newUserId] ||
              (_currentUser.isLoggedIn != currentUser.isLoggedIn)))) {
            _nonZeroUserSwitchGeneration += 1;
        }
        _currentUser = currentUser;
    }
}

- (uint64_t)mp_nonZeroUserSwitchGeneration {
    @synchronized(self) {
        return _nonZeroUserSwitchGeneration;
    }
}

- (MParticleUser *)getUser:(NSNumber *)mpId {
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    if ([userDefaults isExistingUserId:mpId]) {
        MParticleUser *user = [[MParticleUser alloc] init];
        user.userId = mpId;
        return user;
    } else {
        return nil;
    }
}

- (NSArray<MParticleUser *> *)sortedUserArrayByLastSeen:(NSMutableArray<MParticleUser *> *)userArray {
    NSMutableArray<NSDate *> *dates = [NSMutableArray arrayWithCapacity:userArray.count];
    for (MParticleUser *user in userArray) {
        [dates addObject:user.lastSeen ?: [NSDate distantPast]];
    }
    NSArray<NSNumber *> *indexes = [MPIdentityApiLogicPRIVATE sortedIndexesByLastSeen:dates];
    NSMutableArray<MParticleUser *> *sortedUserArray = [NSMutableArray arrayWithCapacity:userArray.count];
    for (NSNumber *index in indexes) {
        [sortedUserArray addObject:userArray[index.unsignedIntegerValue]];
    }
    return sortedUserArray;
}

- (NSArray<MParticleUser *> *)getAllUsers {
    [[MParticle sharedInstance].rokt logRoktApiDiagnostic:@"GET_USERS"];
    MPUserDefaults *userDefaults = MPUserDefaultsConnector.userDefaults;
    NSMutableArray<MParticleUser *> *userArray = [[NSMutableArray alloc] init];
    
    for (NSNumber *userID in [userDefaults userIDsInUserDefaults]) {
        MParticleUser *user = [[MParticleUser alloc] init];
        user.userId = userID;
        
        [userArray addObject:user];
    }
    
    return [self sortedUserArrayByLastSeen:userArray];
}

- (NSString *)deviceApplicationStamp {
    return [MParticle sharedInstance].stateMachine.consumerInfo.deviceApplicationStamp;
}

- (void)identifyNoDispatch:(MPIdentityApiRequest *)identifyRequest completion:(nullable MPIdentityApiResultCallback)completion {
    [MPIdentityApi markRequestStarted];
    [self.networkCommunication identify:identifyRequest.identities completion:^(MPIdentityHTTPBaseSuccessResponse * _Nonnull httpResponse, NSError * _Nullable error) {
        [self onIdentityRequestComplete:identifyRequest identityRequestType:MPIdentityRequestIdentify httpResponse:(MPIdentityHTTPSuccessResponse *)httpResponse completion:completion error: error];
    }];
    // The network call answers on this thread before it returns, so the user has been updated by now.
    [MPIdentityApi markRequestFinished];
}

- (void)identify:(MPIdentityApiRequest *)identifyRequest completion:(nullable MPIdentityApiResultCallback)completion {
    [[MParticle sharedInstance].rokt logRoktApiDiagnostic:@"IDENTIFY"];
    MPIdentityApiResultCallback wrappedCompletion = ^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(apiResult, error);
            });
        }
    };
    [MPIdentityApi markRequestStarted];
    dispatch_async([MParticle messageQueue], ^{
        [self identifyNoDispatch:identifyRequest completion:wrappedCompletion];
        [MPIdentityApi markRequestFinished];
    });
}

- (void)identifyWithCompletion:(nullable MPIdentityApiResultCallback)completion {
    [self identify:(id _Nonnull)nil completion:completion];
}

- (void)login:(MPIdentityApiRequest *)loginRequest completion:(nullable MPIdentityApiResultCallback)completion {
    [[MParticle sharedInstance].rokt logRoktApiDiagnostic:@"LOGIN"];
    MPIdentityApiResultCallback wrappedCompletion = ^(MPIdentityApiResult *_Nullable apiResult, NSError *_Nullable error) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(apiResult, error);
            });
        }
    };
    
    [MPIdentityApi markRequestStarted];
    dispatch_async([MParticle messageQueue], ^{
        
        [self.networkCommunication login:loginRequest.identities completion:^(MPIdentityHTTPBaseSuccessResponse * _Nonnull httpResponse, NSError * _Nullable error) {
            [self onIdentityRequestComplete:loginRequest identityRequestType:MPIdentityRequestLogin httpResponse:(MPIdentityHTTPSuccessResponse *)httpResponse completion:wrappedCompletion error: error];
        }];
        [MPIdentityApi markRequestFinished];
        
    });
}

- (void)loginWithCompletion:(nullable MPIdentityApiResultCallback)completion {
    [self login:(id _Nonnull)nil completion:completion];
}

- (void)logout:(MPIdentityApiRequest *)logoutRequest completion:(nullable MPIdentityApiResultCallback)completion {
    [[MParticle sharedInstance].rokt logRoktApiDiagnostic:@"LOGOUT"];
    MPIdentityApiResultCallback wrappedCompletion = ^(MPIdentityApiResult *_Nullable apiResult, NSError *_Nullable error) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(apiResult, error);
            });
        }
    };
    
    [MPIdentityApi markRequestStarted];
    dispatch_async([MParticle messageQueue], ^{
        [self.networkCommunication logout:logoutRequest.identities completion:^(MPIdentityHTTPBaseSuccessResponse * _Nonnull httpResponse, NSError * _Nullable error) {
            [self onIdentityRequestComplete:logoutRequest identityRequestType:MPIdentityRequestLogout httpResponse:(MPIdentityHTTPSuccessResponse *)httpResponse completion:wrappedCompletion error: error];
        }];
        [MPIdentityApi markRequestFinished];
    });
}

- (void)logoutWithCompletion:(nullable MPIdentityApiResultCallback)completion {
    [self logout:(id _Nonnull)nil completion:completion];
}

- (void)modify:(MPIdentityApiRequest *)modifyRequest completion:(nullable MPModifyApiResultCallback)completion {
    [[MParticle sharedInstance].rokt logRoktApiDiagnostic:@"MODIFY"];
    MPModifyApiResultCallback wrappedCompletion = ^(MPModifyApiResult *_Nullable apiResult, NSError *_Nullable error) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(apiResult, error);
            });
        }
    };
    [MPIdentityApi markRequestStarted];
    dispatch_async([MParticle messageQueue], ^{
        [self.networkCommunication modify:modifyRequest.identities completion:^(MPIdentityHTTPBaseSuccessResponse * _Nonnull httpResponse, NSError * _Nullable error) {
            [self onModifyRequestComplete:modifyRequest httpResponse:(MPIdentityHTTPModifySuccessResponse *)httpResponse completion:wrappedCompletion error: error];
        }];
        [MPIdentityApi markRequestFinished];
    });
}

- (BOOL)aliasUsers:(MPAliasRequest *)aliasRequest {
    [[MParticle sharedInstance].rokt logRoktApiDiagnostic:@"ALIAS_USERS"];
    MPIdentityAliasPlanPRIVATE *plan = [MPIdentityAliasPlanPRIVATE planWithSourceMPID:aliasRequest.sourceMPID
                                                                      destinationMPID:aliasRequest.destinationMPID
                                                                            startTime:aliasRequest.startTime
                                                                              endTime:aliasRequest.endTime
                                                                   usedFirstLastSeen:aliasRequest.usedFirstLastSeen
                                                                       aliasMaxWindow:MParticle.sharedInstance.stateMachine.aliasMaxWindow];
    if (!plan.isValid) {
        MPILogError(@"Invalid alias request - both users must exist and not be equal.");
        return NO;
    }

    aliasRequest.startTime = plan.startTime;
    aliasRequest.endTime = plan.endTime;
    if (plan.shouldWarnDateOrder) {
        MPILogWarning(@"Invalid alias request - Start date must occur before end date. Alias Request will likely fail");
    }
    
    dispatch_async([MParticle messageQueue], ^{
        
        [MParticle.sharedInstance.backendController skipNextUpload];
        [MParticle.sharedInstance.backendController waitForKitsAndUploadWithCompletionHandler:^{
            NSDictionary *aliasDictionary = [self.networkCommunication aliasRequestDictionaryWithSourceMPID:aliasRequest.sourceMPID
                                                                                            destinationMPID:aliasRequest.destinationMPID
                                                                                                  startTime:aliasRequest.startTime
                                                                                                    endTime:aliasRequest.endTime];
            // A reset before this runs leaves no network layer to build the body with, and the
            // alias is dropped.
            if (!aliasDictionary) {
                return;
            }
            NSData *uploadData = [NSJSONSerialization dataWithJSONObject:aliasDictionary options:0 error:nil];
            
            NSString *uuid = aliasDictionary[@"request_id"];
            
            MPUpload *upload = [[MPUpload alloc] initWithSessionId:nil
                                                          uploadId:0
                                                              UUID:uuid
                                                        uploadData:uploadData
                                                         timestamp:[NSDate date].timeIntervalSince1970
                                                        uploadType:MPUploadTypeAlias
                                                        dataPlanId:[MParticle sharedInstance].dataPlanId
                                                   dataPlanVersion:[MParticle sharedInstance].dataPlanVersion
                                                    uploadSettings:[MPUploadSettings currentUploadSettingsWithStateMachine:[MParticle sharedInstance].stateMachine networkOptions:[MParticle sharedInstance].networkOptions]];
            
            [MParticle.sharedInstance.persistenceAdapter saveUpload:upload optedOut:MParticle.sharedInstance.stateMachine.optOut];
            [MParticle.sharedInstance.backendController waitForKitsAndUploadWithCompletionHandler:nil];
        }];
        
    });
    
    return YES;
}

- (NSDictionary<NSNumber *, NSString *>*)currentUserIdentities {
    return self.currentUser.identities;
}

- (NSDictionary<NSNumber *, NSString *>*)userIdentitiesWithMpId:(NSNumber * _Nonnull)mpId {
    return [self getUser:mpId].identities;
}

@end

@implementation MPIdentityChange

@end

@implementation MPIdentityApiResult

@end

@implementation MPModifyApiResult

@end

@implementation MPIdentityHTTPErrorResponse

- (instancetype)initWithJsonObject:(NSDictionary *)dictionary httpCode:(NSInteger) httpCode {
    self = [super init];
    if (self) {
        NSDictionary *fields = [MPIdentityApiLogicPRIVATE errorFieldsFrom:dictionary httpCode:httpCode];
        _httpCode = httpCode;
        _code = [fields[@"code"] unsignedIntegerValue];
        _message = fields[@"message"];
    }
    return self;
}

- (instancetype)initWithCode:(MPIdentityErrorResponseCode) code message: (NSString *) message error: (NSError *) error {
    self = [super init];
    if (self) {
        _code = code;
        _innerError = error;
        _message = message;
    }
    return self;
}

- (NSString *)description {
    NSMutableString *description = [[NSMutableString alloc] initWithString:@"MPIdentityHTTPErrorResponse {\n"];
    [description appendFormat:@"  httpCode: %@\n", @(_httpCode)];
    [description appendFormat:@"  code: %@\n", @(_code)];
    [description appendFormat:@"  message: %@\n", _message];
    [description appendFormat:@"  inner error: %@\n", _innerError];
    [description appendString:@"}"];
    return description;
}

@end
