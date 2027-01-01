import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/call_tokens.dart';

/// حارس أرقام شاشة المكالمة من الـAPK:
/// - `layout/0x7f0e033a.xml` (merge): أزرار الصف كلها `WDSButton` بهوامش
///   `layout_marginTop/Bottom` = `0x7f0701d3` = **8dp**، و`Start/End` =
///   `0x7f0701d2` = **0dp**؛ مجموعة الأزرار `0x7f0701d8` = **8dp** من الجنب.
/// - `0x7f0e0345`: `header_text` = `WDSTextView` بستايل `wds_font_body1`،
///   maxLines 2، وهوامش فوق/تحت `0x7f0701e4`/`0x7f0701dc` = **16dp**.
/// - `0x7f0e0341`: الفاصل `0x7f071365` = **0.5dp**.
/// - أيقونات الأزرار: `ic_voip_mute_filled_selector` / `ic_action_end_call_filled`
///   / `ic_call_white` = **24dp** (`icons-f59f3296.md`).
Widget _host(CallUiState state) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: CallView(
        state: state,
        onAccept: () {},
        onDecline: () {},
        onHangUp: () {},
        onMute: () {},
        onSpeaker: () {},
        onRetry: () {},
        onOpenSettings: () {},
        onClose: () {},
      ),
    );

const CallUiState _active = CallUiState(
  phase: CallPhase.active,
  peerName: 'سارة',
  note: 'مكالمة صوتية',
  duration: Duration(seconds: 65),
);

Future<void> _pump(WidgetTester tester, CallUiState state) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(state));
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('أيقونات أزرار المكالمة ٢٤dp', (WidgetTester tester) async {
    await _pump(tester, _active);
    expect(CallTokens.callIconSize, 24,
        reason: 'APK: أيقونات المكالمة 24dp مش 28');
    final Icon mute = tester.widget<Icon>(find.byIcon(Icons.mic_rounded).first);
    expect(mute.size, 24, reason: 'الزرار بيرسم الأيقونة بمقاس التوكن');
    final Icon end = tester
        .widget<Icon>(find.byIcon(Icons.call_end_rounded).first);
    expect(end.size, 24);
  });
}
