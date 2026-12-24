import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/design/design.dart';
import '../common/user_avatar.dart';
import '../settings/settings_widgets.dart';

/// مدة الاختفاء بالعربي — نفس ألفاظ واتساب.
///
/// دالة عامة عشان شريط المحادثة نفسه يعرض نفس النص (مصدر واحد للألفاظ).
String disappearingLabel(int seconds) => switch (seconds) {
      86400 => '٢٤ ساعة',
      604800 => '٧ أيام',
      7776000 => '٩٠ يوم',
      _ => 'مقفولة',
    };

/// «معلومات المحادثة»: صورة المحادثة واسمها، ومدة اختفاء الرسائل.
///
/// واتساب بيحط مدة «الرسائل المختفية» هنا (معلومات المحادثة) مش في قائمة
/// ⋮ بس، وبيعرض المدة الحالية في نفس الصف. الشاشة دي هي المكان الرسمي
/// للضبط؛ قائمة ⋮ بتفضل مدخل تاني لنفس الوظيفة.
///
/// **حد معروف ومقصود:** الرسالة صف واحد مشترك في القاعدة، فلو أي عضو
/// حفظها («احتفظ بالرسالة») بتفضل موجودة **للجميع** — مفيش نسخة لكل
/// مستخدم تختفي لوحدها. القرار ده متعمّد (راجع
/// `supabase/patch_134_kept_messages_survive_expiry.sql`).
class ChatInfoScreen extends StatefulWidget {
  const ChatInfoScreen({
    super.key,
    required this.repository,
    required this.chat,
    required this.me,
  });

  final ChatRepository repository;
  final ChatSummary chat;
  final AppUser me;

  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> {
  /// المدة الحالية بالثواني (٠ = مقفولة). بتبدأ من المحادثة وبتتغيّر
  /// محليًا بعد ما الحفظ ينجح.
  late int _seconds = widget.chat.disappearingSeconds;
  bool _busy = false;

  Future<void> _pickDisappearing() async {
    if (_busy) return;
    final int? picked = await showAppSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16, Space.u8, Space.u16, Space.u8),
                child: Text('الرسائل المختفية',
                    style: context.typography.pageTitle),
              ),
              for (final MapEntry<int, String> e in <int, String>{
                0: 'مقفولة',
                86400: '٢٤ ساعة',
                604800: '٧ أيام',
                7776000: '٩٠ يوم',
              }.entries)
                ListTile(
                  key: Key('disappearing_${e.key}'),
                  leading: Icon(
                    e.key == _seconds
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: e.key == _seconds
                        ? context.colors.primary
                        : context.colors.textSecondary,
                  ),
                  title: Text(e.value),
                  onTap: () => Navigator.of(sheetContext).pop(e.key),
                ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16, Space.u8, Space.u16, Space.u16),
                child: Text(
                  'الرسايل الجديدة هتختفي بعد المدة دي من الاتنين. '
                  'المحفوظة بنجمة بتفضل.',
                  style: context.typography.meta
                      .copyWith(color: context.colors.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked == _seconds || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.setChatDisappearing(widget.chat.id, picked);
      if (!mounted) return;
      setState(() => _seconds = picked);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(picked == 0
            ? 'الرسايل المختفية اتقفلت'
            : 'الرسايل الجديدة هتختفي بعد ${disappearingLabel(picked)}'),
      ));
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _title => widget.chat.isGroup
      ? widget.chat.title
      : widget.chat.titleFor(widget.me.id);

  @override
  Widget build(BuildContext context) {
    final String? peerUid =
        widget.chat.isGroup ? null : widget.chat.otherUid(widget.me.id);
    return Scaffold(
      appBar: const SettingsAppBar('معلومات المحادثة'),
      body: DesktopSettingsBody(
        child: ListView(
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u16, Space.u16, Space.u8),
              child: Row(
                children: <Widget>[
                  UserAvatar(
                    uid: peerUid,
                    chatId: widget.chat.isGroup ? widget.chat.id : null,
                    isGroup: widget.chat.isGroup,
                    name: _title,
                    path: widget.chat.isGroup
                        ? widget.chat.photoUrl
                        : widget.chat.otherAvatar(widget.me.id),
                    radius: Sizes.avatarLg / 2,
                  ),
                  const SizedBox(width: Space.u16),
                  Expanded(
                    child: Text(
                      _title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.pageTitle,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            RsSection(
              children: <Widget>[
                RsListTile(
                  key: const Key('chat_info_disappearing'),
                  leadingIcon: Icons.timer_outlined,
                  title: 'الرسائل المختفية',
                  subtitle: _seconds == 0
                      ? 'مقفولة'
                      : 'الرسائل تختفي بعد ${disappearingLabel(_seconds)}',
                  trailing: _busy
                      ? const SizedBox(
                          width: Sizes.iconSm,
                          height: Sizes.iconSm,
                          child: const CircularProgressIndicator(
                            strokeWidth: Sizes.spinnerStroke,
                          ),
                        )
                      : null,
                  onTap: _busy ? null : _pickDisappearing,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
