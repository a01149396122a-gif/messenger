/// بطاقة بروفايل جاية من الدالة `readable_profile_card` على السيرفر.
///
/// كل حقل حساس (آخر ظهور / الصورة / النبذة) بيرجع null لو صاحبه قافله عني،
/// وعشان كده الشاشة مبتقررش بنفسها — هي بس بتعرض اللي وصلها. الفرق بين
/// "مفيش قيمة" و"مش مسموح تشوفها" محفوظ في حقول canSee عشان الواجهة تقول
/// "مخفي" بدل ما تبان فاضية.
class ProfileCard {
  const ProfileCard({
    required this.id,
    required this.username,
    required this.displayName,
    this.about,
    this.lastSeenAt,
    this.canSeeAbout = true,
    this.canSeePhoto = true,
    this.canSeeLastSeen = true,
  });

  final String id;
  final String username;
  final String displayName;

  /// النبذة، أو null لو مخفية/فاضية.
  final String? about;

  final DateTime? lastSeenAt;

  final bool canSeeAbout;
  final bool canSeePhoto;
  final bool canSeeLastSeen;

  factory ProfileCard.fromMap(Map<String, dynamic> map) => ProfileCard(
        id: (map['id'] ?? '') as String,
        username: (map['username'] as String?) ?? '',
        displayName: (map['display_name'] as String?) ?? '',
        about: map['about'] as String?,
        lastSeenAt: DateTime.tryParse((map['last_seen_at'] as String?) ?? '')
            ?.toLocal(),
        canSeeAbout: (map['can_see_about'] as bool?) ?? true,
        canSeePhoto: (map['can_see_photo'] as bool?) ?? true,
        canSeeLastSeen: (map['can_see_last_seen'] as bool?) ?? true,
      );
}
