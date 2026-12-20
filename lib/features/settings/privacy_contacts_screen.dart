import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

class PrivacyContactsScreen extends StatefulWidget {
  const PrivacyContactsScreen({super.key, required this.repository});
  final ChatRepository repository;

  @override
  State<PrivacyContactsScreen> createState() => _PrivacyContactsScreenState();
}

class _PrivacyContactsScreenState extends State<PrivacyContactsScreen> {
  late Future<List<AppUser>> _contacts =
      widget.repository.loadPrivacyContacts();
  bool _saving = false;

  void _refresh() {
    setState(() => _contacts = widget.repository.loadPrivacyContacts());
  }

  Future<void> _mutate(Future<void> Function() operation) async {
    if (!mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await operation();
      if (mounted) _refresh();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('التغيير متحفظش. اتأكد من اسم المستخدم والاتصال.')),
        );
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
    if (name != null && name.isNotEmpty)
      await _mutate(() => widget.repository.addPrivacyContact(name));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SettingsAppBar('جهات الاتصال'),
        body: FutureBuilder<List<AppUser>>(
          future: _contacts,
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return Center(
                  child: OutlinedButton(
                      onPressed: _refresh, child: const Text('جرّب تاني')));
            final contacts = snapshot.data;
            if (contacts == null)
              return const Center(child: CircularProgressIndicator());
            return ListView(
              padding: EdgeInsets.all(context.tokens.spacing.lg),
              children: [
                Text('بس الناس اللي ضفتهم هنا هيتحسبوا ضمن اختيار «أصحابي».',
                    style: context.texts.bodyMedium),
                SizedBox(height: context.tokens.spacing.md),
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
      );
}
