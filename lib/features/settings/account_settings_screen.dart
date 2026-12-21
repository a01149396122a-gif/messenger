import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../theme/app_theme.dart';
import '../profile/delete_account_screen.dart';
import 'settings_widgets.dart';
import '../../theme/design_tokens.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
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
        content: ConstrainedBox(
          // الحوار كان بمقاس ثابت (300×190) فالحقل بيتقص مع تكبير الخط؛
          // دلوقتي بيسيب الحقل ياخد طوله وبيسقّفه بس على عرض النموذج.
          constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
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
    // تباين مقاس على خلفية الشاشة: 8.25:1 في الداكن و7.85:1 في الفاتح
    // (النص الصغير محتاج 4.5:1، وده بيعدّي بمسافة مريحة).
    // لون الخطر بدرجة مقروءة على خلفية الشاشة (تباين مقاس 8.25:1 داكن،
    // 7.85:1 فاتح) — ده مش لون من الباليت الأساسي.
    final danger = settingsDark(context)
        ? const Color(0xFFFF8A94) // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
        : const Color(0xFFA31515); // design-lint: ok (لون إجراء مقصود (هدّام أو ثمب) مش من الباليت)
    return Scaffold(
      appBar: const SettingsAppBar('الحساب'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(child: ListView(
        padding: EdgeInsets.only(bottom: context.spacing.xxl),
        children: <Widget>[
          SizedBox(height: context.spacing.xl),
          Center(
            child: Text(
              '@$_username',
              textDirection: TextDirection.ltr,
              style: context.texts.bodySmall,
            ),
          ),
          SizedBox(height: context.spacing.xl),
          SettingsCard(
            children: <Widget>[
              SettingsTile(
                icon: Icons.badge_outlined,
                title: 'الاسم',
                subtitle: _name,
                onTap: _busy ? null : _editName,
              ),
              SettingsTile(
                icon: Icons.info_outline,
                title: 'النبذة',
                // النبذة ممكن تكون أطول من سطرين: بنسيب لها ٤ سطور قبل
                // القص بدل ما تبان مقطوعة عند أول سطرين.
                subtitleMaxLines: 4,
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
          SizedBox(height: context.spacing.lg),
          Padding(
            padding:
                EdgeInsets.symmetric(horizontal: context.spacing.xl),
            child: Text(
              'تقدر تحدد مين يشوف نبذتك من شاشة الخصوصية.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
          ),
          SizedBox(height: context.spacing.xl),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.lg),
            child: OutlinedButton.icon(
              icon: Icon(Icons.delete_outline, size: context.sizes.iconMd),
              label: const Text('حذف حسابي'),
              style: OutlinedButton.styleFrom(
                minimumSize: Size.fromHeight(context.sizes.touchTargetMin),
                foregroundColor: danger,
                side: BorderSide(color: danger),
                shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(context.radii.md)),
              ),
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(AppPageRoute<void>(
                        builder: (_) => DeleteAccountScreen(auth: widget.auth),
                      )),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              context.spacing.lg,
              context.spacing.sm,
              context.spacing.lg,
              0,
            ),
            child: Text(
              // الزرار كان جنب تعديل الاسم والنبذة من غير أي كلام عن
              // نتيجته. العواقب لازم تبان قبل ما تدوس، مش بعدها.
              'حذف الحساب بيمسح حسابك وبياناته نهائيًا، ومش هتقدر ترجع '
              'فيه بعد التأكيد.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall?.copyWith(
                color: context.colors.textSecondary,
                height: 1.5,
              ),
            ),
          ),
        ],
      )),
      ),
    );
  }
}
