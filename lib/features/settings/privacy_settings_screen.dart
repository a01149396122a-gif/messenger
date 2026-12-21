import 'dart:async';

import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/privacy_settings.dart';
import '../profile/blocked_users_screen.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';
import '../../theme/design_tokens.dart';
import '../../design/numerals.dart';
import 'privacy_contacts_screen.dart';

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

  Future<void> _load() async {
    try {
      final settings = await widget.repository.loadPrivacySettings();
      if (!mounted) return;
      setState(() {
        _privacy = settings;
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
    }
  }

  Future<void> _save(PrivacySettings next, String field) async {
    if (!mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.repository.savePrivacySettings(next, only: {field});
      if (mounted) setState(() => _privacy = next);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(error))),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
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
                          onPressed: _load,
                          child: const Text('الخصوصية محمّلتش. جرّب تاني')))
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
                          ],
                        ),
                        const SettingsKitLabel('الرسايل'),
                        SettingsKitCard(
                          children: <Widget>[
                            SettingsKitSwitch(
                              icon: Icons.done_all_rounded,
                              title: 'علامات القراءة',
                              subtitle: _privacy.readReceipts
                                  ? 'لما تقرا رسالة، الطرف التاني بيعرف'
                                  : 'القراءات الجديدة مش بتتبعت لحد',
                              value: _privacy.readReceipts,
                              onChanged: _saving
                                  ? null
                                  : (value) => _save(
                                        _privacy.copyWith(
                                            readReceipts: value),
                                        'read_receipts',
                                      ),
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
