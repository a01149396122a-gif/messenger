# قواعد R8 الإضافية.
#
# Flutter والبلجنز بيجيبوا قواعدهم معاهم في الـAAR، فالقواعد هنا للحاجات
# اللي بتتشال بالغلط وبتتكسر في وقت التشغيل بس (مش في وقت البناء).

# محرك فلاتر وربط البلجنز.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Firebase / Crashlytics: بيقروا أسماء الكلاسات بالـreflection وقت الكراش.
-keepattributes SourceFile,LineNumberTable
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }

# إشعارات محلية: الـreceiver بيتنادى بالاسم من النظام.
-keep class com.dexterous.** { *; }

# WebRTC: JNI بيربط بالاسم.
-keep class org.webrtc.** { *; }
