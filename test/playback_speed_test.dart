import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/playback_speed.dart';

/// سرعة الفيديو: اللف على السرعات والتسمية العربية.
void main() {
  test('السرعة بتتلف ١ ← ١.٥ ← ٢ ← ١', () {
    expect(PlaybackSpeed.next(1.0), 1.5);
    expect(PlaybackSpeed.next(1.5), 2.0);
    expect(PlaybackSpeed.next(2.0), 1.0);
  });

  test('سرعة مش من القايمة بتبدأ من ١×', () {
    expect(PlaybackSpeed.next(0.75), 1.0);
  });

  test('التسمية بأرقام عربية-هندية', () {
    expect(PlaybackSpeed.label(1.0), '١×');
    expect(PlaybackSpeed.label(1.5), '١.٥×');
    expect(PlaybackSpeed.label(2.0), '٢×');
  });
}
