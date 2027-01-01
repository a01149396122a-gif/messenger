import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/auth_service.dart';
import '../../data/app_lock_service.dart';
import '../../data/auto_download_settings.dart';
import '../../data/chat_lock_store.dart';
import '../../data/chat_repository.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/design.dart';
import '../chats/chat_favourites_store.dart';
import '../common/user_avatar.dart';
import '../settings/data_storage_screen.dart';
import '../settings/settings_widgets.dart';
import 'media_gallery_screen.dart';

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

  /// مفتاح العرض المحلي الوحيد اللي لسه بيتحفظ هنا. القفل والمفضلة ليهم
  /// مخازن مشتركة ([ChatLockStore] و[ChatFavouritesStore]) لأن القايمة
  /// نفسها بتقرا منهم — مفتاح محلي هنا كان بيخلي الشاشة تتغير والقايمة لأ.
  static const String _mediaVisibleKey = 'chat_media_visible_v1';

  bool _locked = false;
  bool _favorite = false;
  bool _mediaVisible = true;
  bool _settingsLoaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocalSettings());
    // السطر بيعرض مدة الاختفاء من النسخة اللي جاية مع الشاشة؛ لو دي قديمة
    // (محادثة جديدة مثلًا) بيعرض «مقفولة» والرسايل فعلًا بتختفي.
    unawaited(_refreshDisappearing());
  }

  /// مدة الاختفاء الحقيقية من السيرفر — الفشل مش بيمنع الشاشة، القيمة
  /// اللي معانا هي اللي بتفضل معروضة.
  Future<void> _refreshDisappearing() async {
    try {
      final fresh = await widget.repository.loadChat(widget.chat.id);
      final seconds = fresh?.disappearingSeconds;
      if (!mounted || seconds == null || seconds == _seconds) return;
      setState(() => _seconds = seconds);
    } catch (_) {
      // شبكة أو صلاحيات: القيمة القديمة هي اللي بتتعرض.
    }
  }

  Future<void> _loadLocalSettings() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await AutoDownloadSettings.instance.load();
      await ChatLockStore.instance.load();
      await ChatFavouritesStore.instance.load();
      if (!mounted) return;
      setState(() {
        _locked = ChatLockStore.instance.contains(widget.chat.id);
        _favorite = ChatFavouritesStore.instance.contains(widget.chat.id);
        _mediaVisible = prefs.getBool(_mediaVisibleKey) ?? true;
        _settingsLoaded = true;
      });
    } catch (_) {
      // مفيش تخزين (اختبار/منصة غريبة): الشاشة بتفضل شغالة بالقيم الافتراضية.
      if (mounted) setState(() => _settingsLoaded = true);
    }
  }

  Future<void> _setBool(String key, bool value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // الحفظ فشل: الحالة على الشاشة اتغيّرت بالفعل، والسطر ده بيمنع
      // انهيار الشاشة في بيئة من غير تخزين.
    }
  }

  /// صف بمفتاح تشغيل/إيقاف (زي واتساب: المفتاح على الطرف).
  Widget _toggleRow({
    required Key key,
    required IconData icon,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    Color? titleColor,
  }) {
    return RsListTile(
      key: key,
      leadingIcon: icon,
      title: title,
      subtitle: subtitle,
      titleStyle: titleColor == null ? null : TextStyle(color: titleColor),
      trailing: Switch(
        value: value,
        onChanged: _settingsLoaded ? onChanged : null,
      ),
      onTap: _settingsLoaded ? () => onChanged(!value) : null,
    );
  }

  /// ورقة شرح صغيرة: للصفوف اللي بتشرح حالة مش إعداد بتتغيّر.
  void _explain(String title, String body) {
    showAppSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u20, Space.u4, Space.u20, Space.u20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: context.typography.pageTitle),
              const SizedBox(height: Space.u8),
              Text(
                body,
                style: context.typography.body
                    .copyWith(color: context.colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClear() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('مسح محتوى الدردشة؟'),
        content: const Text('كل الرسايل هتتشال من المحادثة دي عندك. '
            'مش بترجع تاني.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error),
            child: const Text('امسح'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.clearChat(widget.chat.id);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('اتمسح محتوى الدردشة')),
      );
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

  Future<void> _pickDisappearing() async {
    if (_busy) return;
    final int? picked = await showAppSheet<int>(
      context: context,
      showDragHandle: true,
      scrollBody: false,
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
            // مجموعة الوسائط والتخزين — زي واتساب بالترتيب.
            RsSection(
              children: <Widget>[
                RsListTile(
                  key: const Key('chat_info_media'),
                  leadingIcon: Icons.perm_media_outlined,
                  title: 'وسائط وروابط ومستندات',
                  onTap: () => Navigator.of(context).push(
                    ChatMediaGalleryScreen.route(
                      repository: widget.repository,
                      chatId: widget.chat.id,
                      chatTitle: _title,
                    ),
                  ),
                ),
                RsListTile(
                  key: const Key('chat_info_storage'),
                  leadingIcon: Icons.storage_outlined,
                  title: 'إدارة مساحة التخزين',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DataStorageScreen(
                        repository: widget.repository,
                      ),
                    ),
                  ),
                ),
                _toggleRow(
                  key: const Key('chat_info_media_visible'),
                  icon: Icons.visibility_outlined,
                  title: 'إمكانية رؤية الوسائط',
                  value: _mediaVisible,
                  onChanged: (bool v) {
                    setState(() => _mediaVisible = v);
                    unawaited(_setBool(_mediaVisibleKey, v));
                  },
                ),
              ],
            ),
            const SizedBox(height: Space.u8),
            // مجموعة الخصوصية: الاختفاء والقفل والتشفير.
            RsSection(
              children: <Widget>[
                RsListTile(
                  key: const Key('chat_info_disappearing'),
                  leadingIcon: Icons.timer_outlined,
                  title: 'الرسائل ذاتية الاختفاء',
                  subtitle: _seconds == 0
                      ? 'مقفولة'
                      : 'الرسائل تختفي بعد ${disappearingLabel(_seconds)}',
                  trailing: _busy
                      ? const SizedBox(
                          width: Sizes.iconSm,
                          height: Sizes.iconSm,
                          child: CircularProgressIndicator(
                            strokeWidth: Sizes.spinnerStroke,
                          ),
                        )
                      : null,
                  onTap: _busy ? null : _pickDisappearing,
                ),
                _toggleRow(
                  key: const Key('chat_info_lock'),
                  icon: Icons.lock_outline_rounded,
                  title: 'قفل الدردشة',
                  subtitle: 'تختفي من الشاشة الرئيسية وتتفتح بالرقم السري',
                  value: _locked,
                  onChanged: (bool v) {
                    setState(() => _locked = v);
                    unawaited(ChatLockStore.instance.setLocked(
                        widget.chat.id, v));
                    // القفل بيخفي المحادثة، والحماية الحقيقية هي رقم قفل
                    // التطبيق. من غير رقم، أي حد فاتح الموبايل بيفتحها.
                    if (v && !AppLockService.instance.hasPin) {
                      _explain(
                        'قفل الدردشة',
                        'المحادثة هتختفي من القايمة الرئيسية، وهتلاقيها تحت '
                            '«المحادثات المقفولة». عشان القفل يمنع حد غيرك، '
                            'فعّل قفل التطبيق برقم سري من الإعدادات.',
                      );
                    }
                  },
                ),
                RsListTile(
                  key: const Key('chat_info_encryption'),
                  leadingIcon: Icons.verified_user_outlined,
                  title: 'تشفير النقل',
                  // subtitle اتشال: «إيقاف التشفير» كانت بتوحي بتحكم
                  // مفيش، والضغط بيعرض توضيح بس.
                  onTap: () => _explain(
                    'التشفير',
                    // «ومحدش بيقدر يقراها غيرك انت والطرف التاني» ادعاء
                    // تشفير طرف-لطرف، والتطبيق مش كده: الرسايل متخزّنة على
                    // السيرفر. اللي صح هو تشفير النقل (TLS).
                    'رسايل المحادثة دي متشفّرة أثناء النقل بين جهازك '
                        'والسيرفر (TLS).',
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.u8),
            // مجموعة الأدوات.
            RsSection(
              children: <Widget>[
                _toggleRow(
                  key: const Key('chat_info_translate'),
                  icon: Icons.translate_rounded,
                  title: 'ترجمة الرسائل',
                  value: false,
                  onChanged: (_) => _explain(
                    'ترجمة الرسائل',
                    'الترجمة لسه مش متاحة في النسخة دي — هتيجي في تحديث '
                        'جاي. مفيش رسالة بتتبعت لمترجم دلوقتي.',
                  ),
                ),
                RsListTile(
                  key: const Key('chat_info_favorite'),
                  leadingIcon: _favorite
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  title: 'إضافة إلى المفضلة',
                  subtitle: _favorite ? 'في المفضلة' : null,
                  onTap: () {
                    final bool next = !_favorite;
                    setState(() => _favorite = next);
                    // نفس المخزن اللي شريحة «المفضلة» بتفلتر عليه.
                    unawaited(
                        ChatFavouritesStore.instance.toggle(widget.chat.id));
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(
                        content:
                            Text(next ? 'اتضافت للمفضلة' : 'اتشالت من المفضلة'),
                      ),
                    );
                  },
                ),
                RsListTile(
                  key: const Key('chat_info_clear'),
                  leadingIcon: Icons.delete_outline_rounded,
                  title: 'مسح محتوى الدردشة',
                  isDestructive: true,
                  onTap: _busy ? null : () => unawaited(_confirmClear()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
