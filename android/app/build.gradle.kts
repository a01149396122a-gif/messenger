import java.io.File
import java.io.FileInputStream
import java.security.KeyStore
import java.security.MessageDigest
import java.util.Properties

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

// ---------------------------------------------------------------------------
// بوابة التوقيع.
//
// قبل كده: لو مفيش key.properties كنا بنسقط بصمت على مفتاح الديبج، والـCI
// كان بيطبع "debug-signed release" ويكمّل. النتيجة: APK موقّع بمفتاح غلط،
// مش بيتسطّب فوق النسخة اللي عند المستخدمين، ومحدش بيعرف غير بعد النشر.
//
// دلوقتي: أي بناء ممكن يتوزّع لازم يكون موقّع بمفتاح الإصدار، وبصمة الشهادة
// لازم تطابق البصمة المعروفة. الاستثناء الوحيد هو بناء المحاكي (x86_64 بس)
// لأنه مش بيتوزّع على تليفون.
// ---------------------------------------------------------------------------

// بصمة SHA-256 للشهادة الرسمية، متأكد منها من APK 183 و184.
val expectedCertSha256 =
    "55:84:66:A4:EC:E5:EE:DB:51:3A:51:3A:04:E1:C7:83:95:34:15:70:59:54:44:B8:63:B2:FD:FC:E7:7C:E9:7F"

// Flutter بيتمرّر -Ptarget-platform. بناء x86_64 بس معناه محاكي، مش تليفون.
val targetPlatforms = (project.findProperty("target-platform") as String?) ?: ""
val isEmulatorOnlyBuild = targetPlatforms.isNotEmpty() &&
    targetPlatforms.split(",").all { it.trim() == "android-x64" }

// مخرج صريح للتطوير المحلي فقط: -PallowDebugSigning=true
val allowDebugSigning =
    (project.findProperty("allowDebugSigning") as String?)?.toBoolean() ?: false

// البناء اللي مسموح يتوقّع بالديبج.
val debugSigningAllowed = isEmulatorOnlyBuild || allowDebugSigning

fun openKeystore(store: File, password: String): KeyStore {
    var last: Exception? = null
    for (type in listOf("JKS", "PKCS12")) {
        try {
            val ks = KeyStore.getInstance(type)
            store.inputStream().use { ks.load(it, password.toCharArray()) }
            return ks
        } catch (e: Exception) {
            last = e
        }
    }
    throw GradleException("مش قادر أفتح الـkeystore ${store.name}: ${last?.message}")
}

fun certSha256(ks: KeyStore, alias: String): String {
    val cert = ks.getCertificate(alias)
        ?: throw GradleException("مفيش شهادة بالاسم '$alias' جوه الـkeystore")
    val digest = MessageDigest.getInstance("SHA-256")
        .digest(cert.encoded)
    return digest.joinToString(":") { "%02X".format(it.toInt() and 0xFF) }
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
            // armeabi-v7a كمان: البيلد بقى arm64 بس، والـ32-بت كانت بتتثبت وتكرش.
            //
            // `includeX86`: بيتبني من CI للمحاكي. لازم يكون **خاصية Gradle**
            // مش تعديل نصي على الملف من الـworkflow: الـworkflow كان بيعمل
            // `str.replace` على نص مش موجود بالحرف (السطر ده بقى فيه
            // armeabi-v7a)، فالاستبدال كان بيسكت من غير أثر — والـAPK بتاع
            // المحاكي كان بيطلع **من غير libflutter.so خالص**، والتطبيق
            // بيكرش قبل ما يفتح. كل فشل e2e كنا بنطارده كان ده.
            val keepX86 = (project.findProperty("includeX86") as String?)
                ?.toBoolean() == true
            excludes += if (keepX86) {
                listOf("lib/x86/**", "lib/armeabi-v7a/**")
            } else {
                listOf("lib/x86/**", "lib/x86_64/**", "lib/armeabi-v7a/**")
            }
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
            // لو الـ keystore موجود بنوقّع بمفتاح الإصدار. لو مش موجود،
            // البوابة تحت (task graph) بتوقف أي بناء ممكن يتوزّع؛ هنا بنحط
            // الديبج مؤقتًا عشان الـconfiguration ميقعش للـdebug كمان.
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
    testImplementation("junit:junit:4.13.2")
}

flutter {
    source = "../.."
}

// ---------------------------------------------------------------------------
// بوابة التوقيع وقت التنفيذ.
//
// بتتنفّذ بعد الـconfiguration وقبل أي مهمة، عشان بناء الـdebug يفضل شغال
// عادي (الـconfiguration بيتم لكل الأنواع مهما كان اللي هيتنفّذ).
// ---------------------------------------------------------------------------
gradle.taskGraph.whenReady {
    val shippableRelease = allTasks.any { task ->
        task.project == project &&
            (task.name.startsWith("assembleRelease") ||
                task.name.startsWith("bundleRelease"))
    }
    if (shippableRelease && !debugSigningAllowed) {
        if (!keystorePropertiesFile.exists()) {
            throw GradleException(
                """
                |⛔ بناء release من غير مفتاح الإصدار.
                |
                |الملف android/key.properties مش موجود، وبناء من غير مفتاح
                |الإصدار بيطلع APK مش هيتسطّب فوق النسخة اللي عند المستخدمين.
                |
                |على CI: تأكد إن ANDROID_KEYSTORE_BASE64 وANDROID_STORE_PASSWORD
                |متظبطين في secrets الريبو.
                |محليًا: حط android/key.properties (شوف docs/RELEASE_SIGNING.md)،
                |أو ابنِ للمحاكي: flutter build apk --release --target-platform android-x64
                """.trimMargin()
            )
        }
        val storeFileValue = keystoreProperties["storeFile"] as String
        val storeFile = project.file(storeFileValue)
        if (!storeFile.exists()) {
            throw GradleException(
                "⛔ الـkeystore مش موجود على المسار " + storeFile.absolutePath +
                    " (متظبط في key.properties كـ" + storeFileValue + ")."
            )
        }
        val alias = keystoreProperties["keyAlias"] as String
        val storePassword = keystoreProperties["storePassword"] as String
        val actual = certSha256(openKeystore(storeFile, storePassword), alias)
        if (!actual.equals(expectedCertSha256, ignoreCase = true)) {
            throw GradleException(
                """
                |⛔ بصمة شهادة الإصدار مش مطابقة.
                |
                |المتوقّع: $expectedCertSha256
                |الموجود:  $actual
                |
                |يعني المفتاح اللي في الـkeystore مش المفتاح الرسمي، والـAPK
                |اللي هيطلع مش هيتسطّب فوق نسخة موجودة عند المستخدمين.
                """.trimMargin()
            )
        }
    }
}
