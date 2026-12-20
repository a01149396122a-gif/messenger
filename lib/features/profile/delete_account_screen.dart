import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/draft_store.dart';
import '../../data/local_message_store.dart';
import '../../data/media_cache.dart';
import '../../data/outbox.dart';
import '../../theme/design_tokens.dart';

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
        padding: const EdgeInsets.all(Tokens.s20),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(Tokens.s16),
            decoration: BoxDecoration(
              color: Tokens.surface2,
              borderRadius: BorderRadius.circular(Tokens.rCard),
              border: Border.all(color: Tokens.accentCrimson.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.warning_amber_rounded,
                        color: Tokens.accentCrimson, size: 20),
                    const SizedBox(width: Tokens.s8),
                    Text('ده مش بيترجع', style: Tokens.bodyStrong),
                  ],
                ),
                const SizedBox(height: Tokens.s12),
                const Text(
                  'لما تحذف حسابك:',
                  style: Tokens.bodyStrong,
                ),
                const SizedBox(height: Tokens.s8),
                const Text(
                  '• مش هتقدر تدخل تاني بنفس الإيميل أو اسم المستخدم.\n'
                  '• رسايلك ومحادثاتك هتتشال من حسابك، والمحادثات اللي انت طرفها هتتأثر.\n'
                  '• صورتك واسمك هيتشالوا من قوايم أصحابك.\n'
                  '• الملفات اللي رفعتها هتتشال من التخزين.\n'
                  '• الكاش والمسودات والرسايل المستنية على الجهاز ده هتتمسح.',
                  style: Tokens.caption,
                ),
                const SizedBox(height: Tokens.s8),
                const Text(
                  'لو انت عايز تاخد فترة راحة بس، سيب التطبيق من غير حذف — الحساب مش بيتقفل لوحده.',
                  style: Tokens.caption,
                ),
              ],
            ),
          ),
          const SizedBox(height: Tokens.s24),
          Text(
            'عشان تأكد، اكتب: ${DeleteAccountScreen.confirmWord}',
            style: Tokens.body,
          ),
          const SizedBox(height: Tokens.s8),
          TextField(
            controller: _confirm,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: DeleteAccountScreen.confirmWord),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: Tokens.s12),
            Text(
              _error!,
              style: Tokens.caption.copyWith(color: Tokens.accentCrimson),
            ),
          ],
          const SizedBox(height: Tokens.s20),
          ElevatedButton(
            onPressed: (_canDelete && !_busy) ? _delete : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: Tokens.accentCrimson,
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
