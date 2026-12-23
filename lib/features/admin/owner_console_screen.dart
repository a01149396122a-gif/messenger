import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'owner_console_repository.dart';
import 'remote_config_payload.dart';
import 'wcag_contrast.dart';

/// لوحة تحكم المالك — الشاشة الوحيدة اللي بتكتب في `app_remote_config`.
///
/// البوابة من السيرفر مش من الكلاينت: أول حاجة الشاشة بتعملها
/// `rpc('is_app_owner')`. لو رجّعت أي حاجة غير true (أو الاستدعاء نفسه فشل)
/// الشاشة بتقف على حالة رفض ومش بتبني أي حقل ولا بتحمّل أي إعداد. مفيش إيميل
/// مكتوب هنا ولا قايمة أسماء — المصدر الوحيد `app_admins` في القاعدة.
///
/// اللي الشاشة بتحرره هو `payload` بتاع الصف الوحيد `config_key = 'global'`،
/// بنفس أسماء المفاتيح اللي في patch_128. أي مفتاح مش بتلمسه بيفضل زي ما هو.
class OwnerConsoleScreen extends StatefulWidget {
  const OwnerConsoleScreen({super.key, this.repository});

  /// بيتحط في التست؛ في التطبيق بيتعمل واحد على Supabase.
  final OwnerConsoleRepository? repository;

  /// مسار الشاشة — بيتستخدم من أي مكان عايز يفتحها.
  static Route<void> route({OwnerConsoleRepository? repository}) =>
      AppPageRoute<void>(
        builder: (_) => OwnerConsoleScreen(repository: repository),
      );

  @override
  State<OwnerConsoleScreen> createState() => _OwnerConsoleScreenState();
}

enum _Gate { checking, allowed, denied }

class _OwnerConsoleScreenState extends State<OwnerConsoleScreen> {
  static final RegExp _rolloutKeyPattern = RegExp(r'^[a-z][a-z0-9_]*$');

  /// أسماء مفاتيح التشغيل الحقيقية في `payload.flags` (patch_128). أي مفتاح
  /// تاني موجود في الصف بيتعرض كمان تحتهم، عشان إعداد ضافه حد تاني ما يختفيش.
  static const Map<String, String> _flagLabels = <String, String>{
    'voice_lock_enabled': 'تثبيت تسجيل الصوت',
    'stories_enabled': 'الحالات',
    'calls_enabled': 'المكالمات',
    'stickers_enabled': 'الملصقات',
    'dynamic_notif_enabled': 'كبسولة الإشعارات',
    'inline_quick_reply': 'الرد السريع من الإشعار',
    'registration_open': 'فتح تسجيل حسابات جديدة',
  };

  OwnerConsoleRepository get _repo =>
      widget.repository ?? (_fallbackRepo ??= SupabaseOwnerConsoleRepository());
  SupabaseOwnerConsoleRepository? _fallbackRepo;

  _Gate _gate = _Gate.checking;
  bool _loadingConfig = false;
  bool _saving = false;
  bool _loadingLogs = false;
  String? _configError;
  String? _feedback;
  bool _feedbackIsError = false;
  List<String> _notices = const <String>[];
  List<ClientErrorLogEntry> _logs = const <ClientErrorLogEntry>[];

  RemoteConfigSnapshot? _snapshot;

  late final TextEditingController _maintenanceMessageCtrl;
  late final TextEditingController _minBuildCtrl;
  late final TextEditingController _latestBuildCtrl;
  late final TextEditingController _updateUrlCtrl;
  late final TextEditingController _updateMessageCtrl;
  late final TextEditingController _appTitleCtrl;
  late final TextEditingController _developerNameCtrl;
  late final TextEditingController _supportWhatsappCtrl;
  late final TextEditingController _accentCtrl;
  late final TextEditingController _goldCtrl;
  late final TextEditingController _heroCtrl;
  late final TextEditingController _wallpaperCtrl;
  late final TextEditingController _splashCtrl;
  late final TextEditingController _maxVoiceCtrl;
  late final TextEditingController _maxMediaCtrl;
  late final TextEditingController _editWindowCtrl;
  late final TextEditingController _deleteWindowCtrl;
  late final TextEditingController _newRolloutKeyCtrl;
  late final TextEditingController _annTitleCtrl;
  late final TextEditingController _annBodyCtrl;
  late final TextEditingController _annImageCtrl;
  late final TextEditingController _annActionLabelCtrl;
  late final TextEditingController _annActionLinkCtrl;

  bool _maintenanceEnabled = false;
  Map<String, bool> _flags = <String, bool>{};
  Map<String, int> _rollouts = <String, int>{};
  bool _announcementEnabled = false;
  bool _announcementDismissible = true;
  DateTime? _announcementStartsAt;
  DateTime? _announcementEndsAt;

