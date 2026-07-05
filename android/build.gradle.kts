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
    val configureAndroid = Action<Project> {
        val android = extensions.findByName("android")
        if (android != null) {
            val base = android as com.android.build.gradle.BaseExtension
            base.compileSdkVersion(36)
        }
        
        project.tasks.configureEach {
            val task = this
            val taskName = task.javaClass.name
            if (taskName.contains("KotlinCompile") || taskName.contains("KotlinAndroidCompile") || taskName.contains("KotlinJvmCompile")) {
                try {
                    var targetStr = "1.8"
                    for (t in project.tasks) {
                        if (t is JavaCompile) {
                            val compat = t.targetCompatibility
                            if (compat != null && compat.isNotEmpty()) {
                                targetStr = compat
                                break
                            }
                        }
                    }
                    if (targetStr == "8") targetStr = "1.8"

                    val compilerOptions = task.property("compilerOptions")
                    if (compilerOptions != null) {
                        val jvmTargetProp = compilerOptions.javaClass.getMethod("getJvmTarget").invoke(compilerOptions)
                        if (jvmTargetProp is org.gradle.api.provider.Property<*>) {
                            val enumName = when (targetStr) {
                                "1.8" -> "JVM_1_8"
                                "8" -> "JVM_1_8"
                                "9" -> "JVM_9"
                                "11" -> "JVM_11"
                                "17" -> "JVM_17"
                                "21" -> "JVM_21"
                                else -> "JVM_" + targetStr.replace(".", "_")
                            }
                            val jvmTargetEnumClass = Class.forName("org.jetbrains.kotlin.gradle.dsl.JvmTarget")
                            val jvmTargetValue = jvmTargetEnumClass.getField(enumName).get(null)
                            (jvmTargetProp as org.gradle.api.provider.Property<Any>).set(jvmTargetValue)
                        }
                    }
                } catch (e: Exception) {
                    try {
                        var targetStr = "1.8"
                        for (t in project.tasks) {
                            if (t is JavaCompile) {
                                val compat = t.targetCompatibility
                                if (compat != null && compat.isNotEmpty()) {
                                    targetStr = compat
                                    break
                                }
                            }
                        }
                        if (targetStr == "8") targetStr = "1.8"

                        val kotlinOptions = task.property("kotlinOptions")
                        if (kotlinOptions != null) {
                            kotlinOptions.javaClass.getMethod("setJvmTarget", String::class.java).invoke(kotlinOptions, targetStr)
                        }
                    } catch (e2: Exception) {
                        // ignore
                    }
                }
            }
        }
    }
    if (state.executed) {
        configureAndroid.execute(this)
    } else {
        afterEvaluate(configureAndroid)
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
