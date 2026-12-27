import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'admin_chat_viewer_screen.dart';
import '../../data/chat_repository.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../chat/chat_screen.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// تاب «المحادثات»: بحث إداري + فتح محادثة للقراءة فقط.
///
/// البحث بيروح لـ`admin_chat_search` (بيدوّر باسم المحادثة أو باسم عضو أو
/// رقمه أو يوزرنيمه)، وكل بحث بيتسجل في `admin_access_log` على السيرفر.
class AdminChatsTab extends StatefulWidget {
  const AdminChatsTab({
    super.key,
    required this.admin,
    this.chat,
    this.me,
    this.initialQuery = '',
    this.showAccessLog = false,
    this.canModerate = false,
  });

  final AdminRepository admin;

  /// ريبو المحادثات وصاحب الجلسة: بيهم بنعرف المحادثة دي من محادثات
  /// المالك نفسه ولا لأ، ونفتحها بشاشة المحادثة العادية بدل عارض المراجعة.
  final ChatRepository? chat;
  final AppUser? me;

  /// بحث مبدئي — من «شوف محادثاته» في تفاصيل المستخدم.
  final String initialQuery;

  /// سجل الوصول بيظهر للمالك بس.
  final bool showAccessLog;

  /// الحظر ومسح الرسالة للمالك بس.
  final bool canModerate;

  @override
  State<AdminChatsTab> createState() => _AdminChatsTabState();
}

class _AdminChatsTabState extends State<AdminChatsTab> {
  late final TextEditingController _query =
      TextEditingController(text: widget.initialQuery);
  List<AdminChatHit>? _items;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final int request = ++_request;
    setState(() => _error = null);
    try {
      final List<AdminChatHit> items = await widget.admin.searchChats(_query.text);
      if (!mounted || request != _request) return;
      setState(() => _items = items);
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _items = const <AdminChatHit>[];
        _error = 'مقدرتش أجيب المحادثات — جرّب تحدّث';
      });
    }
  }

  /// المحادثة دي من محادثات صاحب الجلسة؟ بترجع المحادثة نفسها لو آه.
  Future<ChatSummary?> _ownChat(String chatId) async {
    final ChatRepository? repo = widget.chat;
    if (repo == null || widget.me == null) return null;
    try {
      final List<ChatSummary> mine = await repo.loadChats(limit: 200);
      for (final ChatSummary c in mine) {
        if (c.id == chatId) return c;
      }
    } catch (_) {
      // مفيش جلسة أو الشبكة وقعت: نكمّل بالعارض العادي.
    }
    return null;
  }

  Future<void> _open(AdminChatHit hit) async {
    // محادثة بتاعت المالك نفسه: تتفتح زي أي محادثة عادية (كتابة وإرسال)،
    // مش عارض قراءة فقط. العارض بيفضل للمحادثات اللي مش بتاعته.
    final ChatSummary? own = await _ownChat(hit.chatId);
    if (!mounted) return;
    if (own != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            repository: widget.chat!,
            me: widget.me!,
            chat: own,
          ),
        ),
      );
      if (mounted) unawaited(_load());
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminChatViewerScreen(
          admin: widget.admin,
          chatId: hit.chatId,
          title: hit.title.isEmpty ? 'محادثة' : hit.title,
          canModerate: widget.canModerate,
        ),
      ),
    );
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminChatHit>? items = _items;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u12,
            Space.u16,
            Space.u8,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_load()),
                  decoration: settingsFieldDecoration(
                    context,
                    hintText: 'اسم المحادثة أو عضو أو رقمه',
                    suffixIcon: IconButton(
                      tooltip: 'بحث',
                      onPressed: () => unawaited(_load()),
                      icon: const Icon(Icons.search_rounded),
                    ),
                  ),
                ),
              ),
              if (widget.showAccessLog) ...<Widget>[
                const SizedBox(width: Space.u8),
                IconButton(
                  tooltip: 'سجل الوصول',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdminAccessLogScreen(admin: widget.admin),
                    ),
                  ),
                  icon: const Icon(Icons.history_rounded),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'مش قادر أجيب المحادثات',
                      description: _error!,
                      isError: true,
                      actionLabel: 'حاول تاني',
                      onAction: () => unawaited(_load()),
                    )
                  : items.isEmpty
                      ? const AppEmptyState(
                          icon: Icons.forum_outlined,
                          title: 'مفيش نتايج',
                          description: 'مفيش محادثة مطابقة للبحث ده.',
                        )
                      : ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, __) => Divider(
                            height: Sizes.hairlineDivider,
                            thickness: Sizes.hairlineDivider,
                            color: context.colors.border,
                          ),
                          itemBuilder: (BuildContext context, int index) =>
                              _row(context, items[index]),
                        ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, AdminChatHit hit) {
    return InkWell(
      onTap: () => unawaited(_open(hit)),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u12,
          Space.u16,
          Space.u12,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              hit.isGroup ? Icons.groups_rounded : Icons.person_outline_rounded,
              size: Sizes.iconLg,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    hit.title.isEmpty ? 'محادثة' : hit.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleMedium,
                  ),
                  Text(
                    '${hit.isGroup ? 'مجموعة' : 'شخصي'} · '
                    '${Ar.number(hit.members)} عضو · ${hit.reason}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.u8),
            Text(
              hit.lastActivity == null
                  ? '—'
                  : Ar.dayLabel(hit.lastActivity!),
              style: context.texts.bodySmall
                  ?.copyWith(color: context.colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// شاشة سجل الوصول — للمالك بس (السيرفر بيرفض غير المالك).
class AdminAccessLogScreen extends StatefulWidget {
  const AdminAccessLogScreen({super.key, required this.admin});

  final AdminRepository admin;

  @override
  State<AdminAccessLogScreen> createState() => _AdminAccessLogScreenState();
}

class _AdminAccessLogScreenState extends State<AdminAccessLogScreen> {
  List<AdminAccessEntry>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final List<AdminAccessEntry> items = await widget.admin.accessLog();
      if (!mounted) return;
      setState(() => _items = items);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'السجل للمالك بس — أو مقدرتش أقراه');
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminAccessEntry>? items = _items;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const SettingsAppBar('سجل الوصول'),
      body: DesktopSettingsBody(
        child: items == null
            ? (_error == null
                ? const Center(child: CircularProgressIndicator())
                : AppEmptyState(
                    icon: Icons.lock_outline_rounded,
                    title: 'مش قادر أقرا السجل',
                    description: _error!,
                    isError: true,
                    actionLabel: 'حاول تاني',
                    onAction: () => unawaited(_load()),
                  ))
            : items.isEmpty
                ? const AppEmptyState(
                    icon: Icons.history_rounded,
                    title: 'السجل فاضي',
                    description: 'مفيش أي وصول إداري اتسجل لسه.',
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => Divider(
                      height: Sizes.hairlineDivider,
                      thickness: Sizes.hairlineDivider,
                      color: context.colors.border,
                    ),
                    itemBuilder: (BuildContext context, int index) {
                      final AdminAccessEntry entry = items[index];
                      return Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          Space.u16,
                          Space.u12,
                          Space.u16,
                          Space.u12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${entry.actionLabel} · ${entry.targetLabel}',
                              style: context.texts.titleSmall,
                            ),
                            Text(
                              '${entry.staffName} · '
                              '${Ar.date(entry.createdAt)} '
                              '${Ar.clock12(entry.createdAt)}',
                              style: context.texts.bodySmall?.copyWith(
                                color: context.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
