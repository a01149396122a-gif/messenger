import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_kit.dart';
import '../settings/settings_widgets.dart';

/// شاشة «إعدادات تحديث التطبيق» — زي واتساب بالحرف (لقطة المستخدم،
/// ٣٦٠×٨٠٠: صفّين بمفتاح، وقسمين بعنوان).
///
/// المقاسات من اللقطة (`dp = px × 1.25` لأن اللقطة مصغّرة ٠.٨):
/// - هيدر ٥٦dp بسهم رجوع وعنوان ١٦sp.
/// - عنوان قسم ١٦sp، بفراغ ١٦dp قبله.
/// - صف: عنوان ١٦sp + شرح ١٣sp رمادي، حشو ١٦dp، **من غير أيقونة ومن
///   غير سهم** — الصفوف هنا نص ومفتاح بس.
///
/// المفتاحان محفوظان محليًا: «تحديث تلقائي» بيسأل السيرفر من غير ما
/// المستخدم يدوس، و«إشعار عند توفر تحديث» بيسمح بشريط التحديث فوق
/// قايمة المحادثات. الاتنين مفتوحين افتراضيًا.
class UpdateSettingsScreen extends StatefulWidget {
  const UpdateSettingsScreen({
    super.key,
    this.version,
    this.onCheck,
    this.checking = false,
  });

  /// النسخة الحالية اللي بتتعرض في صف «التحقق من التحديثات».
  final String? version;

  /// فحص التحديث دلوقتي — نفس فحص صف الإعدادات القديم.
  final Future<void> Function()? onCheck;

  final bool checking;

  static const String autoKey = 'update_auto_v1';
  static const String notifyKey = 'update_notify_v1';

  @override
  State<UpdateSettingsScreen> createState() => _UpdateSettingsScreenState();
}

class _UpdateSettingsScreenState extends State<UpdateSettingsScreen> {
  bool _auto = true;
  bool _notify = true;
  bool _loaded = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _checking = widget.checking;
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _auto = prefs.getBool(UpdateSettingsScreen.autoKey) ?? true;
      _notify = prefs.getBool(UpdateSettingsScreen.notifyKey) ?? true;
      _loaded = true;
    });
  }

  Future<void> _setAuto(bool value) async {
    setState(() => _auto = value);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(UpdateSettingsScreen.autoKey, value);
  }

  Future<void> _setNotify(bool value) async {
    setState(() => _notify = value);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(UpdateSettingsScreen.notifyKey, value);
  }

  Future<void> _check() async {
    final Future<void> Function()? onCheck = widget.onCheck;
    if (onCheck == null || _checking) return;
    setState(() => _checking = true);
    try {
      await onCheck();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('إعدادات تحديث التطبيق'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(
          child: ListView(
            padding: const EdgeInsets.only(bottom: Space.u24),
            children: <Widget>[
              const SettingsKitLabel('تحديثات التطبيق'),
              SettingsKitCard(
                children: <Widget>[
                  _ToggleRow(
                    key: const ValueKey<String>('update_auto_row'),
                    title: 'تحديث Kokly تلقائيًا',
                    subtitle: _auto
                        ? 'بينزّل التحديث في الخلفية ويثبّته لما تفتح التطبيق'
                        : 'مش بينزّل حاجة من غير ما تدوس «تحقق»',
                    value: _auto,
                    onChanged: _loaded ? _setAuto : null,
                  ),
                  _LinkRow(
                    key: const ValueKey<String>('update_check_row'),
                    title: 'التحقق من التحديثات',
                    // الرقم في سطر تحته مش في الآخر: «النسخة الحالية
                    // 0.3.150+329» جنب العنوان كانت بتتقص لـ«...0.3.150+3».
                    subtitle: widget.version == null
                        ? null
                        : 'النسخة الحالية \u2066${widget.version}\u2069',
                    value: _checking ? 'بيفحص…' : null,
                    onTap: widget.onCheck == null || _checking ? null : _check,
                  ),
                ],
              ),
              const SettingsKitLabel('الإشعارات'),
              SettingsKitCard(
                children: <Widget>[
                  _ToggleRow(
                    key: const ValueKey<String>('update_notify_row'),
                    title: 'تحديث Kokly متوفر',
                    subtitle: 'تلقي إشعارات عند توفر تحديثات.',
                    value: _notify,
                    onChanged: _loaded ? _setNotify : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صف بعنوان وشرح ومفتاح — من غير أيقونة، زي اللقطة.
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Container(
          constraints: const BoxConstraints(minHeight: Space.u68),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: Space.u16,
            vertical: Space.u12,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      style: context.typography.listTitle.copyWith(
                fontSize: FontSizes.s16,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: Space.u2),
                    Text(
                      subtitle,
                      style: context.typography.subtitle.copyWith(
                fontSize: FontSizes.s13,
                        height: 1.3,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.u12),
              Switch(
                value: value,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صف نصي بسهم وقيمة — للفحص اليدوي.
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String? v = value;
    final String? sub = subtitle;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: Space.u56),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u16,
          vertical: Space.u12,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    title,
                    style: context.typography.listTitle.copyWith(
                fontSize: FontSizes.s16,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  if (sub != null)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.subtitle.copyWith(
                fontSize: FontSizes.s13,
                        color: context.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            if (v != null)
              Text(
                v,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.typography.subtitle.copyWith(
                fontSize: FontSizes.s13,
                  color: context.colors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
