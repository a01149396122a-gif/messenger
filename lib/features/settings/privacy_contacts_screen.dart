import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;

import '../../data/chat_repository.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../domain/models/app_user.dart';
import '../../theme/app_theme.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/chat_list_skeleton.dart';
import '../common/user_avatar.dart';
import 'settings_widgets.dart';
import '../../theme/tokens.dart';

/// رسالة فشل إضافة/حذف جهة اتصال خصوصية — حسب السبب الحقيقي.
///
/// قبل كده كل خطأ غير `TimeoutException` كان بيطلع «اتأكد من الاتصال»،
/// فإدخال اسم مش موجود كان بيبعت المستخدم يدوّر على مشكلة شبكة مش
/// موجودة.
String contactMutationMessage(Object error) {
  if (error is TimeoutException) return 'السيرفر ماردش. جرّب تاني.';
  if (error is PostgrestException) {
    final code = error.code ?? '';
    final text = error.message.toLowerCase();
    // مفيش صف رجع: PostgREST بترمي PGRST116 (متوقع صف واحد)، أو RPC
    // بترمي 404.
    if (code == 'PGRST116' ||
        code == '404' ||
        text.contains('no rows') ||
        text.contains('not found')) {
      return 'مفيش مستخدم بالاسم ده.';
    }
    if (code == '403' || code == '42501' || text.contains('permission')) {
      return 'مش مسموح بالحساب ده.';
    }
    if (code.startsWith('23')) return 'الحساب ده مضاف بالفعل.';
  }
  return 'التغيير متحفظش. اتأكد من الاتصال وجرّب تاني.';
}

class PrivacyContactsScreen extends StatefulWidget {
  const PrivacyContactsScreen({super.key, required this.repository});
  final ChatRepository repository;

  @override
  State<PrivacyContactsScreen> createState() => _PrivacyContactsScreenState();
}

class _PrivacyContactsScreenState extends State<PrivacyContactsScreen> {
  late Future<List<AppUser>> _contacts = _fetch();
  bool _saving = false;

  static const _timeout = Duration(seconds: 12); // design-lint: ok (مؤقت أو مهلة، مش حركة)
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
        // نص السيرفر الخام مش بيتعرض: Postgres بيرجّع إنجليزي داخلي
        // («duplicate key value violates…») في واجهة عربية، والباقي في
        // الشاشة دي (زي _ContactsError) بيتحوّل لعربي. النص بيروح للوج
        // في وضع التطوير بس عشان نلاقي الحالات الجديدة.
        final raw =
            error is PostgrestException ? error.message.trim() : '';
        if (kDebugMode && raw.isNotEmpty) {
          debugPrint('[contacts] رسالة سيرفر: $raw');
        }
        // الأسباب مختلفة ومايتخلطوش: «مفيش مستخدم بالاسم ده» مش مشكلة
        // نت، وكان بيقول للمستخدم يتأكد من الاتصال وهو متصل.
        final message = contactMutationMessage(error);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _add() async {
    var entered = '';
    final name = await showAppDialog<String>(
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
                AppFilledButton(
                    onPressed: () => Navigator.pop(
                        dialog, entered.trim().replaceFirst(RegExp(r'^@'), '')),
                    child: const Text('إضافة')),
              ],
            ));
    // الحوار بينتظر، والشاشة ممكن تكون اتقفلت قبل ما نرجع نستخدم context.
    if (!mounted) return;
    if (name == null || name.isEmpty) return;
    if (!_usernamePattern.hasMatch(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'اسم المستخدم لازم يكون من ٣ لـ ٢٠ حرف إنجليزي صغير أو أرقام أو _.')),
      );
      return;
    }
    await _mutate(() => widget.repository.addPrivacyContact(name));
  }

  @override
  /// شيل جهة اتصال — بتأكيد زي حذف المجموعة.
  ///
  /// كان بيتمسح بضغطة واحدة من غير سؤال، وبعكسه حذف المجموعة اللي بيسأل.
  /// الاتنين بقوا بنفس السياسة.
  Future<void> _confirmRemove(AppUser contact) async {
    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تشيل جهة الاتصال؟'),
        content: Text(
          '${contact.displayName} هتشال من قايمة جهات الاتصال. '
          'مش هيتمسح حساب ولا محادثة، وتقدر تضيفه تاني في أي وقت.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'شيلها',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await _mutate(() => widget.repository.removePrivacyContact(contact.id));
  }

  Widget build(BuildContext context) => Scaffold(
        appBar: const SettingsAppBar('جهات الاتصال'),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(child: FutureBuilder<List<AppUser>>(
          future: _contacts,
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return _ContactsError(
                error: snapshot.error,
                onRetry: _refresh,
              );
            final contacts = snapshot.data;
            if (contacts == null)
              return const _ContactsLoading();
            return ListView.builder(
              padding: EdgeInsets.all(context.spacing.lg),
              itemCount: 2 + (contacts.isEmpty ? 1 : contacts.length),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Text(
                      'بس الناس اللي ضفتهم هنا هيتحسبوا ضمن اختيار «أصحابي».',
                      style: context.texts.bodyMedium);
                }
                if (index == 1) {
                  return Padding(
                    padding: EdgeInsets.only(top: context.spacing.md),
                    child: OutlinedButton.icon(
                        onPressed: _saving ? null : _add,
                        icon: const Icon(Icons.person_add_alt_outlined),
                        label: const Text('ضيف باسم المستخدم')),
                  );
                }
                if (contacts.isEmpty) {
                  return const Padding(
                      padding: EdgeInsets.all(Space.u16),
                      child: Text('لسه مفيش حد في القائمة.'));
                }
                final contact = contacts[index - 2];
                return ListTile(
                    // صورة الشخص زي باقي القوايم؛ الاسم جنبها فالصورة
                    // ديكور مش محتاجة تتقرا.
                    leading: ExcludeSemantics(
                      child: UserAvatar(
                        uid: contact.id,
                        name: contact.displayName,
                        path: contact.avatarUrl,
                        radius: Sizes.avatarSm / 2,
                      ),
                    ),
                    title: Text(contact.displayName),
                    subtitle: Text('@${contact.username}',
                        textDirection: TextDirection.ltr),
                    trailing: IconButton(
                        tooltip: 'شيل ${contact.displayName} من القائمة',
                        icon: const Icon(Icons.person_remove_outlined),
                        onPressed:
                            _saving ? null : () => _confirmRemove(contact)));
              },
            );
          },
          ),
          ),
        ),
      );
}

