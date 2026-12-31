import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../domain/models/profile_card.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';
import '../../design/widgets/design.dart';
import '../common/user_avatar.dart';
import '../settings/settings_widgets.dart';
import 'chat_snack.dart';
import 'media_gallery_screen.dart';

/// «معلومات جهة الاتصال» — صفحة كاملة بدل الشيت الصغير.
///
/// واتساب بيعرض من الهيدر صفحة مش شيت: صورة كبيرة، اسم، نبذة، آخر ظهور،
/// وسائط، وكتم/حظر/إبلاغ. الشيت القديم كان بيعرض الاسم و@ و«تمام» بس،
/// فمفيش أي فعل ممكن تعمله من هناك.
///
/// **الرقم:** بيظهر بس لو [phone] جاي من المصدر. دلوقتي مفيش مصدر بيرجّع
/// رقم طرف تاني (الريبو بيحفظ بصمة مش رقم)، فالصف مش بيترسم خالص. لو
/// اتضاف مصدر بعدين (دفتر التليفون المحلي مثلًا) الصفحة بتعرضه من غير أي
/// تعديل تاني.
class ContactInfoScreen extends StatefulWidget {
  const ContactInfoScreen({
    super.key,
    required this.repository,
    required this.chat,
    required this.me,
    required this.uid,
    this.blocked = false,
    this.onToggleBlock,
    this.phone,
    this.phoneLoader,
    this.mutedUntil,
    this.now,
  });

  final ChatRepository repository;
  final ChatSummary chat;
  final AppUser me;

  /// الطرف التاني في المحادثة الفردية.
  final String uid;

  /// حالة الحظر الحالية — الشاشة اللي فتحتنا هي اللي بتعرفها.
  final bool blocked;

  /// بتنفّذ الحظر/إلغاء الحظر بكل تأكيداته، وبترجّع الحالة الجديدة.
  final Future<bool> Function()? onToggleBlock;

  /// رقم التليفون لو المصدر عنده واحد. فاضي = الصف مش بيترسم.
  final String? phone;

  /// مصدر الرقم وقت الفتح (دفتر الجهاز من الذاكرة). بيرجع null لو مفيش
  /// رقم — وساعتها الصف مش بيترسم. الرقم ما بيتحفظش هنا خالص.
  final Future<String?> Function()? phoneLoader;

  /// حالة الكتم الحالية من [ChatFlags] — الشاشة اللي فتحتنا هي اللي معاها.
  final DateTime? mutedUntil;

  /// ساعة قابلة للحقن في التستات (آخر ظهور).
  final DateTime? now;

  @override
  State<ContactInfoScreen> createState() => _ContactInfoScreenState();
}

