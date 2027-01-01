import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/chat_repository.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../config/oauth.dart';
import '../../data/web_link_parse.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import 'chat_screen.dart';

/// رابط دعوة المجموعة (patch_142).
///
/// حاجتين في ملف واحد:
///   1. [showGroupInviteSheet] — شيت «رابط الدعوة» من قائمة ⋮ بتاعة
///      معلومات المجموعة: بيعرض الرابط، بينسخه، وبيلغيه.
///   2. [joinGroupByInvite] — الانضمام من لينك `messenger://join/<code>`
///      أو `https://<الدومين>/#/join/<code>`.
///
/// الميزة كلها بتختفي لو الترحيل ما اتطبّقش: النداء الأول
/// (`chat_invite_peek`) بيرجع `available = false`، والبند في القائمة
/// مابيتعرضش خالص.

/// نص خطأ الانضمام من السيرفر بالعربي. الرسايل اللي السيرفر بيرميها
/// معروفة (من `patch_142`)، وأي رسالة جديدة بتفضل زي ما هي في وضع
/// التطوير وبتظهر عامة للمستخدم.
String inviteErrorText(Object error) {
  if (error is PostgrestException) {
    final raw = error.message.trim().toLowerCase();
    if (raw.contains('invite not found')) {
      return 'الرابط مش شغّال — يمكن اتلغى. اطلب رابط جديد من مشرف المجموعة.';
    }
    if (raw.contains('chat is full')) {
      return 'المجموعة وصلت الحد الأقصى للأعضاء.';
    }
    if (raw.contains('too many attempts')) {
      return 'جرّبت كتير — استنى شوية وجرّب تاني.';
    }
    if (raw.contains('invite_required')) {
      return 'لازم تكون داخل بدعوة عشان تنضم.';
    }
    if (raw.contains('not signed in')) {
      return 'لازم تسجّل دخول تاني.';
    }
  }
  return 'مش قادر أكمّل العملية دي دلوقتي. جرّب تاني بعد شوية.';
}

/// شيت «رابط الدعوة» — مشرف/مالك بس.
///
/// [initialCode] الكود الحيّ اللي القايمة قرأته قبل الفتح (null = مفيش
/// رابط شغّال، فالشيت بيبدأ بزرار «إنشاء رابط»).
Future<void> showGroupInviteSheet(
  BuildContext context, {
  required ChatRepository repository,
  required String chatId,
  String? initialCode,
}) {
  return showAppSheet<void>(
    context: context,
    builder: (_) => _GroupInviteSheet(
      repository: repository,
      chatId: chatId,
      initialCode: initialCode,
    ),
  );
}

class _GroupInviteSheet extends StatefulWidget {
  const _GroupInviteSheet({
    required this.repository,
    required this.chatId,
    this.initialCode,
  });

  final ChatRepository repository;
  final String chatId;
  final String? initialCode;

  @override
  State<_GroupInviteSheet> createState() => _GroupInviteSheetState();
}

class _GroupInviteSheetState extends State<_GroupInviteSheet> {
  String? _code;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _code = widget.initialCode;
  }

  // نفس قاعدة رابط المحادثة: على الويب من مسار التطبيق الشغال، مش من
  // الثابت `kWebAppUrl` (اللي بيوصل لنسخة تانية).
  String get _link => inviteLinkFor(
        kIsWeb ? webAppBaseUrlFrom(Uri.base) : kWebAppUrl,
        _code ?? '',
        web: kIsWeb,
      );

  Future<void> _create() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final code = await widget.repository.createChatInvite(widget.chatId);
      if (!mounted) return;
      setState(() {
        _code = code.isEmpty ? null : code;
        _error = _code == null ? 'مش قادر أعمل الرابط دلوقتي' : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = inviteErrorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    final code = _code;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: _link));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('اتنسخ رابط الدعوة')));
  }

  Future<void> _revoke() async {
    if (_busy) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تلغي الرابط؟'),
        content: const Text('الرابط ده مش هينضم بيه حد تاني. تقدر تعمل رابط '
            'جديد في أي وقت.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('سيبها'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('الغيه'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.revokeChatInvite(widget.chatId);
      if (!mounted) return;
      setState(() => _code = null);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = inviteErrorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(context.spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'رابط الدعوة',
              style: context.typography.pageTitle,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: context.spacing.sm),
            Text(
              code == null
                  ? 'اعمل رابط وابعته لأي حد تحبه ينضم للمجموعة.'
                  : 'أي حد عنده الرابط ده يقدر ينضم للمجموعة.',
              style: context.typography.body
                  .copyWith(color: context.colors.textSecondary),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: context.spacing.lg),
            if (code != null) ...<Widget>[
              Container(
                key: const ValueKey<String>('group_invite_link'),
                padding: EdgeInsets.all(context.spacing.md),
                decoration: BoxDecoration(
                  color: context.colors.card,
                  borderRadius: BorderRadius.circular(Radii.r12),
                ),
                child: SelectableText(
                  _link,
                  textAlign: TextAlign.center,
                  style: context.typography.body,
                ),
              ),
              SizedBox(height: context.spacing.md),
            ],
            if (_error != null) ...<Widget>[
              Text(
                _error!,
                style: context.typography.caption
                    .copyWith(color: context.colors.danger),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: context.spacing.sm),
            ],
            if (code == null)
              AppFilledButton(
                key: const ValueKey<String>('group_invite_create'),
                onPressed: _busy ? null : _create,
                child: const Text('إنشاء رابط'),
              )
            else ...<Widget>[
              AppFilledButton(
                key: const ValueKey<String>('group_invite_copy'),
                onPressed: _busy ? null : _copy,
                child: const Text('نسخ الرابط'),
              ),
              SizedBox(height: context.spacing.sm),
              TextButton(
                key: const ValueKey<String>('group_invite_revoke'),
                onPressed: _busy ? null : _revoke,
                child: Text(
                  'إلغاء الرابط',
                  style: TextStyle(color: context.colors.danger),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// الانضمام لمجموعة من كود دعوة، وبعد النجاح بيفتح المحادثة.
///
/// بيرجّع true لو انضم (أو كان عضو أصلًا)، وfalse لو المستخدم رفض أو
/// حصل خطأ (الخطأ بيظهر في توست).
Future<bool> joinGroupByInvite(
  BuildContext context, {
  required ChatRepository repository,
  required AppUser me,
  required String code,
}) async {
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('انضمام لمجموعة'),
      content: const Text('هتنضم للمجموعة من الرابط ده؟'),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('لأ'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('انضم'),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return false;

  String chatId;
  try {
    chatId = await repository.joinChatByInvite(code);
  } catch (error) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(inviteErrorText(error))));
    return false;
  }
  if (chatId.isEmpty || !context.mounted) return false;

  ChatSummary? chat;
  try {
    chat = await repository.loadChat(chatId);
  } catch (_) {
    chat = null;
  }
  if (!context.mounted) return true;
  if (chat == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('اتضميت — المجموعة هتظهر '
          'في القايمة')));
    return true;
  }

  await Navigator.of(context).push(
    appChatPageRoute<void>(
      (_) => ChatScreen(repository: repository, me: me, chat: chat!),
    ),
  );
  return true;
}
