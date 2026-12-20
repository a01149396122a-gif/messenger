import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../theme/app_theme.dart';
import 'blocked_users_screen.dart';
import 'delete_account_screen.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../../data/app_time.dart';
import '../../data/theme_mode_service.dart';
import '../../data/time_format_service.dart';
import '../../data/media_cache.dart';
import '../../data/push_service.dart';
import '../permissions/permissions_screen.dart';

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
  bool _busy = false;

  /// حجم كاش الميديا على القرص (للعرض في الإعدادات).
  int _cacheBytes = 0;

  String get _cacheLabel {
    if (_cacheBytes <= 0) return 'فاضي';
    if (_cacheBytes < 1024 * 1024) return '${(_cacheBytes / 1024).round()} ك.ب';
    return '${(_cacheBytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }

  Future<void> _loadCacheSize() async {
    final bytes = await MediaCache.instance.sizeBytes();
    if (mounted) setState(() => _cacheBytes = bytes);
  }

  /// مسح الكاش بإرادة المستخدم. الصور بتتنزّل تاني أول ما تفتح المحادثة.
  Future<void> _clearCache() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تمسح كاش الصور والفويس؟'),
        content: const Text(
          'الصور والرسايل الصوتية هتتنزّل تاني أول ما تفتحها. '
          'مفيش رسايل هتتشال.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('امسح'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await MediaCache.instance.clear();
    await _loadCacheSize();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اتمسح')));
    }
  }
  late bool _phoneLinked = widget.me.phoneHash != null;
  bool _contactsDiscovery = false;

  @override
  void initState() {
    super.initState();
    // الحالة بتتقرا من التخزين المحلي — الافتراضي مقفول
    unawaited(ContactsConsent.isEnabled().then((value) {
      if (mounted && value != _contactsDiscovery) {
        setState(() => _contactsDiscovery = value);
      }
    }));
    unawaited(_loadCacheSize());
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: _displayName);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعديل الاسم'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (result == null || result.isEmpty || result == _displayName) return;

    setState(() => _busy = true);
    try {
      await widget.repository.updateDisplayName(widget.me.id, result);
      if (!mounted) return;
      setState(() => _displayName = result);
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
          const SnackBar(content: Text('مش قادر أعمل كود دلوقتي، جرب تاني.')),
        );
        return;
      }
      await showDialog<void>(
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
              SizedBox(height: context.tokens.spacing.md),
              Text(
                'ابعت الكود ده لصاحبك. صالح 14 يوم ومرة واحدة.',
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
    final agreed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تفتح لقاء الأصحاب؟'),
        content: const Text(
          'هنقرا أرقام التليفونات على جهازك ونحوّل كل رقم لبصمة (كود مشفّر) على الموبايل، والبصمات بس هي اللي بتطلع.\n\n'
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
    final linked = widget.me.phoneHash != null;
    if (linked) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تشيل رقمك؟'),
          content: const Text('أصحابك مش هيشوفوك في "من الأصحاب" تاني.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('لا'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('شيله'),
            ),
          ],
        ),
      );
      if (sure != true) return;
      setState(() => _busy = true);
      try {
        await widget.repository.clearMyPhoneHash();
        if (!mounted) return;
        setState(() => _phoneLinked = false);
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

    final controller = TextEditingController();
    final entered = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اربط رقمك'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'رقم الموبايل',
                hintText: '01012345678',
              ),
            ),
            SizedBox(height: context.tokens.spacing.md),
            Text(
              'بنحوّل الرقم لبصمة (كود مشفّر) على الموبايل قبل ما يطلع، والبصمة بس هي اللي بتتبعت. '
              'البصمة مش الرقم، بس ممكن تتطابق مع الرقم بالتجربة — يعني اعتبرها معلومة عن الرقم مش سر.',
              style: context.texts.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('اربط'),
          ),
        ],
      ),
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
      setState(() => _phoneLinked = true);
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
    final proceed = await showDialog<bool>(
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
              SizedBox(height: context.tokens.spacing.md),
              CheckboxListTile(
                value: clearCache,
                onChanged: (value) =>
                    setDialogState(() => clearCache = value ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('امسح كاش الصور والفويس من الجهاز'),
                subtitle: Text(_cacheLabel, style: context.texts.bodySmall),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('خروج'),
            ),
          ],
        ),
      ),
    );
    if (proceed != true) return;

    // نشيل توكن الإشعارات قبل الخروج، وإلا الجهاز يفضل يستقبل إشعارات
    // الحساب اللي خرج منه.
    await PushService.instance.unregister(widget.repository);
    if (clearCache) {
      try {
        await MediaCache.instance.clear();
      } catch (_) {
        // المسح فشل: الخروج بيكمل، والكاش بيتشال من الإعدادات بعدين
      }
    }
    await widget.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// اختيار وضع الألوان: داكن (الافتراضي) / فاتح / حسب النظام.
  Future<void> _pickThemeMode(BuildContext context) async {
    final current = ThemeModeService.instance.mode.value;
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('المظهر'),
        children: <Widget>[
          for (final mode in <ThemeMode>[
            ThemeMode.dark,
            ThemeMode.light,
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

  /// اختيار نظام الوقت: 12 ساعة (الافتراضي) ولا 24 ساعة.
  Future<void> _pickClockFormat(BuildContext context) async {
    final current = TimeFormatService.instance.format.value;
    final picked = await showDialog<ClockFormat>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('تنسيق الوقت'),
        children: <Widget>[
          for (final value in <ClockFormat>[
            ClockFormat.system,
            ClockFormat.h12,
            ClockFormat.h24,
          ])
            RadioListTile<ClockFormat>(
              value: value,
              groupValue: current,
              title: Text(
                '${TimeFormatService.label(value)} — '
                '${TimeFormatService.example(value, systemUses24: AppTime.systemUses24)}',
              ),
              onChanged: (next) => Navigator.of(dialogContext).pop(next),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await TimeFormatService.instance.set(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('بروفايلك')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.tokens.spacing.lg,
            vertical: context.tokens.spacing.xl,
          ),
          children: [
            // أفاتار 104dp (نصف قطر 52) زي مواصفات شاشة البروفايل.
            Center(
              child: CircleAvatar(
                radius: 52,
                backgroundColor: context.colors.primaryContainer,
                child: Text(
                  _displayName.isEmpty ? '?' : _displayName.substring(0, 1),
                  style: context.texts.headlineSmall?.copyWith(
                    color: context.colors.onPrimaryContainer,
                  ),
                ),
              ),
            ),
            SizedBox(height: context.tokens.spacing.md),
            Center(
              child: Text(
                _displayName,
                style: context.texts.headlineSmall,
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                '@${widget.me.username}',
                textDirection: TextDirection.ltr,
                style: context.texts.bodySmall,
              ),
            ),
            const SizedBox(height: 28),
            // بطاقة مجمّعة: الشكل كله جاي من cardTheme (سطح + حد 0.75 + 16).
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: const Text('الاسم الظاهر'),
                    subtitle: Text(_displayName),
                    trailing: const Icon(Icons.edit_outlined, size: 20),
                    onTap: _busy ? null : _editName,
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ListTile(
                    leading: const Icon(Icons.alternate_email),
                    title: const Text('اسم المستخدم'),
                    subtitle: Text(widget.me.username, textDirection: TextDirection.ltr),
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ListTile(
                    leading: Icon(
                      _phoneLinked ? Icons.phone_android : Icons.phone_iphone_outlined,
                      color: _phoneLinked ? context.tokens.online : context.colors.primary,
                    ),
                    title: const Text('رقم الموبايل'),
                    subtitle: Text(
                      _phoneLinked
                          ? 'مربوط — بصمة بس، الرقم مش متخزن'
                          : 'اربطه عشان تلاقي أصحابك',
                    ),
                    trailing: Icon(
                      _phoneLinked ? Icons.link_off : Icons.add_link,
                      size: 20,
                    ),
                    onTap: _busy ? null : _linkPhone,
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  SwitchListTile(
                    secondary: Icon(Icons.people_outline, color: context.colors.primary),
                    title: const Text('لقاء الأصحاب من التليفونات'),
                    subtitle: Text(
                      _contactsDiscovery
                          ? 'مفتوحة — بصمات أرقام بس، والغرض لقاء الأصحاب'
                          : 'مقفولة — مش بيطلع أي حاجة من تليفوناتك',
                      style: context.texts.bodySmall,
                    ),
                    value: _contactsDiscovery,
                    activeColor: context.colors.primary,
                    onChanged: (value) async {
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
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ValueListenableBuilder<ThemeMode>(
                    valueListenable: ThemeModeService.instance.mode,
                    builder: (context, mode, _) => ListTile(
                      leading: const Icon(Icons.brightness_6_outlined),
                      title: const Text('المظهر'),
                      subtitle: Text(ThemeModeService.label(mode)),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _pickThemeMode(context),
                    ),
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ValueListenableBuilder<ClockFormat>(
                    valueListenable: TimeFormatService.instance.format,
                    builder: (context, clockFormat, _) => ListTile(
                      leading: const Icon(Icons.schedule_outlined),
                      title: const Text('تنسيق الوقت'),
                      subtitle: Text(
                        '${TimeFormatService.label(clockFormat)} — '
                        '${TimeFormatService.example(clockFormat, systemUses24: AppTime.systemUses24)}',
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _pickClockFormat(context),
                    ),
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ListTile(
                    leading: const Icon(Icons.sd_storage_outlined),
                    title: const Text('كاش الصور والفويس'),
                    subtitle: Text(_cacheLabel),
                    trailing: const Icon(Icons.delete_outline, size: 20),
                    onTap: _busy ? null : _clearCache,
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text('الأذونات'),
                    subtitle: Text(
                      'الإشعارات، الميكروفون، الصور',
                      style: context.texts.bodySmall,
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PermissionsScreen(),
                      ),
                    ),
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ListTile(
                    leading: const Icon(Icons.block_outlined),
                    title: const Text('المحظورون'),
                    subtitle: Text(
                      'تشوفهم وتفك الحظر',
                      style: context.texts.bodySmall,
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BlockedUsersScreen(
                          repository: widget.repository,
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 1, indent: 56, endIndent: 16, color: context.tokens.border),
                  ListTile(
                    leading: Icon(Icons.card_giftcard_outlined, color: context.colors.primary),
                    title: const Text('اعمل كود دعوة'),
                    subtitle: const Text('كود يدخل بيه صاحبك'),
                    trailing: const Icon(Icons.chevron_right, size: 20),
                    onTap: _busy ? null : _createInvite,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DeleteAccountScreen(auth: widget.auth),
                ),
              ),
              child: Text(
                'حذف الحساب',
                style: context.texts.bodySmall?.copyWith(color: context.colors.error),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _signOut,
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل خروج'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: context.colors.error,
                side: BorderSide(color: context.colors.error),
                textStyle: context.texts.labelLarge,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'الرسايل بتتزامن لوحدها.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