  @override
  void initState() {
    super.initState();
    _maintenanceMessageCtrl = TextEditingController();
    _minBuildCtrl = TextEditingController();
    _latestBuildCtrl = TextEditingController();
    _updateUrlCtrl = TextEditingController();
    _updateMessageCtrl = TextEditingController();
    _appTitleCtrl = TextEditingController();
    _developerNameCtrl = TextEditingController();
    _supportWhatsappCtrl = TextEditingController();
    _accentCtrl = TextEditingController();
    _goldCtrl = TextEditingController();
    _heroCtrl = TextEditingController();
    _wallpaperCtrl = TextEditingController();
    _splashCtrl = TextEditingController();
    _maxVoiceCtrl = TextEditingController();
    _maxMediaCtrl = TextEditingController();
    _editWindowCtrl = TextEditingController();
    _deleteWindowCtrl = TextEditingController();
    _newRolloutKeyCtrl = TextEditingController();
    _annTitleCtrl = TextEditingController();
    _annBodyCtrl = TextEditingController();
    _annImageCtrl = TextEditingController();
    _annActionLabelCtrl = TextEditingController();
    _annActionLinkCtrl = TextEditingController();
    unawaited(_verifyOwner());
  }

  @override
  void dispose() {
    for (final TextEditingController controller in <TextEditingController>[
      _maintenanceMessageCtrl,
      _minBuildCtrl,
      _latestBuildCtrl,
      _updateUrlCtrl,
      _updateMessageCtrl,
      _appTitleCtrl,
      _developerNameCtrl,
      _supportWhatsappCtrl,
      _accentCtrl,
      _goldCtrl,
      _heroCtrl,
      _wallpaperCtrl,
      _splashCtrl,
      _maxVoiceCtrl,
      _maxMediaCtrl,
      _editWindowCtrl,
      _deleteWindowCtrl,
      _newRolloutKeyCtrl,
      _annTitleCtrl,
      _annBodyCtrl,
      _annImageCtrl,
      _annActionLabelCtrl,
      _annActionLinkCtrl,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------
  // البوابة والتحميل
  // ---------------------------------------------------------------

  Future<void> _verifyOwner() async {
    bool allowed = false;
    try {
      allowed = await _repo.verifyIsOwner();
    } catch (_) {
      allowed = false;
    }
    if (!mounted) return;
    setState(() => _gate = allowed ? _Gate.allowed : _Gate.denied);
    if (allowed) unawaited(_loadConfig());
  }

  Future<void> _loadConfig() async {
    setState(() {
      _loadingConfig = true;
      _configError = null;
    });
    try {
      final RemoteConfigSnapshot snapshot = await _repo.loadRemoteConfig();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _applySnapshot(snapshot);
        _loadingConfig = false;
      });
      unawaited(_refreshLogs());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _configError = '$error';
        _loadingConfig = false;
      });
    }
  }

  /// بيملا كل الحقول من الصف اللي في السيرفر.
  ///
  /// مفيش listener على المتحكمات: كل حقل بيطلب إعادة بناء بنفسه عند
  /// التغيير، فمفيش setState جوه setState وقت التحميل.
  void _applySnapshot(RemoteConfigSnapshot snapshot) {
    _maintenanceEnabled = snapshot.maintenanceEnabled;
    _maintenanceMessageCtrl.text = snapshot.maintenanceMessageAr;
    _minBuildCtrl.text = '${snapshot.minBuild}';
    _latestBuildCtrl.text = '${snapshot.latestBuild}';
    _updateUrlCtrl.text = snapshot.updateUrl;
    _updateMessageCtrl.text = snapshot.updateMessageAr;
    _appTitleCtrl.text = snapshot.appTitle;
    _developerNameCtrl.text = snapshot.developerName;
    _supportWhatsappCtrl.text = snapshot.supportWhatsapp;
    _accentCtrl.text = snapshot.accentHex;
    _goldCtrl.text = snapshot.goldHex;
    _heroCtrl.text = snapshot.heroBannerUrl;
    _wallpaperCtrl.text = snapshot.chatWallpaperUrl;
    _splashCtrl.text = snapshot.splashOverlayUrl;
    _maxVoiceCtrl.text = '${snapshot.maxVoiceSeconds}';
    _maxMediaCtrl.text = '${snapshot.maxMediaMb}';
    _editWindowCtrl.text = '${snapshot.editWindowSeconds}';
    _deleteWindowCtrl.text = '${snapshot.deleteEveryoneSeconds}';

    final Map<String, bool> flags = snapshot.flags;
    _flags = <String, bool>{
      for (final String key in _flagKeys(snapshot)) key: flags[key] ?? true,
    };
    _rollouts = Map<String, int>.from(snapshot.rollouts);

    final AnnouncementInput announcement = snapshot.announcement;
    _announcementEnabled = announcement.enabled;
    _announcementDismissible = announcement.dismissible;
    _announcementStartsAt = announcement.startsAt;
    _announcementEndsAt = announcement.endsAt;
    _annTitleCtrl.text = announcement.titleAr;
    _annBodyCtrl.text = announcement.bodyAr;
    _annImageCtrl.text = announcement.imageUrl;
    _annActionLabelCtrl.text = announcement.actionLabelAr;
    _annActionLinkCtrl.text = announcement.actionDeepLink;
  }

  List<String> _flagKeys(RemoteConfigSnapshot snapshot) {
    final List<String> keys = <String>[..._flagLabels.keys];
    for (final String key in snapshot.flags.keys) {
      if (!keys.contains(key)) keys.add(key);
    }
    return keys;
  }

  Future<void> _refreshLogs() async {
    setState(() => _loadingLogs = true);
    try {
      final List<ClientErrorLogEntry> rows = await _repo.recentErrorLogs(
        limit: OwnerConsoleTokens.errorLogsLimit,
      );
      if (!mounted) return;
      setState(() {
        _logs = rows;
        _loadingLogs = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingLogs = false;
        _feedback = 'مش قادر أقرا سجل الأعطال: $error';
        _feedbackIsError = true;
      });
    }
  }

  // ---------------------------------------------------------------
  // القراءة من الحقول والحفظ
  // ---------------------------------------------------------------

  int _intOf(TextEditingController controller, int fallback, int min, int max) {
    final int parsed = int.tryParse(controller.text.trim()) ?? fallback;
    return parsed < min ? min : (parsed > max ? max : parsed);
  }

  RemoteConfigInput _readInput() {
    final RemoteConfigSnapshot snapshot = _snapshot!;
    return RemoteConfigInput(
      maintenanceEnabled: _maintenanceEnabled,
      maintenanceMessageAr: _maintenanceMessageCtrl.text.trim(),
      minBuild: _intOf(
        _minBuildCtrl,
        snapshot.minBuild,
        0,
        OwnerConsoleTokens.maxBuildCeiling,
      ),
      latestBuild: _intOf(
        _latestBuildCtrl,
        snapshot.latestBuild,
        0,
        OwnerConsoleTokens.maxBuildCeiling,
      ),
      updateUrl: _updateUrlCtrl.text.trim(),
      updateMessageAr: _updateMessageCtrl.text.trim(),
      appTitle: _appTitleCtrl.text.trim(),
      developerName: _developerNameCtrl.text.trim(),
      supportWhatsapp: _supportWhatsappCtrl.text.trim(),
      accentHex: _accentCtrl.text.trim(),
      goldHex: _goldCtrl.text.trim(),
      heroBannerUrl: _heroCtrl.text.trim(),
      chatWallpaperUrl: _wallpaperCtrl.text.trim(),
      splashOverlayUrl: _splashCtrl.text.trim(),
      maxVoiceSeconds: _intOf(
        _maxVoiceCtrl,
        snapshot.maxVoiceSeconds,
        OwnerConsoleTokens.maxVoiceSecMin,
        OwnerConsoleTokens.maxVoiceSecMax,
      ),
      maxMediaMb: _intOf(
        _maxMediaCtrl,
        snapshot.maxMediaMb,
        OwnerConsoleTokens.maxMediaMbMin,
        OwnerConsoleTokens.maxMediaMbMax,
      ),
      editWindowSeconds: _intOf(
        _editWindowCtrl,
        snapshot.editWindowSeconds,
        0,
        OwnerConsoleTokens.maxEditWindowSec,
      ),
      deleteEveryoneSeconds: _intOf(
        _deleteWindowCtrl,
        snapshot.deleteEveryoneSeconds,
        0,
        OwnerConsoleTokens.maxDeleteWindowSec,
      ),
      flags: Map<String, bool>.unmodifiable(_flags),
      rollouts: Map<String, int>.unmodifiable(_rollouts),
      announcement: AnnouncementInput(
        enabled: _announcementEnabled,
        titleAr: _annTitleCtrl.text.trim(),
        bodyAr: _annBodyCtrl.text.trim(),
        imageUrl: _annImageCtrl.text.trim(),
        actionLabelAr: _annActionLabelCtrl.text.trim(),
        actionDeepLink: _annActionLinkCtrl.text.trim(),
        startsAt: _announcementStartsAt,
        endsAt: _announcementEndsAt,
        dismissible: _announcementDismissible,
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final RemoteConfigSnapshot? snapshot = _snapshot;
    if (snapshot == null) return;

    final RemoteConfigCheck check = checkRemoteConfigInput(_readInput());
    if (!check.canSave) {
      // قفل صريح: مفيش أي كتابة على السيرفر، والرسالة بتشرح السبب.
      setState(() {
        _feedback = check.blockers.join('\n');
        _feedbackIsError = true;
        _notices = const <String>[];
      });
      return;
    }

    setState(() {
      _saving = true;
      _feedback = null;
      _notices = const <String>[];
    });

    try {
      final Map<String, dynamic> payload = buildRemoteConfigPayload(
        base: snapshot.payload,
        input: check.input,
      );
      final RemoteConfigSnapshot saved = await _repo.saveRemoteConfigPayload(
        payload,
      );
      if (!mounted) return;
      setState(() {
        _snapshot = saved;
        _applySnapshot(saved);
        _saving = false;
        _feedbackIsError = false;
        _feedback =
            'اتحفظ. نسخة الإعدادات بقت ${Ar.number(saved.version)}، '
            'والتطبيق بيقراها من صف app_remote_config.';
        _notices = check.notices;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _feedbackIsError = true;
        _feedback = 'فشل الحفظ: $error';
      });
    }
  }

  void _addRolloutKey() {
    final String key = _newRolloutKeyCtrl.text.trim();
    if (!_rolloutKeyPattern.hasMatch(key) ||
        key.length > OwnerConsoleTokens.rolloutKeyMaxLength) {
      setState(() {
        _feedback =
            'مفتاح الإطلاق لازم يبدأ بحرف إنجليزي صغير، وبعدها حروف '
            'صغيرة وأرقام و_ بس.';
        _feedbackIsError = true;
      });
      return;
    }
    setState(() {
      _rollouts.putIfAbsent(key, () => OwnerConsoleTokens.rolloutMinPercent);
      _newRolloutKeyCtrl.clear();
      _feedback = null;
    });
  }

  Future<void> _pickAnnouncementDate({required bool start}) async {
    final DateTime now = DateTime.now();
    final DateTime current = (start ? _announcementStartsAt : _announcementEndsAt) ??
        now;
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year - OwnerConsoleTokens.announcementPastYears),
      lastDate: DateTime(now.year + OwnerConsoleTokens.announcementWindowYears),
    );
    if (date == null || !mounted) return;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final DateTime picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        _announcementStartsAt = picked;
      } else {
        _announcementEndsAt = picked;
      }
    });
  }

  // ---------------------------------------------------------------
  // البناء
  // ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    switch (_gate) {
      case _Gate.checking:
        return _plainScaffold(
          child: const Center(child: CircularProgressIndicator()),
        );
      case _Gate.denied:
        return _plainScaffold(child: _refusal(context));
      case _Gate.allowed:
        break;
    }

    if (_configError != null) {
      return _plainScaffold(
        child: _loadFailure(context, _configError!),
      );
    }
    if (_snapshot == null || _loadingConfig) {
      return _plainScaffold(
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: context.colors.surface,
        appBar: AppBar(
          backgroundColor: context.colors.surface,
          foregroundColor: context.colors.textPrimary,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'لوحة تحكم المالك',
                style: context.typography.chatTitle.copyWith(
                  color: context.colors.textPrimary,
                ),
              ),
              Text(
                'نسخة الإعدادات ${Ar.number(_snapshot!.version)}',
                style: context.typography.caption.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            Padding(
              padding: EdgeInsetsDirectional.only(end: context.spacing.md),
              child: TextButton.icon(
                onPressed: _saving ? null : _save,
                icon: Icon(
                  Icons.cloud_upload_rounded,
                  size: context.sizes.iconSm,
                ),
                label: Text(_saving ? 'بيتحفظ…' : 'حفظ'),
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.primary,
                ),
              ),
            ),
          ],
          // أربع تابات لازم تشوفها كلها من غير سحب: على 320 العرض بيقسم
          // أربعة أرباع، فالأسماء قصيرة والأقسام جواها بتشرح نفسها.
          bottom: const TabBar(
            isScrollable: false,
            labelPadding: EdgeInsets.symmetric(horizontal: 4),
            tabs: <Widget>[
              Tab(text: 'التحكم'),
              Tab(text: 'الهوية'),
              Tab(text: 'الإطلاق'),
              Tab(text: 'الأعطال'),
            ],
          ),
        ),
        body: Column(
          children: <Widget>[
            if (_feedback != null) _feedbackBanner(context),
            if (_notices.isNotEmpty) _noticeBanner(context),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  _controlTab(context),
                  _brandingTab(context),
                  _rolloutTab(context),
                  _announcementTab(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plainScaffold({required Widget child}) => Scaffold(
    backgroundColor: context.colors.surface,
    appBar: AppBar(
      backgroundColor: context.colors.surface,
      foregroundColor: context.colors.textPrimary,
      title: Text(
        'لوحة تحكم المالك',
        style: context.typography.chatTitle.copyWith(
          color: context.colors.textPrimary,
        ),
      ),
    ),
    body: child,
  );

  /// حالة الرفض: أيقونة وسطرين وبس. مفيش حقل، ولا تاب، ولا زرار حفظ.
  Widget _refusal(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsetsDirectional.all(context.spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.lock_rounded,
              size: context.sizes.iconXxl,
              color: context.colors.textDisabled,
            ),
            SizedBox(height: context.spacing.md),
            Text(
              'الصفحة دي للمالك بس',
              textAlign: TextAlign.center,
              style: context.typography.bodyStrong.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
            SizedBox(height: context.spacing.xs),
            Text(
              'السيرفر رفض الصلاحية، فمفيش أي إعدادات بتظهر هنا.',
              textAlign: TextAlign.center,
              style: context.typography.caption.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _loadFailure(BuildContext context, String error) {
    return Center(
      child: Padding(
        padding: EdgeInsetsDirectional.all(context.spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'مش قادر أقرا الإعدادات من السيرفر.',
              textAlign: TextAlign.center,
              style: context.typography.bodyStrong.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
            SizedBox(height: context.spacing.sm),
            Text(
              error,
              textAlign: TextAlign.center,
              style: context.typography.caption.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            SizedBox(height: context.spacing.lg),
            settingsPrimaryButton(
              context,
              label: 'إعادة المحاولة',
              onPressed: _loadConfig,
            ),
          ],
        ),
      ),
    );
  }

  Widget _feedbackBanner(BuildContext context) {
    final Color color = _feedbackIsError
        ? context.colors.danger
        : context.colors.success;
    return Container(
      width: double.infinity,
      margin: EdgeInsetsDirectional.fromSTEB(
        context.spacing.md,
        context.spacing.sm,
        context.spacing.md,
        0,
      ),
      padding: EdgeInsetsDirectional.all(context.spacing.md),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r12),
        border: Border.all(color: color, width: Sizes.borderWidth),
      ),
      child: Semantics(
        liveRegion: true,
        child: Text(
          _feedback!,
          style: context.typography.caption.copyWith(color: color),
        ),
      ),
    );
  }

  Widget _noticeBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: EdgeInsetsDirectional.fromSTEB(
        context.spacing.md,
        context.spacing.sm,
        context.spacing.md,
        0,
      ),
      padding: EdgeInsetsDirectional.all(context.spacing.md),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r12),
        border: Border.all(
          color: context.colors.warning,
          width: Sizes.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final String notice in _notices)
            Text(
              notice,
              style: context.typography.caption.copyWith(
                color: context.colors.warning,
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------
  // التاب الأول: التحكم
  // ---------------------------------------------------------------

  Widget _controlTab(BuildContext context) {
    final int minBuild = int.tryParse(_minBuildCtrl.text.trim()) ?? 0;
    final int latestBuild = int.tryParse(_latestBuildCtrl.text.trim()) ?? 0;
    final bool lockoutRisk = minBuild > latestBuild;

    return _tabList(<Widget>[
      _section(context, 'وضع الصيانة', <Widget>[
        SettingsSwitchTile(
          icon: Icons.construction_rounded,
          title: 'قفل التطبيق مؤقتًا',
          subtitle: 'بيوقف الدخول وبيعرض الرسالة اللي تحت لكل المستخدمين',
          value: _maintenanceEnabled,
          onChanged: (bool value) => setState(() => _maintenanceEnabled = value),
        ),
        _countedField(
          context,
          label: 'رسالة الصيانة',
          controller: _maintenanceMessageCtrl,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          maxLines: 2,
        ),
      ]),
      _section(context, 'بوابة الإصدارات', <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _numberField(
                context,
                label: 'أقل إصدار مسموح',
                controller: _minBuildCtrl,
                onChanged: () => setState(() {}),
              ),
            ),
            SizedBox(width: context.spacing.md),
            Expanded(
              child: _numberField(
                context,
                label: 'آخر إصدار موجود',
                controller: _latestBuildCtrl,
                onChanged: () => setState(() {}),
              ),
            ),
          ],
        ),
        if (lockoutRisk) _lockoutWarning(context, minBuild, latestBuild),
        _plainField(
          context,
          label: 'رابط التحديث',
          controller: _updateUrlCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          hint: 'https://…',
        ),
        _countedField(
          context,
          label: 'رسالة التحديث',
          controller: _updateMessageCtrl,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          maxLines: 2,
        ),
      ]),
      _section(context, 'مفاتيح التشغيل والإيقاف', <Widget>[
        for (final String key in _flags.keys)
          SettingsSwitchTile(
            icon: Icons.toggle_on_rounded,
            title: _flagLabels[key] ?? key,
            subtitle: key,
            value: _flags[key] ?? true,
            onChanged: (bool value) => setState(() => _flags[key] = value),
          ),
      ]),
    ]);
  }

  /// تحذير القفل: الرقم اللي بيمنع الحفظ، وبيشرح ليه قبل ما المالك يدوس حفظ.
  Widget _lockoutWarning(BuildContext context, int minBuild, int latestBuild) {
    return Container(
      width: double.infinity,
      padding: EdgeInsetsDirectional.all(context.spacing.md),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r10),
        border: Border.all(
          color: context.colors.danger,
          width: Sizes.borderWidth,
        ),
      ),
      child: Text(
        'أقل إصدار مسموح (${Ar.number(minBuild)}) أكبر من آخر إصدار '
        '(${Ar.number(latestBuild)}): كل مستخدم هيتقفل برّه التطبيق ومش '
        'هيلاقي نسخة ينزّلها. الحفظ مقفول لحد ما الرقمين يتظبطوا.',
        style: context.typography.caption.copyWith(
          color: context.colors.danger,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------
  // التاب التاني: الهوية والحدود
  // ---------------------------------------------------------------

  Widget _brandingTab(BuildContext context) {
    final RemoteConfigSnapshot snapshot = _snapshot!;
    return _tabList(<Widget>[
      _section(context, 'الهوية والدعم', <Widget>[
        _countedField(
          context,
          label: 'اسم التطبيق',
          controller: _appTitleCtrl,
          maxLength: OwnerConsoleTokens.shortTextMaxLength,
        ),
        _countedField(
          context,
          label: 'اسم المطوّر',
          controller: _developerNameCtrl,
          maxLength: OwnerConsoleTokens.shortTextMaxLength,
        ),
        _countedField(
          context,
          label: 'رقم دعم واتساب',
          controller: _supportWhatsappCtrl,
          maxLength: OwnerConsoleTokens.shortTextMaxLength,
        ),
      ]),
      _section(context, 'الألوان', <Widget>[
        _plainField(
          context,
          label: 'لون الأكسنت \u2066#RRGGBB\u2069',
          controller: _accentCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.hexColorMaxLength,
          onChanged: (_) => setState(() {}),
        ),
        _contrastBadge(
          context,
          label: 'تباين الأكسنت',
          rawHex: _accentCtrl.text,
          fallsBackToCyan: true,
        ),
        _plainField(
          context,
          label: 'اللون الذهبي \u2066#RRGGBB\u2069',
          controller: _goldCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.hexColorMaxLength,
          onChanged: (_) => setState(() {}),
        ),
        _contrastBadge(
          context,
          label: 'تباين الذهبي',
          rawHex: _goldCtrl.text,
          fallsBackToCyan: false,
        ),
      ]),
      _section(context, 'صور الواجهة', <Widget>[
        _plainField(
          context,
          label: 'صورة البانر — نسخة '
              '${Ar.number(snapshot.heroBannerVersion)}',
          controller: _heroCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          hint: 'https://…',
        ),
        _plainField(
          context,
          label: 'خلفية المحادثات — نسخة '
              '${Ar.number(snapshot.chatWallpaperVersion)}',
          controller: _wallpaperCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          hint: 'https://…',
        ),
        _plainField(
          context,
          label: 'شاشة البداية — نسخة '
              '${Ar.number(snapshot.splashOverlayVersion)}',
          controller: _splashCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          hint: 'https://…',
        ),
        Text(
          'لما رابط الصورة يتغيّر، رقم نسختها بيزيد لوحده مع الحفظ عشان '
          'كل الأجهزة تنزّل الصورة الجديدة بدل الكاش القديم.',
          style: context.typography.caption.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      ]),
      _section(context, 'الحدود التشغيلية', <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _numberField(
                context,
                label: 'أقصى مدة فويس (ثانية)',
                controller: _maxVoiceCtrl,
              ),
            ),
            SizedBox(width: context.spacing.md),
            Expanded(
              child: _numberField(
                context,
                label: 'أقصى حجم ملف (ميجا)',
                controller: _maxMediaCtrl,
              ),
            ),
          ],
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: _numberField(
                context,
                label: 'نافذة التعديل (ثانية)',
                controller: _editWindowCtrl,
              ),
            ),
            SizedBox(width: context.spacing.md),
            Expanded(
              child: _numberField(
                context,
                label: 'حذف للجميع (ثانية)',
                controller: _deleteWindowCtrl,
              ),
            ),
          ],
        ),
      ]),
    ]);
  }

  /// شارة التباين الحي: بتتحسب مع كل حرف بيتكتب في حقل اللون.
  Widget _contrastBadge(
    BuildContext context, {
    required String label,
    required String rawHex,
    required bool fallsBackToCyan,
  }) {
    final Color? color = parseHexColor(rawHex);
    final TextStyle style = context.typography.caption;
    if (rawHex.trim().isEmpty) {
      return Text(
        '$label: الحقل فاضي — هيفضل اللون اللي في السيرفر.',
        style: style.copyWith(color: context.colors.textSecondary),
      );
    }
    if (color == null) {
      return Text(
        '$label: الشكل غلط، لازم #RRGGBB.',
        style: style.copyWith(color: context.colors.danger),
      );
    }
    final double ratio = contrastOnOled(color);
    final bool ok = ratio >= OwnerConsoleTokens.minContrast;
    final String tail = ok
        ? 'مقروء'
        : (fallsBackToCyan
              ? 'ضعيف — هيترفض ويرجع للسيان'
              : 'ضعيف — الحفظ مقفول');
    return Row(
      children: <Widget>[
        Container(
          width: context.sizes.iconLg,
          height: context.sizes.iconLg,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(Radii.r4),
            border: Border.all(
              color: context.colors.border,
              width: Sizes.borderWidth,
            ),
          ),
        ),
        SizedBox(width: context.spacing.sm),
        Expanded(
          child: Text(
            '$label: ${Ar.digits('${ratio.toStringAsFixed(2)}:1')} — $tail',
            style: style.copyWith(
              color: ok ? context.colors.success : context.colors.danger,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------
  // التاب التالت: الإطلاق التدريجي
  // ---------------------------------------------------------------

  Widget _rolloutTab(BuildContext context) {
    return _tabList(<Widget>[
      _section(context, 'نسبة الإطلاق التدريجي', <Widget>[
        Text(
          'كل مفتاح بيتحفظ كنسبة صحيحة من '
          '${Ar.number(OwnerConsoleTokens.rolloutMinPercent)} لـ'
          '${Ar.number(OwnerConsoleTokens.rolloutMaxPercent)}٪.',
          style: context.typography.caption.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
        for (final String key in _rollouts.keys) _rolloutRow(context, key),
        Row(
          children: <Widget>[
            Expanded(
              child: _plainField(
                context,
                label: 'مفتاح إطلاق جديد',
                controller: _newRolloutKeyCtrl,
                ltrCode: true,
                maxLength: OwnerConsoleTokens.rolloutKeyMaxLength,
                hint: 'مثال: ai_summary',
              ),
            ),
            SizedBox(width: context.spacing.sm),
            IconButton.filled(
              onPressed: _addRolloutKey,
              tooltip: 'إضافة مفتاح',
              icon: const Icon(Icons.add_rounded),
              style: IconButton.styleFrom(
                backgroundColor: context.colors.primary,
                foregroundColor: context.colors.onPrimary,
              ),
            ),
          ],
        ),
      ]),
    ]);
  }

  Widget _rolloutRow(BuildContext context, String key) {
    final int percent = _rollouts[key] ?? OwnerConsoleTokens.rolloutMinPercent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                key,
                overflow: TextOverflow.ellipsis,
                style: context.typography.body.copyWith(
                  color: context.colors.textPrimary,
                ),
              ),
            ),
            Text(
              '${Ar.number(percent)}٪',
              style: context.typography.bodyStrong.copyWith(
                color: context.colors.primary,
              ),
            ),
          ],
        ),
        Slider(
          value: percent.toDouble(),
          min: OwnerConsoleTokens.rolloutMinPercent.toDouble(),
          max: OwnerConsoleTokens.rolloutMaxPercent.toDouble(),
          divisions: OwnerConsoleTokens.rolloutDivisions,
          activeColor: context.colors.primary,
          label: '${Ar.number(percent)}٪',
          onChanged: (double value) =>
              setState(() => _rollouts[key] = value.round()),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------
  // التاب الرابع: الإعلان وسجل الأعطال
  // ---------------------------------------------------------------

  Widget _announcementTab(BuildContext context) {
    return _tabList(<Widget>[
      _section(context, 'لافتة إعلان', <Widget>[
        SettingsSwitchTile(
          icon: Icons.campaign_rounded,
          title: 'الإعلان شغّال',
          subtitle: 'بيظهر لكل المستخدمين في المدة اللي تحت',
          value: _announcementEnabled,
          onChanged: (bool value) =>
              setState(() => _announcementEnabled = value),
        ),
        _countedField(
          context,
          label: 'عنوان الإعلان',
          controller: _annTitleCtrl,
          maxLength: OwnerConsoleTokens.announcementTitleMaxLength,
        ),
        _countedField(
          context,
          label: 'نص الإعلان',
          controller: _annBodyCtrl,
          maxLength: OwnerConsoleTokens.announcementBodyMaxLength,
          maxLines: 3,
        ),
        _plainField(
          context,
          label: 'رابط صورة الإعلان',
          controller: _annImageCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          hint: 'https://…',
        ),
        _countedField(
          context,
          label: 'نص زر الإعلان',
          controller: _annActionLabelCtrl,
          maxLength: OwnerConsoleTokens.shortTextMaxLength,
        ),
        _plainField(
          context,
          label: 'الرابط اللي بيفتحه الزر',
          controller: _annActionLinkCtrl,
          ltrCode: true,
          maxLength: OwnerConsoleTokens.longTextMaxLength,
          hint: 'رابط داخلي أو https://…',
        ),
        _announcementDateRow(context, start: true),
        _announcementDateRow(context, start: false),
        SettingsSwitchTile(
          icon: Icons.close_rounded,
          title: 'المستخدم يقدر يقفله',
          subtitle: 'لو مقفول، اللافتة بتفضل لحد آخر المدة',
          value: _announcementDismissible,
          onChanged: (bool value) =>
              setState(() => _announcementDismissible = value),
        ),
      ]),
      _section(context, 'سجل أعطال الأجهزة', <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'آخر ${Ar.number(OwnerConsoleTokens.errorLogsLimit)} عطل من '
                'client_error_logs.',
                style: context.typography.caption.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
            IconButton(
              onPressed: _loadingLogs ? null : _refreshLogs,
              tooltip: 'تحديث السجل',
              icon: const Icon(Icons.refresh_rounded),
              color: context.colors.primary,
            ),
          ],
        ),
        if (_loadingLogs)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Space.u12),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_logs.isEmpty)
          Text(
            'مفيش أعطال مسجّلة.',
            style: context.typography.caption.copyWith(
              color: context.colors.textSecondary,
            ),
          )
        else
          for (final ClientErrorLogEntry log in _logs) _logEntry(context, log),
      ]),
    ]);
  }

  Widget _announcementDateRow(BuildContext context, {required bool start}) {
    final DateTime? value = start ? _announcementStartsAt : _announcementEndsAt;
    final String label = start ? 'بداية العرض' : 'نهاية العرض';
    return Row(
      children: <Widget>[
        Expanded(
          child: SizedBox(
            height: Sizes.touchTargetMin,
            child: OutlinedButton.icon(
              onPressed: () => _pickAnnouncementDate(start: start),
              icon: Icon(
                Icons.event_rounded,
                size: context.sizes.iconSm,
              ),
              label: Text(
                value == null
                    ? '$label: غير محدد'
                    : '$label: ${Ar.date(value)} · ${Ar.clock(value)}',
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                alignment: AlignmentDirectional.centerStart,
                foregroundColor: context.colors.textPrimary,
                side: BorderSide(
                  color: context.colors.border,
                  width: Sizes.borderWidth,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.r12),
                ),
              ),
            ),
          ),
        ),
        if (value != null)
          IconButton(
            onPressed: () => setState(() {
              if (start) {
                _announcementStartsAt = null;
              } else {
                _announcementEndsAt = null;
              }
            }),
            tooltip: 'مسح $label',
            icon: const Icon(Icons.clear_rounded),
            color: context.colors.textSecondary,
          ),
      ],
    );
  }

  Widget _logEntry(BuildContext context, ClientErrorLogEntry log) {
    final String device = log.deviceModel.isEmpty ? 'جهاز غير معروف' : log.deviceModel;
    final String os = log.osVersion.isEmpty ? 'نظام غير معروف' : log.osVersion;
    final String screen = log.screenName.isEmpty ? 'شاشة غير معروفة' : log.screenName;
    return Container(
      width: double.infinity,
      margin: EdgeInsetsDirectional.only(bottom: context.spacing.sm),
      padding: EdgeInsetsDirectional.all(context.spacing.md),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r10),
        border: Border.all(
          color: context.colors.border,
          width: Sizes.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'إصدار ${Ar.number(log.appBuild)} · $device · $os',
            style: context.typography.caption.copyWith(
              color: context.colors.primary,
            ),
          ),
          SizedBox(height: context.spacing.xs),
          Text(
            '$screen · ${log.createdAt == null ? 'وقت غير معروف' : '${Ar.date(log.createdAt!)} · ${Ar.clock(log.createdAt!)}'}',
            style: context.typography.caption.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          SizedBox(height: context.spacing.xs),
          SelectableText(
            log.errorMessage,
            style: context.typography.caption.copyWith(
              color: context.colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------
  // حقول وأقسام مشتركة
  // ---------------------------------------------------------------

  Widget _tabList(List<Widget> children) => ListView(
    padding: EdgeInsetsDirectional.only(
      top: context.spacing.md,
      bottom: context.spacing.xl,
    ),
    children: children,
  );

  /// قسم: عنوان صغير + كارت بحد وخلفية، وبين كل عنصر وعنصر مسافة من التوكنز.
  Widget _section(BuildContext context, String title, List<Widget> children) {
    final List<Widget> spaced = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0) spaced.add(SizedBox(height: context.spacing.sm));
      spaced.add(children[index]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SettingsSectionLabel(title),
        Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.spacing.lg,
          ),
          // Material مش Container: صفوف SettingsSwitchTile عبارة عن ListTile
          // بترسم الخلفية والـink على أقرب Material، وContainer بلون فوقها
          // بيخفي الرسم (وبيرمي assertion في وضع التطوير).
          child: Material(
            color: context.colors.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.r16),
              side: BorderSide(
                color: context.colors.border,
                width: Sizes.borderWidth,
              ),
            ),
            child: Padding(
              padding: EdgeInsetsDirectional.all(context.spacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: spaced,
              ),
            ),
          ),
        ),
        SizedBox(height: context.spacing.md),
      ],
    );
  }

  Widget _countedField(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    required int maxLength,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) {
    return ArabicCountedField(
      controller: controller,
      labelText: label,
      maxLength: maxLength,
      maxLines: maxLines,
      onChanged: onChanged,
    );
  }

  Widget _plainField(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    required int maxLength,
    String? hint,
    ValueChanged<String>? onChanged,
    bool ltrCode = false,
  }) {
    return TextFormField(
      controller: controller,
      onChanged: onChanged,
      // أكواد HEX والروابط اتجاهها LTR ومحاذاتها يمين. من غير كده الـbidi
      // بيقلب أول حرف (#) لآخر النص، فيطلع "FFC857#" مكان "#FFC857".
      textDirection: ltrCode ? TextDirection.ltr : null,
      textAlign: ltrCode ? TextAlign.right : TextAlign.start,
      inputFormatters: <TextInputFormatter>[
        LengthLimitingTextInputFormatter(maxLength),
      ],
      decoration: settingsFieldDecoration(
        context,
        labelText: label,
        hintText: hint,
      ),
    );
  }

  Widget _numberField(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    VoidCallback? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      onChanged: onChanged == null ? null : (_) => onChanged(),
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(
          OwnerConsoleTokens.numberFieldMaxLength,
        ),
      ],
      decoration: settingsFieldDecoration(context, labelText: label),
    );
  }
}
