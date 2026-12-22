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
        // الفلتر الافتراضي: الاتنين. ولما نبني نسخة لمعمارية واحدة (زي ما
        // الـworkflow بيعمل في نسختين منفصلتين) بنحددها من بره بمتغير
        // ORG_GRADLE_PROJECT_abiFilter، لأن --target-platform لوحده مش
        // كفاية: السطر اللي تحت بيضيف على فلتر Flutter فبيفضل الاتنين.
        val forcedAbi = (project.findProperty("abiFilter") as String?)?.trim()
        ndk {
            if (forcedAbi.isNullOrEmpty()) {
                abiFilters += listOf("armeabi-v7a", "arm64-v8a")
            } else {
                abiFilters.clear()
                abiFilters += listOf(forcedAbi)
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
            // R8: بيشيل الكود والريسورس اللي مش مستخدمين (مكتبات Firebase
            // وwebrtc والإشعارات بتيجي كاملة) وبيقص أسماء الكلاسات.
            // Flutter والبلجنز بيوفروا keep rules في الـAAR بتاعتهم؛ القواعد
            // الإضافية بتاعتنا في proguard-rules.pro.
            // -PnoR8 (أو ORG_GRADLE_PROJECT_noR8=true) بيبني نسخة من غير
            // تصغير، عشان نقارن البدء البارد والبطارية بين النسختين.
            val noR8 = (project.findProperty("noR8") as String?)?.toBoolean() ?: false
            isMinifyEnabled = !noR8
            isShrinkResources = !noR8
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    // ضغط المكتبات الأصلية (.so) جوه الـAPK. الافتراضي في AGP الحديث إنها
    // تتحط غير مضغوطة (عشان التحميل المباشر من الـAPK)، والتطبيق هنا مش
    // بيعتمد على ده، فالضغط بيوفّر حجم كبير على حساب فك ضغط مرة واحدة
    // عند التثبيت.
    packaging {
        jniLibs {
            useLegacyPackaging = true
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
    // FileProvider (تسليم ملف التحديث للمثبّت) جاي من androidx.core.
    implementation("androidx.core:core-ktx:1.13.1")
}

flutter {
    source = "../.."
}
