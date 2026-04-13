package com.termuxaistack.util

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.widget.Toast

object TermuxHelper {

    private const val TERMUX_PACKAGE = "com.termux"
    private const val TERMUX_API_PACKAGE = "com.termux.api"
    private const val FDROID_TERMUX_URL = "https://f-droid.org/en/packages/com.termux/"
    private const val GITHUB_TERMUX_URL = "https://github.com/termux/termux-app/releases/latest"

    fun isTermuxInstalled(context: Context): Boolean {
        return try {
            context.packageManager.getPackageInfo(TERMUX_PACKAGE, 0)
            true
        } catch (e: PackageManager.NameNotFoundException) {
            false
        }
    }

    fun isTermuxApiInstalled(context: Context): Boolean {
        return try {
            context.packageManager.getPackageInfo(TERMUX_API_PACKAGE, 0)
            true
        } catch (e: PackageManager.NameNotFoundException) {
            false
        }
    }

    fun launchTermux(context: Context) {
        val intent = context.packageManager.getLaunchIntentForPackage(TERMUX_PACKAGE)
        if (intent != null) {
            context.startActivity(intent)
        } else {
            Toast.makeText(context, "Termux is not installed", Toast.LENGTH_SHORT).show()
        }
    }

    fun launchTermuxWithCommand(context: Context, command: String) {
        // Use Termux RUN_COMMAND intent if Termux:API is installed
        if (isTermuxApiInstalled(context)) {
            val intent = Intent().apply {
                setClassName(TERMUX_PACKAGE, "com.termux.app.RunCommandService")
                action = "com.termux.RUN_COMMAND"
                putExtra("com.termux.RUN_COMMAND_PATH", "/data/data/com.termux/files/usr/bin/bash")
                putExtra("com.termux.RUN_COMMAND_ARGUMENTS", arrayOf("-c", command))
                putExtra("com.termux.RUN_COMMAND_BACKGROUND", false)
            }
            try {
                context.startService(intent)
            } catch (e: Exception) {
                // Fallback: copy command and open Termux
                copyCommandAndLaunch(context, command)
            }
        } else {
            copyCommandAndLaunch(context, command)
        }
    }

    fun copyCommandAndLaunch(context: Context, command: String) {
        copyToClipboard(context, command)
        Toast.makeText(context, "Command copied! Paste it in Termux", Toast.LENGTH_LONG).show()
        launchTermux(context)
    }

    fun copyToClipboard(context: Context, text: String) {
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = ClipData.newPlainText("termux-ai-stack command", text)
        clipboard.setPrimaryClip(clip)
    }

    fun openTermuxInstallPage(context: Context) {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(FDROID_TERMUX_URL))
        try {
            context.startActivity(intent)
        } catch (e: Exception) {
            // Fallback to GitHub releases
            val fallbackIntent = Intent(Intent.ACTION_VIEW, Uri.parse(GITHUB_TERMUX_URL))
            context.startActivity(fallbackIntent)
        }
    }

    fun openInBrowser(context: Context, url: String) {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
        try {
            context.startActivity(intent)
        } catch (e: Exception) {
            Toast.makeText(context, "Cannot open browser", Toast.LENGTH_SHORT).show()
        }
    }

    fun getInstallCommand(): String {
        return "curl -sL https://raw.githubusercontent.com/lekhanpro/termux-ai-stack/main/installer/install.sh | bash"
    }
}
