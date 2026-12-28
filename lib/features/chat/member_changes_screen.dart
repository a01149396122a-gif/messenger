import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../design/app_errors.dart';
import '../../design/smart_date_ar.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../domain/models/message.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import 'group_info_screen.dart';
import 'group_system_text.dart';

/// «عرض تغييرات الأعضاء» — درج جوه درج زي واتساب (ح-٤ و ح-٥ في مرجع
/// التصميم).
///
/// المصدر هو رسايل النظام نفسها اللي في المحادثة (`messages.type='system'`
/// اللي بيكتبها patch_107/143/144)، مش جدول أحداث تاني: اللي بيتعرض هنا هو
/// بالحرف اللي العضو شافه في المحادثة، مفيش نسخة تانية تتفرّق عنه.
///
/// الشاشة بتقرا رسايل النظام من السيرفر عند الفتح (`systemMessages`)،
/// وبتفلتر على تغييرات الأعضاء بس — تغيير اسم المجموعة أو إعدادات الإرسال
/// مش تغيير أعضاء.
class MemberChangesScreen extends StatefulWidget {
  const MemberChangesScreen({
    super.key,
    required this.repository,
    required this.chat,
    required this.me,
  });

  final ChatRepository repository;
  final ChatSummary chat;
  final AppUser me;

  @override
  State<MemberChangesScreen> createState() => _MemberChangesScreenState();
}

class _MemberChangesScreenState extends State<MemberChangesScreen> {
  List<ChatMessage>? _changes;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final List<ChatMessage> rows = await widget.repository
          .systemMessages(chatId: widget.chat.id);
      if (!mounted) return;
      setState(() {
        _changes = rows
            .where((ChatMessage m) => isMemberChange(m.content))
            .toList(growable: false);
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = AppErrors.humanize(error));
    }
  }

  String _sentence(ChatMessage message) => systemRowText(
        body: message.content,
        isGroup: widget.chat.isGroup,
        isMe: message.senderId == widget.me.id,
        actorName: widget.chat.memberById(message.senderId) == null
            ? null
            : widget.chat.nameOf(message.senderId),
      );

  @override
  Widget build(BuildContext context) {
    final List<ChatMessage>? changes = _changes;
    return Scaffold(
      appBar: AppBar(title: const Text('عرض تغييرات الأعضاء')),
      body: changes == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.all(Space.u16),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: context.typography.subtitle.copyWith(
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() => _error = null);
                            unawaited(_load());
                          },
                          child: const Text('جرّب تاني'),
                        ),
                      ],
                    ),
            )
          : changes.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.u24),
                    child: Text(
                      'مفيش تغييرات في الأعضاء لسه',
                      textAlign: TextAlign.center,
                      style: context.typography.subtitle.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.only(bottom: context.spacing.xxl),
                  itemCount: changes.length,
                  itemBuilder: (BuildContext _, int index) {
                    final ChatMessage message = changes[index];
                    final ChatMemberInfo? actor =
                        widget.chat.memberById(message.senderId);
                    final SmartDateLabel when =
                        SmartDateAr.format(message.createdAt);
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: Space.u16,
                        end: Space.u16,
                        top: Space.u12,
                        bottom: Space.u12,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          UserAvatar(
                            uid: message.senderId,
                            name: actor == null
                                ? ''
                                : widget.chat.nameOf(message.senderId),
                            path: actor?.avatarUrl,
                            radius: GroupInfoMetrics.avatar / 2,
                          ),
                          const SizedBox(width: Space.u16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  _sentence(message),
                                  style: context.typography.body.copyWith(
                                    color: context.colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: Space.u2),
                                Text(
                                  when.text,
                                  style: context.typography.caption.copyWith(
                                    color: context.colors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
