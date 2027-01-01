import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import '../../design/widgets/rs_chevron.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/auth_service.dart';
import '../../data/avatar_service.dart';
import '../../data/avatar_store.dart';
import '../../data/media_service.dart';
import '../../data/permission_service.dart';
import '../../data/chat_repository.dart';
import '../auth/invite_code_dialog.dart';
import '../../domain/models/app_user.dart';
import '../../theme/app_theme.dart';
import 'blocked_users_screen.dart';
import 'delete_account_screen.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../../data/theme_mode_service.dart';
import '../../data/media_cache.dart';
import '../../data/push_service.dart';
import '../calls/call_history_screen.dart';
import '../common/user_avatar.dart';
import '../permissions/permission_prompt.dart';
import '../permissions/permissions_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/settings_widgets.dart';
import 'avatar_crop_screen.dart';
import 'change_username_dialog.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';
import '../../design/widgets/avatar_edit_badge.dart';

/// حالة رقم الموبايل كما نعرفها الآن — مش كما نفترضها.
enum _PhoneState { unknown, linked, unlinked, failed }

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late String _displayName = widget.me.displayName;

  /// اسم المستخدم المعروض. بيتغيّر محليًا بعد ما السيرفر يقبل التغيير،
  /// زي [_displayName] بالظبط، عشان الشاشة ما تحتاجش إعادة تحميل.
  late String _username = widget.me.username;

  /// مسار صورة البروفايل (`avatar/<uid>/<file>`) أو null = مفيش صورة.
  late String? _avatarPath = widget.me.avatarUrl;

  bool _busy = false;
  bool _avatarBusy = false;
  bool _clearingCache = false;

  /// حجم الكاش (للعرض في الإعدادات): على الموبايل ملفات الميديا على
  /// القرص، وعلى الويب كاش المتصفح اللي الـservice worker بيملاه.
  int _cacheBytes = 0;

  String get _cacheLabel {
    if (_cacheBytes <= 0) return 'مفيش حاجة متخزنة';
    if (_cacheBytes < 1024 * 1024) {
      return '${Ar.number((_cacheBytes / 1024).round())} ك.ب';
    }
    return '${Ar.digits((_cacheBytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
  }

  Future<void> _loadCacheSize() async {
    final bytes = await MediaCache.instance.sizeBytes();
    if (mounted) setState(() => _cacheBytes = bytes);
  }

  /// مسح الكاش بإرادة المستخدم. الصور بتتنزّل تاني أول ما تفتح المحادثة.
  Future<void> _clearCache() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تمسح كاش الصور والرسايل الصوتية؟'),
        content: const Text(
          'الصور والرسايل الصوتية هتتنزّل تاني أول ما تفتحها. '
          'مفيش رسايل هتتشال.'
          // على الويب الزرار ده بيمسح كمان كاش ملفات التطبيق في المتصفح،
          // فلازم نقولها بدل ما المستخدم يتفاجئ بتحميل تاني.
          '${kIsWeb ? ' وكمان ملفات التطبيق المتخزنة في المتصفح هتتنزّل تاني أول فتح.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(context,
              label: 'امسح',
              onPressed: () => Navigator.of(dialogContext).pop(true)),
        ],
      ),
    );
    if (ok != true) return;
    // المسح بيمسك التخزين، ولو التخزين ما ردّش (أو الكاش كبير) الزرار كان
    // بيفضل ساكت للأبد: مفيش مؤشر، مفيش نتيجة، والمستخدم مش عارف حصل حاجة
    // ولا لأ. بقى فيه حالة «بيمسح…» + سقف انتظار + نتيجة صريحة في الحالتين.
    setState(() => _clearingCache = true);
    var cleared = false;
    try {
      await MediaCache.instance.clear().timeout(
        const Duration(seconds: 10), // design-lint: ok (سقف انتظار تخزين، مش حركة)
      );
      await _loadCacheSize();
      cleared = true;
    } catch (_) {
      cleared = false;
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(cleared ? 'اتمسح' : 'مش قادر أمسح الكاش دلوقتي'),
      ),
    );
    await _loadCacheSize();
  }
  // الرقم مربوط ولا لأ — بيتقري من السيرفر (my_phone_linked) لأن
  // profiles.phone_hash بقى دايماً null بعد patch_019.
  //
  // `unknown` حالة حقيقية مش تفصيلة: قبل ما الرد يوصل الصف كان بيكتب
  // «اربطه عشان تلاقي أصحابك» لمستخدم مربوط فعلاً وبعدين يقلب. و`failed`
  // كانت بتسيب الاستثناء طاير من غير ما الشاشة تقول أي حاجة.
  _PhoneState _phoneState = _PhoneState.unknown;
  bool _contactsDiscovery = false;
  bool _contactsKnown = false;

  bool get _phoneLinked => _phoneState == _PhoneState.linked;

  String get _phoneSubtitle => switch (_phoneState) {
        _PhoneState.unknown => 'بيتأكد…',
        _PhoneState.linked => 'مربوط — بصمة بس، الرقم مش متخزن',
        _PhoneState.unlinked => 'اربطه عشان تلاقي أصحابك',
        _PhoneState.failed => 'مش قادر أتأكد دلوقتي — دوس تحاول تاني',
      };

  /// مهلة قصيرة: النداء بيروح للسيرفر، ولو السيرفر ساكت الصف كان بيفضل
  /// «بيتأكد…» للأبد — والفرق بين «مش عارف» و«لسه بيتأكد» ضاع، والمستخدم
  /// مالقاش طريق يجرّب تاني. بعد المهلة بنقع على [failed] اللي معاها
  /// «دوس تحاول تاني».
  static const Duration _phoneStateTimeout = Duration(seconds: 12); // design-lint: ok (مهلة، مش حركة)

  Future<void> _loadPhoneState() async {
    try {
      final linked = await widget.repository
          .myPhoneLinked()
          .timeout(_phoneStateTimeout);
      if (!mounted) return;
      setState(() => _phoneState =
          linked ? _PhoneState.linked : _PhoneState.unlinked);
    } catch (_) {
      if (!mounted) return;
      setState(() => _phoneState = _PhoneState.failed);
    }
  }

  @override
  void initState() {
    super.initState();
    // الحالة بتتقرا من التخزين المحلي — الافتراضي مقفول
    unawaited(ContactsConsent.isEnabled().then((value) {
      if (!mounted) return;
      setState(() {
        _contactsDiscovery = value;
        _contactsKnown = true;
      });
    }).catchError((Object _) {
      if (mounted) setState(() => _contactsKnown = true);
    }));
    unawaited(_loadCacheSize());
    unawaited(_loadPhoneState());
  }

  Future<void> _enterInviteCode() async {
    final ok = await showInviteCodeDialog(context, widget.repository);
    if (!mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتفعّل — تقدر تبدأ محادثات دلوقتي')),
    );
  }

  /// قايمة صورة البروفايل: من المعرض، من الكاميرا، أو حذف الصورة.
  Future<void> _avatarOptions() async {
    if (_avatarBusy) return;
    final action = await showAppSheet<String>(
      context: context,
      // الشيت بيسكرول جوّاه: ٤ خيارات بتطول مع تكبير الخط وممكن تقطع آخر واحد.
      scrollBody: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: _rowIcon(context, Icons.photo_library_outlined),
              title: Text('من المعرض'),
              onTap: () => Navigator.of(sheetContext).pop('gallery'),
            ),
            ListTile(
              leading: _rowIcon(context, Icons.photo_camera_outlined),
              title: Text('من الكاميرا'),
              onTap: () => Navigator.of(sheetContext).pop('camera'),
            ),
            if ((_avatarPath ?? '').isNotEmpty)
              ListTile(
                leading: _rowIcon(context, Icons.delete_outline, color: context.colors.danger),
                title: Text(
                  'حذف الصورة',
                  style: TextStyle(color: context.colors.danger),
                ),
                onTap: () => Navigator.of(sheetContext).pop('remove'),
              ),
            ListTile(
              leading: _rowIcon(context, Icons.close),
              title: Text('إلغاء'),
              onTap: () => Navigator.of(sheetContext).pop(),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'gallery') {
      await _pickAvatar(ImageSource.gallery);
    } else if (action == 'camera') {
      await _pickAvatar(ImageSource.camera);
    } else if (action == 'remove') {
      await _removeAvatar();
    }
  }

  /// اختيار → قص مربع → ضغط → رفع على B2 → حفظ المسار في profiles.
  Future<void> _pickAvatar(ImageSource source) async {
    // الإذن بيتشرح ويطلب، لكن رفضه مش بيمنع الفتح: منتقي النظام بيفتح من
    // غير إذن تخزين، وقبل كده كان الرفض بيقفل اختيار الصورة خالص.
    if (source == ImageSource.gallery) {
      await askForPermission(context, AppPermission.photos);
      if (!mounted) return;
    }
    Uint8List? raw;
    try {
      raw = await AvatarService.instance.pickBytes(source: source);
    } on CameraPermissionDenied {
      // زرار الكاميرا كان بيبان ميّت لما الإذن يترفض.
      if (mounted) {
        final blocked =
            await PermissionService.instance.status(AppPermission.camera) ==
                PermissionState.permanentlyDenied;
        if (!mounted) return;
        _toast(
          'محتاج إذن الكاميرا عشان تصوّر',
          actionLabel: blocked ? 'الإعدادات' : null,
          onAction: blocked
              ? () async {
                  await PermissionService.instance.openSettings();
                }
              : null,
        );
      }
      return;
    } catch (_) {
      if (mounted) _toast('مش قادر أفتح الكاميرا/المعرض');
      return;
    }
    if (raw == null || !mounted) return;

    final rawBytes = raw;
    try {
      if (!mounted) return;
      final cropped = await Navigator.of(context).push<Uint8List>(
        appVerticalPageRoute<Uint8List>(
          (_) => AvatarCropScreen(bytes: rawBytes),
        ),
      );
      if (cropped == null || !mounted) return;
      // السبينر بيبدأ بعد ما شاشة القص تقفل: قبل كده كان بيبدأ قبلها،
      // فالمستخدم كان بيرجع من القص يلاقي دايرة سودا مكان بادج الكاميرا.
      setState(() => _avatarBusy = true);
      final jpeg = await AvatarService.instance.compress(cropped);
      final path = await AvatarService.instance.upload(
        uid: widget.me.id,
        jpeg: jpeg,
      );
      final previous = _avatarPath;
      await widget.repository.updateAvatarPath(path);
      AvatarStore.instance.setUser(widget.me.id, path);
      if (!mounted) return;
      setState(() => _avatarPath = path);
      if (previous != null && previous.isNotEmpty && previous != path) {
        unawaited(AvatarService.instance.delete(previous));
      }
      _toast('صورتك اتغيرت');
    } on AvatarRejected catch (e) {
      if (mounted) _toast(e.message);
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  /// حذف الصورة: الصف بيتفضّى، والصورة بتتشال من التخزين.
  Future<void> _removeAvatar() async {
    final current = _avatarPath;
    if ((current ?? '').isEmpty) return;
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تحذف صورة البروفايل؟'),
        content: const Text('هترجع للصورة الافتراضية عند كل الناس.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'احذف',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _avatarBusy = true);
    try {
      await widget.repository.updateAvatarPath(null);
      AvatarStore.instance.setUser(widget.me.id, null);
      if (mounted) setState(() => _avatarPath = null);
      unawaited(AvatarService.instance.delete(current!));
      _toast('الصورة اتشالت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  void _toast(String message, {String? actionLabel, VoidCallback? onAction}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        // persist الافتراضي true لما فيه زرار — الرسالة بتفضل على الشاشة
        // للأبد. بنقفلها بعد ٦ ثواني زي باقي رسايل التطبيق.
        persist: false,
        duration: const Duration(seconds: 6), // design-lint: ok (مؤقت أو مهلة، مش حركة)
        action: actionLabel == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                onPressed: () {
                  messenger.hideCurrentSnackBar();
                  onAction?.call();
                },
              ),
      ),
    );
  }

  /// تغيير اسم المستخدم: حوار واحد بيتولى الصيغة والتفرّد وقاعدة
  /// الأسبوعين، ويرجّع الاسم الجديد لما السيرفر يقبله.
  Future<void> _editUsername() async {
    final updated = await showChangeUsernameDialog(
      context: context,
      repository: widget.repository,
      current: _username,
    );
    if (!mounted || updated == null) return;
    setState(() => _username = updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('اسم المستخدم بقى @$updated')),
    );
  }

  Future<void> _editName() async {
    // الحوار بيملك الـcontroller بتاعه وبيعمله dispose في dispose() —
    // قبل كده كان بيتعمل هنا وعمره ما بيتشال.
    final result = await showAppDialog<String>(
      context: context,
      builder: (_) => _EditNameDialog(initial: _displayName),
    );

    if (result == null) return;
    // الـpromotion بيتلغي جوه الـclosures، فبنمسك القيمة في متغير محلي.
    final name = result;
    if (name.isEmpty) {
      // قبل كده: المستخدم بيمسح الاسم ويدوس حفظ، ومفيش أي حاجة بتحصل.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اكتب اسمك')),
        );
      }
      return;
    }
    if (name == _displayName) return;

    setState(() => _busy = true);
    try {
      await widget.repository.updateDisplayName(widget.me.id, name);
      if (!mounted) return;
      setState(() => _displayName = name);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الاسم اتغير')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// بيعمل كود دعوة ويعرضه مع زرار نسخ.
  Future<void> _createInvite() async {
    setState(() => _busy = true);
    try {
      final code = await widget.repository.createInvite();
      if (!mounted) return;
      if (code.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('مش قادر أعمل كود دلوقتي، جرّب تاني.')),
        );
        return;
      }
      await showAppDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('كود الدعوة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                code,
                textDirection: TextDirection.ltr,
                style: context.texts.titleLarge?.copyWith(letterSpacing: 4),
              ),
              SizedBox(height: context.spacing.md),
              Text(
                'ابعت الكود ده لصاحبك. صالح ١٤ يوم ومرة واحدة.',
                textAlign: TextAlign.center,
                style: context.texts.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('الكود اتنسخ')),
                );
              },
              child: const Text('انسخ'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('تمام'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// ربط رقم الموبايل: الرقم بيتحوّل لبصمة على الجهاز، والبصمة بس
  /// اللي بتطلع منه.
  /// نفس الشرح اللي في شاشة المحادثات، من غير أي وعد بالخصوصية.
  Future<bool> _confirmContactsDiscovery() async {
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تفتح لقاء الأصحاب؟'),
        content: const Text(
          'هنقرا أرقام التليفونات على جهازك ونحوّل كل رقم لبصمة على الموبايل — الرقم نفسه مش بيطلع ولا بيتخزن في أي مكان، والبصمات بس هي اللي بتطلع.\n\n'
          'البصمة مش الرقم، بس أي حد عنده البصمة يقدر يطابقها بالرقم بالتجربة. يعني دي معلومة عن الرقم، مش سر.\n\n'
          'مش بنبعت الأسماء ولا أي حاجة تانية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('موافق'),
          ),
        ],
      ),
    );
    return agreed == true;
  }

  Future<void> _linkPhone() async {
    final linked = _phoneLinked;
    if (linked) {
      final sure = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تشيل رقمك؟'),
          content: const Text('أصحابك مش هيشوفوك في "من الأصحاب" تاني.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إلغاء'),
            ),
            destructiveTextButton(
              dialogContext,
              label: 'شيله',
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        ),
      );
      if (sure != true) return;
      // نفس الحالة: الشاشة ممكن تكون خرجت والديالوج لسه بيسأل.
      if (!mounted) return;
      setState(() => _busy = true);
      try {
        await widget.repository.clearMyPhoneHash();
        if (!mounted) return;
        setState(() => _phoneState = _PhoneState.unlinked);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرقم اتشال')),
        );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AuthService.arabicError(e))),
          );
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    final entered = await showAppDialog<String>(
      context: context,
      builder: (_) => const _LinkPhoneDialog(),
    );
    if (entered == null || entered.isEmpty) return;

    final hash = ContactMatchService.hashPhone(entered);
    if (hash == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرقم شكله مش صح، جرّب تكتبه تاني.')),
        );
      }
      return;
    }

    setState(() => _busy = true);
    try {
      await widget.repository.setMyPhoneHash(hash);
      if (!mounted) return;
      setState(() => _phoneState = _PhoneState.linked);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقم اتربط')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    // الخروج بيسأل عن الكاش: الصور والفويس بتفضل على الجهاز بشكل مقصود
    // (عشان ترجع تلاقيها لو دخلت تاني)، فالمستخدم لازم يقرر لو عايز
    // يمسحها — مش إحنا نقرر عنه في السر.
    var clearCache = false;
    final proceed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('تسجيل خروج'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'الرسايل هتفضل على حسابك في السيرفر. لما تدخل تاني هتلاقيها.',
                style: context.texts.bodyLarge,
              ),
              SizedBox(height: context.spacing.md),
              CheckboxListTile(
                value: clearCache,
                onChanged: (value) =>
                    setDialogState(() => clearCache = value ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('امسح كاش الصور والرسايل الصوتية من الجهاز'),
                subtitle: Text(_cacheLabel, style: context.texts.bodySmall),
              ),
            ],
          ),
          // الزرارين كانوا ملزوقين في الركن: مسافة بينهم وحشو حوليهم.
          actionsPadding: EdgeInsetsDirectional.fromSTEB(
            Space.u8,
            0,
            Space.u16,
            Space.u12,
          ),
          actionsAlignment: MainAxisAlignment.end,
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('إلغاء'),
            ),
            SizedBox(width: Space.u8),
            destructiveTextButton(context,
                label: 'خروج',
                onPressed: () => Navigator.of(dialogContext).pop(true)),
          ],
        ),
      ),
    );
    if (proceed != true) return;

    // نشيل توكن الإشعارات قبل الخروج، وإلا الجهاز يفضل يستقبل إشعارات
    // الحساب اللي خرج منه.
    //
    // ومهما حصل في التنضيف ده، الخروج لازم يكمل: قبل كده فشل إلغاء
    // التوكن (شبكة، أو Firebase مش جاهز) كان بيوقف الخروج في نصه —
    // المستخدم بيدوس «خروج» والديلوج بيقفل وهو لسه داخل، من غير أي رسالة.
    try {
      await PushService.instance.unregister(widget.repository);
    } catch (_) {
      // التوكن هيتلغى في أول محاولة ناجحة بعد كده، أو مع الخروج من
      // أي جهاز تاني.
    }
    if (clearCache) {
      try {
        await MediaCache.instance.clear();
      } catch (_) {
        // المسح فشل: الخروج بيكمل، والكاش بيتشال من الإعدادات بعدين
      }
    }
    try {
      await widget.auth.signOut();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// اختيار وضع الألوان: داكن (الافتراضي) / فاتح / حسب النظام.
  Future<void> _pickThemeMode(BuildContext context) async {
    final current = ThemeModeService.instance.mode.value;
    final picked = await showAppDialog<ThemeMode>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('المظهر'),
        children: <Widget>[
          // الوضع الفاتح مقفول (شوف appearance_screen.dart).
          for (final mode in <ThemeMode>[
            ThemeMode.dark,
            ThemeMode.system,
          ])
            RadioListTile<ThemeMode>(
              value: mode,
              groupValue: current,
              title: Text(ThemeModeService.label(mode)),
              onChanged: (value) => Navigator.of(dialogContext).pop(value),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await ThemeModeService.instance.set(picked);
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
      appBar: SettingsAppBar(
        'بروفايلك',
        divider: true,
        actions: <Widget>[
          SizedBox(
            width: Sizes.touchTargetMin,
            height: Sizes.touchTargetMin,
            child: IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              AppPageRoute<void>(
                builder: (_) => SettingsScreen(
                  repository: widget.repository,
                  auth: widget.auth,
                  me: widget.me,
                  onSignOut: _signOut,
                  // البروفايل بيسأل بنفسه (وفيه خيار مسح الكاش).
                  signOutAsksConfirmation: false,
                ),
              ),
            ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: DesktopSettingsBody(
          child: ListView(
          // مفتاح الـPageStorage: من غيره أي rebuild بيغيّر نوع الودجت
          // اللي فوق القايمة بيهد عنصر السكرول، وموضع المستخدم يرجع
          // لأول الشاشة (قفزة «بروفايلك»). بالمفتاح ده الموضع بيترجع
          // من الـPageStorage بتاع نفس الصفحة.
          key: const PageStorageKey<String>('profile_scroll'),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: Space.u16,
            vertical: Space.u16,
          ),
          children: [
            // كارت الأفاتار: accentGoldSubtle بحد ذهبي، أفاتار 120 بحلقة
            // 2، وزرار تعديل الصورة 48×48 ذهبي.
            Container(
              padding: const EdgeInsets.all(Space.u16),
              decoration: BoxDecoration(
                color: context.colors.card,
                borderRadius: BorderRadius.circular(Radii.r16),
                border: Border.all(
                  color: context.colors.border,
                  width: Sizes.borderWidth,
                ),
                boxShadow: context.shadows.card,
              ),
              child: Column(
                children: <Widget>[
                  Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.colors.accentGoldBorder,
                            width: Sizes.borderWidth,
                          ),
                        ),
                        // الحالة الافتراضية (مفيش صورة) لازم تفضل قابلة
                        // للضغط زي الصورة: قبل كده كانت بتتفرّج بس وزمام
                        // تغيير الصورة الوحيد كان الزرار الصغير.
                        child: (_avatarPath ?? '').isEmpty
                            ? GestureDetector(
                                onTap: _avatarBusy ? null : _avatarOptions,
                                behavior: HitTestBehavior.opaque,
                                child: Container(
                                  width: (Space.u64 - Space.u4) * 2,
                                  height: (Space.u64 - Space.u4) * 2,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: context.colors.selectedRowBg,
                                  ),
                                  child: Icon(
                                    Icons.person,
                                    semanticLabel: 'تغيير الصورة',
                                    size: Sizes.avatarLg,
                                    color: context.colors.primary,
                                  ),
                                ),
                              )
                            : UserAvatar(
                                uid: widget.me.id,
                                name: _displayName,
                                path: _avatarPath,
                                radius: Space.u64 - Space.u4,
                                onTap: _avatarBusy ? null : _avatarOptions,
                              ),
                      ),
                      // الشارة في ركن صندوق الأفاتار مش على الصورة: الركن
                      // برّه الدايرة دايمًا، فبينها وبين الصورة فاصل صغير
                      // (طلب عبدالله 2026-12-31: أصغر وبرّه الصورة المدورة).
                      // ومش سالب: `hitTest` بيرفض النقط برّه مقاس الأب،
                      // فالجزء اللي كان بيطلع برّه الصندوق مكانش بيتضغط.
                      PositionedDirectional(
                        bottom: 0,
                        end: 0,
                        child: _avatarBusy
                            // نفس ألوان AvatarEditBadge: خلفية accentGold
                            // والسبينر onAccentGold. قبل كده كانت الخلفية
                            // `surface` والسبينر غامق عليها، فالشكل كان
                            // دايرة سودا فاضية بدل مؤشر شغل.
                            ? Container(
                                width: AvatarEditBadge.defaultSize,
                                height: AvatarEditBadge.defaultSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: context.colors.accentGold,
                                  border: Border.all(
                                    color: context.colors.surface,
                                    width: Sizes.borderWidth,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(Space.u4),
                                  child: CircularProgressIndicator(
                                    strokeWidth: Sizes.focusBorderWidth,
                                    color: context.colors.onAccentGold,
                                  ),
                                ),
                              )
                            : AvatarEditBadge(
                                onTap: _avatarOptions,
                                ringColor: context.colors.surface,
                                tooltip: 'تغيير الصورة',
                              ),
                      ),
                    ],
                  ),
                  SizedBox(height: context.spacing.md),
                  Text(
                    _displayName,
                    textAlign: TextAlign.center,
                    style: context.typography.pageTitle.copyWith(
                      color: context.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: Space.u4),
                  // الاسم في النص، و@username تحته في نفس العمود وفي النص
                  // كمان. النص نفسه LTR (اسم مستخدم لاتيني) لكن محاذاته
                  // TextAlign.center فمش بتأثر عليه.
                  SizedBox(
                    width: double.infinity,
                    child: Text(
                      '@$_username',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.center,
                      // سطر واحد و«…»: اسم مستخدم طويل كان بيكسر من نص
                      // الكلمة على 320 مع تكبير 1.3 («…_202» / «6»).
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.caption.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),


            const SizedBox(height: Space.u24),
            _group(context, 'حسابك', <Widget>[
              ListTile(
                leading: _rowIcon(context, Icons.badge_outlined),
                title: const Text('الاسم الظاهر'),
                subtitle: Text(_displayName),
                trailing: const Icon(Icons.edit_outlined, size: 20),
                onTap: _busy ? null : _editName,
              ),
              ListTile(
                leading: _rowIcon(context, Icons.alternate_email),
                title: const Text('اسم المستخدم'),
                // القيمة لاتينية (LTR) لكن مكانها عند start زي باقي
                // الصفوف: textDirection للاتيني، والمحاذاة لليمين.
                subtitle: Text(
                  _username,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.edit_outlined, size: 20),
                onTap: _busy ? null : _editUsername,
              ),
              ListTile(
                leading: _rowIcon(context,
                  _phoneLinked ? Icons.phone_android : Icons.phone_iphone_outlined,
                  color: _phoneLinked ? context.colors.success : context.colors.primary,
                ),
                title: const Text('رقم الموبايل'),
                subtitle: Text(_phoneSubtitle),
                trailing: Icon(
                  _phoneLinked ? Icons.link_off : Icons.add_link,
                  size: 20,
                ),
                // لو التأكد فشل، اللمسة بتحاول تاني بدل ما تفتح حوار ربط
                // على مستخدم إحنا مش عارفين حالته.
                onTap: _busy
                    ? null
                    : (_phoneState == _PhoneState.failed
                        ? () => unawaited(_loadPhoneState())
                        : _linkPhone),
              ),
            ]),
            const SizedBox(height: Space.u24),
            _group(context, 'الأصحاب والدعوات', <Widget>[
              // التطبيق invite-only: المدخل ده بيخلّي اللي فاته الكود
              // في التسجيل يلاقيه من غير ما يتوه.
              ListTile(
                leading: _rowIcon(context, Icons.confirmation_number_outlined),
                title: const Text('كود الدعوة'),
                subtitle: const Text('عندك كود؟ فعّله من هنا'),
                trailing: const RsChevron(),
                onTap: _busy ? null : _enterInviteCode,
              ),
              SwitchListTile(
                secondary: Icon(Icons.people_outline, color: context.colors.primary),
                title: const Text('تلاقي أصحابك من أرقامك'),
                subtitle: Text(
                  !_contactsKnown
                      ? 'بيتأكد…'
                      : _contactsDiscovery
                          ? 'مفتوحة — بصمات أرقام بس، والغرض إيجاد الأصحاب'
                          : 'مقفولة — مفيش حاجة بتطلع من جهازك',
                  style: context.texts.bodySmall,
                ),
                value: _contactsDiscovery,
                activeColor: context.colors.primary,
                // المفتاح مش بيتحرك قبل ما نعرف حالته الحقيقية.
                onChanged: !_contactsKnown ? null : (value) async {
                  if (value) {
                    final ok = await _confirmContactsDiscovery();
                    if (!ok) return;
                    await ContactsConsent.enable();
                  } else {
                    await ContactsConsent.disable();
                  }
                  if (!mounted) return;
                  setState(() => _contactsDiscovery = value);
                },
              ),
              ListTile(
                leading: _rowIcon(context, Icons.card_giftcard_outlined, color: context.colors.primary),
                title: const Text('اعمل كود دعوة'),
                subtitle: const Text('كود يدخل بيه صاحبك'),
                trailing: const RsChevron(),
                onTap: _busy ? null : _createInvite,
              ),
            ]),
            const SizedBox(height: Space.u24),
            _group(context, 'التطبيق والخصوصية', <Widget>[
              ValueListenableBuilder<ThemeMode>(
                valueListenable: ThemeModeService.instance.mode,
                builder: (context, mode, _) => ListTile(
                  leading: _rowIcon(context, Icons.brightness_6_outlined),
                  title: const Text('المظهر'),
                  subtitle: Text(ThemeModeService.label(mode)),
                  trailing: const RsChevron(),
                  onTap: () => _pickThemeMode(context),
                ),
              ),
              ListTile(
                leading: _rowIcon(context, Icons.sd_storage_outlined),
                title: Text(
                  kIsWeb
                      ? 'كاش الصور والرسايل الصوتية وملفات التطبيق'
                      : 'كاش الصور والرسايل الصوتية',
                ),
                subtitle: Text(_clearingCache ? 'بيمسح…' : _cacheLabel),
                trailing: const Icon(Icons.delete_outline, size: 20),
                onTap: (_busy || _clearingCache) ? null : _clearCache,
              ),
              ListTile(
                leading: _rowIcon(context, Icons.verified_user_outlined),
                title: const Text('الأذونات'),
                subtitle: Text(
                  'الإشعارات، الميكروفون، الصور',
                  style: context.texts.bodySmall,
                ),
                trailing: const RsChevron(),
                onTap: () => Navigator.of(context).push(
                  AppPageRoute<void>(
                    builder: (_) => const PermissionsScreen(),
                  ),
                ),
              ),
              // مدخل سجل المكالمات: الصادرة والواردة والفائتة.
              ListTile(
                leading: _rowIcon(context, Icons.call_outlined),
                title: const Text('سجل المكالمات'),
                subtitle: Text(
                  'الصادرة والواردة والفائتة',
                  style: context.texts.bodySmall,
                ),
                trailing: const RsChevron(),
                onTap: () => Navigator.of(context).push(
                  AppPageRoute<void>(
                    builder: (_) => const CallHistoryScreen(),
                  ),
                ),
              ),
              ListTile(
                leading: _rowIcon(context, Icons.block_outlined),
                title: const Text('المحظورون'),
                subtitle: Text(
                  'تشوفهم وتفك الحظر',
                  style: context.texts.bodySmall,
                ),
                trailing: const RsChevron(),
                onTap: () => Navigator.of(context).push(
                  AppPageRoute<void>(
                    builder: (_) => BlockedUsersScreen(
                      repository: widget.repository,
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: Space.u24),
            // صف «حذف الحساب» بنفس شكل باقي الصفوف (أيقونة + عنوان + سهم)
            // بلون الخطر — قبل كده كان نص أحمر عريان مختلف عن الكارت كله.
            _group(context, 'الحساب', <Widget>[
              ListTile(
                leading: _rowIcon(context, Icons.delete_outline,
                    color: context.colors.danger),
                title: Text(
                  'حذف الحساب',
                  style: context.typography.listTitle.copyWith(
                    color: context.colors.danger,
                  ),
                ),
                trailing: RsChevron(color: context.colors.danger),
                onTap: () => Navigator.of(context).push(
                  AppPageRoute<void>(
                    builder: (_) => DeleteAccountScreen(auth: widget.auth),
                  ),
                ),
              ),
            ]),

            OutlinedButton.icon(
              onPressed: _busy ? null : _signOut,
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل خروج'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: context.colors.danger,
                side: BorderSide(color: context.colors.danger),
                textStyle: context.texts.labelLarge,
              ),
            ),
            const SizedBox(height: Space.u20),
            Text(
              'الرسايل بتتزامن لوحدها.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
          ],
        ),
        ),
      ),
      ),
    );
  }

  /// مجموعة صفوف بعنوان صغير فوقها.
  ///
  /// التقسيم بأربع مجموعات (حسابك / الأصحاب والدعوات / التطبيق
  /// والخصوصية / الحساب) بيمنع الكارت الطويل الواحد اللي كان بيخلّي
  /// المستخدم يدوّر على الصف اللي عايزه في قايمة من ١١ صف.
  Widget _group(BuildContext context, String title, List<Widget> rows) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u32,
            Space.u4,
            Space.u32,
            Space.u6,
          ),
          child: Text(
            title,
            style: context.typography.sectionHeader
                .copyWith(color: context.colors.textSecondary),
          ),
        ),
        SettingsCard(children: rows),
      ],
    );
  }

  /// أيقونة صف موحّدة: مربع 36×36 r10 على selectedRowBg وأيقونة 20 primary.
  Widget _rowIcon(BuildContext context, IconData icon, {Color? color}) =>
      Container(
        width: Sizes.avatarChatHeader,
        height: Sizes.avatarChatHeader,
        decoration: BoxDecoration(
          color: context.colors.selectedRowBg,
          borderRadius: BorderRadius.circular(Radii.r10),
        ),
        child: Icon(
          icon,
          size: Sizes.iconMd,
          color: color ?? context.colors.primary,
        ),
      );
}

