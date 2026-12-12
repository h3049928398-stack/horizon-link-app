"""Run the production Android bridge against a small JVM platform double, offline.

Requires the existing android-env.ps1 environment and cached Kotlin compiler.
This tests persistence/dispatch, not Android permission UI or vendor SDKs.
"""
import os
from pathlib import Path
import subprocess
import tempfile


SOURCES = {
    'Activity.kt': '''package android.app
class Preferences {
 val data = mutableMapOf<String, Boolean>()
 fun contains(k: String) = data.containsKey(k)
 fun getBoolean(k: String, d: Boolean) = data[k] ?: d
 fun edit() = Editor(this)
 class Editor(val p: Preferences) {
  fun putBoolean(k: String, v: Boolean): Editor { p.data[k] = v; return this }
  fun apply() {}
 }
}
class NotificationManager { var allowed = false; fun areNotificationsEnabled() = allowed }
open class Activity(val stores: MutableMap<String, Preferences> = mutableMapOf()) {
 val manager = NotificationManager()
 val packageName = "qa.app"
 var prompts = 0
 fun getSharedPreferences(n: String, mode: Int) = stores.getOrPut(n) { Preferences() }
 fun <T> getSystemService(c: Class<T>): T = c.cast(manager)
 fun checkSelfPermission(p: String) = if (manager.allowed) 0 else -1
 fun requestPermissions(p: Array<String>, code: Int) { prompts++ }
 fun startActivity(i: android.content.Intent) {}
}
''',
    'Content.kt': '''package android.content
class ActivityNotFoundException : RuntimeException()
class Intent(val action: String, val uri: android.net.Uri? = null) {
 fun putExtra(k: String, v: String) = this
}
''',
    'Package.kt': 'package android.content.pm\nobject PackageManager { const val PERMISSION_GRANTED = 0 }',
    'Uri.kt': 'package android.net\nclass Uri { companion object { fun parse(s: String) = Uri() } }',
    'Build.kt': 'package android.os\nobject Build { var MANUFACTURER = "vivo"; object VERSION { var SDK_INT = 34 } }',
    'Manifest.kt': 'package android\nobject Manifest { object permission { const val POST_NOTIFICATIONS = "post" } }',
    'Settings.kt': '''package android.provider
object Settings {
 const val ACTION_APPLICATION_DETAILS_SETTINGS = "details"
 const val ACTION_APP_NOTIFICATION_SETTINGS = "notifications"
 const val EXTRA_APP_PACKAGE = "package"
}
''',
    'Channel.kt': '''package io.flutter.plugin.common
class MethodChannel {
 interface Result { fun success(data: Any?); fun error(c: String, m: String?, d: Any?); fun notImplemented() }
}
''',
    'Backend.kt': '''package com.horizonlink.horizon_link
import android.app.Activity
import io.flutter.plugin.common.MethodChannel
interface PushBackend { fun handle(m: String, v: Boolean?, r: MethodChannel.Result) }
class VivoPushBridge(a: Activity) : PushBackend {
 companion object { val calls = mutableListOf<Pair<String, Boolean?>>() }
 override fun handle(m: String, v: Boolean?, r: MethodChannel.Result) {
  calls.add(m to v); r.success(mapOf("status" to "tested"))
 }
}
''',
    'Checks.kt': '''package com.horizonlink.horizon_link
import android.app.Activity
import android.os.Build
import io.flutter.plugin.common.MethodChannel
class Result : MethodChannel.Result {
 var data: Map<*, *>? = null
 override fun success(d: Any?) { data = d as Map<*, *> }
 override fun error(c: String, m: String?, d: Any?) { error(c) }
 override fun notImplemented() { error("not implemented") }
}
fun call(b: NotificationBridge, m: String, v: Boolean? = null) = Result().also { b.handle(m, v, it) }
fun main() {
 var checked = 0
 fun verify(name: String, body: () -> Unit) { body(); checked++; println("PASS $name") }
 val fresh = Activity(); var bridge = NotificationBridge(fresh)
 val pending = call(bridge, "initializePermission")
 verify("fresh Android 34 requests before backend") {
  check(fresh.prompts == 1 && pending.data == null && VivoPushBridge.calls.isEmpty())
 }
 bridge.onPermissionsResult(4103)
 call(bridge, "setConsent", true)
 verify("denial disables both prefs without SDK") {
  check(pending.data?.get("enabled") == false)
  check(!fresh.getSharedPreferences("vivo_push", 0).getBoolean("enabled", true))
  check(VivoPushBridge.calls.isEmpty())
 }
 bridge = NotificationBridge(fresh)
 call(bridge, "initializePermission"); call(bridge, "setConsent", true)
 call(bridge, "setConsent", false)
 verify("denial restart neither repeats prompt nor touches SDK") {
  check(fresh.prompts == 1 && VivoPushBridge.calls.isEmpty())
 }
 fresh.manager.allowed = true
 call(bridge, "setConsent", true); call(bridge, "setEnabled", true)
 verify("reenable after denial propagates consent") {
  check(VivoPushBridge.calls.last() == ("setConsent" to true))
 }
 fresh.manager.allowed = false
 call(bridge, "getState")
 verify("system disable closes setting and stops existing backend") {
  check(!fresh.getSharedPreferences("notifications", 0).getBoolean("enabled", true))
  check(VivoPushBridge.calls.last() == ("setEnabled" to false))
 }
 bridge = NotificationBridge(fresh)
 call(bridge, "initializePermission"); call(bridge, "setConsent", true)
 val before = VivoPushBridge.calls.size
 call(bridge, "setConsent", false)
 verify("restart withdrawal cleans previously used backend") {
  check(VivoPushBridge.calls.size == before + 1)
  check(VivoPushBridge.calls.last() == ("setConsent" to false))
 }
 val legacy = Activity()
 legacy.getSharedPreferences("notifications", 0).edit().putBoolean("enabled", false).apply()
 val old = NotificationBridge(legacy)
 call(old, "initializePermission"); call(old, "setConsent", true)
 val oldCount = VivoPushBridge.calls.size
 call(old, "setConsent", false)
 verify("legacy disabled preference preserved but withdrawal cleans") {
  check(legacy.prompts == 0 && VivoPushBridge.calls.size == oldCount + 1)
 }
 val vivoLegacy = Activity()
 vivoLegacy.getSharedPreferences("vivo_push", 0).edit().putBoolean("enabled", true).apply()
 val beforeVivo = VivoPushBridge.calls.size
 val vivoOld = NotificationBridge(vivoLegacy)
 call(vivoOld, "setConsent", true)
 call(vivoOld, "setConsent", false)
 verify("vivo-only legacy registration is cleaned without starting blocked backend") {
  check(VivoPushBridge.calls.size == beforeVivo + 1)
  check(VivoPushBridge.calls.last() == ("setConsent" to false))
 }
 val allowed = Activity(); val grant = NotificationBridge(allowed)
 call(grant, "initializePermission"); allowed.manager.allowed = true
 grant.onPermissionsResult(4103); call(grant, "setConsent", true)
 verify("first allow keeps app enabled") {
  check(call(grant, "getState").data?.get("enabled") == true)
 }
 Build.VERSION.SDK_INT = 32
 val older = Activity(); older.manager.allowed = true
 call(NotificationBridge(older), "initializePermission")
 verify("older Android uses real state without fake dialog") { check(older.prompts == 0) }
 println("$checked native bridge scenarios passed (platform double; no real SDK/UI)")
}
''',
}


