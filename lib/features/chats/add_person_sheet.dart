import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../domain/models/app_user.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/design.dart';
import '../common/user_avatar.dart';
import '../../core/timeouts.dart';

/// نتيجة البحث عن شخص باسم المستخدم.
///
/// الشيت مش عارف حاجة عن الشبكة: الشاشة اللي بتفتحه هي اللي بتدور
/// (findByUsername + فحص كود الدعوة) وبترجّع واحدة من الحالات دي.
sealed class AddPersonLookup {
  const AddPersonLookup();
}

/// لقينا الحساب.
final class AddPersonFound extends AddPersonLookup {
  const AddPersonFound(this.user);

  final AppUser user;
}

/// مفيش حد بالاسم ده.
final class AddPersonNotFound extends AddPersonLookup {
  const AddPersonNotFound();
}

/// البحث بيرجع فاضي لأن حساب اللي بيدوّر لسه ما فعّلش كود الدعوة.
final class AddPersonInvitePending extends AddPersonLookup {
  const AddPersonInvitePending();
}

/// الاسم اللي اتكتب هو اسم اللي بيدوّر نفسه.
final class AddPersonSelf extends AddPersonLookup {
  const AddPersonSelf();
}

/// شيت «إضافة شخص»: حقل @اسم المستخدم، ونتيجة البحث بتظهر تحته.
///
/// بترجّع الحساب اللي المستخدم اختار «ابدأ المحادثة» عليه، أو null لو قفل
/// الشيت. إنشاء المحادثة نفسه بيفضل في الشاشة (نفس منطق الشبكة القديم).
///
/// الشيت بيطلع بـ[AppMotion.normal] و[AppMotion.enterCurve] (من
/// [showAppSheet])، ونتيجة البحث بتتبدل بـ[AppMotion.fast] و
/// [AppMotion.popCurve].
Future<AppUser?> showAddPersonSheet({
  required BuildContext context,
  required Future<AddPersonLookup> Function(String username) lookup,
}) {
  return showAppSheet<AppUser>(
    context: context,
    // الشيت بيرسم خلفيته بنفسه عشان الزوايا العلوية تبقى 24.
    backgroundColor: Colors.transparent,
    enterCurve: context.motion.enterCurve,
    scrollBody: false,
    builder: (_) => _AddPersonSheet(lookup: lookup),
  );
}

enum _Phase { idle, searching, result }

class _AddPersonSheet extends StatefulWidget {
  const _AddPersonSheet({required this.lookup});

  final Future<AddPersonLookup> Function(String username) lookup;

  @override
  State<_AddPersonSheet> createState() => _AddPersonSheetState();
}

class _AddPersonSheetState extends State<_AddPersonSheet> {
  final TextEditingController _controller = TextEditingController();

  _Phase _phase = _Phase.idle;
  AddPersonLookup? _result;
  String? _error;

  /// آخر بحث اتطلب: نتيجة بحث قديم بتوصل بعد بحث جديد بتترمي.
  int _token = 0;

  /// مؤقت البحث أثناء الكتابة.
  Timer? _debounce;

  /// آخر اسم اتطلب له بحث فعلي — عشان ما نكررش نفس البحث.
  String _searchedFor = '';

  /// وقفة الكتابة اللي بعدها بنبحث. ٤٠٠ms طويلة كفاية إن الحرف الواحد
  /// ما يعملش طلب، وقصيرة كفاية إن النتيجة تبان وإنت لسه بتكتب.
  static const Duration _debounceDelay = Timeouts.searchDebounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  String get _username => _controller.text.trim().replaceAll('@', '');

  Future<void> _search() async {
    final username = _username;
    // Enter أو وقفة الكتابة: أي بحث جديد بيلغي المؤقت اللي مستني.
    _debounce?.cancel();
    if (username.isEmpty) {
      setState(() {
        _phase = _Phase.idle;
        _result = null;
        _error = null;
      });
      return;
    }
    final token = ++_token;
    _searchedFor = username;
    setState(() {
      _phase = _Phase.searching;
      _error = null;
    });
    try {
      final found = await widget.lookup(username);
      if (!mounted || token != _token) return;
      setState(() {
        _result = found;
        _phase = _Phase.result;
      });
    } catch (e) {
      if (!mounted || token != _token) return;
      final message = AuthService.arabicError(e).trim();
      setState(() {
        _phase = _Phase.idle;
        _result = null;
        _error = message.isEmpty
            ? 'مش قادر أدوّر دلوقتي. اتأكد من النت وجرّب تاني.'
            : message;
      });
    }
  }

  /// بحث فوري أثناء الكتابة.
  ///
  /// قبل كده البحث كان بيتبعت بـEnter بس: اللي بيكتب اسم مش موجود ماكانش
  /// يشوف «مفيش حد بالاسم ده» غير لما يدوس Enter، وماكانش فيه أي رد فعل
  /// أثناء الكتابة ولا زرار بحث. دلوقتي بنستنى وقفة [_debounceDelay] بعد
  /// آخر حرف، وبعدها بنبحث بنفس مسار Enter بالظبط.
  void _onChanged(String value) {
    _debounce?.cancel();
    final String username = value.trim().replaceAll('@', '');
    if (username.isEmpty) {
      if (_phase != _Phase.idle) {
        _token++;
        setState(() {
          _phase = _Phase.idle;
          _result = null;
          _error = null;
        });
      }
      _searchedFor = '';
      return;
    }
    if (username == _searchedFor) return;
    _debounce = Timer(_debounceDelay, () {
      if (!mounted) return;
      unawaited(_search());
    });
  }

  void _start(AppUser user) => Navigator.of(context).pop(user);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = context.motion;

