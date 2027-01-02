import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'settings_widgets.dart';

/// نافذة «اختصارات لوحة المفاتيح» — نفس اختصارات واتساب على السطح المكتبي.
///
/// القاعدة اللي بتمشي هنا: **كل سطر في الشاشة له اختصار شغّال فعلًا**، وكل
/// اختصار شغّال له سطر. مفيش بند متطبوع للعرض: اختصارات واتساب اللي مش
/// متوصّلة عندنا (أرشفة/كتم/تثبيت محادثة مختارة، واختصارات المكالمات)
/// مش مكتوبة هنا لحد ما تتوصّل — قايمة فيها أزرار ميتة أسوأ من قايمة أقصر.
///
/// الأرقام من واتساب ويب: شيب المفتاح 27 عالي، نصف قطر 6، خلفية
/// `rgba(209,215,219,.12)`، نص 12/400، وعرض مجموعة المفاتيح 150 بيبدأ
/// من اليمين في RTL.
class KeyboardShortcutsScreen extends StatelessWidget {
  const KeyboardShortcutsScreen({super.key});

  /// أقسام القايمة: عنوان + صفوف (اسم الإجراء، ومفاتيحه).
  static const List<_ShortcutSection> sections = <_ShortcutSection>[
    _ShortcutSection('الدردشات', <_Shortcut>[
      _Shortcut('بحث', <String>['Ctrl', 'Alt', '/']),
      _Shortcut('بحث سريع', <String>['Ctrl', 'K']),
      _Shortcut('التنقل بين المحادثات', <String>['Alt', '↓ / ↑']),
      _Shortcut('دردشة جديدة', <String>['Ctrl', 'Alt', 'N']),
      _Shortcut('الإعدادات', <String>['Ctrl', 'Alt', ',']),
      _Shortcut('الدردشة التالية', <String>['Ctrl', 'Alt', 'Shift', ']']),
      _Shortcut('الدردشة السابقة', <String>['Ctrl', 'Alt', 'Shift', '[']),
      _Shortcut('إغلاق البحث', <String>['Escape']),
    ]),
    _ShortcutSection('المحادثة', <_Shortcut>[
      _Shortcut('البحث في الدردشة', <String>['Ctrl', 'Shift', 'F']),
      _Shortcut('لوحة الملصقات والرموز التعبيرية', <String>['Ctrl', 'Alt', 'S']),
      _Shortcut('فتح القائمة المنسدلة للمرفقات', <String>['Alt', 'A']),
      _Shortcut('فتح معلومات الدردشة', <String>['Alt', 'I']),
      _Shortcut('إغلاق الدردشة', <String>['Escape']),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('اختصارات لوحة المفاتيح', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
                vertical: Space.u12,
              ),
              children: <Widget>[
                for (final section in sections) ...<Widget>[
                  SettingsSectionLabel(section.title),
                  SettingsCard(
                    children: <Widget>[
                      for (final shortcut in section.items)
                        _ShortcutRow(shortcut: shortcut),
                    ],
                  ),
                ],
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.spacing.xl,
                    context.spacing.md,
                    context.spacing.xl,
                    0,
                  ),
                  child: Text(
                    'الاختصارات شغالة على الويب وسطح المكتب، وعلى أي جهاز '
                    'متوصل بكيبورد.',
                    style: context.texts.bodySmall,
                  ),
                ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.spacing.xl,
                    context.spacing.lg,
                    context.spacing.xl,
                    context.spacing.lg,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: settingsPrimaryButton(
                      context,
                      label: 'موافق',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// صف اختصار: اسم الإجراء على اليمين، ومفاتيحه في صندوق 150 على الشمال.
class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.shortcut});

  final _Shortcut shortcut;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: SettingsType.rowHorizontalPadding,
          vertical: Space.u8,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                shortcut.label,
                style: context.typography.listTitle
                    .copyWith(fontSize: SettingsType.rowTitleSize),
              ),
            ),
            const SizedBox(width: Space.u12),
            // عرض المجموعة ثابت زي واتساب، والشيبس بتبدأ من اليمين في
            // RTL وتلفّ لو ماكفّتش.
            SizedBox(
              width: _keysWidth,
              child: Wrap(
                alignment: WrapAlignment.start,
                textDirection: TextDirection.rtl,
                spacing: _chipGap,
                runSpacing: _chipGap,
                children: <Widget>[
                  for (final key in shortcut.keys) _KbdChip(label: key),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شيب المفتاح: 27 عالي، نصف قطر 6، خلفية أبيض-رمادي ١٢٪، نص 12/400.
class _KbdChip extends StatelessWidget {
  const _KbdChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _chipHeight,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: Space.u8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _chipBg,
        borderRadius: BorderRadius.circular(Radii.r6),
      ),
      child: Text(
        label,
        style: TextStyle(
              fontSize: FontSizes.s12,
          fontWeight: FontWeight.w400,
          height: 1.2,
          color: context.colors.textPrimary,
        ),
      ),
    );
  }
}

/// ارتفاع شيب المفتاح (واتساب: 27).
const double _chipHeight = 27;

/// خلفية الشيب: `rgba(209,215,219,.12)` من واتساب.
const Color _chipBg = Color(0x1FD1D7DB); // design-lint: ok (لون مقاس)

/// المسافة بين الشيبس (واتساب: ~4).
const double _chipGap = 4; // design-lint: ok (مسافة مقاسة)

/// عرض صندوق المفاتيح (واتساب: 150).
const double _keysWidth = 150; // design-lint: ok (مقاس مقاس)

/// صف اختصار واحد.
class _Shortcut {
  const _Shortcut(this.label, this.keys);

  final String label;
  final List<String> keys;
}

/// قسم في نافذة الاختصارات.
class _ShortcutSection {
  const _ShortcutSection(this.title, this.items);

  final String title;
  final List<_Shortcut> items;
}
