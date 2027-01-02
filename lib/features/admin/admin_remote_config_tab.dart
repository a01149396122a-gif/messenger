import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// تاب «إعدادات عن بعد»: قراءة وتعديل `app_remote_config` من التطبيق.
///
/// الشاشة بتعرض المفاتيح المعروفة بس (سقف الكاش، حدود الميديا، مفاتيح
/// الميزات، الطرح التدريجي) بنوع كل مفتاح. التحقق بيحصل مرتين: هنا قبل
/// الإرسال (نوع + مدى + صيغة)، وعلى السيرفر جوه
/// `admin_remote_config_set` (نفس الشيك + إن المفتاح والقسم معروفين).
///
/// الحفظ بيرفع `config_version`، والعملاء بيقارنوا الرقم ده وبياخدوا
/// التغيير من غير تحديث APK — ده اللي مكتوب في الشريط فوق.
class AdminRemoteConfigTab extends StatefulWidget {
  const AdminRemoteConfigTab({
    super.key,
    required this.admin,
    this.canWrite = true,
    this.role = '',
  });

  final AdminRepository admin;

  /// المالك بس اللي بيعدّل (نفس شرط السيرفر). المشرف بيقرا بس.
  final bool canWrite;

  /// الدور الحالي — بيتعرض في سبب القفل.
  final String role;

  @override
  State<AdminRemoteConfigTab> createState() => _AdminRemoteConfigTabState();
}

/// نوع قيمة المفتاح — بيحدد الودجت والتحقق.
enum _FieldKind { toggle, integer, text, hex, url }

/// مفتاح واحد قابل للتعديل: قسمه ومفتاحه في الحمولة + الاسم العربي.
class _FieldSpec {
  const _FieldSpec(
    this.section,
    this.key,
    this.label,
    this.kind, {
    this.min,
    this.max,
    this.wired = false,
  });

  final String section;
  final String key;
  final String label;
  final _FieldKind kind;
  final int? min;
  final int? max;

  /// التطبيق بيقرا المفتاح ده فعليًا من الصف.
  ///
  /// اللي مش متوصّل بيظهر في اللوحة متعلّم عليه «مش متوصل»: القيمة بتتحفظ
  /// على السيرفر وبتفضل ديكور لحد ما حد يوصلها في الكود. العلامة مقصودة
  /// عشان المالك ما يفتكرش إن مفتاح شغّال وهو مش شغّال — والمفاتيح مايتشالش
  /// من اللوحة.
  final bool wired;

  String get path => '$section.$key';
}

