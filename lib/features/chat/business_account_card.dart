import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../design/app_errors.dart';
import '../../design/app_motion.dart';
import '../../design/ltr_text.dart';
import '../../domain/models/business_profile.dart';
import '../../domain/models/chat_summary.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import '../contacts/contacts_store.dart';

/// كارت الحساب التجاري في أول المحادثة (ك-٤ في مرجع التصميم، وبيانات
/// patch_172).
///
/// الفرق عن درج جهة الاتصال العادية: مفيش أزرار مكالمة ولا فيديو (الحساب
/// التجاري مالوش مكالمات)، ومفيش «وسائط وروابط ومستندات» — بيانات النشاط
/// وأزرار. الكارت **جوه** المحادثة وبيتحرك مع السكرول، مش درج.
///
/// البيانات نوعين: الهيدر (الاسم + الشارة + الرقم) جاي مع قايمة الأعضاء
/// فبيظهر فورًا، والتفاصيل (الفئة/الوصف/العنوان/الموقع/الساعات) بتتقري
/// من `business_profiles` عند الفتح — فالكارت مش بيستنى شبكة عشان يبان.
class BusinessAccountCard extends StatefulWidget {
  const BusinessAccountCard({
    super.key,
    required this.member,
    required this.repository,
    required this.blocked,
    required this.onOpenProfile,
    required this.onBlock,
  });

  final ChatMemberInfo member;
  final ChatRepository repository;

  /// الطرف التاني محظور عندي؟ بيغيّر نص زرار الحظر.
  final bool blocked;

  final VoidCallback onOpenProfile;
  final VoidCallback onBlock;

  @override
  State<BusinessAccountCard> createState() => _BusinessAccountCardState();
}

class _BusinessAccountCardState extends State<BusinessAccountCard> {
  BusinessProfile? _profile;
  bool _inContacts = false;
  bool _busy = false;

  String? get _phone {
    final String raw = (widget.member.businessPhone ?? '').trim();
    return raw.isEmpty ? null : raw;
  }

  String get _name {
    final String business = (widget.member.businessName ?? '').trim();
    if (business.isNotEmpty) return business;
    return widget.member.businessDisplayName;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final BusinessProfile? profile =
          await widget.repository.businessProfile(widget.member.userId);
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (_) {
      // التفاصيل الزيادة مش شرط لعرض الكارت: الهيدر جاي مع قايمة الأعضاء.
    }
    await _loadContactState();
  }

