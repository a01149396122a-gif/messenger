/// تغيير صورة بروفايل أو صورة جروب وصل من الـ realtime.
///
/// واحد من [uid] أو [chatId] بيكون متملي:
/// - [uid]: صورة بروفايل مستخدم اتغيرت ([path] ممكن يكون null = الصورة اتشالت).
/// - [chatId]: صورة جروب اتغيرت.
class AvatarUpdate {
  const AvatarUpdate.user(this.uid, this.path) : chatId = null;
  const AvatarUpdate.chat(this.chatId, this.path) : uid = null;

  final String? uid;
  final String? chatId;
  final String? path;

  @override
  String toString() => uid != null
      ? 'AvatarUpdate(user: $uid, path: $path)'
      : 'AvatarUpdate(chat: $chatId, path: $path)';
}
