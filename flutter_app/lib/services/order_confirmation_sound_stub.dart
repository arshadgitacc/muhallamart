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
