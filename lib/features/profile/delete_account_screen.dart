import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/draft_store.dart';
import '../../data/local_message_store.dart';
import '../../data/media_cache.dart';
import '../../data/outbox.dart';
import '../../theme/app_theme.dart';

/// حذف الحساب — مقصود إنه صعب.
///
/// تلات خطوات: شاشة بتقول بالظبط إيه اللي بيختفي، بعدين كتابة كلمة
/// تأكيد، بعدين النداء. الخطوتين الأولانيين مش زينة: حذف الحساب مش
/// بيتصلح بالتراجع.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key, required this.auth});

  final AuthService auth;

  /// الكلمة اللي لازم تتكتب — عربية ومحددة عشان مش حد يكتبها بالغلط.
  static const String confirmWord = 'احذف حسابي';

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final TextEditingController _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  bool get _canDelete => _confirm.text.trim() == DeleteAccountScreen.confirmWord;

  Future<void> _delete() async {
    if (!_canDelete || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.deleteAccount();
      // النداء نجح: بنمسح كل حاجة على الجهاز وبنسجّل خروج.
      try {
        await LocalMessageStore.clearAllUsers();
        await DraftStore.clearAllUsers();
        await MediaCache.instance.clear();
        await Outbox.instance.clearAll();
      } catch (_) {
        // الحساب اتحذف خلاص؛ فشل المسح المحلي مش سبب نقول للمستخدم
        // إن الحذف فشل.
      }
      await widget.auth.signOut();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        // الحساب زي ما هو — بنقول إيه اللي فشل بدل ما نسيب المستخدم شاكك
        _error = 'الحذف متمّش: ${AuthService.arabicError(e)}\nالحساب زي ما هو، ومفيش حاجة اتشالت.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حذف الحساب')),
      body: ListView(
        padding: EdgeInsets.all(context.tokens.spacing.xl),
        children: <Widget>[
          Container(
            padding: EdgeInsets.all(context.tokens.spacing.lg),
            decoration: BoxDecoration(
              color: context.tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(context.tokens.radii.lg),
              border: Border.all(color: context.colors.error.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.warning_amber_rounded,
                        color: context.colors.error, size: 20),
                    SizedBox(width: context.tokens.spacing.sm),
                    Text('ده مش بيترجع', style: context.texts.titleMedium),
                  ],
                ),
                SizedBox(height: context.tokens.spacing.md),
                Text(
                  'لما تحذف حسابك:',
                  style: context.texts.titleMedium,
                ),
                SizedBox(height: context.tokens.spacing.sm),
                for (final consequence in const <String>[
                  'مش هتقدر تدخل تاني بنفس الإيميل أو اسم المستخدم.',
                  'الرسايل اللي بعتها هتفضل عند اللي استلموها، وهتظهر باسم «حساب محذوف».',
                  'صورتك واسمك هيتشالوا من قوائم أصحابك.',
                  'الملفات اللي رفعتها في المحادثات ممكن تفضل متاحة للمشاركين فيها.',
                  'الكاش والمسودات والرسايل المستنية على الجهاز هتتمسح.',
                  'لو حبيت ترجع بعد فترة، لازم تعمل حساب جديد من الأول.',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Icon(Icons.circle, size: 5, color: context.tokens.textSecondary),
                        ),
                        const SizedBox(width: 7),
                        Expanded(child: Text(consequence, style: context.texts.bodySmall)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: context.tokens.spacing.xxl),
          Text(
            'عشان تأكد، اكتب: ${DeleteAccountScreen.confirmWord}',
            style: context.texts.bodyLarge,
          ),
          SizedBox(height: context.tokens.spacing.sm),
          TextField(
            controller: _confirm,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'كلمة التأكيد',
              hintText: DeleteAccountScreen.confirmWord,
            ),
          ),
          if (_error != null) ...<Widget>[
            SizedBox(height: context.tokens.spacing.md),
            Text(
              _error!,
              style: context.texts.bodySmall?.copyWith(color: context.colors.error),
            ),
          ],
          // الزرار رمادي وهو مقفول، فبنقول للمستخدم إيه اللي ناقص بالظبط
          // بدل ما يفتكره بايظ.
          if (!_canDelete) ...[
            SizedBox(height: context.tokens.spacing.sm),
            Text(
              'الزرار بيتفعّل لما تكتب الكلمة اللي فوق بالظبط.',
              style: context.texts.bodySmall?.copyWith(
                color: context.tokens.textSecondary,
              ),
            ),
          ],
          SizedBox(height: context.tokens.spacing.xl),
          FilledButton(
            onPressed: (_canDelete && !_busy) ? _delete : null,
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.error,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('احذف الحساب نهائيًا'),
          ),
        ],
      ),
    );
  }
}
