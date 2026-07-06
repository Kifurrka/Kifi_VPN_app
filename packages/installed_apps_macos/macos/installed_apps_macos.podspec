#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
#
Pod::Spec.new do |s|
  s.name             = 'installed_apps_macos'
  s.version          = '0.0.1'
  s.summary          = 'Enumerates installed macOS applications for split tunneling.'
  s.description      = <<-DESC
Enumerates installed macOS applications for split tunneling.
                       DESC
  s.homepage         = 'https://github.com/vpnapp'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'KIFI VPN' => 'dev@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'FlutterMacOS'
  s.platform = :osx, '12.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
