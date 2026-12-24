package com.termuxaistack.util

import com.google.gson.Gson
import com.google.gson.annotations.SerializedName
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

/** `GET /health`, see HealthResponse in src/api/schemas.py. */
data class HealthResponse(
    @SerializedName("status") val status: String = "unknown",
    @SerializedName("services") val services: List<ServiceHealth> = emptyList(),
) {
    fun isRunning(service: String): Boolean =
        services.any { it.name == service && it.status == "ok" }
}

data class ServiceHealth(
    @SerializedName("name") val name: String = "",
    @SerializedName("status") val status: String = "unknown",
)

/** One entry of `GET /v1/models`. */
data class ModelInfo(
    @SerializedName("name") val name: String = "",
    @SerializedName("size_bytes") val sizeBytes: Long = 0,
    @SerializedName("quantization") val quantization: String = "",
    @SerializedName("parameter_size") val parameterSize: String = "",
)

private data class ModelPullRequest(@SerializedName("model") val model: String)

private data class ErrorResponse(@SerializedName("detail") val detail: String? = null)

/** Client for the FastAPI server that runs in Termux on this device. */
class ApiClient(
    private val baseUrl: HttpUrl,
    private val apiKey: String = "",
) {
    constructor(connection: ConnectionSettings) :
        this("http://127.0.0.1:${connection.port}/".toHttpUrl(), connection.apiKey)

    sealed class ApiResult<out T> {
        data class Success<T>(val data: T) : ApiResult<T>()
        data class Error(val message: String) : ApiResult<Nothing>()
    }

    suspend fun getHealth(): ApiResult<HealthResponse> =
        call("health") { decode<HealthResponse>(it) }

    suspend fun getModels(): ApiResult<List<ModelInfo>> =
        call("v1/models") { decode<Array<ModelInfo>>(it).toList() }

    /** Returns when the download is complete, which can take many minutes. */
    suspend fun pullModel(modelName: String): ApiResult<Unit> {
        val body = gson.toJson(ModelPullRequest(modelName)).toRequestBody(JSON)
        return call("v1/models/pull", { post(body) }, downloadClient) { }
    }

    suspend fun deleteModel(modelName: String): ApiResult<Unit> =
        call("v1/models/$modelName", { delete() }) { }

    private fun request(path: String, build: Request.Builder.() -> Unit): Request {
        val url = baseUrl.newBuilder().addPathSegments(path).build()
        return Request.Builder()
            .url(url)
            .apply { if (apiKey.isNotEmpty()) header("Authorization", "Bearer $apiKey") }
            .apply(build)
            .build()
    }

    private suspend fun <T> call(
        path: String,
        build: Request.Builder.() -> Unit = {},
        client: OkHttpClient = Companion.client,
        parse: (String) -> T,
    ): ApiResult<T> = withContext(Dispatchers.IO) {
        val request = try {
            request(path, build)
        } catch (e: IllegalArgumentException) {
            // OkHttp accepts only ASCII in a header
            return@withContext ApiResult.Error(BAD_KEY)
        }
        try {
            client.newCall(request).execute().use { response ->
                val body = response.body?.string().orEmpty()
                if (response.isSuccessful) {
                    ApiResult.Success(parse(body))
                } else {
                    ApiResult.Error(errorMessage(response.code, body))
                }
            }
        } catch (e: IOException) {
            ApiResult.Error(e.message ?: "Connection failed")
        } catch (e: RuntimeException) {
            // Something other than our API answers on this port
            ApiResult.Error("Unexpected response from the server")
        }
    }

    /** Gson returns null for an empty body, whatever type is asked for. */
    private inline fun <reified T : Any> decode(json: String): T =
        gson.fromJson(json, T::class.java) ?: error("Empty response")

    private fun errorMessage(code: Int, body: String): String {
        if (code == 401) return BAD_KEY
        val detail = runCatching { gson.fromJson(body, ErrorResponse::class.java)?.detail }.getOrNull()
        return detail ?: "Server returned $code"
    }

    private companion object {
        const val BAD_KEY = "The API key is missing or wrong. Check it in Settings."
        val JSON = "application/json".toMediaType()
        val gson = Gson()

        val client: OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(5, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .build()

        val downloadClient: OkHttpClient = client.newBuilder()
            .readTimeout(0, TimeUnit.SECONDS)
            .build()
    }
}
