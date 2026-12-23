Pod::Spec.new do |s|
    s.name             = "mParticle-Apptentive-6"
    s.module_name      = 'mParticle_Apptentive'
    s.version          = "9.11.0"
    s.summary          = "Apptentive integration for mParticle"
    s.description      = <<-DESC
                       This is the Apptentive integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mparticle-apple-integration-apptentive-6.git", :tag => "v" + s.version.to_s }
    s.ios.deployment_target = "15.0"
    s.ios.source_files      = 'Sources/mParticle-Apptentive/**/*.{h,m}'
    s.ios.resource_bundles  = { 'mParticle-Apptentive-6-Privacy' => ['Sources/mParticle-Apptentive/PrivacyInfo.xcprivacy'] }
    s.ios.dependency 'mParticle-Apple-SDK', '~> 9.8', '>= 9.8.2'
    s.ios.dependency 'ApptentiveKit', '~> 6.6'
end
