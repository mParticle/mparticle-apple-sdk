Pod::Spec.new do |s|
    s.name             = "mParticle-Rokt"
    s.version          = "9.10.0"
    s.summary          = "Rokt integration for mParticle"
    s.description      = <<-DESC
                       This is the Rokt integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mp-apple-integration-rokt.git", :tag => "v" + s.version.to_s }
    s.swift_version = "5.5"
    s.ios.deployment_target = "15.0"
    s.ios.source_files      = 'Sources/mParticle-Rokt/**/*.{h,m}', 'Sources/mParticle-Rokt-Internal/**/*.swift', 'Sources/mParticle-Rokt-Swift/**/*.swift'
    s.ios.resource_bundles  = { 'mParticle-Rokt-Privacy' => ['Sources/mParticle-Rokt/PrivacyInfo.xcprivacy'] }
    s.ios.dependency 'mParticle-Apple-SDK', '~> 9.9', '>= 9.9.0'
    s.ios.dependency 'RoktContracts', '~> 2.1'
    # Rokt SDK+ pins RoktPaymentExtension, which ships in lockstep with Rokt-Widget; change its
    # requirement in Kits/rokt-sdk-plus/rokt-sdk-plus-ios/RoktSDKPlus.podspec together with this one.
    s.ios.dependency 'Rokt-Widget', '~> 5.7', '>= 5.8.0'
end
