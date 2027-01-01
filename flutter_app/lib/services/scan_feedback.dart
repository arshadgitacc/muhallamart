import 'package:flutter/services.dart';

/// Plays a short audible beep and tactile pulse when a scanned barcode matches.
/// Uses Flutter's built-in system sound and haptics so no extra native plugin is required.
Future<void> playMatchedBarcodeBeep() async {
  try {
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.mediumImpact();
  } catch (_) {
    // Ignore on platforms where system sound or haptics are unavailable.
  }
}

/// Plays a stronger multi-pulse alert chime + heavy haptic for incoming shopkeeper orders.
Future<void> playIncomingOrderAlertSound({bool enabled = true}) async {
  if (!enabled) return;
  try {
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 180));
    await SystemSound.play(SystemSoundType.alert);
  } catch (_) {
    // Ignore on platforms where system sound or haptics are unavailable.
  }
}
