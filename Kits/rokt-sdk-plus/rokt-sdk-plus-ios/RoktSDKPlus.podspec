Pod::Spec.new do |s|
  s.name = 'RoktSDKPlus'
  s.version = "9.10.1"
  s.summary = 'Rokt SDK+ umbrella: mParticle Apple SDK, mParticle–Rokt kit, and Rokt Payment Extension.'
  s.description = <<-DESC
    Single CocoaPods entry point for the mParticle Apple SDK, the mParticle Rokt integration kit
    (mParticle-Rokt with RoktContracts 2.x), and Rokt Payment Extension (Shoppable Ads).
  DESC
  s.homepage = 'https://github.com/ROKT/rokt-sdk-plus-ios'
  s.license = { :type => 'Apache 2.0', :file => 'LICENSE' }
  s.author = { 'ROKT' => 'nativeappsdev@rokt.com' }
  s.source = { :git => 'https://github.com/ROKT/rokt-sdk-plus-ios.git', :tag => 'v' + s.version.to_s }
  s.swift_version = '5.9'
  s.ios.deployment_target = '15.0'
  s.requires_arc = true
  s.source_files = 'Sources/RoktSDKPlus/**/*.swift'
  s.dependency 'mParticle-Rokt', s.version.to_s
  # Released in lockstep with Rokt-Widget, at the same version. Keep this requirement equal to the
  # mParticle-Rokt kit's Rokt-Widget requirement (Kits/rokt/rokt/mParticle-Rokt.podspec).
  s.dependency 'RoktPaymentExtension', '~> 5.7', '>= 5.8.0'
end
