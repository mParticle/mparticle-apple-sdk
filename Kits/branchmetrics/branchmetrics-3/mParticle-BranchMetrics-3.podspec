Pod::Spec.new do |s|
    s.name             = "mParticle-BranchMetrics-3"
    s.module_name      = 'mParticle_BranchMetrics'
    s.version          = "9.10.1"
    s.summary          = "Branch Metrics integration for mParticle"
    s.description      = <<-DESC
                       This is the Branch Metrics integration for mParticle.
                       DESC
    s.homepage         = "https://www.mparticle.com"
    s.license          = { :type => 'Apache 2.0', :file => 'LICENSE' }
    s.author           = { "mParticle" => "support@mparticle.com" }
    s.source           = { :git => "https://github.com/mparticle-integrations/mparticle-apple-integration-branchmetrics-3.git", :tag => "v" + s.version.to_s }
    s.ios.deployment_target = "15.0"
    s.ios.source_files      = 'Sources/mParticle-BranchMetrics/**/*.{h,m}'
    s.ios.resource_bundles  = { 'mParticle-BranchMetrics-3-Privacy' => ['Sources/mParticle-BranchMetrics/PrivacyInfo.xcprivacy'] }
    s.ios.dependency 'mParticle-Apple-SDK', '~> 9.8', '>= 9.8.2'
    s.ios.dependency 'BranchSDK', '~> 3.4'
end
