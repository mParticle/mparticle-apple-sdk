Pod::Spec.new do |s|
    s.name             = "mParticle-Leanplum-6"
    s.module_name      = 'mParticle_Leanplum'
    s.version          = "9.11.0"
    s.summary          = "Leanplum integration for mParticle"
    s.description      = <<-DESC
                       This is the Leanplum integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mparticle-apple-integration-leanplum-6.git", :tag => "v" + s.version.to_s }
    s.ios.deployment_target = "15.0"
    s.ios.source_files      = 'Sources/mParticle-Leanplum/**/*.{h,m}'
    s.ios.resource_bundles  = { 'mParticle-Leanplum-6-Privacy' => ['Sources/mParticle-Leanplum/PrivacyInfo.xcprivacy'] }
    s.ios.dependency 'mParticle-Apple-SDK', '~> 9.8', '>= 9.8.2'
    s.ios.dependency 'Leanplum-iOS-SDK', '~> 6.0'
    # Leanplum 6 targets iOS 9 but accepts any CleverTap 7.x; CleverTap 7.9.1 requires iOS 15.
    s.ios.dependency 'CleverTap-iOS-SDK', '>= 7.1', '< 7.9.1'
end
