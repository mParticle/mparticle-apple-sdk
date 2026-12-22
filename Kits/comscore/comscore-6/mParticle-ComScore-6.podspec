Pod::Spec.new do |s|
    s.name             = "mParticle-ComScore-6"
    s.module_name      = 'mParticle_ComScore'
    s.version          = "9.10.1"
    s.summary          = "comScore integration for mParticle"
    s.description      = <<-DESC
                       This is the comScore integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mparticle-apple-integration-comscore-6.git", :tag => "v" + s.version.to_s }
    s.ios.deployment_target  = "15.0"
    s.tvos.deployment_target = "15.0"
    s.source_files      = 'Sources/mParticle-ComScore/**/*.{h,m}'
    s.resource_bundles  = { 'mParticle-ComScore-6-Privacy' => ['Sources/mParticle-ComScore/PrivacyInfo.xcprivacy'] }
    s.frameworks        = 'SystemConfiguration'
    s.dependency 'mParticle-Apple-SDK', '~> 9.8', '>= 9.8.2'
    s.dependency 'ComScore', '~> 6.12'
end
