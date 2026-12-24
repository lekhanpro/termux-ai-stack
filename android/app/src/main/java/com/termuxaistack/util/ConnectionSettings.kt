package com.termuxaistack.util

import android.content.Context

/** How to reach the API server. Must match `termux-ai-stack config` in Termux. */
data class ConnectionSettings(
    val port: Int = DEFAULT_PORT,
    val apiKey: String = "",
) {
    val docsUrl: String get() = "http://localhost:$port/docs"

    fun save(context: Context) {
        preferences(context).edit()
            .putInt(KEY_PORT, port)
            .putString(KEY_API_KEY, apiKey)
            .apply()
    }

    companion object {
        const val DEFAULT_PORT = 8000
        private const val KEY_PORT = "api_port"
        private const val KEY_API_KEY = "api_key"

        fun load(context: Context): ConnectionSettings = preferences(context).run {
            ConnectionSettings(
                port = getInt(KEY_PORT, DEFAULT_PORT),
                apiKey = getString(KEY_API_KEY, null).orEmpty(),
            )
        }

        /** The port, or null if the text is not a valid one. */
        fun parsePort(text: String): Int? = text.trim().toIntOrNull()?.takeIf { it in 1..65535 }

        private fun preferences(context: Context) =
            context.getSharedPreferences("connection", Context.MODE_PRIVATE)
    }
}
