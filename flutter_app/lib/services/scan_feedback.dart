import 'package:flutter/services.dart';

import 'order_confirmation_sound.dart';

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

/// Plays a distinct incoming-order melody + heavy haptic for shopkeepers.
Future<void> playIncomingOrderAlertSound({bool enabled = true}) async {
  if (!enabled) return;
  await playIncomingOrderMelody(enabled: true);
}
