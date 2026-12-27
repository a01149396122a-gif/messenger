import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/content_report.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/message_bubble.dart';
import '../settings/settings_widgets.dart';
import 'admin_models.dart';
import 'admin_repository.dart';
import 'report_media_preview.dart';

/// عارض محادثة للمراجعة — **قراءة فقط** + إجراء حظر على الرسالة.
///
/// القراءة من `admin_chat_messages` (patch_146) اللي بيسجّل كل فتح في
/// `admin_access_log`. مفيش حقل كتابة ولا إرسال ولا تعديل: الإجراء الوحيد
/// هو حظر صاحب الرسالة، وبيستخدم نفس `admin_set_user_state` بتاعة تفاصيل
/// المستخدم (يعني نفس الحارس والتحقق على السيرفر).
///
/// الميديا بتتعرض بنفس ودجت معاينة البلاغات (`ReportMediaPreview`): صورة،
/// فيديو بمصغّرة وزرار تشغيل، صوت بمدة، وملصق — عشان المراجع يشوف المحتوى
/// نفسه مش اسمه.
class AdminChatViewerScreen extends StatefulWidget {
  const AdminChatViewerScreen({
    super.key,
    required this.admin,
    required this.chatId,
    this.title = 'محادثة',
    this.canModerate = false,
    this.isOwnChat = false,
    this.onOpenNormal,
  });

  final AdminRepository admin;
  final String chatId;
  final String title;

  /// الحظر ومسح الرسالة للمالك بس (patch_149). المشرف بيقرا بس،
  /// والأزرار مابتظهرش أصلًا.
  final bool canModerate;

  /// المحادثة دي من محادثات المالك نفسه (مش محادثة حد تاني).
  ///
  /// العارض للمراجعة بس، فلما تكون محادثة بتاعته الشريط بيقول كده
  /// وبيبقى فيه زر يفتحها بشاشة المحادثة العادية (بكتابة وإرسال).
  final bool isOwnChat;

  /// يفتح المحادثة العادية. بيتنادى من زر الشريط لما [isOwnChat].
  final VoidCallback? onOpenNormal;

  @override
  State<AdminChatViewerScreen> createState() => _AdminChatViewerScreenState();
}

class _AdminChatViewerScreenState extends State<AdminChatViewerScreen> {
  List<AdminChatMessage>? _items;
  String? _error;
  bool _loadingMore = false;
  bool _done = false;
  bool _busy = false;

  /// آخر حساب اتحظر من الشاشة دي — بيتعرض شريط تأكيد تحته.
  String _bannedName = '';
  String? _bannedSenderId;

  /// رسايل اتمسحت من الشاشة دي — بتظهر «اتمسحت للمخالفة» من غير ما نعيد
  /// تحميل الصفحة كلها.
  final Set<String> _deleted = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final List<AdminChatMessage> page =
          await widget.admin.chatMessages(widget.chatId);
      if (!mounted) return;
      setState(() {
        _items = page;
        _done = page.length < 50;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مقدرتش أجيب الرسايل — جرّب تحدّث');
    }
  }