    return Material(
      color: colors.surface,
      borderRadius: const BorderRadiusDirectional.vertical(
        top: Radius.circular(Radii.r24),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u10,
            Space.u16,
            Space.u16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: Sizes.sheetHandleWidth,
                  height: Sizes.sheetHandleHeight,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadiusDirectional.circular(Radii.pill),
                  ),
                ),
              ),
              const SizedBox(height: Space.u12),
              Text(
                'إضافة شخص',
                style: context.typography.dialogTitle.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: Space.u4),
              Text(
                'اكتب اسم المستخدم زي ما هو، من غير @.',
                style: context.typography.subtitle.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: Space.u16),
              // الحقل معزول LTR: اسم المستخدم لاتيني دايمًا، ولو خد اتجاه
              // الواجهة (RTL) بيقلب أول ما تكتب @ أو رقم.
              Directionality(
                textDirection: TextDirection.ltr,
                child: AppField(
                  controller: _controller,
                  hintText: 'username',
                  leadingIcon: Icons.alternate_email,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  semanticLabel: 'اسم المستخدم',
                  onChanged: _onChanged,
                  onSubmitted: (_) => _search(),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: Space.u8),
                  child: Text(
                    _error!,
                    style: context.typography.caption.copyWith(
                      color: colors.danger,
                    ),
                  ),
                ),
              const SizedBox(height: Space.u16),
              AnimatedSwitcher(
                duration: motion.fast,
                switchInCurve: motion.popCurve,
                switchOutCurve: motion.exitCurve,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SizeTransition(
                    sizeFactor: animation,
                    alignment: Alignment.topCenter,
                    child: child,
                  ),
                ),
                child: _buildResult(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResult(BuildContext context) {
    switch (_phase) {
      case _Phase.idle:
        return const SizedBox(
          key: ValueKey<String>('idle'),
          width: double.infinity,
        );
      case _Phase.searching:
        return const _SearchingRow(key: ValueKey<String>('searching'));
      case _Phase.result:
        final result = _result;
        return switch (result) {
          AddPersonFound(:final user) => _FoundCard(
              key: ValueKey<String>('found-${user.id}'),
              user: user,
              onStart: () => _start(user),
            ),
          AddPersonSelf() => const _NoticeRow(
              key: ValueKey<String>('self'),
              icon: Icons.person_outline,
              text: 'ده اسمك انت. اكتب اسم حد تاني.',
            ),
          AddPersonInvitePending() => const _NoticeRow(
              key: ValueKey<String>('invite'),
              icon: Icons.confirmation_number_outlined,
              text: 'فعّل كود الدعوة الأول عشان تقدر تلاقي حد.',
            ),
          AddPersonNotFound() || null => const _NoticeRow(
              key: ValueKey<String>('missing'),
              icon: Icons.search_off_rounded,
              text: 'مفيش حد بالاسم ده. اتأكد من الاسم وجرّب تاني.',
            ),
        };
    }
  }
}

/// «بندوّر…»: سطر واحد بنفس ارتفاع النتيجة عشان الشيت ما ينطّش.
class _SearchingRow extends StatelessWidget {
  const _SearchingRow({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: Sizes.touchTargetMin,
      child: Row(
        children: <Widget>[
          _SoftIconCircle(
            child: SizedBox.square(
              dimension: Sizes.iconMd,
              child: CircularProgressIndicator(
                strokeWidth: Sizes.borderWidth,
                color: context.colors.primary,
              ),
            ),
          ),
          const SizedBox(width: Space.u12),
          Text(
            'بندوّر…',
            style: context.typography.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// سطر حالة (مش موجود / اسمك / كود الدعوة).
class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    super.key,
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: Sizes.touchTargetMin),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.u10,
        vertical: Space.u8,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadiusDirectional.circular(Radii.r16),
        border: Border.all(color: colors.border, width: Sizes.borderWidth),
      ),
      child: Row(
        children: <Widget>[
          _SoftIconCircle(
            child: Icon(icon, size: Sizes.iconMd, color: colors.textSecondary),
          ),
          const SizedBox(width: Space.u12),
          Expanded(
            child: Text(
              text,
              style: context.typography.body.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// كارت العضو اللي لقيناه + «ابدأ المحادثة».
class _FoundCard extends StatelessWidget {
  const _FoundCard({
    super.key,
    required this.user,
    required this.onStart,
  });

  final AppUser user;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(Space.u10),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadiusDirectional.circular(Radii.r16),
            border: Border.all(
              color: colors.accentGoldBorder,
              width: Sizes.borderWidth,
            ),
          ),
          child: Row(
            children: <Widget>[
              UserAvatar(
                uid: user.id,
                name: user.displayName.isEmpty
                    ? user.username
                    : user.displayName,
                path: user.avatarUrl,
                radius: Sizes.avatarSm / 2,
              ),
              const SizedBox(width: Space.u12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      user.displayName.isEmpty
                          ? user.username
                          : user.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: Space.u2),
                    // الاسم اللاتيني معزول LTR جوه نص عربي.
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '@${user.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.typography.subtitle.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.u12),
        AppButton(
          label: 'ابدأ المحادثة',
          icon: Icons.chat_bubble_outline,
          expanded: true,
          onPressed: onStart,
        ),
      ],
    );
  }
}

/// دايرة ناعمة 40×40 خلف أيقونة صف: شكل موحّد لأيقونات الشيت بدل أيقونة
/// عريانة وسط النص.
class _SoftIconCircle extends StatelessWidget {
  const _SoftIconCircle({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: Space.u40,
      height: Space.u40,
      decoration: BoxDecoration(
        color: context.colors.selectedRowBg,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}
