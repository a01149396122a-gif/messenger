# قواعد R8 للتطبيق.
#
# المبدأ: بنمسك بس اللي بيتنادى بالاسم من الـnative أو بالـreflection.
# مكتبات زي Firebase وAndroidX وPlay Services بتيجي بقواعدها جوه الـAAR،
# فمش محتاجين نكررها هنا.

# ── محرّك Flutter ────────────────────────────────────────────────────────
# كلاسات المحرّك بتتنادى من كود C++ بالاسم، وأي تشويش عليها بيكسر التطبيق
# من غير أي رسالة مفهومة.
-keep class io.flutter.** { *; }

# أي كلاس فيه دوال native لازم يفضل باسمه الأصلي، وإلا الربط بيفشل.
-keepclasseswithmembernames class * {
    native <methods>;
}

# ── إضافات بتتنادى من كود أصلي أو بالـreflection ─────────────────────────
# flutter_webrtc + WebRTC (المكالمات الصوتية)
-keep class com.cloudwebrtc.webrtc.** { *; }
-keep class org.webrtc.** { *; }
-keep class com.twilio.** { *; }

# flutter_callkit_incoming (شاشة المكالمة الواردة)
-keep class com.hiennv.flutter_callkit_incoming.** { *; }

# flutter_local_notifications (موديلات بتتقرأ بالـreflection)
-keep class com.dexterous.** { *; }

# record (تسجيل الصوت) / audio_waveforms / just_audio
-keep class com.llfbandit.** { *; }
-keep class com.simform.** { *; }
-keep class com.ryanheise.** { *; }

# flutter_foreground_task (الخدمة اللي في المانيفست بالاسم)
-keep class com.pravera.** { *; }

# file_picker / image_picker / flutter_image_compress / video_player
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class com.fluttercandies.** { *; }
-keep class io.flutter.plugins.videoplayer.** { *; }

# flutter_contacts
-keep class co.quis.** { *; }

# MainActivity بتتسجّل في المانيفست باسمها
-keep class com.abdullah.messenger.MainActivity { *; }

# مكتبات بتشتكي من كلاسات اختيارية مش موجودة، والتحذير مش خطأ
# R8 بيقف عند أي كلاس ناقص. Flutter's embedding بيشاور على Play Core
# (deferred components) اللي إحنا مش بنستخدمه، فالكلاسات دي مش موجودة
# أصلًا في المشروع.
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**

-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
-dontwarn javax.annotation.**
