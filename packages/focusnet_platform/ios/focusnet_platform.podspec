#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint focusnet_platform.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'focusnet_platform'
  s.version          = '0.0.1'
  s.summary          = 'FocusNet native bridge (Screen Time shielding on iOS).'
  s.description      = <<-DESC
A new Flutter plugin project.
                       DESC
  s.homepage         = 'http://example.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Your Company' => 'email@example.com' }
  s.source           = { :path => '.' }
  s.source_files = 'focusnet_platform/Sources/focusnet_platform/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '16.0'
  s.frameworks = 'FamilyControls', 'ManagedSettings', 'DeviceActivity', 'SwiftUI', 'UserNotifications'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.9'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  # s.resource_bundles = {'focusnet_platform_privacy' => ['focusnet_platform/Sources/focusnet_platform/PrivacyInfo.xcprivacy']}
end
