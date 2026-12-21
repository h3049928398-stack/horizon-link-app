package com.horizonlink.horizon_link

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.net.URI
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection
import java.util.concurrent.Executors

class UpdateFileProvider : FileProvider()

@Suppress("DEPRECATION")
internal class AppUpdateBridge(private val activity: Activity) {
    private val manager = activity.packageManager
    private val packageName = activity.packageName
    private val prefs = activity.getSharedPreferences("app_updates", 0)
    private val worker = Executors.newSingleThreadExecutor()
    private val directory = File(activity.cacheDir, "app-update")
    private val apk = File(directory, "update.apk")
    private val identity = File(directory, "sha256")
    private var busy = false
    @Volatile private var cancelled = false
    @Volatile private var progress: Map<String, Any> = emptyMap()

    private fun channel(): String {
        val installer = try {
            if (Build.VERSION.SDK_INT >= 30) {
                manager.getInstallSourceInfo(packageName).installingPackageName
            } else {
                manager.getInstallerPackageName(packageName)
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
        return if (installer == VIVO_STORE) "vivo" else BuildConfig.HL_UPDATE_CHANNEL
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "channel" -> result.success(channel())
                "preferences" -> {
                    val prefix = channel()
                    result.success(mapOf(
                        "lastCheck" to prefs.getLong("$prefix.lastCheck", 0),
                        "lastPrompt" to prefs.getLong("$prefix.lastPrompt", 0),
                        "prompted" to prefs.getString("$prefix.prompted", ""),
                        "skipped" to prefs.getString("$prefix.skipped", ""),
                    ))
                }
                "remember" -> {
                    val field = call.argument<String>("field")
                    val edit = prefs.edit()
                    when (field) {
                        "lastCheck" -> edit.putLong("${channel()}.lastCheck", System.currentTimeMillis())
                        "prompted", "skipped" -> {
                            val prefix = channel()
                            edit.putString("$prefix.$field", call.argument<String>("version"))
                            if (field == "prompted") {
                                edit.putLong("$prefix.lastPrompt", System.currentTimeMillis())
                            }
                        }
                        else -> throw UpdateFailure("configuration")
                    }
                    edit.apply()
                    result.success(null)
                }
                "openStore" -> {
                    if (channel() != "vivo") throw UpdateFailure("channel")
                    val store = manager.getPackageInfo(VIVO_STORE, 0)
                    val uri = Uri.Builder().scheme("vivomarket").authority("details")
                        .appendQueryParameter("id", packageName)
                    if (versionCode(store) >= 3100L) uri.appendQueryParameter("th_name", "self_update")
                    activity.startActivity(Intent(Intent.ACTION_VIEW, uri.build()).setPackage(VIVO_STORE))
                    result.success(null)
                }
                "progress" -> result.success(progress)
                "cancel" -> {
                    cancelled = true
                    result.success(null)
                }
                "download" -> {
                    requireStandalone()
                    val release = Release.from(call)
                    val source = sourceUrl(call.argument<String>("url").orEmpty(), true)
                    val hosts = call.argument<List<String>>("redirectHosts").orEmpty().toSet()
                    runWorker(result, {
                        download(source, hosts, release)
                        verify(release)
                    }) { result.success(null) }
                }
                "install" -> {
                    requireStandalone()
                    val release = Release.from(call)
                    runWorker(result, { verify(release) }) {
                        if (Build.VERSION.SDK_INT >= 26 && !manager.canRequestPackageInstalls()) {
                            activity.startActivity(Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.fromParts("package", packageName, null),
                            ))
                            result.success("permission")
                        } else {
                            val uri = FileProvider.getUriForFile(activity, "$packageName.updates", apk)
                            val intent = Intent(Intent.ACTION_INSTALL_PACKAGE)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            activity.startActivity(intent)
                            result.success("installer")
                        }
                    }
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            respondError(result, error, if (call.method == "openStore") "store" else "installer")
        }
    }

    fun close() {
        cancelled = true
        worker.shutdown()
    }

    private fun requireStandalone() {
        if (channel() != "standalone") throw UpdateFailure("channel")
    }

    private fun runWorker(result: MethodChannel.Result, task: () -> Unit, finished: () -> Unit) {
        if (busy) throw UpdateFailure("busy")
        busy = true
        cancelled = false
        progress = emptyMap()
        worker.execute {
            val error = try {
                synchronized(fileLock) {
                    ensureActive()
                    task()
                }
                ensureActive()
                null
            } catch (exception: Exception) {
                exception
            }
            activity.runOnUiThread {
                busy = false
                if (error != null || cancelled) {
                    respondError(result, error ?: UpdateFailure("cancelled"), "download")
                } else {
                    try {
                        requireStandalone()
                        finished()
                    } catch (exception: Exception) {
                        respondError(result, exception, "installer")
                    }
                }
            }
        }
    }

    private fun respondError(result: MethodChannel.Result, error: Exception, fallback: String) {
        result.error((error as? UpdateFailure)?.reason ?: fallback, null, null)
    }

    private fun ensureActive() {
        if (cancelled) throw UpdateFailure("cancelled")
    }

    private fun sourceUrl(value: String, initial: Boolean): URI {
        val uri = URI(value)
        val host = uri.host?.lowercase() ?: throw UpdateFailure("source")
        if (uri.scheme != "https" || uri.port !in listOf(-1, 443) ||
            uri.userInfo != null || uri.fragment != null ||
            (initial && (uri.query != null || host !in SOURCE_HOSTS)) ||
            host == "github.com" || host.endsWith(".github.com") ||
            host.endsWith(".githubusercontent.com") || host.endsWith(".myqcloud.com")) {
            throw UpdateFailure("source")
        }
        return uri
    }

    private fun download(source: URI, redirects: Set<String>, release: Release) {
        if (!directory.mkdirs() && !directory.isDirectory) throw UpdateFailure("storage")
        if (!identity.isFile || identity.readText() != release.sha256 || apk.length() > release.bytes) {
            if (apk.exists() && !apk.delete()) throw UpdateFailure("storage")
            identity.writeText(release.sha256)
        }
        val offset = apk.length()
        if (offset == release.bytes) return
        if (directory.usableSpace < release.bytes - offset) throw UpdateFailure("storage")
        progress = mapOf("bytes" to offset, "speed" to 0)
        var requestedOffset = offset
        var opened = open(source, redirects, requestedOffset)
        try {
            val expectedRange = "bytes $offset-${release.bytes - 1}/${release.bytes}"
            if (offset > 0 && (opened.responseCode == 416 ||
                (opened.responseCode == 206 && opened.getHeaderField("Content-Range") != expectedRange))) {
                opened.disconnect()
                requestedOffset = 0
                opened = open(source, redirects, requestedOffset)
            }
            val response = opened.responseCode
            val start = when {
                response == 200 -> 0L
                response == 206 && requestedOffset > 0 &&
                    opened.getHeaderField("Content-Range") == expectedRange -> offset
                response == 429 -> throw UpdateFailure("rateLimit")
                else -> throw UpdateFailure("source")
            }
            val encoding = opened.getHeaderField("Content-Encoding")
            val length = opened.getHeaderField("Content-Length")?.toLongOrNull()
            if ((encoding != null && !encoding.equals("identity", ignoreCase = true)) ||
                opened.contentType.orEmpty().startsWith("text/", ignoreCase = true) ||
                (length != null && length != release.bytes - start)) {
                throw UpdateFailure("source")
            }
            if (directory.usableSpace < release.bytes - start) throw UpdateFailure("storage")
            var count = start
            var sample = start
            var sampledAt = SystemClock.elapsedRealtime()
            opened.inputStream.use { input ->
                java.io.FileOutputStream(apk, start > 0).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        ensureActive()
                        val size = input.read(buffer)
                        if (size < 0) break
                        if (count + size > release.bytes) {
                            // An oversized response cannot become a valid resumable file.
                            if (apk.exists() && !apk.delete()) throw UpdateFailure("storage")
                            throw UpdateFailure("integrity")
                        }
                        output.write(buffer, 0, size)
                        count += size
                        val now = SystemClock.elapsedRealtime()
                        val elapsed = now - sampledAt
                        if (elapsed >= 500) {
                            progress = mapOf("bytes" to count, "speed" to (count - sample) * 1000 / elapsed)
                            sampledAt = now
                            sample = count
                        }
                    }
                }
            }
            if (count != release.bytes) throw UpdateFailure("incomplete")
            progress = mapOf("bytes" to count, "speed" to 0, "verifying" to true)
        } finally {
            opened.disconnect()
        }
    }

    private fun open(source: URI, redirects: Set<String>, offset: Long): HttpsURLConnection {
        var url = source
        repeat(6) {
            ensureActive()
            val connection = url.toURL().openConnection() as HttpsURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 12_000
            connection.readTimeout = 12_000
            connection.setRequestProperty("Accept-Encoding", "identity")
            if (offset > 0) connection.setRequestProperty("Range", "bytes=$offset-")
            try {
                if (connection.responseCode !in listOf(301, 302, 303, 307, 308)) return connection
                val destination = connection.getHeaderField("Location") ?: throw UpdateFailure("source")
                url = sourceUrl(url.resolve(destination).toString(), false)
                if (url.host != source.host && url.host !in redirects) throw UpdateFailure("source")
            } catch (error: Exception) {
                connection.disconnect()
                throw error
            }
            connection.disconnect()
        }
        throw UpdateFailure("source")
    }

    private fun verify(release: Release) {
        if (!apk.isFile || apk.length() != release.bytes) throw UpdateFailure("integrity")
        val digest = MessageDigest.getInstance("SHA-256")
        apk.inputStream().buffered().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                ensureActive()
                val size = input.read(buffer)
                if (size < 0) break
                digest.update(buffer, 0, size)
            }
        }
        if (digest.digest().joinToString("") { "%02x".format(it) } != release.sha256) {
            if (!apk.delete()) throw UpdateFailure("storage")
            throw UpdateFailure("integrity")
        }
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
            else PackageManager.GET_SIGNATURES
        val candidate = manager.getPackageArchiveInfo(apk.absolutePath, flags)
            ?: throw UpdateFailure("package")
        val installed = manager.getPackageInfo(packageName, flags)
        if (candidate.packageName != packageName || candidate.splitNames?.isNotEmpty() == true) {
            throw UpdateFailure("package")
        }
        if ("${candidate.versionName}+${versionCode(candidate)}" != release.version ||
            versionCode(candidate) <= versionCode(installed)) {
            throw UpdateFailure("version")
        }
        val currentSigners = signers(installed)
        if (currentSigners.isEmpty() || currentSigners != signers(candidate)) {
            throw UpdateFailure("signature")
        }
    }

    private fun signers(info: PackageInfo) =
        (if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures)
            .orEmpty().toSet()

    private fun versionCode(info: PackageInfo) =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    private class UpdateFailure(val reason: String) : IOException(reason)

    private data class Release(val version: String, val bytes: Long, val sha256: String) {
        companion object {
            fun from(call: MethodCall): Release {
                val version = call.argument<String>("version").orEmpty()
                val bytes = call.argument<Number>("bytes")?.toLong() ?: 0
                val sha256 = call.argument<String>("sha256").orEmpty()
                if (!version.matches(Regex("[0-9]+\\.[0-9]+\\.[0-9]+\\+[0-9]+")) ||
                    bytes !in 1L..2_147_483_648L || !sha256.matches(Regex("[0-9a-f]{64}"))) {
                    throw UpdateFailure("configuration")
                }
                return Release(version, bytes, sha256)
            }
        }
    }

    private companion object {
        val fileLock = Any()
        const val VIVO_STORE = "com.bbk.appstore"
        val SOURCE_HOSTS = setOf("atomgit.com", "api.atomgit.com", "gitcode.com", "gitee.com")
    }
}