class _ContactInfoScreenState extends State<ContactInfoScreen> {
  ProfileCard? _card;
  String? _phone;
  bool _blocked = false;
  DateTime? _mutedUntil;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _blocked = widget.blocked;
    _phone = widget.phone;
    _mutedUntil = widget.mutedUntil;
    unawaited(_loadCard());
    unawaited(_loadPhone());
  }

  Future<void> _loadPhone() async {
    if ((_phone ?? '').isNotEmpty) return;
    final loader = widget.phoneLoader;
    if (loader == null) return;
    try {
      final String? phone = await loader();
      if (!mounted || phone == null || phone.trim().isEmpty) return;
      setState(() => _phone = phone.trim());
    } catch (_) {
      // مفيش دفتر أو الإذن مقفول: الصف ما بيظهرش، والصفحة زي ما هي.
    }
  }

  Future<void> _loadCard() async {
    try {
      final ProfileCard? card = await widget.repository.profileCard(widget.uid);
      if (!mounted) return;
      setState(() => _card = card);
    } catch (_) {
      // الخصوصية أو الشبكة: الصفحة بتشتغل بالاسم اللي معانا.
    }
  }

  String get _name {
    final card = _card;
    if (card != null && card.displayName.isNotEmpty) return card.displayName;
    return widget.chat.nameOf(widget.uid);
  }

  String? get _username {
    final card = _card;
    if (card != null && card.username.isNotEmpty) return card.username;
    final member = widget.chat.memberById(widget.uid);
    final username = member?.username ?? '';
    return username.isEmpty ? null : username;
  }

  String? get _about {
    final card = _card;
    if (card == null || !card.canSeeAbout) return null;
    final about = card.about?.trim() ?? '';
    return about.isEmpty ? null : about;
  }

  String? get _lastSeen {
    final card = _card;
    if (card == null || !card.canSeeLastSeen) return null;
    final at = card.lastSeenAt;
    if (at == null) return null;
    final DateTime now = widget.now ?? DateTime.now();
    final Duration diff = now.difference(at);
    if (diff.inMinutes < 1) return 'متصل الآن';
    if (diff.inHours < 1) return 'آخر ظهور قبل ${Ar.number(diff.inMinutes)} دقيقة';
    if (diff.inDays < 1) return 'آخر ظهور قبل ${Ar.number(diff.inHours)} ساعة';
    if (diff.inDays < 7) return 'آخر ظهور قبل ${Ar.number(diff.inDays)} يوم';
    return 'آخر ظهور ${Ar.date(at)}';
  }

  String get _muteLabel {
    final until = _mutedUntil;
    if (until == null) return 'مفتوح';
    if (until.isAfter(DateTime(2030))) return 'دايمًا';
    return 'مكتوم لحد ${Ar.clock12(until)}';
  }

  Future<void> _pickMute() async {
    if (_busy) return;
    final String? choice = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('كتم الإشعارات'),
        children: <Widget>[
          if (_mutedUntil != null)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop('off'),
              child: const Text('إلغاء الكتم'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop('8h'),
            child: const Text('٨ ساعات'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop('7d'),
            child: const Text('أسبوع'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop('forever'),
            child: const Text('دايمًا'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final DateTime now = DateTime.now();
    final DateTime? until = switch (choice) {
      '8h' => now.add(const Duration(hours: 8)),
      '7d' => now.add(const Duration(days: 7)),
      'forever' => DateTime(2037),
      _ => null,
    };
    setState(() {
      _busy = true;
      _mutedUntil = until;
    });
    try {
      await widget.repository.setChatMute(widget.chat.id, until);
    } catch (e) {
      if (mounted) {
        setState(() => _mutedUntil = widget.mutedUntil);
        _toast(AuthService.arabicError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleBlock() async {
    final onToggle = widget.onToggleBlock;
    if (onToggle == null || _busy) return;
    setState(() => _busy = true);
    try {
      final bool next = await onToggle();
      if (mounted) setState(() => _blocked = next);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    showChatSnack(context, message);
  }

  void _explain(String title, String body) {
    showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? phone = _phone?.trim();
    final bool hasPhone = phone != null && phone.isNotEmpty;
    return Scaffold(
      appBar: const SettingsAppBar('معلومات جهة الاتصال'),
      body: DesktopSettingsBody(
        child: ListView(
          children: <Widget>[
            const SizedBox(height: Space.u16),
            Center(
              child: UserAvatar(
                uid: widget.uid,
                name: _name,
                path: widget.chat.memberById(widget.uid)?.avatarUrl,
                radius: ContactInfoMetrics.avatar,
              ),
            ),
            SizedBox(height: context.spacing.md),
            Text(
              _name,
              textAlign: TextAlign.center,
              style: context.typography.chatTitle,
            ),
            if (_username != null) ...<Widget>[
              SizedBox(height: context.spacing.xs),
              Text(
                '@$_username',
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.typography.meta,
              ),
            ],
            if (hasPhone) ...<Widget>[
              SizedBox(height: context.spacing.sm),
              Text(
                phone,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                style: context.typography.meta,
              ),
            ],
            if (_about != null) ...<Widget>[
              SizedBox(height: context.spacing.md),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.u32),
                child: Text(
                  _about!,
                  textAlign: TextAlign.center,
                  style: context.typography.subtitle,
                ),
              ),
            ],
            if (_lastSeen != null) ...<Widget>[
              SizedBox(height: context.spacing.sm),
              Text(
                _lastSeen!,
                textAlign: TextAlign.center,
                style: context.typography.meta.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: Space.u16),
            RsSection(
              children: <Widget>[
                RsListTile(
                  key: const Key('contact_info_media'),
                  leadingIcon: Icons.perm_media_outlined,
                  title: 'وسائط وروابط ومستندات',
                  onTap: () => Navigator.of(context).push(
                    ChatMediaGalleryScreen.route(
                      repository: widget.repository,
                      chatId: widget.chat.id,
                      chatTitle: _name,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.u8),
            RsSection(
              children: <Widget>[
                RsListTile(
                  key: const Key('contact_info_mute'),
                  leadingIcon: _mutedUntil == null
                      ? Icons.notifications_none
                      : Icons.notifications_off_outlined,
                  title: 'كتم الإشعارات',
                  subtitle: _muteLabel,
                  onTap: _busy ? null : _pickMute,
                ),
                RsListTile(
                  key: const Key('contact_info_block'),
                  leadingIcon: Icons.block,
                  title: _blocked ? 'إلغاء الحظر' : 'حظر',
                  subtitle: _blocked
                      ? 'مش هيقدر يبعتلك رسايل لحد ما تلغي الحظر'
                      : 'مش هيقدر يبعتلك رسايل ولا يشوف حالتك',
                  onTap: _busy || widget.onToggleBlock == null
                      ? null
                      : _toggleBlock,
                ),
                RsListTile(
                  key: const Key('contact_info_report'),
                  leadingIcon: Icons.flag_outlined,
                  title: 'إبلاغ',
                  subtitle: 'بيتبعت لفريق المراجعة',
                  onTap: () => _explain(
                    'إبلاغ',
                    'لو الحساب ده بيضايقك، احظره الأول — الإبلاغ لوحده مش '
                        'بيمنعه يبعتلك.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.u24),
          ],
        ),
      ),
    );
  }
}

/// مقاسات صفحة جهة الاتصال. الصورة ١١٠ زي واتساب أندرويد.
abstract final class ContactInfoMetrics {
  static const double avatar = 55;
}
