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

// ---------------------------------------------------------------------------
// 统一抬升所有插件模块的 compileSdk 到 36 —— 必须放在 evaluationDependsOn 之前，
// 否则子项目已被评估完，afterEvaluate 会抛
// "Cannot run Project.afterEvaluate(Action) when the project is already evaluated"。
//
// 为什么需要：Flutter 3.50 的 compileSdk 是 36，但一些插件（如 file_picker 8.x）
// 在自己的 build.gradle 里写死了 compileSdk 34，AGP 会在 checkReleaseAarMetadata
// 时报 "flutter_plugin_android_lifecycle requires ... compile against version 36"。
// 插件是 pub 上的第三方代码，不改源码，只在构建期把 compileSdk 抬高。
// 用反射是因为根工程的 buildscript 里看不到 AGP 的类。
// ---------------------------------------------------------------------------
subprojects {
    afterEvaluate {
        val androidExt = extensions.findByName("android") ?: return@afterEvaluate
        val viaDeprecatedApi = runCatching {
            androidExt.javaClass
                .getMethod("compileSdkVersion", Int::class.javaPrimitiveType)
                .invoke(androidExt, 36)
        }.isSuccess
        if (!viaDeprecatedApi) {
            // AGP 8 的 compileSdk 是属性，用 setter 兜底
            runCatching {
                androidExt.javaClass
                    .getMethod("setCompileSdk", Int::class.javaObjectType)
                    .invoke(androidExt, 36)
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
