package com.example.oasis

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.audiofx.Equalizer
import android.net.Uri
import android.os.Build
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
