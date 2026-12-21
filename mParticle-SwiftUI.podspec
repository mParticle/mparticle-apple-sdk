Pod::Spec.new do |s|
    s.name             = "mParticle-SwiftUI"
    s.version          = "9.10.0"
    s.summary          = "Optional SwiftUI screen-tracking modifiers for the mParticle Apple SDK."

    s.description      = <<-DESC
                         Optional SwiftUI module providing `.mpScreen(_:id:attributes:)` and `.mpNoTrack(_:)` view modifiers
                         for the mParticle Apple SDK on iOS 15+ and tvOS 15+. Core `mParticle-Apple-SDK` never imports SwiftUI.
                         DESC

    s.homepage          = "https://www.mparticle.com"
    s.license           = { :type => 'Apache 2.0', :file => 'LICENSE'}
    s.author            = { "mParticle" => "support@mparticle.com" }
    s.source            = { :git => "https://github.com/mParticle/mparticle-apple-sdk.git", :tag => "v" + s.version.to_s }
    s.documentation_url = "https://docs.mparticle.com/developers/sdk/ios/screen-tracking/"
    s.social_media_url  = "https://twitter.com/mparticle"
    s.requires_arc      = true
    s.module_name       = 'mParticle_SwiftUI'
    s.ios.deployment_target  = "15.0"
    s.tvos.deployment_target = "15.0"
    s.swift_versions = ["5.0"]

    s.source_files = 'mParticle-SwiftUI/Sources/**/*.swift'
    s.frameworks = 'SwiftUI', 'UIKit'
    s.dependency 'mParticle-Apple-SDK', s.version.to_s
end
