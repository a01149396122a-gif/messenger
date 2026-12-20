import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// ── مفاتيح الحجم ──────────────────────────────────────────────────────────
// بتتحكم من الـCI بمتغيرات بيئة (أو -P) عشان نقيس كل خطوة على نفس الكوميت.
// الافتراضي هو الإعداد اللي بيطلع للمستخدم، فالـCI بيقيس البدائل بإطفائه.
fun sizeFlag(name: String, default: Boolean): Boolean =
    (System.getenv(name) ?: project.findProperty(name)?.toString())?.toBoolean() ?: default

// R8 كامل + تقليص الموارد. مفتوح افتراضيًا (النسخة المشحونة)، وبيتقفل
// بمتغير البيئة لما نقيس نسخة قديمة للمقارنة.
val enableR8 = sizeFlag("MESSENGER_ENABLE_R8", true)
// x86_64 بيخص المحاكيات بس؛ الافتراضي إنه برّه النسخة المشحونة.
val includeX86 = sizeFlag("MESSENGER_INCLUDE_X86", false)
// ضغط المكتبات الأصلية بيصغّر الملف المحمّل بس بيكبّر المساحة بعد التنصيب.
val compressNatives = sizeFlag("MESSENGER_COMPRESS_NATIVES", false)

android {
    namespace = "com.abdullah.messenger"
    // flutter_local_notifications 23 بيطلب compileSdk 37 على الأقل
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications بيعتمد على desugaring
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.abdullah.messenger"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = 35
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // مكتبات البلجنز (زي webrtc) بتيجي بكل المعماريات جوه الـ AAR، وفلتر
        // --target-platform بتاع flutter مش بيأثر عليها. من غير السطر ده
        // الـ APK بيشيل x86_64 كمان ويطلع أكبر بحوالي 16 ميجا من غير فايدة.
        ndk {
            abiFilters += if (includeX86) {
                listOf("armeabi-v7a", "arm64-v8a", "x86_64")
            } else {
                listOf("armeabi-v7a", "arm64-v8a")
            }
        }
    }

    // abiFilters لوحدها مش كفاية: flutter_webrtc بتحط مكتباتها في jniLibs
    // بتاع البلجن نفسه، والفلتر مش بيوصلها، فالـ x86_64 (16 ميجا) بيفضل
    // جوه الـ APK. الاستبعاد الصريح ده هو اللي بيشيلها فعلاً.
    packaging {
        jniLibs {
            if (!includeX86) excludes += listOf("lib/x86/**", "lib/x86_64/**")
            useLegacyPackaging = compressNatives
        }
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // لو مفيش key.properties (زي أول بناء على CI) بنسيب التوقيع
            // الافتراضي بدل ما البناء يفشل.
            // لو الـ keystore موجود (زي CI) بنوقّع بمفتاح الإصدار،
            // ولو مش موجود (تشغيل محلي) بنرجع لمفتاح الديبج.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = enableR8
            isShrinkResources = enableR8
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
