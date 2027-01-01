/// قرار «نمسح بيانات الحساب من الجهاز ولا لأ».
///
/// الفرق بين «مفيش مستخدم» و«مفيش جلسة لسه»: وقت الإقلاع على الويب الجلسة
/// بترجع بعد أول فريم، فـ`currentUser` بيبقى null والتطبيق لسه **مش عارف**
/// حالته. الاعتماد على `user == null` لوحده كان بينفّذ تنضيف الخروج في كل
/// إقلاع: `Outbox.clearAll()` بتمسح كل الرسايل المستنية، و
/// `LocalMessageStore.clearAllUsers()` و`ChatListCache.clearAll()` بيفضّوا
/// الكاش — يعني كل reload بيمحو شغل المستخدم.
///
/// المسح مشروع في حالتين بس:
///   - كان فيه مستخدم في الجلسة دي وبقى null (خروج حقيقي).
///   - المستخدم داس خروج بنفسه (`signingOutManually`).
bool shouldWipeAccountData({
  required bool hadUser,
  required bool signingOutManually,
}) =>
    hadUser || signingOutManually;
