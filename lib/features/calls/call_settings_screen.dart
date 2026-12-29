import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/settings/app_settings_store.dart';
import '../../data/crash_reporting.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../settings/settings_kit.dart';
import '../settings/settings_widgets.dart';
import 'call_favourites_screen.dart';
import 'call_kit_service.dart';
import 'call_ringtone_screen.dart';
import 'call_sound_prefs.dart';

/// إعدادات المكالمات: النغمة، الاهتزاز، وشكل إشعار المكالمة الواردة.
///
/// كل صف هنا ليه مستهلك حقيقي:
/// - النغمة: `CallRinger.start` بيقراها قبل ما يشغّل الصوت.
/// - الاهتزاز: `CallRinger.start` بيوقف النبضة لما يتقفل.
/// - شكل الإشعار: `CallKitService.incomingParams` بيمرّره للبلجن
///   (`isShowFullLockedScreen`).
/// - إذن الشاشة الكاملة: أندرويد ١٤+ مابيسمحش بالشكل ده من غيره، فالصف
///   بيطلبه ويقول النتيجة.
///
/// مفيش صف هنا بيعرض اختيار من غير ما الكود يقراه.
class CallSettingsScreen extends StatefulWidget {
  const CallSettingsScreen({super.key, this.soundPrefs});

  /// للاختبار: نغمة الرنين ليها تخزينها الخاص (`CallSoundPrefs`).
  final CallSoundPrefs? soundPrefs;

  @override
  State<CallSettingsScreen> createState() => _CallSettingsScreenState();
}

class _CallSettingsScreenState extends State<CallSettingsScreen> {
  CallRingtone? _ringtone;
  bool _checkingPermission = false;

  @override
  void initState() {
    super.initState();
    unawaited(AppSettingsStore.instance.load());
    unawaited(_loadRingtone());
  }

  Future<void> _loadRingtone() async {
    final value =
        await (widget.soundPrefs ?? CallSoundPrefs.instance).load();
    if (!mounted) return;
    setState(() => _ringtone = value);
  }

  String get _ringtoneLabel => switch (_ringtone) {
        CallRingtone.silent => 'صامت',
        CallRingtone.ring => 'نغمة رسايل',
        null => '…',
      };

  Future<void> _openRingtone() async {
    await Navigator.of(context).push<void>(
      AppPageRoute<void>(
        builder: (_) => CallRingtoneScreen(prefs: widget.soundPrefs),
      ),
    );
    if (mounted) await _loadRingtone();
  }

  /// إذن «الإشعارات على الشاشة الكاملة» — أندرويد ١٤+ بس.
  Future<void> _askFullScreenPermission() async {
    if (_checkingPermission) return;
    setState(() => _checkingPermission = true);
    try {
      final ok = await CallKitService.instance.ensureFullScreenPermission();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(ok
            ? 'شاشة المكالمة مسموح لها تظهر على قفل الشاشة'
            : 'لو التليفون أندرويد ١٤ أو أحدث، فعّل «الإشعارات على الشاشة الكاملة» من إعدادات النظام'),
      ));
    } catch (error, stack) {
      CrashReporting.recordUnexpected(
        error,
        stack,
        reason: 'call_settings_permission',
        stage: 'full_screen_permission',
      );
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('مش قادرين نفتح إعدادات النظام من هنا'),
        ));
      }
    } finally {
      if (mounted) setState(() => _checkingPermission = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppSettingsStore settings = AppSettingsStore.instance;
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('إعدادات المكالمات', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
              children: <Widget>[
                const SettingsKitLabel('الصوت'),
                SettingsKitCard(
                  children: <Widget>[
                    SettingsTile(
                      icon: Icons.music_note_outlined,
                      title: 'نغمة الرنين',
                      subtitle: 'بتسمعها قبل ما تختارها',
                      value: _ringtoneLabel,
                      onTap: _openRingtone,
                    ),
                    // المفضلة كانت بتتفتح من أيقونة النجمة في شريط لوحة
                    // الأرقام، والشريط بقى زي واتساب (رجوع + عنوان) فالأيقونة
                    // اتشالت. الصف ده بيسدّ الطريق الوحيد الباقي للشاشة.
                    SettingsTile(
                      icon: Icons.star_outline_rounded,
                      title: 'المفضلة',
                      subtitle: 'الناس اللي بتتصل بيهم بضغطة من لوحة الأرقام',
                      onTap: () => Navigator.of(context).push<void>(
                        AppPageRoute<void>(
                          builder: (_) => const CallFavouritesScreen(),
                        ),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: settings.callVibrate,
                      builder: (BuildContext context, bool value, _) =>
                          SettingsKitSwitch(
                        icon: Icons.vibration,
                        title: 'اهتزاز عند الرنين',
                        subtitle: value
                            ? 'الموبايل بيهتز مع نغمة الرنين'
                            : 'صوت بس، من غير اهتزاز',
                        value: value,
                        onChanged: settings.setCallVibrate,
                      ),
                    ),
                  ],
                ),
                const SettingsKitLabel('شكل إشعار المكالمة'),
                SettingsKitCard(
                  children: <Widget>[
                    ValueListenableBuilder<CallNotificationStyle>(
                      valueListenable: settings.callNotificationStyle,
                      builder: (BuildContext context,
                          CallNotificationStyle style, _) {
                        return Column(
                          children: <Widget>[
                            _StyleRow(
                              title: 'شاشة كاملة',
                              subtitle:
                                  'المكالمة بتاخد الشاشة زي واتساب — محتاجة إذن على أندرويد ١٤+',
                              selected:
                                  style == CallNotificationStyle.fullScreen,
                              onTap: () => settings.setCallNotificationStyle(
                                  CallNotificationStyle.fullScreen),
                            ),
                            _StyleRow(
                              title: 'شريط أعلى',
                              subtitle:
                                  'إشعار عادي فوق الشاشة، وتفتح المكالمة بنفسك',
                              selected: style == CallNotificationStyle.banner,
                              onTap: () => settings.setCallNotificationStyle(
                                  CallNotificationStyle.banner),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
                const SettingsKitLabel('إذن النظام'),
                SettingsKitCard(
                  children: <Widget>[
                    SettingsTile(
                      icon: Icons.fullscreen_rounded,
                      title: 'شاشة المكالمة على قفل الشاشة',
                      subtitle: _checkingPermission
                          ? 'بنسأل النظام…'
                          : 'أندرويد ١٤+ بيطلب إذن خاص للنوع ده',
                      showChevron: false,
                      onTap:
                          _checkingPermission ? null : _askFullScreenPermission,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u24,
                    Space.u16,
                    Space.u24,
                    0,
                  ),
                  child: Text(
                    'الإعدادات دي بتتحفظ على الجهاز وبتتطبق على المكالمات الجاية.',
                    style: context.texts.bodySmall?.copyWith(
                      color: context.colors.textSecondary,
                      height: 1.5,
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

/// خيار واحد من خيارين: دائرة اختيار + عنوان + سطر توضيحي.
class _StyleRow extends StatelessWidget {
  const _StyleRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SettingsTile(
      icon: selected ? Icons.radio_button_checked : Icons.radio_button_off,
      iconColor: selected ? context.colors.primary : context.colors.textSecondary,
      title: title,
      subtitle: subtitle,
      showChevron: false,
      onTap: onTap,
    );
  }
}
