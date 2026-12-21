#import <Foundation/Foundation.h>

@import mParticle_Apple_SDK;
@import mParticle_Kochava;

void mparticle_package_kit_xcframework_import_smoke(void) {
    (void)NSClassFromString(@"MPKitKochava");
    (void)mParticle_KochavaVersionNumber;
}
