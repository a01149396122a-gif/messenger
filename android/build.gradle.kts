// الإضافات (زي file_picker) بتترجم بـ compileSdk قديم من عندها، وبعض
// إضافات Flutter بتحتاج 36+. بنرفع الـ compileSdk لكل الموديولات هنا.
// بنستخدم reflection عشان الملف ده ميعرفش كلاسات Android Gradle Plugin.
subprojects {
    afterEvaluate {
        if (project.name == "app") return@afterEvaluate
        val androidExt = extensions.findByName("android") ?: return@afterEvaluate
        try {
            val setter = androidExt.javaClass.methods.firstOrNull {
                it.name == "compileSdkVersion" &&
                    it.parameterTypes.size == 1 &&
                    it.parameterTypes[0] == Int::class.javaPrimitiveType
            }
            setter?.invoke(androidExt, 37)
        } catch (_: Throwable) {
            // لو الشكل مختلف في نسخة AGP دي، البناء هيكمل زي ما هو
        }
        // لينت الـ AGP بينهار في موديولات الإضافات (باج جوه اللينت نفسه:
        // NoSuchMethodError جوه CommentDetector). اللينت مش جزء من بوابة
        // الجودة عندنا، فبنعطّله للموديولات بدل ما البناء يفشل.
        tasks.matching { it.name.startsWith("lint") }.configureEach { enabled = false }
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