/// حالة الخطأ: كل سبب ورسالته.
///
/// قبل كده كان فيه نص واحد لكل الحالات («اتأكد من الاتصال») حتى لو السبب
/// إن مفيش صلاحية أو إن السيرفر مردش — والمستخدم مش عارف يعمل إيه.
class _ContactsError extends StatelessWidget {
  const _ContactsError({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final copy = _copyFor(error);
    return AppEmptyState(
      icon: copy.$1,
      title: copy.$2,
      description: copy.$3,
      actionLabel: 'جرّب تاني',
      onAction: onRetry,
      isError: true,
    );
  }

  /// (أيقونة، عنوان، شرح) حسب السبب الحقيقي.
  static (IconData, String, String) _copyFor(Object? error) {
    if (error is TimeoutException) {
      return (
        Icons.hourglass_empty_rounded,
        'السيرفر ماردش',
        'خد وقت أطول من المعتاد. جرّب تاني بعد شوية.',
      );
    }
    if (error is PostgrestException) {
      if (error.code == '42501' || error.message.contains('permission')) {
        return (
          Icons.lock_outline,
          'مش مسموح لك',
          'الحساب ده مش قادر يشوف قائمة جهات الاتصال.',
        );
      }
      return (
        Icons.error_outline_rounded,
        'حصلت مشكلة في السيرفر',
        'الطلب اترفض. جرّب تاني، ولو كرر اتكلم مع الدعم.',
      );
    }
    return (
      Icons.cloud_off_rounded,
      'مفيش اتصال',
      'اتأكد من النت وجرّب تاني.',
    );
  }
}

/// حالة التحميل: هيكل بدل سبينر فاضي بيلف ثواني.
class _ContactsLoading extends StatelessWidget {
  const _ContactsLoading();

  @override
  Widget build(BuildContext context) {
    // هيكل تحميل بنفس شكل الصفوف بدل سبينر بيلف: الشاشة بتبان بتترتب
    // ومفيش قفزة في المقاسات لما البيانات توصل.
    return ChatListSkeleton(rows: 5);
  }
}
