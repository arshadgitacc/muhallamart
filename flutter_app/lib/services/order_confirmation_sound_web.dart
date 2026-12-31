import 'package:web/web.dart' as web;

web.AudioContext? _audioContext;

void playOrderConfirmationSound() {
  final context = _audioContext ??= web.AudioContext();
  context.resume();

  final now = context.currentTime;
  final oscillator = context.createOscillator();
  final gain = context.createGain();

  oscillator.type = 'sine';
  oscillator.frequency.setValueAtTime(880, now);
  oscillator.frequency.setValueAtTime(1175, now + 0.14);
  gain.gain.setValueAtTime(0.0001, now);
  gain.gain.linearRampToValueAtTime(0.16, now + 0.015);
  gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.36);

  oscillator.connect(gain);
  gain.connect(context.destination);
  oscillator.start(now);
  oscillator.stop(now + 0.36);
}