def main():
    cache = Path(os.environ['GRADLE_USER_HOME']) / 'caches/modules-2/files-2.1'
    java = Path(os.environ['JAVA_HOME']) / 'bin/java.exe'
    compiler = max(cache.glob('org.jetbrains.kotlin/kotlin-compiler-embeddable/*/*/*.jar'))
    version = compiler.parents[1].name
    jars = [compiler]
    for artifact in ('kotlin-stdlib', 'kotlin-script-runtime', 'kotlin-daemon-embeddable'):
        jars.extend(cache.glob(f'org.jetbrains.kotlin/{artifact}/{version}/*/*.jar'))
    for group, artifact in [('org.jetbrains.kotlin', 'kotlin-reflect'),
                            ('org.jetbrains.kotlinx', 'kotlinx-coroutines-core-jvm'),
                            ('org.jetbrains', 'annotations')]:
        jars.append(max(cache.glob(f'{group}/{artifact}/*/*/*.jar')))
    cp = os.pathsep.join(map(str, jars))
    source = Path(__file__).resolve().parents[1] / 'flutter_app/android/app/src/main/kotlin/com/horizonlink/horizon_link/NotificationBridge.kt'
    with tempfile.TemporaryDirectory(prefix='hl-notification-test-') as folder:
        root = Path(folder)
        for name, body in SOURCES.items():
            (root / name).write_text(body, encoding='utf-8')
        output = root / 'classes'
        subprocess.run([str(java), '-cp', cp, 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler',
                        '-no-stdlib', '-no-reflect', '-nowarn', '-classpath', cp,
                        '-d', str(output), str(source), *map(str, root.glob('*.kt'))], check=True)
        subprocess.run([str(java), '-cp', str(output) + os.pathsep + cp,
                        'com.horizonlink.horizon_link.ChecksKt'], check=True)


if __name__ == '__main__':
    main()
