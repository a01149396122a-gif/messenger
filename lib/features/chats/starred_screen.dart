import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/message.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/chat_list_skeleton.dart';
import '../chat/chat_screen.dart';
import '../settings/settings_widgets.dart';
import '../../design/numerals.dart';

/// الرسايل المحفوظة: كل اللي حافظه في أي محادثة، الأحدث الأول.
class StarredScreen extends StatefulWidget {
  const StarredScreen({super.key, required this.repository, this.me});

  final ChatRepository repository;

  /// صاحب الحساب — بيلزم عشان نفتح المحادثة اللي فيها الرسالة المحفوظة.
  /// من غيره الصف بيفضل عرض بس (اختبارات الشاشة لوحدها).
  final AppUser? me;

  @override
  State<StarredScreen> createState() => _StarredScreenState();
}

class _StarredScreenState extends State<StarredScreen> {
  List<ChatMessage>? _items;
  String? _error;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// فتح الرسالة المحفوظة في محادثتها والوقوف عليها. قبل كده الصف
  /// كله كان ميت: المستخدم شايف رسالة محفوظة ومش عارف هي منين.
  Future<void> _open(ChatMessage message) async {
    final me = widget.me;
    if (me == null || _opening) return;
    setState(() => _opening = true);
    try {
      final chat = await widget.repository.loadChat(message.chatId);
      if (!mounted) return;
      if (chat == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('المحادثة دي مش موجودة — ممكن تكون اتمسحت.')),
        );
        return;
      }
      await Navigator.of(context).push(
        appChatPageRoute<void>(
          (_) => ChatScreen(
            repository: widget.repository,
            me: me,
            chat: chat,
            initialMessageId: message.id,
          ),
        ),
      );
      if (mounted) await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _load() async {
    try {
      final items = await widget.repository.myStarredMessages();
      if (!mounted) return;
      setState(() {
        // المحذوفة للجميع بتتشال من المفضلة: الصف باقي على السيرفر بس
        // نصه اتمسح، فمكانها مش هنا.
        _items = items.where((m) => !m.isDeleted).toList();
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _items = const <ChatMessage>[];
        _error = AuthService.arabicError(e);
      });
    }
  }

  Future<void> _unstar(ChatMessage message) async {
    try {
      await widget.repository.unstarMessage(message.id);
      if (!mounted) return;
      setState(() => _items?.removeWhere((m) => m.id == message.id));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      // «الرسائل المحفوظة» — كلام عبدالله نفسه (٣١ ديسمبر)، مش اسم مخترع:
      // «المحفوظات» في واتساب = Archived (حاجة تانية)، و«المميزة» مش كلامه.
      appBar: const SettingsAppBar('الرسائل المحفوظة'),
      body: DesktopSettingsBody(
        child: items == null
            // هيكل تحميل بدل سبينر: الصفحة بتبان بتترتب، ومفيش قفزة في
            // المقاسات لما الرسايل المحفوظة توصل.
            ? ChatListSkeleton(rows: 5)
            : items.isEmpty
                ? AppEmptyState(
                    icon: Icons.bookmark_border_rounded,
                    title: 'محفوظاتك فاضية',
                    description: _error ??
                        'مفيش رسايل محفوظة. دوس مطوّل على أي رسالة واختار "احفظ الرسالة".',
                    isError: _error != null,
                    actionLabel:
                        _error == null ? 'ارجع للمحادثات' : 'جرّب تاني',
                    onAction: _error == null
                        ? () async {
                            Navigator.of(context).maybePop();
                          }
                        : _load,
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: context.colors.border),
                    itemBuilder: (_, index) {
                      final m = items[index];
                      final local = m.createdAt.toLocal();
                      final when = '${Ar.dayMonth(local)} · ${Ar.clock(local)}';
                      final label = m.isImage
                          ? 'صورة'
                          : m.isFile
                              ? (m.attachmentName ?? 'ملف')
                              : m.isVoice
                                  ? 'رسالة صوتية'
                                  : m.content;
                      // المواصفة: كارت لكل رسالة محفوظة (card + حد ذهبي
                      // رفيع + r16 + ظل card) بمسافة 16×6.
                      return Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: Space.u16,
                          vertical: Space.u6,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.card,
                          border: Border.all(
                            color: context.colors.accentGoldBorder,
                            width: Sizes.borderWidth,
                          ),
                          borderRadius: BorderRadius.circular(Radii.r16),
                          boxShadow: context.shadows.card,
                        ),
                        clipBehavior: Clip.antiAlias,
                        // ListTile بيرسم خلفيته وripple على أقرب Material؛
                        // الـDecoratedBox حواليه بيخفيهم فبنحط Material شفاف.
                        child: Material(
                          type: MaterialType.transparency,
                          child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: Space.u12,
                          vertical: Space.u12,
                        ),
                        onTap: widget.me == null ? null : () => _open(m),
                        title: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.bodyLarge,
                        ),
                        subtitle: Text(when, style: context.texts.bodySmall),
                        trailing: IconButton(
                          tooltip: 'شيلها',
                          // المواصفة: نجمة 16 بلون accentGold. كانت بلون
                          // warning وكانت بتترسم من غير ما تبان.
                          icon: Icon(
                            Icons.star,
                            size: Sizes.iconXs,
                            color: context.colors.accentGold,
                          ),
                          onPressed: () => _unstar(m),
                        ),
                        ),
                          ),
                      );
                    },
                  ),
      ),
    );
  }
}