  /// الصفحة اللي بعدها: أقدم وقت في اللي معانا (ترقيم بـp_before).
  Future<void> _loadMore() async {
    final List<AdminChatMessage>? current = _items;
    if (current == null || current.isEmpty || _loadingMore || _done) return;
    setState(() => _loadingMore = true);
    try {
      final List<AdminChatMessage> page = await widget.admin.chatMessages(
        widget.chatId,
        before: current.last.createdAt,
      );
      if (!mounted) return;
      setState(() {
        _items = <AdminChatMessage>[...current, ...page];
        _done = page.length < 50;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مقدرتش أجيب الأقدم — جرّب تاني');
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  /// حسابي أنا — مفيش زرار حظر على رسايلي، والسيرفر بيرفضها أصلًا.
  String? get _myId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// بلاغ مصطنع من الرسالة — بس عشان `ReportMediaPreview` يعرض الميديا
  /// بنفس شكل شاشة البلاغات (نفس المصغّرات والمشغّل).
  ContentReport _asReport(AdminChatMessage message) => ContentReport(
        id: message.id,
        targetKind: 'message',
        reason: '',
        createdAt: message.createdAt,
        targetUserId: message.senderId,
        targetName: message.senderName,
        messageType: message.type,
        mediaPath: message.mediaPath,
        mediaBucket: message.mediaBucket,
        mediaMime: message.mediaMime,
        mediaThumbPath: message.thumbPath,
        mediaDurationMs: message.durationMs ?? 0,
        isSticker: message.isSticker,
        mediaState: message.isDeleted ? 'deleted' : null,
        mediaCaption: message.body,
      );

  Future<void> _ban(AdminChatMessage message) async {
    final String? senderId = message.senderId;
    if (senderId == null || senderId.isEmpty || _busy) return;

    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('تحظر ${message.senderName}؟'),
        content: const Text(
            'الحظر بيمنع الإرسال وإنشاء المحادثات ورفع الميديا، وبيطلّع '
            'المستخدم من كل أجهزته.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'احظر',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    final String? reason = await showAppDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => const _BanReasonDialog(),
    );
    if (reason == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.admin.setUserState(
        senderId,
        AdminUserState.banned,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {
        _bannedName = message.senderName;
        _bannedSenderId = senderId;
      });
      _toast('اتحظر على السيرفر');
    } catch (_) {
      if (!mounted) return;
      _toast('الحظر ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminChatMessage>? items = _items;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(widget.title),
      body: DesktopSettingsBody(
        child: Column(
          children: <Widget>[
            _banner(context),
            if (_bannedName.isNotEmpty) _bannedBar(context),
            Expanded(
              child: items == null
                  ? (_error == null
                      ? const Center(child: CircularProgressIndicator())
                      : AppEmptyState(
                          icon: Icons.cloud_off_rounded,
                          title: 'مش قادر أفتح المحادثة',
                          description: _error!,
                          isError: true,
                          actionLabel: 'حاول تاني',
                          onAction: () => unawaited(_load()),
                        ))
                  : items.isEmpty
                      ? const AppEmptyState(
                          icon: Icons.forum_outlined,
                          title: 'مفيش رسايل',
                          description: 'المحادثة دي مفيهاش رسايل لسه.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsetsDirectional.only(
                            top: Space.u8,
                            bottom: Space.u24,
                          ),
                          itemCount: items.length + 1,
                          separatorBuilder: (_, __) => Divider(
                            height: Sizes.hairlineDivider,
                            thickness: Sizes.hairlineDivider,
                            color: context.colors.border,
                          ),
                          itemBuilder: (BuildContext context, int index) {
                            if (index == items.length) return _footer(context);
                            return _row(
                              context,
                              items[index],
                              // الرسايل مرتبة الأحدث فوق: الصف اللي فوقه هو
                              // الأحدث، فلو من نفس المرسل يبقى نفس المجموعة.
                              showSender: index == 0 ||
                                  items[index - 1].senderId !=
                                      items[index].senderId,
                              showDate: index == 0 ||
                                  !_sameDay(items[index - 1].createdAt,
                                      items[index].createdAt),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _banner(BuildContext context) {
    if (widget.isOwnChat) return _ownChatBanner(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        Space.u8,
      ),
      color: context.colors.warning.withValues(alpha: Opacities.a16),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.visibility_outlined,
            size: Sizes.iconMd,
            color: context.colors.warning,
          ),
          const SizedBox(width: Space.u8),
          Expanded(
            child: Text(
              'وضع المراجعة — قراءة فقط، والوصول متسجّل',
              style: context.texts.bodySmall
                  ?.copyWith(color: context.colors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  /// شريط المحادثة اللي بتاعت المالك: المراجعة مش مطلوبة عليها،
  /// وبيعرض زر يفتحها بشاشة المحادثة العادية.
  Widget _ownChatBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        Space.u8,
      ),
      color: context.colors.primary.withValues(alpha: Opacities.a16),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.chat_bubble_outline_rounded,
            size: Sizes.iconMd,
            color: context.colors.primary,
          ),
          const SizedBox(width: Space.u8),
          Expanded(
            child: Text(
              'دي محادثة من محادثاتك — الشاشة دي للمراجعة بس',
              style: context.texts.bodySmall
                  ?.copyWith(color: context.colors.textPrimary),
            ),
          ),
          if (widget.onOpenNormal != null)
            TextButton(
              onPressed: widget.onOpenNormal,
              child: const Text('افتحها عادي'),
            ),
        ],
      ),
    );
  }

  Widget _bannedBar(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        Space.u8,
      ),
      color: context.colors.danger.withValues(alpha: Opacities.a16),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.block_rounded,
            size: Sizes.iconMd,
            color: context.colors.danger,
          ),
          const SizedBox(width: Space.u8),
          Expanded(
            child: Text(
              'اتحظر $_bannedName — جلساته اتقفلت',
              style: context.texts.bodySmall
                  ?.copyWith(color: context.colors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context) {
    if (_done) {
      return Padding(
        padding: const EdgeInsetsDirectional.all(Space.u16),
        child: Text(
          'دي بداية المحادثة',
          textAlign: TextAlign.center,
          style: context.texts.bodySmall
              ?.copyWith(color: context.colors.textSecondary),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.all(Space.u16),
      child: settingsPrimaryButton(
        context,
        label: 'الأقدم',
        loading: _loadingMore,
        onPressed: _loadingMore ? null : () => unawaited(_loadMore()),
      ),
    );
  }

  Future<void> _deleteMessage(AdminChatMessage message) async {
    if (_busy || !widget.canModerate) return;

    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تمسح الرسالة؟'),
        content: const Text(
            'حذف ناعم: الرسالة بتتشال من المحادثة للمستخدمين، والملف '
            'بيفضل في التخزين. الحذف بيتسجّل في سجل الوصول.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'امسح',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    final String? reason = await showAppDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) =>
          const _BanReasonDialog(title: 'سبب مسح الرسالة (اختياري)'),
    );
    if (reason == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.admin.deleteMessage(message.id, reason: reason);
      if (!mounted) return;
      setState(() => _deleted.add(message.id));
      _toast('الرسالة اتمسحت');
    } catch (_) {
      if (!mounted) return;
      _toast('المسح ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// نفس اليوم؟ (فاصل التاريخ بيظهر مرة لكل يوم).
  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// مرفق الرسالة بشكل فقاعة الشات (نوع + مدة للفويس).
  MessageAttachment _attachment(AdminChatMessage message) {
    final MessageAttachmentKind kind = switch (message.type) {
      'image' => MessageAttachmentKind.image,
      'voice' || 'audio' => MessageAttachmentKind.voice,
      _ => MessageAttachmentKind.file,
    };
    final int? ms = message.durationMs;
    return MessageAttachment(
      kind: kind,
      durationLabel: ms == null ? null : '${(ms / 1000).round()} ث',
    );
  }

  Widget _row(
    BuildContext context,
    AdminChatMessage message, {
    bool showSender = true,
    bool showDate = true,
  }) {
    final bool deleted = message.isDeleted || _deleted.contains(message.id);
    final bool canBan = widget.canModerate &&
        message.senderId != null &&
        message.senderId!.isNotEmpty &&
        message.senderId != _myId &&
        message.senderId != _bannedSenderId &&
        !_busy;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        Space.u8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              // الاسم والتاريخ مرة واحدة أول المجموعة: نفس مرسل ورا بعضه
              // ما بيكررش الاسم في كل فقاعة (زي شاشة المحادثة).
              Expanded(
                child: showSender
                    ? Text(
                        message.senderUsername.isEmpty
                            ? message.senderName
                            : '${message.senderName} · '
                                '@${message.senderUsername}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.titleSmall,
                      )
                    : const SizedBox.shrink(),
              ),
              // التاريخ فاصل بس لما اليوم يتغير، والوقت جوه الفقاعة.
              if (showDate)
                Text(
                  Ar.date(message.createdAt),
                  style: context.texts.bodySmall
                      ?.copyWith(color: context.colors.textSecondary),
                ),
              if (canBan)
                IconButton(
                  tooltip: 'احظر ${message.senderName}',
                  onPressed: () => unawaited(_ban(message)),
                  icon: Icon(
                    Icons.block_rounded,
                    size: Sizes.iconSm,
                    color: settingsDanger(context),
                  ),
                ),
              if (widget.canModerate && !deleted)
                IconButton(
                  tooltip: 'امسح الرسالة',
                  onPressed: () => unawaited(_deleteMessage(message)),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: Sizes.iconSm,
                    color: settingsDanger(context),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.u4),
          if (deleted)
            Text(
              _deleted.contains(message.id)
                  ? 'اتمسحت للمخالفة'
                  : 'رسالة محذوفة',
              style: context.texts.bodyMedium
                  ?.copyWith(color: context.colors.textSecondary),
            )
          else ...<Widget>[
            // نفس فقاعة شاشة المحادثة العادية: الصادرة على ناحية والواردة
            // على الناحية التانية، بنفس اللون والزوايا والوقت جوه الفقاعة.
            MessageBubble(
              isOutgoing: message.senderId == _myId,
              text: message.body.trim().isNotEmpty && !message.hasMedia
                  ? message.body
                  : null,
              time: Ar.clock12(message.createdAt),
              attachment: message.hasMedia ? _attachment(message) : null,
            ),
            if (message.hasMedia)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: Space.u4),
                child: ReportMediaPreview(
                  report: _asReport(message),
                  onNotice: _toast,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// حوار سبب الحظر — الـcontroller ملك الحوار عشان مايتستخدمش بعد التخلص منه.
class _BanReasonDialog extends StatefulWidget {
  const _BanReasonDialog({this.title = 'سبب الحظر (اختياري)'});

  final String title;

  @override
  State<_BanReasonDialog> createState() => _BanReasonDialogState();
}

class _BanReasonDialogState extends State<_BanReasonDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 200,
        buildCounter: (BuildContext context,
                {required int currentLength,
                required bool isFocused,
                required int? maxLength}) =>
            null,
        decoration: settingsFieldDecoration(
          context,
          hintText: 'بيتسجّل مع القرار',
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('كمّل'),
        ),
      ],
    );
  }
}
