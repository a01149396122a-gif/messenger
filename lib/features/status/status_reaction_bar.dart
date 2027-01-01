import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models/status.dart';
import '../../data/status_repository.dart';
import '../../theme/tokens.dart';
import '../../theme/status_tokens.dart';

/// شريط الإمبوجي تحت الحالة: ستة إمبوجي زي واتساب.
///
/// بيتحمّل لوحده لحظة ما الحالة تفتح (طلب واحد صغير)، والضغط بيبدّل
/// التفاعل فورًا على الشاشة وبعدها بيروح للسيرفر. لو السيرفر رفض،
/// الشاشة بترجع للحالة اللي كانت عليها — مفيش تفاعل بيبان وهو مش محفوظ.
class StatusReactionBar extends StatefulWidget {
  const StatusReactionBar({
    super.key,
    required this.repository,
    required this.statusId,
    required this.myId,
  });

  final StatusRepository repository;
  final String statusId;
  final String myId;

  @override
  State<StatusReactionBar> createState() => _StatusReactionBarState();
}

class _StatusReactionBarState extends State<StatusReactionBar> {
  StatusReactions _reactions = StatusReactions.empty;
  StreamSubscription<String>? _changes;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    // صاحب الحالة لما يرد على الحالة بتفاعل، الشريط عند اللي شايفها
    // بيتحدّث من غير ما يقفلها ويفتحها.
    _changes = widget.repository
        .watchReactionChanges(widget.statusId)
        .listen((_) => _load());
  }

  @override
  void didUpdateWidget(StatusReactionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.statusId == widget.statusId) return;
    // العارض بينتقل لحالة تانية في نفس مكان الشريط في الشجرة، فالـState
    // بيتعاد استخدامه: التفاعل القديم كان بيفضل معروض (والإمبوجي بتاعي
    // بتاع الحالة اللي فاتت يبان مختار)، والاشتراك الحى كان فاضل على الحالة
    // القديمة، فالتغييرات الجديدة ما كانتش بتوصل خالص.
    _reactions = StatusReactions.empty;
    _busy = false;
    unawaited(_changes?.cancel());
    _changes = widget.repository
        .watchReactionChanges(widget.statusId)
        .listen((_) => _load());
    unawaited(_load());
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final next = await widget.repository.reactions(widget.statusId);
      if (!mounted) return;
      setState(() => _reactions = next);
    } catch (_) {
      // الشريط مش أساسي لعرض الحالة — لو القراءة فشلت بيفضل زي ما هو.
    }
  }

  Future<void> _toggle(String emoji) async {
    if (_busy) return;
    final previous = _reactions;
    setState(() {
      _busy = true;
      _reactions = previous.withMine(
        previous.mine == emoji ? null : emoji,
        widget.myId,
      );
    });
    try {
      final mine = await widget.repository.toggleReaction(
        statusId: widget.statusId,
        emoji: emoji,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        // السيرفر هو المرجع: لو رجّع إمبوجي تاني (أو null) بنمشي عليه.
        if (mine != _reactions.mine) {
          _reactions = previous.withMine(mine, widget.myId);
        }
      });
      // تأكيد واضح إن التفاعل اتسجل: الشريط لوحده كان بيلوّن الإمبوجي
      // المختار بس، والمستخدم ماكانش يفرّق بين «اتسجل» و«الدوسة ضاعت».
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2), // design-lint: ok (تأكيد قصير)
          content: Text(
            mine == null ? 'تم إلغاء التفاعل' : 'تم إرسال التفاعل $mine',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _reactions = previous;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.u12, Space.u0, Space.u12, Space.u8),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.u4,
          vertical: Space.u4,
        ),
        decoration: BoxDecoration(
          color: t.surfaceSheet,
          // الحاوية كبسولة: شريط إيموجي مش زرار؛ كل إيموجي جواه زرار لوحده.
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            for (final emoji in statusReactionEmojis)
              _ReactionButton(
                emoji: emoji,
                selected: _reactions.mine == emoji,
                tokens: t,
                onTap: _busy ? null : () => _toggle(emoji),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReactionButton extends StatelessWidget {
  const _ReactionButton({
    required this.emoji,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final StatusTokens tokens;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'تفاعل $emoji',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        // مساحة اللمس ٤٨ والدوايرة المرسومة بتفضل ٤٠ زي ما هي.
        child: SizedBox(
          width: Sizes.touchTargetMin,
          height: Sizes.touchTargetMin,
          child: Center(
            child: Container(
              constraints: const BoxConstraints(
                minWidth: Space.u40,
                minHeight: Space.u40,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? tokens.brandPrimary : tokens.surfaceSubtle,
                shape: BoxShape.circle,
              ),
              child: Text(
                emoji,
                style: const TextStyle(fontSize: statusFont16),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
