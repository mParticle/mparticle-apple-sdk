Pod::Spec.new do |s|
    s.name             = "mParticle-Optimizely-4"
    s.module_name      = 'mParticle_Optimizely'
    s.version          = "9.10.0"
    s.summary          = "Optimizely integration for mParticle"
    s.description      = <<-DESC
                       This is the Optimizely integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mparticle-apple-integration-optimizely-4.git", :tag => "v" + s.version.to_s }
    s.ios.deployment_target  = "15.0"
    s.tvos.deployment_target = "15.0"
    s.source_files      = 'Sources/mParticle-Optimizely/**/*.{h,m}'
    s.resource_bundles  = { 'mParticle-Optimizely-4-Privacy' => ['Sources/mParticle-Optimizely/PrivacyInfo.xcprivacy'] }
    s.dependency 'mParticle-Apple-SDK', '~> 9.8', '>= 9.8.2'
    s.dependency 'OptimizelySwiftSDK', '~> 4.0'
end