const List<_FieldSpec> _specs = <_FieldSpec>[
  _FieldSpec('maintenance', 'enabled', 'وضع الصيانة', _FieldKind.toggle,
      wired: true),
  _FieldSpec('maintenance', 'message_ar', 'رسالة الصيانة', _FieldKind.text,
      wired: true),
  _FieldSpec('version_gate', 'min_build', 'أقل إصدار مسموح', _FieldKind.integer,
      min: 1, max: 100000),
  _FieldSpec('version_gate', 'latest_build', 'أحدث إصدار', _FieldKind.integer,
      min: 1, max: 100000),
  _FieldSpec('version_gate', 'update_url', 'رابط التحديث', _FieldKind.url),
  _FieldSpec('version_gate', 'message_ar', 'رسالة التحديث', _FieldKind.text),
  _FieldSpec('branding', 'app_title', 'اسم التطبيق', _FieldKind.text),
  _FieldSpec('branding', 'developer_name', 'اسم المطوّر', _FieldKind.text),
  _FieldSpec('branding', 'support_whatsapp', 'واتساب الدعم', _FieldKind.text,
      wired: true),
  _FieldSpec('branding', 'accent_hex', 'اللون الأساسي', _FieldKind.hex),
  _FieldSpec('branding', 'gold_hex', 'اللون الذهبي', _FieldKind.hex),
  _FieldSpec('branding', 'hero_banner_url', 'بانر الترحيب', _FieldKind.url),
  _FieldSpec('limits', 'max_voice_seconds', 'أقصى مدة فويس (ثانية)',
      _FieldKind.integer, min: 1, max: 3600),
  _FieldSpec('limits', 'max_media_mb', 'أقصى حجم ميديا (ميجا)', _FieldKind.integer,
      min: 1, max: 200),
  _FieldSpec('limits', 'edit_window_seconds', 'نافذة التعديل (ثانية)',
      _FieldKind.integer, min: 0, max: 86400),
  _FieldSpec('limits', 'delete_everyone_seconds', 'نافذة الحذف للجميع (ثانية)',
      _FieldKind.integer, min: 0, max: 86400),
  _FieldSpec('limits', 'story_ttl_hours', 'عمر الحالة (ساعة)', _FieldKind.integer,
      min: 1, max: 168),
  _FieldSpec('limits', 'max_forward_chats', 'أقصى محادثات للتحويل',
      _FieldKind.integer, min: 1, max: 50),
  _FieldSpec('limits', 'notif_banner_ms', 'مدة بانر الإشعار (مللي)',
      _FieldKind.integer, min: 0, max: 20000),
  _FieldSpec('flags', 'voice_lock_enabled', 'قفل التسجيل', _FieldKind.toggle),
  _FieldSpec('flags', 'stories_enabled', 'الحالات', _FieldKind.toggle),
  _FieldSpec('flags', 'calls_enabled', 'المكالمات', _FieldKind.toggle),
  _FieldSpec('flags', 'stickers_enabled', 'الملصقات', _FieldKind.toggle),
  _FieldSpec('flags', 'dynamic_notif_enabled', 'إشعارات ديناميكية',
      _FieldKind.toggle),
  _FieldSpec('flags', 'inline_quick_reply', 'رد سريع من الإشعار',
      _FieldKind.toggle),
  _FieldSpec('flags', 'registration_open', 'التسجيل مفتوح', _FieldKind.toggle),
  _FieldSpec('rollouts', 'new_voice_ecg', 'الموجة الجديدة', _FieldKind.integer,
      min: 0, max: 100),
  _FieldSpec('rollouts', 'experimental_theme_skin', 'الثيم التجريبي',
      _FieldKind.integer, min: 0, max: 100),
];

const Map<String, String> _sectionTitles = <String, String>{
  'maintenance': 'الصيانة',
  'version_gate': 'بوابة الإصدار',
  'branding': 'الهوية',
  'limits': 'الحدود',
  'flags': 'مفاتيح الميزات',
  'rollouts': 'الطرح التدريجي',
};

class _AdminRemoteConfigTabState extends State<AdminRemoteConfigTab> {
  AdminRemoteConfig? _config;
  final Map<String, TextEditingController> _editors =
      <String, TextEditingController>{};
  final Map<String, bool> _flags = <String, bool>{};
  final Map<String, String> _errors = <String, String>{};
  String? _loadError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _editors.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Object? _valueOf(_FieldSpec spec) => _config?.section(spec.section)[spec.key];

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final AdminRemoteConfig config = await widget.admin.loadConfig();
      if (!mounted) return;
      setState(() {
        _config = config;
        _errors.clear();
        _flags.clear();
        for (final _FieldSpec spec in _specs) {
          final Object? value = _valueOf(spec);
          if (spec.kind == _FieldKind.toggle) {
            _flags[spec.path] = value == true;
          } else {
            final String text = value == null ? '' : '$value';
            final TextEditingController? existing = _editors[spec.path];
            if (existing == null) {
              _editors[spec.path] = TextEditingController(text: text);
            } else if (existing.text != text) {
              existing.text = text;
            }
          }
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'الإعدادات عن البُعد مش متاحة على السيرفر — '
          'جرّب تحدّث أو اتأكد إن دوال الإدارة متطبّقة');
    }
  }

  bool get _dirty {
    for (final _FieldSpec spec in _specs) {
      final Object? current = _valueOf(spec);
      if (spec.kind == _FieldKind.toggle) {
        if ((_flags[spec.path] ?? false) != (current == true)) return true;
        continue;
      }
      final String draft = (_editors[spec.path]?.text ?? '').trim();
      final String base = current == null ? '' : '$current';
      if (spec.kind == _FieldKind.integer) {
        final int? parsed = int.tryParse(draft);
        if (parsed == null || parsed != current) return true;
      } else if (draft != base) {
        return true;
      }
    }
    return false;
  }

