import java.util.Base64
import java.net.URI
import java.security.MessageDigest

buildscript {
    repositories {
        maven { url = uri("https://developer.huawei.com/repo/") }
        maven { url = uri("https://developer.hihonor.com/repo") }
        google()
        mavenCentral()
    }
    dependencies {
        if (System.getenv("HL_PUSH_HUAWEI") == "1") classpath("com.huawei.agconnect:agcp:1.9.6.300")
        if (System.getenv("HL_PUSH_HONOR") == "1") classpath("com.hihonor.mcs:asplugin:2.0.1.300")
    }
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val updateChannel = System.getenv("HL_ANDROID_UPDATE_CHANNEL").orEmpty().ifEmpty { "disabled" }
check(updateChannel in setOf("standalone", "vivo", "disabled")) { "Invalid Android update channel." }

val releaseRequested = gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
val vivoAppId = System.getenv("VIVO_PUSH_APP_ID").orEmpty()
val vivoAppKey = System.getenv("VIVO_PUSH_APP_KEY").orEmpty()
val additionalPush = listOf("XIAOMI", "HUAWEI", "HONOR", "OPPO")
    .associateWith { System.getenv("HL_PUSH_$it") == "1" }
fun pushInput(name: String): String = System.getenv("HL_$name").orEmpty()
fun requirePushInput(name: String): String = pushInput(name).also {
    check(it.isNotBlank()) { "Missing optional push input: HL_$name" }
}
fun verifiedPushAar(vendor: String): File {
    val sdk = file(requirePushInput("${vendor}_SDK_PATH"))
    requirePushInput("${vendor}_SDK_VERSION")
    check(sdk.isFile && sdk.extension == "aar") { "Official $vendor SDK AAR is missing." }
    val expected = requirePushInput("${vendor}_SDK_SHA256").lowercase()
    val actual = MessageDigest.getInstance("SHA-256").digest(sdk.readBytes()).joinToString("") { "%02x".format(it) }
    check(expected == actual) { "$vendor SDK checksum mismatch." }
    return sdk
}
val pushAars = listOf("XIAOMI", "OPPO").filter { additionalPush[it] == true }
    .associateWith(::verifiedPushAar)
if (additionalPush["HUAWEI"] == true) {
    check(file("agconnect-services.json").isFile) { "Prepare the official Huawei configuration in the isolated build workspace first." }
    requirePushInput("HUAWEI_PUSH_APP_ID")
    apply(plugin = "com.huawei.agconnect")
}
if (additionalPush["HONOR"] == true) {
    check(file("mcs-services.json").isFile) { "Prepare the official Honor configuration in the isolated build workspace first." }
    apply(plugin = "com.hihonor.mcs.asplugin")
}
check(vivoAppId.isEmpty() == vivoAppKey.isEmpty()) { "Both vivo push client values are required." }
val signingValues = listOf("HL_KEYSTORE", "HL_STORE_PASSWORD", "HL_KEY_ALIAS", "HL_KEY_PASSWORD")
    .associateWith { System.getenv(it).orEmpty() }
val releaseDefines = (project.findProperty("dart-defines") as String?).orEmpty().split(',')
    .filter { it.isNotBlank() }.associate {
        val decoded = String(Base64.getDecoder().decode(it), Charsets.UTF_8)
        decoded.substringBefore('=') to decoded.substringAfter('=', "")
    }
fun validateReleaseInputs() {
    check(vivoAppId.matches(Regex("[0-9]+")) && vivoAppKey.matches(Regex("[a-zA-Z0-9]+"))) { "Missing or invalid vivo push AppID/AppKey. Configure VIVO_PUSH_APP_ID and VIVO_PUSH_APP_KEY privately." }
    check(signingValues.values.all { it.isNotBlank() }) {
        "Release signing is not configured. Set HL_KEYSTORE, HL_STORE_PASSWORD, HL_KEY_ALIAS, HL_KEY_PASSWORD privately; no debug fallback."
    }
    check(file(signingValues.getValue("HL_KEYSTORE")).isFile) { "Release keystore is missing." }
    for (name in listOf("WEEKLY_CONTENT_URL", "ANNOUNCEMENT_URL", "DEVELOPER_NAME", "CONTACT_EMAIL", "PRIVACY_POLICY_URL", "PRIVACY_EFFECTIVE_DATE", "APP_FILING_NUMBER")) {
        check(!releaseDefines[name].isNullOrBlank()) { "Missing release metadata: $name. Use scripts/android/build_android_release.ps1." }
    }
    for (name in listOf("WEEKLY_CONTENT_URL", "ANNOUNCEMENT_URL", "PRIVACY_POLICY_URL")) {
        val uri = URI(releaseDefines.getValue(name))
        check(uri.scheme == "https" && !uri.host.isNullOrBlank() && uri.userInfo == null && uri.fragment == null) { "Invalid HTTPS metadata: $name" }
    }
}
if (releaseRequested) validateReleaseInputs()
// Also protect aggregate Gradle tasks (e.g. assemble), not only Flutter's
// explicit assembleRelease/bundleRelease entry points.
gradle.taskGraph.whenReady {
    if (!releaseRequested && allTasks.any { it.project == project && it.name.contains("Release") }) {
        validateReleaseInputs()
    }
}

val releaseCarrier = releaseRequested && System.getenv("HL_PNVS_RELEASE_DIR") != null
val pnvsDir = if (releaseCarrier) file(System.getenv("HL_PNVS_RELEASE_DIR")) else file("../../../artifacts/pnvs")
val pnvsEnabled = System.getenv("HL_PNVS_DEBUG") == "1" && !releaseRequested
val pnvsAars = fileTree(pnvsDir) { include("*.aar") }
android {
    buildTypes.configureEach {
        val variant = name
        val useCarrier = (variant == "debug" && pnvsEnabled) || (variant == "release" && releaseCarrier)
        sourceSets.getByName(variant) {
            java.srcDir(if (useCarrier) "src/pnvs/kotlin" else "src/noCarrier/kotlin")
            if (useCarrier) {
                manifest.srcFile("src/pnvs/AndroidManifest.xml")
                res.srcDir("src/pnvs/res")
            }
        }
        if (useCarrier) {
            check(pnvsAars.files.size == 3) { "Expected three official PNVS AARs" }
            val sdk = pnvsDir.resolve(if (releaseCarrier) "release-sdk.txt" else "sdk.txt").takeIf { it.isFile }?.readText().orEmpty().trim().removePrefix("\uFEFF")
            check((!releaseCarrier && sdk.isEmpty()) || sdk.matches(Regex("[a-zA-Z0-9_+/=-]{40,}"))) { "Invalid PNVS SDK configuration" }
            buildConfigField("String", "PNVS_SDK", "\"$sdk\"")
        }
    }
    buildFeatures { buildConfig = true }
    sourceSets.getByName("main") {
        for ((vendor, enabled) in additionalPush) {
            if (enabled) java.srcDir("src/push${vendor.lowercase().replaceFirstChar { it.uppercase() }}/kotlin")
        }
    }
    if (updateChannel == "standalone") {
        for (variant in listOf("debug", "profile", "release")) {
            if (variant == "release" && releaseCarrier) continue
            sourceSets.maybeCreate(variant).manifest.srcFile("src/standalone/AndroidManifest.xml")
        }
    }
    namespace = "com.horizonlink.horizon_link"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.horizonlink.horizon_link"
        buildConfigField("String", "HL_UPDATE_CHANNEL", "\"$updateChannel\"")
        manifestPlaceholders["vivoPushAppId"] = vivoAppId
        manifestPlaceholders["vivoPushAppKey"] = vivoAppKey
        for ((vendor, enabled) in additionalPush) {
            manifestPlaceholders["${vendor.lowercase()}PushEnabled"] = enabled.toString()
        }
        for (name in listOf("XIAOMI_PUSH_APP_ID", "XIAOMI_PUSH_APP_KEY", "HUAWEI_PUSH_APP_ID", "OPPO_PUSH_APP_KEY", "OPPO_PUSH_APP_SECRET")) {
            val vendor = name.substringBefore('_')
            val value = if (additionalPush[vendor] == true) requirePushInput(name) else ""
            check(value.matches(Regex("[a-zA-Z0-9_-]*"))) { "Invalid client push configuration: $name" }
            buildConfigField("String", name, "\"$value\"")
        }
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("production") {
            if (signingValues.values.all { it.isNotBlank() }) {
                storeFile = file(signingValues.getValue("HL_KEYSTORE"))
                storePassword = signingValues.getValue("HL_STORE_PASSWORD")
                keyAlias = signingValues.getValue("HL_KEY_ALIAS")
                keyPassword = signingValues.getValue("HL_KEY_PASSWORD")
            }
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("production")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    if (releaseCarrier) add("releaseImplementation", pnvsAars)
    if (pnvsEnabled) add("debugImplementation", pnvsAars)
    implementation("com.google.android.material:material:1.13.0")
    implementation("vivo:vpush:4.1.7.0")
    pushAars.values.forEach { implementation(files(it)) }
    if (additionalPush["HUAWEI"] == true) implementation("com.huawei.hms:push:6.13.0.301")
    if (additionalPush["HONOR"] == true) implementation("com.hihonor.mcs:push:10.0.31.302")
    if (additionalPush["OPPO"] == true) {
        implementation("com.google.code.gson:gson:2.10.1")
        implementation("androidx.annotation:annotation:1.1.0")
    }
}
