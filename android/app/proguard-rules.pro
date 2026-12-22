# قواعد R8.
#
# فلاتر والبلجنز بيجيبوا قواعدهم معاهم جوه الـAAR، واللي هنا بس للحاجات اللي
# بتتشال بالغلط وبتكسر وقت التشغيل مش وقت البناء: JNI، reflection،
# receivers/services بتتنادى بالاسم، وموديلات بتتحوّل لـJSON.
# المكوّنات المعلنة في AndroidManifest محفوظة تلقائياً من AGP، فمش محتاجة keep.

# ---------- محرك فلاتر ----------
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# ---------- WebRTC (flutter_webrtc) ----------
# JNI بيربط بالاسم، والكولباكات بترجع من الـnative للجافا.
-keep class org.webrtc.** { *; }
-keepclassmembers class org.webrtc.** { *; }
-dontwarn org.webrtc.**

# ---------- flutter_callkit_incoming ----------
# الموديلات بتتحوّل لـJSON، والـreceiver/service بيتنادوا بالاسم من النظام.
-keep class com.hiennv.flutter_callkit_incoming.** { *; }
-keepclassmembers class com.hiennv.flutter_callkit_incoming.** { *; }
-keep class com.hiennv.flutter_callkit_incoming.CallkitIncomingBroadcastReceiver { *; }
-keep class com.hiennv.flutter_callkit_incoming.CallkitIncomingService { *; }
-dontwarn com.hiennv.flutter_callkit_incoming.**

# ---------- Firebase / FCM / Crashlytics ----------
# Crashlytics بيقرا أسماء الكلاسات وأرقام السطور من الـstack trace.
-keepattributes SourceFile,LineNumberTable,Signature,*Annotation*,InnerClasses,EnclosingMethod
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-keep class * extends com.google.firebase.messaging.FirebaseMessagingService { *; }
-keep class com.google.firebase.messaging.FirebaseMessagingReceiver { *; }
-keep class com.google.firebase.iid.** { *; }
-keep class com.google.firebase.crashlytics.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# ---------- إشعارات محلية (flutter_local_notifications) ----------
# الـreceivers والـservices بتتنادى بالاسم من الـAlarmManager/النظام،
# والموديلات بتتخزن كـJSON في الـintent.
-keep class com.dexterous.** { *; }
-keepclassmembers class com.dexterous.** { *; }
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }
-keep class com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver { *; }
-keep class com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver { *; }
-keep class com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver { *; }
-dontwarn com.dexterous.**

# ---------- خدمة البقاء في الخلفية (flutter_foreground_task) ----------
-keep class com.pravera.flutter_foreground_task.** { *; }
-keepclassmembers class com.pravera.flutter_foreground_task.** { *; }
-dontwarn com.pravera.flutter_foreground_task.**

# ---------- حساب جوجل والقفل البيومتري ----------
-keep class com.google.android.gms.auth.** { *; }
-keep class androidx.biometric.** { *; }

# ---------- تسلسل عام ----------
# Parcelable/Serializable/Enum: الأسماء بتتحوّل لنصوص في بعض المكتبات.
-keepclassmembers class * implements android.os.Parcelable {
    public static final ** CREATOR;
}
-keepclassmembers enum * { *; }
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    !static !transient <fields>;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}
