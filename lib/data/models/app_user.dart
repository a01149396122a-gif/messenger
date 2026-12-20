/// مستخدم من جدول profiles.
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.onboarded = false,
    this.phoneHash,
  });

  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;

  /// false = لسه ما اختارش اسم المستخدم (اللي في الصف اسم مؤقت).
  final bool onboarded;

  /// SHA-256 لرقم الموبايل، أو null لو مش مربوط. الرقم نفسه مش موجود.
  final String? phoneHash;

  String get initial {
    final name = displayName.trim();
    if (name.isEmpty) return '?';
    return name.substring(0, 1);
  }

  factory AppUser.fromMap(Map<String, dynamic> map) => AppUser(
        id: map['id'] as String,
        username: (map['username'] as String?) ?? '',
        displayName: (map['display_name'] as String?) ?? '',
        avatarUrl: map['avatar_url'] as String?,
        onboarded: (map['onboarded'] as bool?) ?? false,
        phoneHash: map['phone_hash'] as String?,
      );
}
