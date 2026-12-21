Pod::Spec.new do |s|
    s.name             = "mParticle-FirebaseGA4-12"
    s.module_name      = 'mParticle_FirebaseGA4'
    s.version          = "9.10.0"
    s.summary          = "Firebase Analytics (GA4) integration for mParticle"
    s.description      = <<-DESC
                       This is the Firebase Analytics (GA4) integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mparticle-apple-integration-google-analytics-firebase-ga4-12.git", :tag => "v" + s.version.to_s }
    s.static_framework = true
    s.ios.deployment_target  = "15.0"
    s.tvos.deployment_target = "15.0"
    s.source_files      = 'Sources/mParticle-FirebaseGA4/**/*.{h,m}'
    s.resource_bundles  = { 'mParticle-Google-Analytics-Firebase-GA4-12-Privacy' => ['Sources/mParticle-FirebaseGA4/PrivacyInfo.xcprivacy'] }
    s.dependency 'mParticle-Apple-SDK', '~> 9.8', '>= 9.8.2'
    s.dependency 'FirebaseAnalytics', '~> 12.0'
end
