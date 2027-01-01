import 'order_confirmation_sound_stub.dart'
    if (dart.library.js_interop) 'order_confirmation_sound_web.dart' as platform;

Future<void> playOrderConfirmationSound({bool enabled = true}) async {
  if (!enabled) return;
  await platform.playOrderConfirmationSound();
}

Future<void> playIncomingOrderMelody({bool enabled = true}) async {
  if (!enabled) return;
  await platform.playIncomingOrderMelody();
}
