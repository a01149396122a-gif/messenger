/// إعدادات الخصوصية — نفس أسماء القيم اللي في قاعدة البيانات
/// (`privacy_settings`)، عشان اللي في الواجهة واللي على السيرفر ما يختلفوش.
library;

/// مين يشوف الحاجة: الكل / أصحابي / محدش.
enum PrivacyScope { everyone, contacts, nobody }

/// القيمة اللي بتتخزن في العمود.
String privacyScopeToDb(PrivacyScope scope) => scope.name;

PrivacyScope privacyScopeFromDb(Object? raw) {
  switch (raw) {
    case 'contacts':
      return PrivacyScope.contacts;
    case 'nobody':
      return PrivacyScope.nobody;
    case 'everyone':
    default:
      return PrivacyScope.everyone;
  }
}

String privacyScopeLabel(PrivacyScope scope) {
  switch (scope) {
    case PrivacyScope.everyone:
      return 'الكل';
    case PrivacyScope.contacts:
      return 'أصحابي';
    case PrivacyScope.nobody:
      return 'محدش';
  }
}

/// سطر «مين هيشوف الحالة» اللي بيتعرض في شاشة النشر قبل ما المستخدم ينشر.
///
/// نفس القيم اللي في `privacy_settings.status`؛ أي قيمة غير معروفة بترجّع
/// null عشان السطر ما يتعرضش بدل ما يقول حاجة غلط.
String? statusAudienceLabel(String raw) {
  switch (raw) {
    case 'everyone':
      return 'الحالة هتظهر لكل اللي بينك وبينهم محادثة';
    case 'contacts':
      // القاعدة قائمة يديرها المستخدم بنفسه، مش قائمة جهات الاتصال:
      // قبل كده كان بيقرا إن حالته هتوصل لأصحابه وهو لسه ما اختارش حد،
      // وينشر وما حدش يشوف حاجة.
      return 'الحالة هتظهر للناس اللي تختارهم بنفسك في القائمة';
    case 'nobody':
      return 'الحالة مش هتظهر لحد غيرك';
    default:
      return null;
  }
}

/// الشبكات اللي التحميل التلقائي للميديا بيشتغل عليها.
enum MediaNetwork { wifi, mobile, roaming }

String mediaNetworkLabel(MediaNetwork network) {
  switch (network) {
    case MediaNetwork.wifi:
      return 'واي فاي';
    case MediaNetwork.mobile:
      return 'بيانات الموبايل';
    case MediaNetwork.roaming:
      return 'تجوال';
  }
}

MediaNetwork? mediaNetworkFromDb(String raw) {
  for (final network in MediaNetwork.values) {
    if (network.name == raw) return network;
  }
  return null;
}

/// صف `privacy_settings` بتاع المستخدم.
class PrivacySettings {
  const PrivacySettings({
    this.lastSeen = PrivacyScope.everyone,
    this.profilePhoto = PrivacyScope.everyone,
    this.about = PrivacyScope.everyone,
    this.status = PrivacyScope.everyone,
    this.groupsAdd = PrivacyScope.everyone,
    this.hasGroupsAdd = false,
    this.readReceipts = true,
    this.defaultDisappearingSeconds = 0,
    this.hasDefaultDisappearing = false,
    this.mediaAutoDownload = const <MediaNetwork>{...MediaNetwork.values},
  });

  /// Keep the existing download behavior until the user changes it.
  static const PrivacySettings defaults = PrivacySettings();

  final PrivacyScope lastSeen;
  final PrivacyScope profilePhoto;
  final PrivacyScope about;
  final PrivacyScope status;

  /// مين يقدر يضيفني لمجموعة: الكل / أصحابي / محدش.
  ///
  /// السيرفر هو اللي بينفّذ (`can_add_to_group` في patch_135) — العميل
  /// بيحفظ الاختيار ويعرضه بس.
  final PrivacyScope groupsAdd;

  /// هل السيرفر بيرجّع عمود `groups_add` فعلًا؟
  ///
  /// `false` معناها إن SQL بتاع الإعداد ده لسه مااتطبّقش — والشاشة بتخفي
  /// الصف بدل ما تعرض صف بيفشل لما المستخدم يغيّره.
  final bool hasGroupsAdd;

  /// false = علامة "تمت القراءة" مش بتتبعت للطرف التاني.
  final bool readReceipts;

  /// مدة اختفاء الرسايل الافتراضية للمحادثات الجديدة.
  ///
  /// 0 = مقفولة. القيم المقبولة في السيرفر: 0 / 86400 / 604800 / 7776000.
  /// بتتطبق وقت إنشاء المحادثة، والمحادثات الموجودة مابتتأثرش.
  final int defaultDisappearingSeconds;

