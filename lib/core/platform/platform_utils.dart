import 'dart:io';

/// Desktop platforms that use Hiddify FFI + gRPC for VPN.
bool get isDesktopVpn => Platform.isWindows || Platform.isMacOS;

/// Desktop platforms with tray/window shell (includes Linux for UI copy only).
bool get isDesktopUi =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;
