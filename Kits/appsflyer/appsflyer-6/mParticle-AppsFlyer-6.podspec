Pod::Spec.new do |s|
    s.name             = "mParticle-AppsFlyer-6"
    s.module_name      = 'mParticle_AppsFlyer'
    s.version          = "9.10.1"
    s.summary          = "AppsFlyer integration for mParticle"
    s.description      = <<-DESC
                       This is the AppsFlyer integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mparticle-apple-integration-appsflyer-6.git", :tag => "v" + s.version.to_s }
    s.static_framework = true
    s.ios.deployment_target = "15.0"
    s.ios.source_files      = 'Sources/mParticle-AppsFlyer/**/*.{h,m}'
    s.ios.resource_bundles  = { 'mParticle-AppsFlyer-6-Privacy' => ['Sources/mParticle-AppsFlyer/PrivacyInfo.xcprivacy'] }
    s.ios.dependency 'mParticle-Apple-SDK', '~> 9.8', '>= 9.8.2'
    s.ios.dependency 'AppsFlyerFramework', '~> 6.0'
end