  Future<void> _loadContactState() async {
    final String? phone = _phone;
    if (phone == null) return;
    try {
      final List<AppContact> contacts = await ContactsStore.instance.load();
      if (!mounted) return;
      setState(() {
        _inContacts = contacts.any((AppContact c) => c.phone == phone);
      });
    } catch (_) {
      // دفتر جهات الاتصال محلي: فشل قراءته ما بيكسرش الكارت.
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addToContacts() async {
    final String? phone = _phone;
    if (phone == null || _busy) return;
    setState(() => _busy = true);
    try {
      final bool added = await ContactsStore.instance.add(
        AppContact(
          id: 'business-${widget.member.userId}',
          name: _name,
          phone: phone,
          // مش من دفتر الجهاز — جهة اتصال كتبها المستخدم من التطبيق.
          onDevice: false,
        ),
      );
      if (!mounted) return;
      setState(() => _inContacts = true);
      _toast(added ? 'اتضاف في جهات الاتصال' : 'الرقم موجود عندك بالفعل');
    } catch (error) {
      if (mounted) _toast(AppErrors.humanize(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSafetyTools() async {
    await showAppSheet<void>(
      context: context,
      backgroundColor: context.colors.card,
      constraints: const BoxConstraints(maxWidth: Layout.maxWidthSheet),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.u20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.verified_user_outlined,
                      color: context.colors.primary, size: Sizes.iconMd),
                  const SizedBox(width: Space.u8),
                  Text('أدوات الأمان', style: context.typography.chatTitle),
                ],
              ),
              const SizedBox(height: Space.u12),
              Text(
                // «مشفرة تمامًا بين الطرفين» وعد E2E، والرسايل مش E2E:
                // بتتحفظ على السيرفر والقراءة متحكمة بـRLS بس. الصح إن
                // اللي بيننا وبين السيرفر متشفّر أثناء النقل.
                'رسايل ومكالمات $_name بتوصل مشفّرة أثناء النقل.',
                style: context.typography.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
              const SizedBox(height: Space.u16),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('تمام'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// سطر تفاصيل: أيقونة + نص، وبيفضل مخفي لو القيمة فاضية.
  Widget _detail(BuildContext context, IconData icon, String value,
      {bool ltr = false}) {
    final TextStyle style = context.typography.body.copyWith(
      color: context.colors.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.only(top: Space.u6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: Sizes.iconSm, color: context.colors.textSecondary),
          const SizedBox(width: Space.u8),
          Expanded(
            child: ltr
                ? LtrText(value, maxLines: 2, style: style)
                : Text(value, style: style),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ChatMemberInfo member = widget.member;
    final String? phone = _phone;
    final BusinessProfile? profile = _profile;
    final String category = (profile?.category ?? '').trim();
    final String description = (profile?.description ?? '').trim();
    final String address = (profile?.address ?? '').trim();
    final String website = (profile?.website ?? '').trim();
    final List<String> hours = profile?.hourLines ?? const <String>[];
    final bool verified = member.isVerified || (profile?.isVerified ?? false);
    final bool hasDetails = category.isNotEmpty ||
        description.isNotEmpty ||
        address.isNotEmpty ||
        website.isNotEmpty ||
        hours.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.u12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(Corners.medium),
          border: Border.all(color: context.colors.border),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Corners.medium),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // هيدر أخضر: أفاتار الحساب + الاسم + الشارة + الرقم.
              Container(
                color: context.colors.primary,
                padding: const EdgeInsets.all(Space.u12),
                child: Row(
                  children: <Widget>[
                    UserAvatar(
                      uid: member.userId,
                      name: _name,
                      path: member.avatarUrl,
                      radius: Space.u20,
                    ),
                    const SizedBox(width: Space.u12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  _name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.typography.listTitle.copyWith(
                                    color: context.colors.onPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (verified) ...<Widget>[
                                const SizedBox(width: Space.u4),
                                Icon(
                                  Icons.verified,
                                  size: Sizes.iconSm,
                                  color: context.colors.onPrimary,
                                ),
                              ],
                            ],
                          ),
                          if (phone != null)
                            LtrText(
                              phone,
                              maxLines: 1,
                              style: context.typography.caption.copyWith(
                                color: context.colors.onPrimary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Space.u12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      _name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle.copyWith(
                        color: context.colors.textPrimary,
                      ),
                    ),
                    Text(
                      category.isEmpty ? 'حساب تجاري' : 'حساب تجاري · $category',
                      style: context.typography.caption.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                    if (description.isNotEmpty)
                      _detail(context, Icons.info_outline, description),
                    if (address.isNotEmpty)
                      _detail(context, Icons.place_outlined, address),
                    if (website.isNotEmpty)
                      _detail(context, Icons.public, website, ltr: true),
                    if (hours.isNotEmpty)
                      _detail(context, Icons.schedule, hours.join(' · ')),
                    if (!hasDetails && _profile == null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.u6),
                        child: Text(
                          'بيانات النشاط مش متاحة دلوقتي',
                          style: context.typography.caption.copyWith(
                            color: context.colors.textDisabled,
                          ),
                        ),
                      ),
                    const SizedBox(height: Space.u8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: _openSafetyTools,
                        icon: const Icon(Icons.shield_outlined,
                            size: Sizes.iconSm),
                        label: const Text('أدوات الأمان'),
                        style: TextButton.styleFrom(
                          foregroundColor: context.colors.primary,
                          minimumSize: const Size(0, Sizes.pillButton),
                          padding:
                              const EdgeInsets.symmetric(horizontal: Space.u8),
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.u4),
                    if (phone != null) ...<Widget>[
                      _PillButton(
                        label: _inContacts
                            ? 'في جهات الاتصال'
                            : 'إضافة إلى جهات الاتصال',
                        color: _inContacts
                            ? context.colors.textSecondary
                            : context.colors.primary,
                        onPressed:
                            _inContacts || _busy ? null : _addToContacts,
                      ),
                      const SizedBox(height: Space.u8),
                    ],
                    _PillButton(
                      label: 'ملف شخصي',
                      color: context.colors.primary,
                      onPressed: widget.onOpenProfile,
                    ),
                    const SizedBox(height: Space.u8),
                    _PillButton(
                      label: widget.blocked ? 'إلغاء الحظر' : 'حظر',
                      color: context.colors.danger,
                      onPressed: widget.onBlock,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// زر pill بعرض الكارت: ارتفاع ٤٠، استدارة كاملة، إطار ١px زي ك-٤.
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: Sizes.pillButton,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: context.colors.border),
          shape: const StadiumBorder(),
          textStyle: context.typography.button.copyWith(
            fontSize: ChatTypography.businessButtonSize,
            fontWeight: FontWeight.w400,
          ),
          padding: const EdgeInsets.symmetric(horizontal: Space.u12),
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
