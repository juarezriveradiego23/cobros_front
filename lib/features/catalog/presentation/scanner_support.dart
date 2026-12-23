import 'package:flutter/foundation.dart';

/// `true` donde `mobile_scanner` puede usar la cámara: web, Android, iOS y
/// macOS. En Linux y Windows se usa un lector USB o el teclado.
bool cameraScanSupported({TargetPlatform? platform, bool? isWeb}) {
  if (isWeb ?? kIsWeb) return true;
  return switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.macOS => true,
    _ => false,
  };
}
