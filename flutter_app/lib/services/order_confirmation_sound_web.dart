import 'package:web/web.dart' as web;

web.AudioContext? _audioContext;

Future<void> playOrderConfirmationSound() async {
  // Cheerful 4-note ascending celebratory melody: C5 -> E5 -> G5 -> C6
  await _playNotes(const [
    (freq: 523.25, start: 0.00, dur: 0.14),
    (freq: 659.25, start: 0.12, dur: 0.14),
    (freq: 783.99, start: 0.24, dur: 0.16),
    (freq: 1046.50, start: 0.38, dur: 0.34),
  ]);
}

Future<void> playIncomingOrderMelody() async {
  // Distinct rising shopkeeper alert chime: E5 -> A5 -> D6 -> E6
  await _playNotes(const [
    (freq: 659.25, start: 0.00, dur: 0.15),
    (freq: 880.00, start: 0.14, dur: 0.15),
    (freq: 1174.66, start: 0.28, dur: 0.17),
    (freq: 1318.51, start: 0.44, dur: 0.32),
  ]);
}

Future<void> _playNotes(
  List<({double freq, double start, double dur})> notes,
) async {
  try {
    final context = _audioContext ??= web.AudioContext();
    context.resume();

    final base = context.currentTime;
    for (final note in notes) {
      final osc = context.createOscillator();
      final overtone = context.createOscillator();
      final gain = context.createGain();
      final overtoneGain = context.createGain();

      osc.type = 'sine';
      overtone.type = 'triangle';
      osc.frequency.setValueAtTime(note.freq, base + note.start);
      overtone.frequency.setValueAtTime(note.freq * 2, base + note.start);

      gain.gain.setValueAtTime(0.0001, base + note.start);
      gain.gain.linearRampToValueAtTime(0.20, base + note.start + 0.018);
      gain.gain.exponentialRampToValueAtTime(0.0001, base + note.start + note.dur);

      overtoneGain.gain.setValueAtTime(0.0001, base + note.start);
      overtoneGain.gain.linearRampToValueAtTime(0.04, base + note.start + 0.018);
      overtoneGain.gain.exponentialRampToValueAtTime(0.0001, base + note.start + note.dur);

      osc.connect(gain);
      overtone.connect(overtoneGain);
      gain.connect(context.destination);
      overtoneGain.connect(context.destination);

      osc.start(base + note.start);
      overtone.start(base + note.start);
      osc.stop(base + note.start + note.dur + 0.03);
      overtone.stop(base + note.start + note.dur + 0.03);
    }
  } catch (_) {
    // Ignore audio restrictions if browser blocks playback
  }
}
