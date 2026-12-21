import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/draft_store.dart';
import '../../data/local_message_store.dart';
import '../../data/media_cache.dart';
import '../../data/outbox.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design/app_card.dart';
import '../settings/settings_widgets.dart';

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
      // الحساب اتحذف خلاص. لو الخروج المحلي فشل (نادر) مش معنى كده إن
      // الحذف فشل — من غير الفصل ده المستخدم كان بياخد «الحذف متمّش…
      // الحساب زي ما هو» وهو فعلاً محذوف، ويعيد المحاولة على حساب مش موجود.
      try {
        await widget.auth.signOut();
      } catch (_) {
        // الجلسة المحلية بتتشال قبل أي نداء شبكة في Supabase، فالفشل هنا
        // مش بيوقف الحذف.
      }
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
      appBar: const SettingsAppBar('حذف الحساب'),
      body: DesktopSettingsBody(child: SettingsScrollFade(child: ListView(
        padding: EdgeInsets.all(context.spacing.xl),
        children: <Widget>[
          // تحذير واحد في كارت التطبيق: نفس استدارة/حد/ظل أي كارت تاني،
          // بحد خطر بدل الحد العادي عشان يبان إنه إجراء مش رجوع.
          AppCard(
            accent: context.colors.danger.withValues(alpha: Opacities.a40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.warning_amber_rounded,
                        color: context.colors.danger, size: 20),
                    SizedBox(width: context.spacing.sm),
                    Text('ده مش بيترجع', style: context.texts.titleMedium),
                  ],
                ),
                SizedBox(height: context.spacing.md),
                Text(
                  'لما تحذف حسابك:',
                  style: context.texts.titleMedium,
                ),
                SizedBox(height: context.spacing.sm),
                Text(
                  '• مش هتقدر تدخل تاني بنفس الإيميل أو اسم المستخدم.\n'
                  '• رسايلك ومحادثاتك هتتشال من حسابك، والمحادثات اللي انت طرفها هتتأثر.\n'
                  '• صورتك واسمك هيتشالوا من قوائم أصحابك.\n'
                  '• الملفات اللي رفعتها هتتشال من التخزين.\n'
                  '• الكاش والمسودات والرسايل المستنية على الجهاز ده هتتمسح.',
                  style: context.texts.bodySmall,
                ),
                SizedBox(height: context.spacing.sm),
                Text(
                  'لو انت عايز تاخد فترة راحة بس، سيب التطبيق من غير حذف — الحساب مش بيتقفل لوحده.',
                  style: context.texts.bodySmall,
                ),
              ],
            ),
          ),
          SizedBox(height: context.spacing.xxl),
          Text(
            'عشان تأكد، اكتب: ${DeleteAccountScreen.confirmWord}',
            style: context.texts.bodyLarge,
          ),
          SizedBox(height: context.spacing.sm),
          TextField(
            controller: _confirm,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'كلمة التأكيد',
              // فوق تكبير 1.6 الكلمة الإرشادية بتتقص جوّه الحقل، فبنشيلها.
              hintText:
                  settingsHintText(context, DeleteAccountScreen.confirmWord),
            ),
          ),
          if (_error != null) ...<Widget>[
            SizedBox(height: context.spacing.md),
            Text(
              _error!,
              style: context.texts.bodySmall?.copyWith(color: context.colors.danger),
            ),
          ],
          // الزرار رمادي وهو مقفول، فبنقول للمستخدم إيه اللي ناقص بالظبط
          // بدل ما يفتكره بايظ.
          if (!_canDelete) ...[
            SizedBox(height: context.spacing.sm),
            Text(
              'الزرار بيتفعّل لما تكتب الكلمة اللي فوق بالظبط.',
              style: context.texts.bodySmall?.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ],
          SizedBox(height: context.spacing.xl),
          // الزرار بينبض 0.97→1 لما يتفعّل (صف ٣٧).
          TweenAnimationBuilder<double>(
            key: ValueKey<bool>(_canDelete),
            tween: Tween<double>(begin: _canDelete ? 0.97 : 1, end: 1),
            duration: context.motion.fast,
            curve: context.motion.emphasizedCurve,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: FilledButton(
            onPressed: (_canDelete && !_busy) ? _delete : null,
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.danger,
              foregroundColor: context.colors.onDanger,
              minimumSize: const Size.fromHeight(48),
            ),
            child: _busy
                ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.colors.onDanger,
                    ),
                  )
                : const Text('احذف الحساب نهائيًا'),
          ),
          ),
        ],
      ))),
    );
  }
}
