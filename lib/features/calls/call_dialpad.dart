import 'package:flutter/material.dart';

import '../../core/haptics/app_haptics.dart';
import '../../theme/call_tokens.dart';
import '../../theme/tokens.dart';

/// لوحة الأرقام جوّه المكالمة (DTMF) — نفس أرقام الـAPK
/// (`layout/0x7f0e1941.xml`): شاشة الرقم 30sp، والشبكة 4×3 بكل مفتاح 88dp.
class InCallDialpad extends StatefulWidget {
  const InCallDialpad({super.key, required this.onDigit});

  /// بتتنادى مع كل رقم. بترجّع false لو النغمة مش اتبعتت (مفيش تراك صوت).
  final bool Function(String digit) onDigit;

  @override
  State<InCallDialpad> createState() => _InCallDialpadState();
}

class _InCallDialpadState extends State<InCallDialpad> {
  String _typed = '';

  static const List<List<String>> _keys = <List<String>>[
    <String>['1', ''],
    <String>['2', 'ABC'],
    <String>['3', 'DEF'],
    <String>['4', 'GHI'],
    <String>['5', 'JKL'],
    <String>['6', 'MNO'],
    <String>['7', 'PQRS'],
    <String>['8', 'TUV'],
    <String>['9', 'WXYZ'],
    <String>['*', ''],
    <String>['0', '+'],
    <String>['#', ''],
  ];

  void _press(String digit) {
    AppHaptics.trigger(AppHaptic.selection);
    // فشل إرسال النغمة ما يقفّلش اللوحة: الرقم بيظهر مهما حصل.
    try {
      widget.onDigit(digit);
    } catch (error) {
      debugPrint('[call] dtmf $error');
    }
    setState(() => _typed = '$_typed$digit');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      key: const Key('incall-dialpad'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16,
              CallTokens.dialpadDisplayPadTop,
              Space.u16,
              CallTokens.dialpadDisplayPadBottom,
            ),
            child: Text(
              _typed,
              key: const Key('incall-dialpad-display'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: CallTokens.dialpadDisplaySize,
                fontWeight: FontWeight.w300,
                color: c.textPrimary,
              ),
            ),
          ),
          for (int row = 0; row < CallTokens.dialpadRows; row++)
            SizedBox(
              height: CallTokens.dialpadKeyHeight,
              // الأرقام لازم تفضل 1-2-3 من الشمال لليمين مهما كانت لغة
              // الواجهة: الذاكرة العضلية للمستخدم مبنية على الترتيب ده،
              // وفي RTL كان بيطلع 3-2-1 وده بيكسر الاتصال من اللوحة.
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                children: <Widget>[
                  for (int col = 0; col < CallTokens.dialpadCols; col++)
                    Expanded(
                      child: InkWell(
                        onTap: () => _press(
                            _keys[row * CallTokens.dialpadCols + col][0]),
                        customBorder: const CircleBorder(),
                        highlightColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                        overlayColor:
                            const WidgetStatePropertyAll<Color>(
                                Colors.transparent),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Text(
                              _keys[row * CallTokens.dialpadCols + col][0],
                              style: TextStyle(
                                fontSize: CallTokens.dialpadKeyTextSize,
                                fontWeight: FontWeight.w400,
                                color: c.textPrimary,
                              ),
                            ),
                            if (_keys[row * CallTokens.dialpadCols + col][1]
                                .isNotEmpty)
                              Text(
                                _keys[row * CallTokens.dialpadCols + col][1],
                                style: TextStyle(
                                  fontSize: CallTokens.dialpadSubTextSize,
                                  letterSpacing: 1.5,
                                  color: c.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              ),
            ),
        ],
      ),
    );
  }
}