  /// تحقق محلي: نفس قواعد السيرفر، لكن بالعربي وقبل ما نرسل حاجة.
  String? _validate(_FieldSpec spec, String raw) {
    final String value = raw.trim();
    switch (spec.kind) {
      case _FieldKind.integer:
        final int? parsed = int.tryParse(value);
        if (parsed == null) return 'لازم رقم صحيح';
        if (spec.min != null && parsed < spec.min!) {
          return 'أقل من ${Ar.number(spec.min!)}';
        }
        if (spec.max != null && parsed > spec.max!) {
          return 'أكبر من ${Ar.number(spec.max!)}';
        }
        return null;
      case _FieldKind.hex:
        if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value)) {
          return 'صيغة اللون: شباك + ٦ خانات';
        }
        return null;
      case _FieldKind.url:
        if (value.isEmpty) return null;
        if (!value.startsWith('http://') && !value.startsWith('https://')) {
          return 'لازم يبدأ بـ http أو https';
        }
        return null;
      case _FieldKind.text:
        if (value.length > 2000) return 'أطول من المسموح';
        return null;
      case _FieldKind.toggle:
        return null;
    }
  }

  Future<void> _save() async {
    final AdminRemoteConfig? config = _config;
    if (config == null || !widget.canWrite) return;

    final Map<String, String> errors = <String, String>{};
    final Map<String, Object?> patch = <String, Object?>{};

    for (final _FieldSpec spec in _specs) {
      final Object? current = _valueOf(spec);
      if (spec.kind == _FieldKind.toggle) {
        final bool next = _flags[spec.path] ?? false;
        if (next == (current == true)) continue;
        _put(patch, spec, next);
        continue;
      }

      final String raw = (_editors[spec.path]?.text ?? '').trim();
      final String? error = _validate(spec, raw);
      if (error != null) {
        errors[spec.path] = error;
        continue;
      }
      final Object value = spec.kind == _FieldKind.integer ? int.parse(raw) : raw;
      final String base = current == null ? '' : '$current';
      if ('$value' == base) continue;
      _put(patch, spec, value);
    }

    if (errors.isNotEmpty) {
      setState(() => _errors
        ..clear()
        ..addAll(errors));
      _toast('فيه قيم مش مظبوطة — صحّحها الأول');
      return;
    }
    if (patch.isEmpty) {
      _toast('مفيش تغيير');
      return;
    }

    setState(() => _saving = true);
    try {
      final AdminRemoteConfig saved = await widget.admin.saveConfig(patch);
      if (!mounted) return;
      _toast('اتحفظ على السيرفر — النسخة ${Ar.number(saved.version)}');
      await _load();
    } catch (_) {
      if (!mounted) return;
      _toast('الحفظ ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _put(Map<String, Object?> patch, _FieldSpec spec, Object value) {
    final Map<String, Object?> section = patch[spec.section] is Map
        ? (patch[spec.section]! as Map<String, Object?>)
        : <String, Object?>{};
    section[spec.key] = value;
    patch[spec.section] = section;
  }

  /// اسم الدور بالعربي للعرض في سبب القفل.
  static String _roleLabel(String role) => switch (role) {
        'owner' => 'مالك',
        'admin' => 'مشرف',
        'moderator' => 'مراجع',
        _ => 'مش معروف',
      };

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final AdminRemoteConfig? config = _config;
    if (config == null) {
      return _loadError == null
          ? const Center(child: CircularProgressIndicator())
          : AppEmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'مش قادر أجيب الإعدادات',
              description: _loadError!,
              isError: true,
              actionLabel: 'حاول تاني',
              onAction: () => _load(),
            );
    }

    final List<String> sections = <String>[];
    for (final _FieldSpec spec in _specs) {
      if (!sections.contains(spec.section)) sections.add(spec.section);
    }

    return ListView(
      key: const ValueKey<String>('admin_config_list'),
      padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u12,
            Space.u16,
            Space.u8,
          ),
          child: _notice(context, config),
        ),
        if (!widget.canWrite)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16,
              Space.u0,
              Space.u16,
              Space.u8,
            ),
            child: settingsErrorBar(
              context,
              'الإعدادات عن بعد للمالك بس — دورك الحالي: '
              '${_roleLabel(widget.role)}. بتقدر تقرا القيم، والتعديل مقفول.',
            ),
          ),
        for (final String section in sections) ...<Widget>[
          SettingsSectionLabel(_sectionTitles[section] ?? section),
          SettingsCard(
            children: <Widget>[
              for (final _FieldSpec spec in _specs)
                if (spec.section == section) _field(context, spec),
            ],
          ),
        ],
        if (_readOnlyKeys(config).isNotEmpty) ...<Widget>[
          const SettingsSectionLabel('مفاتيح تانية (قراءة فقط)'),
          SettingsCard(
            children: <Widget>[
              SettingsTile(
                icon: Icons.lock_outline_rounded,
                title: 'مش قابلة للتعديل من هنا',
                subtitle: _readOnlyKeys(config).join(' · '),
                showChevron: false,
                subtitleMaxLines: 4,
              ),
            ],
          ),
        ],
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u16,
            Space.u16,
            Space.u8,
          ),
          child: settingsPrimaryButton(
            context,
            label: 'حفظ التغييرات',
            onPressed: _saving || !_dirty || !widget.canWrite
                ? null
                : () => unawaited(_save()),
            loading: _saving,
          ),
        ),
      ],
    );
  }

  List<String> _readOnlyKeys(AdminRemoteConfig config) {
    final Set<String> known = _specs.map((_FieldSpec s) => s.path).toSet();
    final List<String> extra = <String>[];
    for (final String section in config.payload.keys) {
      final Map<String, Object?> values = config.section(section);
      for (final String key in values.keys) {
        if (known.contains('$section.$key')) continue;
        extra.add('$section.$key');
      }
    }
    return extra;
  }

  Widget _notice(BuildContext context, AdminRemoteConfig config) {
    final String when =
        config.updatedAt == null ? '—' : Ar.date(config.updatedAt!);
    return Container(
      padding: const EdgeInsetsDirectional.all(Space.u12),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r12),
        border: Border.all(
          color: context.colors.border,
          width: Sizes.borderWidth,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.sync_rounded,
            size: Sizes.iconMd,
            color: context.colors.primary,
          ),
          const SizedBox(width: Space.u8),
          Expanded(
            child: Text(
              'الحفظ بيكتب على السيرفر فورًا ويرفع رقم النسخة، والعملاء '
              'بياخدوا التغيير من غير تحديث التطبيق.\n'
              'النسخة الحالية: ${Ar.number(config.version)} · '
              'آخر تعديل: $when',
              style: context.texts.bodySmall
                  ?.copyWith(color: context.colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// سطر واحد تحت المفتاح اللي التطبيق مش بيقراه لسه.
  Widget _notWiredHint(BuildContext context) => Text(
        'مش متوصل — بيتحفظ على السيرفر ومحدش بيقراه في التطبيق',
        style: context.texts.bodySmall,
      );

  Widget _field(BuildContext context, _FieldSpec spec) {
    if (spec.kind == _FieldKind.toggle) {
      return SwitchListTile(
        title: Text(spec.label, style: context.texts.bodyLarge),
        subtitle: spec.wired ? null : _notWiredHint(context),
        value: _flags[spec.path] ?? false,
        onChanged: _saving || !widget.canWrite
            ? null
            : (bool value) => setState(() => _flags[spec.path] = value),
      );
    }

    final String? error = _errors[spec.path];
    final TextEditingController controller =
        _editors.putIfAbsent(spec.path, () => TextEditingController());

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        Space.u12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            spec.label,
            style: context.texts.bodyLarge,
          ),
          if (!spec.wired) ...<Widget>[
            const SizedBox(height: Space.u4),
            _notWiredHint(context),
          ],
          const SizedBox(height: Space.u8),
          TextField(
            controller: controller,
            enabled: !_saving && widget.canWrite,
            keyboardType: spec.kind == _FieldKind.integer
                ? TextInputType.number
                : TextInputType.text,
            inputFormatters: spec.kind == _FieldKind.integer
                ? <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly]
                : null,
            textDirection: TextDirection.ltr,
            onChanged: (String value) {
              // الخطأ القديم على قيمة اتغيّرت بيبقى كذب — بيتشال أول تعديل،
              // والزرار بيتفعّل/يتقفل حسب وجود تغيير فعلي.
              _errors.remove(spec.path);
              setState(() {});
            },
            decoration: settingsFieldDecoration(
              context,
              hintText: spec.kind == _FieldKind.integer ? 'رقم' : null,
              errorText: error,
            ),
          ),
        ],
      ),
    );
  }
}
