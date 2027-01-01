/// نسخة غير-ويب: مفيش Notification API، فكل حاجة بترجّع false بهدوء.
bool get supported => false;

String get permission => 'unsupported';

Future<String> requestPermission() async => 'unsupported';

bool show({
  required String title,
  required String body,
  String? tag,
  void Function()? onClick,
}) =>
    false;

void setTitle(String title) {}
