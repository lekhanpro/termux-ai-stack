package com.termuxaistack.util

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.Environment
import android.os.StatFs
import java.util.Locale

data class DeviceInfoData(
    val model: String,
    val manufacturer: String,
    val androidVersion: String,
    val sdkVersion: Int,
    val architecture: String,
    val totalRam: Long,
    val availableRam: Long,
    val totalStorage: Long,
    val availableStorage: Long,
)

object DeviceInfo {

    fun get(context: Context): DeviceInfoData {
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memInfo)

        val statFs = StatFs(Environment.getDataDirectory().path)

        return DeviceInfoData(
            model = Build.MODEL,
            manufacturer = Build.MANUFACTURER.replaceFirstChar { it.uppercase() },
            androidVersion = Build.VERSION.RELEASE,
            sdkVersion = Build.VERSION.SDK_INT,
            architecture = getArchitecture(),
            totalRam = memInfo.totalMem,
            availableRam = memInfo.availMem,
            totalStorage = statFs.totalBytes,
            availableStorage = statFs.availableBytes,
        )
    }

    private fun getArchitecture(): String {
        val abis = Build.SUPPORTED_ABIS
        return when {
            abis.any { it.contains("arm64") } -> "arm64-v8a (64-bit)"
            abis.any { it.contains("armeabi") } -> "armeabi-v7a (32-bit)"
            abis.any { it.contains("x86_64") } -> "x86_64 (64-bit)"
            abis.any { it.contains("x86") } -> "x86 (32-bit)"
            else -> abis.firstOrNull() ?: "Unknown"
        }
    }

    fun formatBytes(bytes: Long): String {
        val gb = bytes / (1024.0 * 1024.0 * 1024.0)
        return if (gb >= 1.0) {
            String.format(Locale.US, "%.1f GB", gb)
        } else {
            val mb = bytes / (1024.0 * 1024.0)
            String.format(Locale.US, "%.0f MB", mb)
        }
    }

    fun isArm64(): Boolean {
        return Build.SUPPORTED_ABIS.any { it.contains("arm64") }
    }

    fun hasEnoughRam(context: Context): Boolean {
        val info = get(context)
        val totalGb = info.totalRam / (1024.0 * 1024.0 * 1024.0)
        // A "3 GB" phone reports less; same limit as installer/utils/checks.sh
        return totalGb >= 2.55
    }

    fun hasEnoughStorage(context: Context): Boolean {
        val info = get(context)
        val availGb = info.availableStorage / (1024.0 * 1024.0 * 1024.0)
        return availGb >= 4.0
    }
}