  /// هل السيرفر بيرجّع عمود `default_disappearing_seconds` فعلًا؟
  ///
  /// `false` معناها إن patch_132 لسه مااتطبّقش — والشاشة بتخفي الصف بدل
  /// ما تعرض صف بيفشل عند الحفظ.
  final bool hasDefaultDisappearing;

  /// الشبكات اللي الميديا بتتنزّل عليها لوحدها.
  final Set<MediaNetwork> mediaAutoDownload;

  factory PrivacySettings.fromMap(Map<String, dynamic> map) {
    final rawNetworks = map['media_auto_download'];
    final networks = <MediaNetwork>{};
    if (rawNetworks is List) {
      for (final item in rawNetworks) {
        final network = mediaNetworkFromDb('$item');
        if (network != null) networks.add(network);
      }
    }
    return PrivacySettings(
      lastSeen: privacyScopeFromDb(map['last_seen']),
      profilePhoto: privacyScopeFromDb(map['profile_photo']),
      about: privacyScopeFromDb(map['about']),
      status: privacyScopeFromDb(map['status']),
      groupsAdd: privacyScopeFromDb(map['groups_add']),
      hasGroupsAdd: map.containsKey('groups_add'),
      readReceipts: (map['read_receipts'] as bool?) ?? true,
      defaultDisappearingSeconds:
          (map['default_disappearing_seconds'] as num?)?.toInt() ?? 0,
      hasDefaultDisappearing: map.containsKey('default_disappearing_seconds'),
      mediaAutoDownload: rawNetworks == null
          ? const <MediaNetwork>{...MediaNetwork.values}
          : networks,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'last_seen': privacyScopeToDb(lastSeen),
        'profile_photo': privacyScopeToDb(profilePhoto),
        'about': privacyScopeToDb(about),
        'status': privacyScopeToDb(status),
        'groups_add': privacyScopeToDb(groupsAdd),
        'read_receipts': readReceipts,
        'default_disappearing_seconds': defaultDisappearingSeconds,
        'media_auto_download':
            mediaAutoDownload.map((network) => network.name).toList()..sort(),
      };

  PrivacySettings copyWith({
    PrivacyScope? lastSeen,
    PrivacyScope? profilePhoto,
    PrivacyScope? about,
    PrivacyScope? status,
    PrivacyScope? groupsAdd,
    bool? hasGroupsAdd,
    bool? readReceipts,
    int? defaultDisappearingSeconds,
    bool? hasDefaultDisappearing,
    Set<MediaNetwork>? mediaAutoDownload,
  }) =>
      PrivacySettings(
        lastSeen: lastSeen ?? this.lastSeen,
        profilePhoto: profilePhoto ?? this.profilePhoto,
        about: about ?? this.about,
        status: status ?? this.status,
        groupsAdd: groupsAdd ?? this.groupsAdd,
        hasGroupsAdd: hasGroupsAdd ?? this.hasGroupsAdd,
        readReceipts: readReceipts ?? this.readReceipts,
        defaultDisappearingSeconds:
            defaultDisappearingSeconds ?? this.defaultDisappearingSeconds,
        hasDefaultDisappearing:
            hasDefaultDisappearing ?? this.hasDefaultDisappearing,
        mediaAutoDownload: mediaAutoDownload ?? this.mediaAutoDownload,
      );

  /// وصف مختصر للتحميل التلقائي: "واي فاي" / "واي فاي وبيانات الموبايل" / "مقفول".
  String get autoDownloadLabel {
    if (mediaAutoDownload.isEmpty) return 'مقفول';
    final ordered = <MediaNetwork>[
      for (final network in MediaNetwork.values)
        if (mediaAutoDownload.contains(network)) network,
    ];
    return ordered.map(mediaNetworkLabel).join(' و');
  }

  bool get hasAutoDownload => mediaAutoDownload.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is PrivacySettings &&
      other.lastSeen == lastSeen &&
      other.profilePhoto == profilePhoto &&
      other.about == about &&
      other.status == status &&
      other.readReceipts == readReceipts &&
      // الحقول دي كانت ناقصة من المقارنة: إعدادات «من يقدر يضيفني
      // للمجموعات» و«مدة اختفاء الرسايل الافتراضية» ما كانش تغييرها
      // بيعتبر تغيير، فالحفظ بيتخطى والشاشة بتفضل بقيمة قديمة.
      other.groupsAdd == groupsAdd &&
      other.hasGroupsAdd == hasGroupsAdd &&
      other.defaultDisappearingSeconds == defaultDisappearingSeconds &&
      other.hasDefaultDisappearing == hasDefaultDisappearing &&
      other.autoDownloadLabel == autoDownloadLabel;

  @override
  int get hashCode => Object.hash(
        lastSeen,
        profilePhoto,
        about,
        status,
        readReceipts,
        groupsAdd,
        hasGroupsAdd,
        defaultDisappearingSeconds,
        hasDefaultDisappearing,
        autoDownloadLabel,
      );
}
