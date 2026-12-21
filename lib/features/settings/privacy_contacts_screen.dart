import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_empty_state.dart';
import 'settings_widgets.dart';

class PrivacyContactsScreen extends StatefulWidget {
  const PrivacyContactsScreen({super.key, required this.repository});
  final ChatRepository repository;

  @override
  State<PrivacyContactsScreen> createState() => _PrivacyContactsScreenState();
}

class _PrivacyContactsScreenState extends State<PrivacyContactsScreen> {
  late Future<List<AppUser>> _contacts = _fetch();
  bool _saving = false;

  static const _timeout = Duration(seconds: 12); // design-lint: ok
  static final _usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');

  /// من غير مهلة، السبينر بيفضل يلف للأبد لو السيرفر ساكت.
  Future<List<AppUser>> _fetch() =>
      widget.repository.loadPrivacyContacts().timeout(_timeout);

  void _refresh() {
    setState(() => _contacts = _fetch());
  }

  Future<void> _mutate(Future<void> Function() operation) async {
    if (!mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await operation();
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) {
        // سببين مختلفين مايتخلطوش في رسالة واحدة.
        final message = error is TimeoutException
            ? 'السيرفر ماردش. جرّب تاني.'
            : error is PostgrestException && error.message.trim().isNotEmpty
                ? error.message
                : 'التغيير متحفظش. اتأكد من الاتصال وجرّب تاني.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _add() async {
    var entered = '';
    final name = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
              title: const Text('ضيف جهة اتصال'),
              content: TextField(
                autofocus: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'اسم المستخدم'),
                onChanged: (value) => entered = value,
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(
                        dialog, entered.trim().replaceFirst(RegExp(r'^@'), '')),
                    child: const Text('إضافة')),
              ],
            ));
    if (name == null || name.isEmpty) return;
    if (!_usernamePattern.hasMatch(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'اسم المستخدم لازم يكون من 3 لـ 20 حرف إنجليزي صغير أو أرقام أو _.')),
      );
      return;
    }
    await _mutate(() => widget.repository.addPrivacyContact(name));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SettingsAppBar('جهات الاتصال'),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: FutureBuilder<List<AppUser>>(
              future: _contacts,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return AppEmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'القائمة محمّلتش',
                    description: 'اتأكد من الاتصال وجرّب تاني.',
                    actionLabel: 'جرّب تاني',
                    onAction: _refresh,
                  );
                final contacts = snapshot.data;
                if (contacts == null)
                  return const Center(child: CircularProgressIndicator());
                return ListView(
                  padding: EdgeInsets.all(context.spacing.lg),
                  children: [
                    Text(
                        'بس الناس اللي ضفتهم هنا هيتحسبوا ضمن اختيار «أصحابي».',
                        style: context.texts.bodyMedium),
                    SizedBox(height: context.spacing.md),
                    OutlinedButton.icon(
                        onPressed: _saving ? null : _add,
                        icon: const Icon(Icons.person_add_alt_outlined),
                        label: const Text('ضيف باسم المستخدم')),
                    if (contacts.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('لسه مفيش حد في القائمة.')),
                    for (final contact in contacts)
                      ListTile(
                          title: Text(contact.displayName),
                          subtitle: Text('@${contact.username}',
                              textDirection: TextDirection.ltr),
                          trailing: IconButton(
                              tooltip: 'شيل ${contact.displayName} من القائمة',
                              icon: const Icon(Icons.person_remove_outlined),
                              onPressed: _saving
                                  ? null
                                  : () => _mutate(() => widget.repository
                                      .removePrivacyContact(contact.id)))),
                  ],
                );
              },
            ),
          ),
        ),
      );
}
