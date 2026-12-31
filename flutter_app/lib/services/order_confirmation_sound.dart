import 'order_confirmation_sound_stub.dart'
    if (dart.library.html) 'order_confirmation_sound_web.dart' as platform;

void playOrderConfirmationSound() => platform.playOrderConfirmationSound();
