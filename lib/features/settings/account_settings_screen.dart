import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/app_motion.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../profile/change_username_dialog.dart';
import '../profile/delete_account_screen.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';

/// Edit the account name and bio. Profile photos have a separate feature.
class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
    required this.initialName,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;
  final String initialName;

  static const int aboutMaxLength = 139;

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  late String _name = widget.initialName;
  late String _username = widget.me.username;
  bool _loadingAbout = false;
  String? _about;
  bool _busy = false;
  bool _loaded = false;
  bool _inviting = false;
  DateTime? _usernameChangedAt;

  @override
  void initState() {
    super.initState();
    _load();
    unawaited(_loadUsernameCooldown());
  }

  /// آخر مرة اتغيّر فيها اسم المستخدم: المصدر هو السيرفر مش رقم في الواجهة.
  Future<void> _loadUsernameCooldown() async {
    try {
      final at = await widget.repository.usernameChangedAt();
      if (mounted) setState(() => _usernameChangedAt = at);
    } catch (_) {
      // من غير العدّاد الشاشة شغالة: السيرفر هو اللي بيرفض التغيير المبكر.
    }
  }

  /// «باقي N يوم» لو لسه في فترة الانتظار، وإلا null.
  String? get _cooldownLabel {
    final at = _usernameChangedAt;
    if (at == null) return null;
    final left = at.add(kUsernameChangeCooldown).difference(DateTime.now());
    if (left.isNegative || left.inHours < 24) return null;
    return 'باقي ${Ar.number(left.inDays)} يوم وتقدر تغيّره';
  }

  Future<void> _editUsername() async {
    final next = await showChangeUsernameDialog(
      context: context,
      repository: widget.repository,
      current: _username,
    );
    if (!mounted || next == null) return;
    setState(() => _username = next);
    _toast('اسم المستخدم بقى @$next');
    await _loadUsernameCooldown();
  }

  /// كود دعوة لصاحب: بيتعمل من السيرفر وبيتنسخ فورًا.
  Future<void> _createInvite() async {
    setState(() => _inviting = true);
    try {
      final code = await widget.repository.createInvite();
      await Clipboard.setData(ClipboardData(text: code));
      _toast('الكود اتنسخ');
    } catch (_) {
      _toast('مش قادر أعمل كود دلوقتي، جرّب تاني.');
    } finally {
      if (mounted) setState(() => _inviting = false);
    }
  }

  /// تغيير كلمة السر من غير ما تسيب الشاشة (نفس مسار الاسترجاع).
  Future<void> _changePassword() async {
    final controller = TextEditingController();
    final result = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغيير كلمة السر'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'كلمة السر الجديدة'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || result == null || result.isEmpty) return;
    if (result.length < 6) {
      _toast('كلمة السر قصيرة');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.auth.updatePassword(result);
      if (mounted) _toast('كلمة السر اتغيرت');
    } catch (error) {
      _toast(AuthService.arabicError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    if (_loadingAbout) return;
    setState(() => _loadingAbout = true);
    try {
      final card = await widget.repository.profileCard(widget.me.id);
      if (!mounted) return;
      setState(() {
        _about = card?.about;
        _name = card?.displayName ?? _name;
        _username = card?.username ?? _username;
        // البطاقة بترجع null لو الدالة مش منشورة — بنفرّق بين
        // «مفيش صلاحية» و«مفيش بيانات» عشان الصف يقول الحقيقة.
        _loaded = card?.canSeeAbout == true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = false);
    } finally {
      if (mounted) setState(() => _loadingAbout = false);
    }
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: _name);
    final form = GlobalKey<FormState>();
    final result = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الاسم'),
        content: SizedBox(
          width: 300,
          height: 110,
          child: Form(
          key: form,
          child: ArabicCountedField(
            controller: controller,
            autofocus: true,
            maxLength: 40,
            labelText: 'الاسم الظاهر',
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'اكتب اسمك' : null,
          ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () {
              if (form.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    // الكونترولر بيتقفل مع الحوار: قبل كده كان بيفضل ماسك مستمع للـFocus
    // بعد ما الشاشة تقفل.
    controller.dispose();
    if (!mounted || result == null || result.isEmpty || result == _name) return;
    setState(() => _busy = true);
    try {
      await widget.repository.updateDisplayName(widget.me.id, result);
      if (!mounted) return;
      setState(() => _name = result);
      _toast('الاسم اتغير');
    } catch (error) {
      _toast(AuthService.arabicError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editAbout() async {
    var draft = _about ?? '';
    final result = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('النبذة'),
        content: SizedBox(
          // مفيش ارتفاع مثبت: الحقل بيكبر مع تكبير الخط بدل ما يتقص.
          width: 300,
          child: ArabicCountedField(
          initialValue: draft,
          autofocus: true,
          maxLength: AccountSettingsScreen.aboutMaxLength,
          maxLines: 3,
          hintText: 'اكتب حاجة عنك',
          onChanged: (value) => draft = value,
        ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(draft.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    // حوار النبذة بيستخدم ArabicCountedField (بتدير نصها لوحدها)، فمفيش
    // TextEditingController هنا يتعمله dispose.
    if (!mounted || result == null) return;
    setState(() => _busy = true);
    try {
      await widget.repository.setMyAbout(result);
      if (!mounted) return;
      setState(() => _about = result.isEmpty ? null : result);
      _toast('النبذة اتغيرت');
    } catch (error) {
      _toast(AuthService.arabicError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final about = _about;
    final c = context.colors;
    return Scaffold(
      appBar: const SettingsAppBar('الحساب'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(
          child: ListView(
            padding: const EdgeInsets.only(bottom: Space.u24),
            children: <Widget>[
              const SettingsKitLabel('الحساب'),
              SettingsKitCard(
                children: <Widget>[
                  SettingsKitTile(
                    icon: Icons.badge_outlined,
                    title: 'الاسم',
                    subtitle: _name,
                    onTap: _busy ? null : _editName,
                  ),
                  SettingsKitTile(
                    icon: Icons.alternate_email_rounded,
                    title: 'اسم المستخدم',
                    subtitle: _username.isEmpty ? null : '@$_username',
                    value: _cooldownLabel,
                    onTap: _busy ? null : _editUsername,
                  ),
                  SettingsKitTile(
                    icon: Icons.info_outline,
                    title: 'النبذة',
                    // النبذة ممكن تكون أطول من سطرين: بنسيب لها ٤ سطور قبل
                    // القص بدل ما تبان مقطوعة عند أول سطرين.
                    subtitle: _loadingAbout
                        ? 'بنحمّل النبذة…'
                        : !_loaded
                            ? 'النبذة محمّلتش. اضغط وحاول تاني.'
                            : (about == null || about.isEmpty)
                                ? 'اكتب حاجة عنك (${Ar.number(AccountSettingsScreen.aboutMaxLength)} حرف كحد أقصى)'
                                : about,
                    onTap: _busy || _loadingAbout
                        ? null
                        : (_loaded ? _editAbout : _load),
                  ),
                ],
              ),
              const SettingsKitLabel('الدعوات والأمان'),
              SettingsKitCard(
                children: <Widget>[
                  SettingsKitTile(
                    icon: Icons.person_add_alt_outlined,
                    title: 'دعوة صديق',
                    subtitle: _inviting
                        ? 'بنعمل الكود…'
                        : 'اعمل كود وابعته لصاحبك',
                    onTap: _busy || _inviting ? null : _createInvite,
                  ),
                  SettingsKitTile(
                    icon: Icons.lock_outline_rounded,
                    title: 'تغيير كلمة السر',
                    subtitle: 'كلمة سر جديدة لحسابك',
                    onTap: _busy ? null : _changePassword,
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
                  'تقدر تحدد مين يشوف نبذتك من شاشة الخصوصية.',
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
              const SettingsKitLabel('منطقة الخطر'),
              SettingsKitCard(
                children: <Widget>[
                  SettingsKitTile(
                    icon: Icons.delete_outline_rounded,
                    title: 'حذف حسابي',
                    subtitle: 'حذف نهائي — مش بيترجع',
                    titleColor: c.danger,
                    iconColor: c.danger,
                    onTap: _busy
                        ? null
                        : () => Navigator.of(context).push(AppPageRoute<void>(
                              builder: (_) =>
                                  DeleteAccountScreen(auth: widget.auth),
                            )),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u24,
                  Space.u12,
                  Space.u24,
                  0,
                ),
                child: Text(
                  // الزرار كان جنب تعديل الاسم والنبذة من غير أي كلام عن
                  // نتيجته. العواقب لازم تبان قبل ما تدوس، مش بعدها.
                  'حذف الحساب بيمسح حسابك وبياناته نهائيًا، ومش هتقدر ترجع '
                  'فيه بعد التأكيد.',
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall?.copyWith(
                    color: c.textSecondary,
                    height: 1.5,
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
