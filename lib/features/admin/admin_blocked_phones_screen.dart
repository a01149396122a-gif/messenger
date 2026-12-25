import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// الأرقام الممنوعة من إنشاء حساب — للمالك بس (patch_149).
///
/// الإضافة والفك بيمشوا على دوال السيرفر (`admin_block_phone` /
/// `admin_unblock_phone`)، والسيرفر بيرفض أي حد مش مالك. التريجر على
/// `auth.users` هو اللي بيمنع التسجيل فعلًا؛ الشاشة دي بس إدارة القايمة.
class AdminBlockedPhonesScreen extends StatefulWidget {
  const AdminBlockedPhonesScreen({super.key, required this.admin});

  final AdminRepository admin;

  @override
  State<AdminBlockedPhonesScreen> createState() =>
      _AdminBlockedPhonesScreenState();
}

class _AdminBlockedPhonesScreenState extends State<AdminBlockedPhonesScreen> {
  List<BlockedPhone>? _items;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final List<BlockedPhone> items = await widget.admin.blockedPhones();
      if (!mounted) return;
      setState(() => _items = items);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'القايمة للمالك بس — أو مقدرتش أقراها');
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add() async {
    final TextEditingController phone = TextEditingController();
    final TextEditingController reason = TextEditingController();
    final bool? ok = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('امنع رقم من التسجيل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: settingsFieldDecoration(
                dialogContext,
                hintText: '+20…',
              ),
            ),
            const SizedBox(height: Space.u8),
            TextField(
              controller: reason,
              maxLength: 200,
              buildCounter: (BuildContext context,
                      {required int currentLength,
                      required bool isFocused,
                      required int? maxLength}) =>
                  null,
              decoration: settingsFieldDecoration(
                dialogContext,
                hintText: 'السبب (اختياري)',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('امنع'),
          ),
        ],
      ),
    );
    final String value = phone.text.trim();
    final String why = reason.text.trim();
    phone.dispose();
    reason.dispose();
    if (ok != true || !mounted) return;
    if (value.isEmpty) {
      _toast('اكتب الرقم الأول');
      return;
    }

    setState(() => _busy = true);
    try {
      await widget.admin.blockPhone(value, reason: why);
      if (!mounted) return;
      _toast('الرقم اتمنع من التسجيل');
      await _load();
    } catch (_) {
      if (!mounted) return;
      _toast('المنع ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(BlockedPhone entry) async {
    setState(() => _busy = true);
    try {
      await widget.admin.unblockPhone(entry.phone);
      if (!mounted) return;
      _toast('الرقم اتفك');
      await _load();
    } catch (_) {
      if (!mounted) return;
      _toast('الفك ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<BlockedPhone>? items = _items;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(
        'أرقام ممنوعة',
        actions: <Widget>[
          IconButton(
            tooltip: 'امنع رقم',
            onPressed: _busy ? null : () => unawaited(_add()),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: DesktopSettingsBody(
        child: items == null
            ? (_error == null
                ? const Center(child: CircularProgressIndicator())
                : AppEmptyState(
                    icon: Icons.lock_outline_rounded,
                    title: 'مش قادر أقرا القايمة',
                    description: _error!,
                    isError: true,
                    actionLabel: 'حاول تاني',
                    onAction: () => unawaited(_load()),
                  ))
            : items.isEmpty
                ? const AppEmptyState(
                    icon: Icons.phone_disabled_rounded,
                    title: 'مفيش أرقام ممنوعة',
                    description: 'أي رقم يقدر يعمل حساب دلوقتي.',
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => Divider(
                      height: Sizes.hairlineDivider,
                      thickness: Sizes.hairlineDivider,
                      color: context.colors.border,
                    ),
                    itemBuilder: (BuildContext context, int index) {
                      final BlockedPhone entry = items[index];
                      return ListTile(
                        title: Text(
                          entry.phone,
                          textDirection: TextDirection.ltr,
                          style: context.texts.titleSmall,
                        ),
                        subtitle: Text(
                          entry.reason ?? 'من غير سبب',
                          style: context.texts.bodySmall?.copyWith(
                            color: context.colors.textSecondary,
                          ),
                        ),
                        trailing: TextButton(
                          onPressed:
                              _busy ? null : () => unawaited(_remove(entry)),
                          child: const Text('فك'),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
