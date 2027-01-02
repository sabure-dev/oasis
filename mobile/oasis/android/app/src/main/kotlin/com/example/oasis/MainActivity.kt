package com.example.oasis

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.media.audiofx.Equalizer
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.roundToInt

class MainActivity : AudioServiceActivity() {
    private val notifChannelName = "com.oasis.music/notifications"
    private val updaterChannelName = "com.oasis.music/updater"
    private val eqChannelName = "com.oasis.music/equalizer"
    private val mediaChannelName = "com.oasis.music/media"
    private val requestCodeNotifications = 1001
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var equalizer: Equalizer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, notifChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermission" -> requestNotificationPermission(result)
                    "areNotificationsEnabled" -> {
                        result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, updaterChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.success("error:Missing APK file path")
                        } else {
                            installApk(path, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, eqChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "apply" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val bandsDb = call.argument<List<Double>>("bandsDb") ?: emptyList()
                        result.success(applyEqualizer(enabled, bandsDb))
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, mediaChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImageToGallery" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val filename = call.argument<String>("filename") ?: "oasis_quote.png"
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(null)
                        } else {
                            result.success(saveImageToGallery(bytes, filename))
                        }
                    }
                    "saveAudioToMusic" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val filename = call.argument<String>("filename") ?: "track.mp3"
                        if (sourcePath.isNullOrBlank()) {
                            result.success(null)
                        } else {
                            result.success(saveAudioToMusic(sourcePath, filename))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun saveImageToGallery(bytes: ByteArray, filename: String): String? {
        val safeName = filename.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, safeName)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(
                        MediaStore.Images.Media.RELATIVE_PATH,
                        "${Environment.DIRECTORY_PICTURES}/Oasis",
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    values,
                ) ?: return null
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) } ?: return null
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                "Pictures/Oasis/$safeName"
            } else {
                @Suppress("DEPRECATION")
                val dir = File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
                    "Oasis",
                )
                if (!dir.exists()) dir.mkdirs()
                val outFile = File(dir, safeName)
                outFile.writeBytes(bytes)
                MediaScannerConnection.scanFile(
                    this,
                    arrayOf(outFile.absolutePath),
                    arrayOf("image/png"),
                    null,
                )
                "Pictures/Oasis/$safeName"
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun guessAudioMime(filename: String): String {
        val lower = filename.lowercase()
        return when {
            lower.endsWith(".flac") -> "audio/flac"
            lower.endsWith(".wav") -> "audio/wav"
            lower.endsWith(".m4a") -> "audio/mp4"
            lower.endsWith(".ogg") || lower.endsWith(".opus") -> "audio/ogg"
            else -> "audio/mpeg"
        }
    }

    private fun saveAudioToMusic(sourcePath: String, filename: String): String? {
        val src = File(sourcePath)
        if (!src.exists() || src.length() <= 0L) return null
        val safeName = filename.replace(Regex("""[\\/:*?"<>|]"""), "_").trim()
        val finalName = if (safeName.isEmpty()) "track.mp3" else safeName
        val mime = guessAudioMime(finalName)
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Audio.Media.DISPLAY_NAME, finalName)
                    put(MediaStore.Audio.Media.MIME_TYPE, mime)
                    put(
                        MediaStore.Audio.Media.RELATIVE_PATH,
                        "${Environment.DIRECTORY_MUSIC}/Oasis",
                    )
                    put(MediaStore.Audio.Media.IS_MUSIC, 1)
                    put(MediaStore.Audio.Media.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    values,
                ) ?: return null
                contentResolver.openOutputStream(uri)?.use { out ->
                    src.inputStream().use { input -> input.copyTo(out) }
                } ?: return null
                values.clear()
                values.put(MediaStore.Audio.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                "Music/Oasis/$finalName"
            } else {
                @Suppress("DEPRECATION")
                val dir = File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
                    "Oasis",
                )
                if (!dir.exists()) dir.mkdirs()
                val outFile = File(dir, finalName)
                src.copyTo(outFile, overwrite = true)
                MediaScannerConnection.scanFile(
                    this,
                    arrayOf(outFile.absolutePath),
                    arrayOf(mime),
                    null,
                )
                "Music/Oasis/$finalName"
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun applyEqualizer(enabled: Boolean, bandsDb: List<Double>): Boolean {
        return try {
            val eq = equalizer ?: Equalizer(0, 0).also { equalizer = it }
            eq.enabled = enabled
            if (enabled && bandsDb.isNotEmpty()) {
                val count = eq.numberOfBands.toInt()
                val range = eq.bandLevelRange
                val minLevel = range[0].toInt()
                val maxLevel = range[1].toInt()
                for (i in 0 until count) {
                    val mappedIdx = if (count <= 1) 0 else
                        ((i.toDouble() / (count - 1)) * (bandsDb.size - 1)).roundToInt()
                    val db = bandsDb[mappedIdx.coerceIn(0, bandsDb.size - 1)]
                    // Convert dB (-12..+12) to millibels, clamped to device range
                    val mb = (db * 100.0).roundToInt().coerceIn(minLevel, maxLevel)
                    eq.setBandLevel(i.toShort(), mb.toShort())
                }
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onDestroy() {
        try {
            equalizer?.release()
        } catch (_: Exception) {}
        equalizer = null
        super.onDestroy()
    }

    private fun installApk(filePath: String, result: MethodChannel.Result) {
        try {
            val file = File(filePath)
            if (!file.exists() || file.length() <= 0L) {
                result.success("error:Downloaded APK file not found")
                return
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                !packageManager.canRequestPackageInstalls()
            ) {
                val settingsIntent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(settingsIntent)
                result.success("permission_requested")
                return
            }

            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.oasis.fileprovider",
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success("ok")
        } catch (e: Exception) {
            result.success("error:${e.message ?: e.javaClass.simpleName}")
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
            return
        }
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(true)
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            requestCodeNotifications,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == requestCodeNotifications) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
}