/// حوار تعديل الاسم الظاهر. بيملك الـcontroller بتاعه عشان يتشال معاه.
class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({required this.initial});

  final String initial;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تعديل الاسم'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        // نفس حد الاسم في شاشة الحساب (40). من غير الحد ده كان ممكن
        // اسم 500 حرف يتسجل ويقصّ في قوايم المحادثات.
        inputFormatters: <TextInputFormatter>[
          LengthLimitingTextInputFormatter(40),
        ],
        decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

/// حوار ربط رقم الموبايل. بيملك الـcontroller بتاعه عشان يتشال معاه.
class _LinkPhoneDialog extends StatefulWidget {
  const _LinkPhoneDialog();

  @override
  State<_LinkPhoneDialog> createState() => _LinkPhoneDialogState();
}

class _LinkPhoneDialogState extends State<_LinkPhoneDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('اربط رقمك'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم الموبايل',
              // فوق تكبير 1.6 الـhint بيتقص جوّه الحقل، فبنشيله.
              hintText: settingsHintText(context, '01012345678'), // numerals-lint: ok (مثال رقم موبايل)
            ),
          ),
          SizedBox(height: context.spacing.md),
          Text(
            'بنحوّل الرقم لبصمة على الموبايل قبل ما يطلع — الرقم نفسه مش بيتبعت ولا بيتخزن، والبصمة بس هي اللي بتتبعت. '
            'البصمة مش الرقم، بس ممكن تتطابق مع الرقم بالتجربة — يعني اعتبرها معلومة عن الرقم مش سر.',
            style: context.texts.bodySmall,
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('اربط'),
        ),
      ],
    );
  }
}
