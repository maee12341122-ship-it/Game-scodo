allprojects {
    repositories {
        google()
        mavenCentral()
    }
}
val sharedBuildDirectory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(sharedBuildDirectory)
subprojects {
    val moduleBuildDirectory = sharedBuildDirectory.dir(project.name)
    project.layout.buildDirectory.value(moduleBuildDirectory)
}
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
