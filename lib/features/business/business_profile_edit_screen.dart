import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../design/app_errors.dart';
import '../../domain/models/business_profile.dart';
import '../../theme/tokens.dart';

/// تعديل بيانات حسابي التجاري (patch_172).
///
/// الحساب بيبقى تجاري أول ما يحفظ هنا: الصف بيتعمل في `business_profiles`
/// بـ `user_id` بتاعي، ومن اللحظة دي الكارت بيظهر لأي حد بيفتح محادثة
/// معايا (الكارت بيقرا من قايمة الأعضاء).
///
/// الشارة (`is_verified`) مش موجودة في الشاشة عن قصد: السيرفر بيرفض
/// تغييرها من العميل، فحقل للعرض بس في الأعلى.
class BusinessProfileEditScreen extends StatefulWidget {
  const BusinessProfileEditScreen({
    super.key,
    required this.repository,
    required this.userId,
    required this.fallbackName,
  });

  final ChatRepository repository;
  final String userId;

  /// الاسم اللي بيتحط في خانة الاسم لو مفيش بروفايل تجاري لسه.
  final String fallbackName;

  @override
  State<BusinessProfileEditScreen> createState() =>
      _BusinessProfileEditScreenState();
}

class _BusinessProfileEditScreenState extends State<BusinessProfileEditScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _category = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _hours = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _website = TextEditingController();
  final TextEditingController _phone = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  bool _verified = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name.text = widget.fallbackName;
    unawaited(_load());
  }

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    _description.dispose();
    _hours.dispose();
    _address.dispose();
    _website.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final BusinessProfile? profile =
          await widget.repository.businessProfile(widget.userId);
      if (!mounted) return;
      setState(() {
        if (profile != null) {
          _name.text = profile.businessName.isEmpty
              ? widget.fallbackName
              : profile.businessName;
          _category.text = profile.category;
          _description.text = profile.description;
          _hours.text = profile.hourLines.join(' · ');
          _address.text = profile.address;
          _website.text = profile.website;
          _phone.text = profile.phone ?? '';
          _verified = profile.isVerified;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppErrors.humanize(error);
      });
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    if (_busy) return;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      _toast('اسم النشاط مطلوب');
      return;
    }
    final String phone = _phone.text.trim();
    if (phone.isNotEmpty && !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(phone)) {
      _toast('الرقم لازم يكون بصيغة دولية: +20…'); // numerals-lint: ok (صيغة دولية)
      return;
    }
    final String hours = _hours.text.trim();
    setState(() => _busy = true);
    try {
      await widget.repository.saveBusinessProfile(
        BusinessProfile(
          userId: widget.userId,
          businessName: name,
          category: _category.text,
          description: _description.text,
          // ساعات العمل سطر واحد حر: الشكل الحر أصدق من سبعة حقول فارغة،
          // وjsonb بيستوعب التقسيم يوم بيوم بعدين من غير تغيير في الجدول.
          hours: hours.isEmpty
              ? const <String, dynamic>{}
              : <String, dynamic>{'daily': hours},
          address: _address.text,
          website: _website.text,
          phone: phone.isEmpty ? null : phone,
        ),
      );
      if (!mounted) return;
      _toast('اتحفظت بيانات النشاط');
      Navigator.of(context).pop(true);
    } catch (error) {
      _toast(AppErrors.humanize(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool ltr = false,
    int maxLines = 1,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.u12),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        textDirection: ltr ? TextDirection.ltr : null,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الحساب التجاري')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(Space.u16),
              children: <Widget>[
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.u12),
                    child: Text(
                      _error!,
                      style: context.typography.subtitle.copyWith(
                        color: context.colors.danger,
                      ),
                    ),
                  ),
                if (_verified)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.u12),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.verified,
                            size: Sizes.iconSm, color: context.colors.primary),
                        const SizedBox(width: Space.u8),
                        Expanded(
                          child: Text(
                            'حساب موثّق — الشارة بتتدار من إدارة التطبيق.',
                            style: context.typography.caption.copyWith(
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                _field(_name, 'اسم النشاط'),
                _field(_category, 'الفئة', hint: 'مطعم، متجر، خدمة…'),
                _field(_description, 'الوصف', maxLines: 3),
                _field(_hours, 'ساعات العمل', hint: '٠٩:٠٠ - ٢٢:٠٠'),
                _field(_address, 'العنوان'),
                _field(_website, 'الموقع الإلكتروني', ltr: true),
                _field(_phone, 'الرقم العام (اختياري)', ltr: true, hint: '+20…'),
                const SizedBox(height: Space.u8),
                SizedBox(
                  height: Sizes.pillButton,
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(
                            width: Sizes.iconSm,
                            height: Sizes.iconSm,
                            child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
                          )
                        : const Text('حفظ'),
                  ),
                ),
                const SizedBox(height: Space.u12),
                Text(
                  'لما تحفظ، أي حد بيفتح محادثة معاك بيشوف كارت النشاط في '
                  'أول المحادثة: الاسم والفئة والوصف والعنوان والموقع '
                  'والساعات.',
                  style: context.typography.caption.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
    );
  }
}
