import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/app_motion.dart';

import '../../core/settings/app_settings_store.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../domain/models/privacy_settings.dart';
import '../profile/blocked_users_screen.dart';
import '../../theme/disappearing_tokens.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';
import 'privacy_contacts_screen.dart';

/// خيارات «الرسائل المختفية الافتراضية» — مصدر واحد للتسمية والقايمة.
///
/// القيم لازم تطابق قيد السيرفر (`privacy_default_disappearing_values` في
/// patch_132) وإلا الحفظ بيرجع خطأ. `privacy_effects_test` بيتأكد من ده.
const Map<int, String> kDefaultDisappearingChoices = <int, String>{
  0: 'مقفولة',
  86400: '٢٤ ساعة',
  604800: '٧ أيام',
  7776000: '٩٠ يوم',
};

/// الخصوصية لوحدها: كل بند بيتحفظ على السيرفر لحظة ما تغيّره.
///
/// ليه على السيرفر؟ لأن الواجهة لوحدها مش خصوصية: أي حد عنده توكن الحساب
/// بيقدر يقرا الداتابيز على طول. عشان كده القرار محفوظ في `privacy_settings`
/// وبيتفرض في `can_see()` / `profile_card()` / سياسات التخزين.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key, required this.repository});

  final ChatRepository repository;

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  PrivacySettings _privacy = PrivacySettings.defaults;
  bool _loading = true;
  bool _loadFailed = false;
  bool _saving = false;

  /// اختيار وصل أثناء الحفظ: بيتنفذ بعد ما الحفظ الحالي يخلص.
  (PrivacySettings, String)? _queuedSave;
  int? _blockedCount;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadBlockedCount());
  }

  Future<void> _loadBlockedCount() async {
    try {
      final count = await widget.repository.myBlockedCount();
      if (mounted) setState(() => _blockedCount = count);
    } catch (_) {
      if (mounted) setState(() => _blockedCount = null);
    }
  }

  Future<void> _openBlockedUsers() async {
    await Navigator.of(context).push(AppPageRoute<void>(
      builder: (_) => BlockedUsersScreen(repository: widget.repository),
    ));
    if (mounted) await _loadBlockedCount();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    // المحاولة التانية لازم تبان: بنرجّع السكيلتون عشان المستخدم يشوف إن
    // فيه حاجة بتحصل، والزرار بيتقفل (شوف `onPressed` تحت).
    if (_loadFailed && mounted) setState(() => _loading = true);
    try {
      // `forceRefresh` في المحاولة التانية: لازم تقرا من السيرفر مش من
      // لقطة الإقلاع. من غيره الضغط كان بيرجع لنفس اللقطة اللي فشلت —
      // صفر طلبات ونفس الفشل، وده اللي الفحص قاسه.
      final settings =
          await widget.repository.loadPrivacySettings(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _privacy = settings;
        _loading = false;
        _loadFailed = false;
      });
    } catch (error) {
      // السبب بيتطبع: الشاشة كانت بتقول «محمّلتش» من غير أي أثر يقول ليه،
      // والفحص قاس صفر طلبات وماكانش قادر يعرف السبب.
      debugPrint('[privacy] load failed: $error');
      if (mounted)
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
    }
  }

  /// تسمية المدة الافتراضية في صف الخصوصية.
  String get _defaultDisappearingLabel =>
      kDefaultDisappearingChoices[_privacy.defaultDisappearingSeconds] ??
      'غير معروفة';

  /// اختيار المدة الافتراضية: بتتطبق على أي محادثة جديدة.
  Future<void> _pickDefaultDisappearing() async {
    if (_saving) return;
    final int? picked = await showAppSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DisappearingTokens.sheetPad,
                DisappearingTokens.sheetPad,
                DisappearingTokens.sheetPad,
                DisappearingTokens.titleGap,
              ),
              child: Text(
                'الرسائل المختفية الافتراضية',
                style: sheetContext.typography.listTitle
                    .copyWith(fontSize: DisappearingTokens.titleSize),
              ),
            ),
            for (final entry in kDefaultDisappearingChoices.entries)
              Semantics(
                selected: entry.key == _privacy.defaultDisappearingSeconds,
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: DisappearingTokens.sheetPad,
                    vertical: DisappearingTokens.optionPadV,
                  ),
                  leading: Icon(
                    entry.key == _privacy.defaultDisappearingSeconds
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: entry.key == _privacy.defaultDisappearingSeconds
                        ? sheetContext.colors.primary
                        : sheetContext.colors.textSecondary,
                  ),
                  title: Text(
                    entry.value,
                    style: sheetContext.typography.body
                        .copyWith(fontSize: DisappearingTokens.optionSize),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(entry.key),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DisappearingTokens.sheetPad,
                DisappearingTokens.bodyGapTop,
                DisappearingTokens.sheetPad,
                DisappearingTokens.sheetPad,
              ),
              child: Text(
                'بتتطبق على أي محادثة جديدة تبدأها من بعد كده. '
                'المحادثات الموجودة بتفضل على إعدادها.',
                style: sheetContext.typography.body.copyWith(
                  fontSize: DisappearingTokens.bodySize,
                  color: sheetContext.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked == null || picked == _privacy.defaultDisappearingSeconds) return;
    await _save(
      _privacy.copyWith(defaultDisappearingSeconds: picked),
      'default_disappearing_seconds',
    );
  }

  Future<void> _save(PrivacySettings next, String field) async {
    if (!mounted) return;
    // اختيار تاني والحفظ شغال: بيتحفظ كـ«اللي بعده» بدل ما يتشال في
    // السكوت — قبل كده كان الـreturn الصامت ده بيخلي الاختيار الأخير يضيع.
    if (_saving) {
      _queuedSave = (next, field);
      return;
    }
    // **علامات القراءة وآخر ظهور مستقلين.** كان هنا ربط على طريقة واتساب
    // (قفل القراءة يقفل آخر ظهور)، واتشال: المستخدم كان بيلاقي «محدش»
    // مقفولة عليه من غير ما يطلبها. وفضل وراه كود بيحفظ «آخر ظهور مفتكر»
    // وقت القفل ويرجّعه لما القراءة تتفتح — يعني اللي يغيّر آخر ظهور وهو
    // القفل مقفول، رجوعه يفتح القراءة بيمسح اختياره ويرجّع القديم من غير
    // ما يعرف. الحقل اللي بيتحفظ هو اللي المستخدم غيّره وبس.
    setState(() => _saving = true);
    try {
      await widget.repository.savePrivacySettings(next, only: <String>{field});
      if (mounted) setState(() => _privacy = next);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(error))),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
      // اللي اتطلب أثناء الحفظ بيتنفذ دلوقتي — آخر اختيار هو اللي بيوصل.
      final (PrivacySettings, String)? queued = _queuedSave;
      _queuedSave = null;
      if (queued != null) await _save(queued.$1, queued.$2);
    }
  }

  Future<void> _pick({
    required String field,
    required String title,
    required String subtitle,
    required PrivacyScope current,
    required PrivacySettings Function(PrivacyScope) apply,
  }) {
    if (_saving) return Future<void>.value();
    return showScopeSheet(
      context: context,
      title: title,
      subtitle: subtitle,
      current: current,
      options: PrivacyScope.values,
      labelOf: (option) => privacyScopeLabel(option as PrivacyScope),
      descriptionOf: (option) {
        switch (option as PrivacyScope) {
          case PrivacyScope.everyone:
            return 'أي حد في التطبيق';
          case PrivacyScope.contacts:
            return 'الناس اللي ضفتهم لقائمة جهات الاتصال';
          case PrivacyScope.nobody:
            return 'انت بس';
        }
      },
      onPicked: (option) => _save(apply(option as PrivacyScope), field),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: const SettingsAppBar('الخصوصية'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(
          child: _loading
              ? const _PrivacySkeleton()
              : _loadFailed
                  ? Center(
                      child: OutlinedButton(
                          // الزرار ده كان بيسيب الشاشة زي ما هي بعد الضغط:
                          // مفيش مؤشر، مفيش قفل، ومفيش أي علامة إن فيه محاولة
                          // شغالة — فالفحص داس مرتين وحسبه ميت. بقى بيدخل
                          // حالة `_loading` (سكيلتون) وبيتقفل وهو بيجرّب.
                          onPressed: _loading
                              ? null
                              : () => _load(forceRefresh: true),
                          child: Text(_loading
                              ? 'بيجرّب…'
                              : 'الخصوصية محمّلتش. جرّب تاني')))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: Space.u24),
                      children: <Widget>[
                        // «الكل» كانت كلمة من غير تعريف، وكل بند افتراضيًا
                        // عليها من غير ما حد يقول للمستخدم.
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            Space.u24,
                            Space.u12,
                            Space.u24,
                            Space.u8,
                          ),
                          child: Text(
                            '«الكل» معناه أي حد في التطبيق — حتى اللي مش من '
                            'أصحابك. كل بند تحت تقدر تضيّقه لوحده، والتغيير '
                            'بيتحفظ على طول.',
                            style: context.texts.bodySmall?.copyWith(
                              color: c.textSecondary,
                              height: 1.5,
                            ),
                          ),
                        ),
                        const SettingsKitLabel('مين يشوف إيه'),
                        SettingsKitCard(
                          children: <Widget>[
                            SettingsKitTile(
                              icon: Icons.schedule,
                              title: 'آخر ظهور',
                              subtitle: privacyScopeLabel(_privacy.lastSeen),
                              onTap: () => _pick(
                                field: 'last_seen',
                                title: 'مين يشوف آخر ظهورك؟',
                                subtitle: 'آخر وقت فتحت فيه التطبيق.',
                                current: _privacy.lastSeen,
                                apply: (scope) =>
                                    _privacy.copyWith(lastSeen: scope),
                              ),
                            ),
                            SettingsKitTile(
                              icon: Icons.account_circle_outlined,
                              title: 'الصورة الشخصية',
                              subtitle:
                                  privacyScopeLabel(_privacy.profilePhoto),
                              onTap: () => _pick(
                                field: 'profile_photo',
                                title: 'مين يشوف صورتك؟',
                                subtitle: 'الصورة بتظهر للي تختارهم بس.',
                                current: _privacy.profilePhoto,
                                apply: (scope) =>
                                    _privacy.copyWith(profilePhoto: scope),
                              ),
                            ),
                            SettingsKitTile(
                              icon: Icons.info_outline,
                              title: 'النبذة',
                              subtitle: privacyScopeLabel(_privacy.about),
                              onTap: () => _pick(
                                field: 'about',
                                title: 'مين يشوف نبذتك؟',
                                subtitle: 'النبذة اللي تحت اسمك.',
                                current: _privacy.about,
                                apply: (scope) =>
                                    _privacy.copyWith(about: scope),
                              ),
                            ),
                            SettingsKitTile(
                              icon: Icons.trip_origin,
                              title: 'الحالة',
                              subtitle: privacyScopeLabel(_privacy.status),
                              onTap: () => _pick(
                                field: 'status',
                                title: 'مين يشوف حالتك؟',
                                subtitle:
                                    'من الناس اللي بينك وبينهم محادثة، مين يشوف الحالة؟',
                                current: _privacy.status,
                                apply: (scope) =>
                                    _privacy.copyWith(status: scope),
                              ),
                            ),
                            // «مين يقدر يضيفني للمجموعات» — السيرفر بينفّذها
                            // (`can_add_to_group` في patch_135)، والصف هنا
                            // بيحفظ الاختيار ويعرضه.
                            // الصف بيظهر بس لو العمود موجود على السيرفر؛
                            // قبل تطبيق patch_135 بيتخفي بدل ما يفشل عند الحفظ.
                            if (_privacy.hasGroupsAdd)
                              SettingsKitTile(
                                icon: Icons.group_add_outlined,
                                title: 'مين يقدر يضيفني للمجموعات',
                                subtitle:
                                    privacyScopeLabel(_privacy.groupsAdd),
                                onTap: () => _pick(
                                  field: 'groups_add',
                                  title: 'مين يقدر يضيفك لمجموعة؟',
                                  subtitle: 'الناس اللي مسموح لهم يضيفوك '
                                      'لجروبات من غير ما يسألوك.',
                                  current: _privacy.groupsAdd,
                                  apply: (scope) =>
                                      _privacy.copyWith(groupsAdd: scope),
                                ),
                              ),
                          ],
                        ),
                        const SettingsKitLabel('الرسايل'),
                        SettingsKitCard(
                          children: <Widget>[
                            SettingsKitSwitch(
                              icon: Icons.done_all_rounded,
                              title: 'علامات القراءة',
                              // الشرح بيقول اللي بيحصل بالظبط: القراءة بس.
                              // **مفيش وعد بأن آخر ظهور بيتقفل** — الإعدادين
                              // مستقلين، والنص القديم كان بيوعد بحماية مش
                              // موجودة.
                              subtitle: _privacy.readReceipts
                                  ? 'لما تقرا رسالة، الطرف التاني بيعرف'
                                  : 'القراءات مش بتتبعت لحد، ومابتعرفش مين '
                                      'قرا رسايلك. آخر ظهور ليك إعداد لوحده.',
                              value: _privacy.readReceipts,
                              onChanged: _saving
                                  ? null
                                  : (value) => _save(
                                        _privacy.copyWith(
                                            readReceipts: value),
                                        'read_receipts',
                                      ),
                            ),
                            // مؤشر الكتابة: مفتاح محلي بمستهلك حقيقي
                            // (`SupabaseChatRepository.typingBroadcastAllowed`)،
                            // وكان من غير صف في الشاشة — الإعداد موجود
                            // ومفيش طريقة تتحكم فيه.
                            ValueListenableBuilder<bool>(
                              valueListenable:
                                  AppSettingsStore.instance.typingBroadcast,
                              builder: (BuildContext context, bool value, _) =>
                                  SettingsKitSwitch(
                                icon: Icons.keyboard_alt_outlined,
                                title: 'مؤشر «بيكتب…»',
                                subtitle: value
                                    ? 'الطرف التاني بيشوف إنك بتكتب'
                                    : 'مفيش إشارة كتابة بتتبعت',
                                value: value,
                                onChanged: AppSettingsStore.instance
                                    .setTypingBroadcast,
                              ),
                            ),
                            // زي صف المجموعات: لو العمود مش موجود على
                            // السيرفر (patch_132 مااتطبّقش) الصف بيتخفي بدل
                            // ما يفشل عند الحفظ.
                            if (_privacy.hasDefaultDisappearing)
                              SettingsKitTile(
                                icon: Icons.timer_outlined,
                                title: 'الرسائل المختفية الافتراضية',
                                subtitle: _defaultDisappearingLabel,
                                onTap: _saving ? null : _pickDefaultDisappearing,
                              ),
                            SettingsKitTile(
                              icon: Icons.person_add_alt_outlined,
                              title: 'جهات الاتصال',
                              subtitle: 'الناس اللي انت ضفتهم لقائمة الخصوصية',
                              onTap: () => Navigator.of(context)
                                  .push(AppPageRoute<void>(
                                builder: (_) => PrivacyContactsScreen(
                                    repository: widget.repository),
                              )),
                            ),
                            SettingsKitTile(
                              icon: Icons.block_outlined,
                              title: 'المحظورون',
                              subtitle: 'مش بيقدروا يبعتوا لك',
                              value: _blockedCount == null
                                  ? null
                                  : Ar.number(_blockedCount!),
                              onTap: _openBlockedUsers,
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
                            'اختيار «أصحابي» بيشمل بس الناس اللي ضفتهم بنفسك. حتى لو اتكلمت مع حد تاني، مش هيتضاف للقائمة.',
                            style: context.texts.bodySmall?.copyWith(
                              color: c.textSecondary,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}

/// هيكل تحميل الخصوصية: نفس ترتيب الكروت، بلوكات رمادية مكان الصفوف.
class _PrivacySkeleton extends StatelessWidget {
  const _PrivacySkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: Space.u24),
      children: const <Widget>[
        SizedBox(height: Space.u8),
        SettingsKitSkeleton(),
        SettingsKitSkeleton(),
        SettingsKitSkeleton(),
        SettingsKitSkeleton(),
      ],
    );
  }
}
