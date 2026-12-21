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
        //
        // الفلتر بيتبع --target-platform: بناء arm64 لوحده مايشيلش مكتبات
        // arm (وإلا النسختين بيبقوا بنفس الحجم تقريبًا)، والبناء من غير
        // تحديد بيفضل على الاتنين زي الأول.
        val requestedAbis = (project.findProperty("target-platform") as String?)
            ?.split(",")
            ?.map { it.trim() }
            ?.mapNotNull {
                when (it) {
                    "android-arm" -> "armeabi-v7a"
                    "android-arm64" -> "arm64-v8a"
                    "android-x64" -> "x86_64"
                    else -> null
                }
            }
            .orEmpty()
        ndk {
            abiFilters += if (requestedAbis.isEmpty()) {
                listOf("armeabi-v7a", "arm64-v8a")
            } else {
                requestedAbis
            }
        }
    }

    // abiFilters لوحدها مش كفاية: flutter_webrtc بتحط مكتباتها في jniLibs
    // بتاع البلجن نفسه، والفلتر مش بيوصلها، فالـ x86_64 (16 ميجا) بيفضل
    // جوه الـ APK. الاستبعاد الصريح ده هو اللي بيشيلها فعلاً.
    packaging {
        jniLibs {
            excludes += listOf("lib/x86/**", "lib/x86_64/**")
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
            isMinifyEnabled = false
            isShrinkResources = false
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
