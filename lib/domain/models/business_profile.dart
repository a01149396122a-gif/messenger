/// بيانات الحساب التجاري (patch_172: جدول `business_profiles`).
///
/// صف واحد لكل حساب، والقراءة عامة (الكارت في المحادثة بيقراه لأي حد)،
/// والكتابة لصاحب الحساب بس. [isVerified] **مش** بيتكتب من العميل: تريجر
/// على السيرفر بيرفض أي تغيير فيه من غير service_role، فالحقل هنا للعرض
/// بس — ومفيش أي مسار في التطبيق بيبعته في الحفظ.
class BusinessProfile {
  const BusinessProfile({
    required this.userId,
    this.businessName = '',
    this.category = '',
    this.description = '',
    this.hours = const <String, dynamic>{},
    this.address = '',
    this.website = '',
    this.phone,
    this.isVerified = false,
  });

  final String userId;
  final String businessName;
  final String category;
  final String description;

  /// ساعات العمل كـ jsonb: إما `{'daily': '٠٩:٠٠ - ٢٢:٠٠'}` أو يوم بيوم.
  final Map<String, dynamic> hours;
  final String address;
  final String website;

  /// الرقم العام (E.164) — null يعني النشاط مش ناشر رقم.
  final String? phone;

  /// شارة التوثيق. إدارية، للعرض بس.
  final bool isVerified;

  bool get isEmpty => businessName.trim().isEmpty;

  /// ساعات العمل كسطور للعرض: «يوم: ساعات».
  List<String> get hourLines {
    final List<String> lines = <String>[];
    for (final MapEntry<String, dynamic> entry in hours.entries) {
      final String value = '${entry.value ?? ''}'.trim();
      if (value.isEmpty) continue;
      final String key = entry.key.trim();
      lines.add(key.isEmpty || key == 'daily' ? value : '$key: $value');
    }
    return lines;
  }

  static String _text(Object? value) => value is String ? value.trim() : '';

  factory BusinessProfile.fromMap(Map<String, dynamic> map) => BusinessProfile(
        userId: _text(map['user_id']),
        businessName: _text(map['business_name']),
        category: _text(map['category']),
        description: _text(map['description']),
        hours: map['hours'] is Map
            ? Map<String, dynamic>.from(map['hours'] as Map)
            : const <String, dynamic>{},
        address: _text(map['address']),
        website: _text(map['website']),
        phone: _text(map['phone']).isEmpty ? null : _text(map['phone']),
        isVerified: map['is_verified'] == true,
      );

  /// للكتابة على السيرفر — من غير `is_verified` عن قصد (العميل مش بيملكه).
  Map<String, dynamic> toWriteMap() => <String, dynamic>{
        'user_id': userId,
        'business_name': businessName.trim(),
        'category': category.trim(),
        'description': description.trim(),
        'hours': hours,
        'address': address.trim(),
        'website': website.trim(),
        'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
      };

  BusinessProfile copyWith({
    String? businessName,
    String? category,
    String? description,
    Map<String, dynamic>? hours,
    String? address,
    String? website,
    String? phone,
    bool clearPhone = false,
  }) =>
      BusinessProfile(
        userId: userId,
        businessName: businessName ?? this.businessName,
        category: category ?? this.category,
        description: description ?? this.description,
        hours: hours ?? this.hours,
        address: address ?? this.address,
        website: website ?? this.website,
        phone: clearPhone ? null : (phone ?? this.phone),
        isVerified: isVerified,
      );
}
