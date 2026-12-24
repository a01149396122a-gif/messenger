import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// عارض محادثة للمراجعة — **قراءة فقط**.
///
/// مفيش حقل كتابة ولا إرسال ولا تعديل في الشاشة دي، والـRPC اللي بيغذّيها
/// (`admin_chat_messages`) قراءة بس ومسجّل: كل فتح بيتكتب في
/// `admin_access_log` من السيرفر نفسه.
///
/// الميديا بتتعرض بمسارها ونوعها وطولها (صورة/فيديو/صوت/ملصق) — الشاشة
/// دي مش بتنزّل الملفات ولا بتفتحها، عشان المراجعة ما تحتاجش تحميل محتوى
/// المستخدم على الجهاز.
class AdminChatViewerScreen extends StatefulWidget {
  const AdminChatViewerScreen({
    super.key,
    required this.admin,
    required this.chatId,
    this.title = 'محادثة',
  });

  final AdminRepository admin;
  final String chatId;
  final String title;

  @override
  State<AdminChatViewerScreen> createState() => _AdminChatViewerScreenState();
}

class _AdminChatViewerScreenState extends State<AdminChatViewerScreen> {
  List<AdminChatMessage>? _items;
  String? _error;
  bool _loadingMore = false;
  bool _done = false;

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
                            return _row(context, items[index]);
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _banner(BuildContext context) {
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

  Widget _row(BuildContext context, AdminChatMessage message) {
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
              Expanded(
                child: Text(
                  message.senderUsername.isEmpty
                      ? message.senderName
                      : '${message.senderName} · @${message.senderUsername}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleSmall,
                ),
              ),
              Text(
                '${Ar.date(message.createdAt)} · ${Ar.clock12(message.createdAt)}',
                style: context.texts.bodySmall
                    ?.copyWith(color: context.colors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: Space.u4),
          if (message.isDeleted)
            Text(
              'رسالة محذوفة',
              style: context.texts.bodyMedium
                  ?.copyWith(color: context.colors.textSecondary),
            )
          else if (message.body.trim().isNotEmpty)
            Text(message.body, style: context.texts.bodyMedium),
          if (message.hasMedia) ...<Widget>[
            const SizedBox(height: Space.u4),
            Row(
              children: <Widget>[
                Icon(
                  switch (message.mediaLabel) {
                    'صورة' => Icons.image_outlined,
                    'فيديو' => Icons.videocam_outlined,
                    'رسالة صوتية' => Icons.mic_none_rounded,
                    'ملصق' => Icons.emoji_emotions_outlined,
                    _ => Icons.attach_file_rounded,
                  },
                  size: Sizes.iconSm,
                  color: context.colors.textSecondary,
                ),
                const SizedBox(width: Space.u4),
                Expanded(
                  child: Text(
                    message.durationMs == null
                        ? '${message.mediaLabel} · ${message.mediaPath}'
                        : '${message.mediaLabel} · ${Ar.duration(Duration(milliseconds: message.durationMs!))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.textSecondary),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
