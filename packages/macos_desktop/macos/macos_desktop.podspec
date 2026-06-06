Pod::Spec.new do |s|
  s.name             = 'macos_desktop'
  s.version          = '0.0.1'
  s.summary          = 'macOS desktop integrations for KIFI VPN'
  s.description      = <<-DESC
macOS desktop integrations for KIFI VPN.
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
