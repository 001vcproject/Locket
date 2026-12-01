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
subprojects {
    // another_telephony ships kotlinOptions.jvmTarget = "1.8" while its Java
    // target is 11, which fails Gradle's JVM-target validation
    // (":another_telephony:compileReleaseKotlin"). Align the plugin's Kotlin
    // target with its Java target. Only this plugin is touched; the app
    // module keeps Java 17 / Kotlin JVM 17.
    if (project.name == "another_telephony") {
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
            compilerOptions {
                jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
            }
        }
    }
}
subprojects {
    // Release builds of Android library modules run a "lintVital" analysis
    // of the plugin's own sources. For the SMS plugin this analysis is both
    // useless (it lints third-party plugin internals, not the app's code)
    // and memory-hungry: on CI it died with OutOfMemoryError: Metaspace
    // (":another_telephony:lintVitalAnalyzeRelease"). Disable the lintVital
    // tasks of library modules only; the app module keeps its own lint, and
    // the quality gate stays flutter analyze + flutter test. The check runs
    // afterEvaluate, because library plugins are applied during the
    // subproject's own evaluation.
    afterEvaluate {
        if (plugins.hasPlugin("com.android.library")) {
            tasks.matching { it.name.startsWith("lintVital") }.configureEach {
                enabled = false
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
