import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _orderSoundChannel = MethodChannel('purchoony/order_confirmation_sound');

/// Plays a confirmation sound and haptic feedback on supported mobile platforms.
Future<void> playOrderConfirmationSound() async {
  try {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        await _orderSoundChannel.invokeMethod<void>('play');
        await HapticFeedback.mediumImpact();
      case TargetPlatform.iOS:
        await SystemSound.play(SystemSoundType.click);
        await HapticFeedback.mediumImpact();
      default:
        return;
    }
  } on PlatformException catch (error) {
    debugPrint('Order confirmation sound failed: ${error.message}');
  } on MissingPluginException catch (error) {
    debugPrint('Order confirmation sound is unavailable: $error');
  }
}

/// Plays a distinct shopkeeper incoming-order chime + heavy haptic on mobile.
Future<void> playIncomingOrderMelody() async {
  try {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        await _orderSoundChannel.invokeMethod<void>('playIncomingOrder');
        await HapticFeedback.heavyImpact();
      case TargetPlatform.iOS:
        await SystemSound.play(SystemSoundType.alert);
        await HapticFeedback.heavyImpact();
        await Future<void>.delayed(const Duration(milliseconds: 180));
        await SystemSound.play(SystemSoundType.alert);
      default:
        return;
    }
  } on PlatformException catch (error) {
    debugPrint('Incoming order melody failed: ${error.message}');
  } on MissingPluginException catch (error) {
    debugPrint('Incoming order melody is unavailable: $error');
  }
}
