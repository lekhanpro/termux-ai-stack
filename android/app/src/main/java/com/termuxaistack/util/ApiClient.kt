package com.termuxaistack.util

import com.google.gson.Gson
import com.google.gson.annotations.SerializedName
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit

data class HealthResponse(
    @SerializedName("status") val status: String = "unknown",
    @SerializedName("ollama") val ollama: String = "stopped",
    @SerializedName("chromadb") val chromadb: String = "stopped",
    @SerializedName("api") val api: String = "stopped",
)

data class ModelInfo(
    @SerializedName("name") val name: String = "",
    @SerializedName("size") val size: Long = 0,
    @SerializedName("quantization") val quantization: String = "",
    @SerializedName("modified_at") val modifiedAt: String = "",
    @SerializedName("digest") val digest: String = "",
    @SerializedName("parameter_size") val parameterSize: String = "",
)

data class ModelsResponse(
    @SerializedName("models") val models: List<ModelInfo> = emptyList(),
)

data class SystemStats(
    @SerializedName("cpu_usage") val cpuUsage: Float = 0f,
    @SerializedName("memory_used") val memoryUsed: Long = 0,
    @SerializedName("memory_total") val memoryTotal: Long = 0,
    @SerializedName("disk_used") val diskUsed: Long = 0,
    @SerializedName("disk_total") val diskTotal: Long = 0,
)

class ApiClient(
    private val baseUrl: String = "http://localhost:8000"
) {
    private val client = OkHttpClient.Builder()
        .connectTimeout(5, TimeUnit.SECONDS)
        .readTimeout(10, TimeUnit.SECONDS)
        .writeTimeout(10, TimeUnit.SECONDS)
        .build()

    private val gson = Gson()

    sealed class ApiResult<out T> {
        data class Success<T>(val data: T) : ApiResult<T>()
        data class Error(val message: String) : ApiResult<Nothing>()
    }

    suspend fun getHealth(): ApiResult<HealthResponse> = withContext(Dispatchers.IO) {
        try {
            val request = Request.Builder()
                .url("$baseUrl/health")
                .get()
                .build()
            val response = client.newCall(request).execute()
            if (response.isSuccessful) {
                val body = response.body?.string() ?: "{}"
                val health = gson.fromJson(body, HealthResponse::class.java)
                ApiResult.Success(health)
            } else {
                ApiResult.Error("Server returned ${response.code}")
            }
        } catch (e: Exception) {
            ApiResult.Error(e.message ?: "Connection failed")
        }
    }

    suspend fun getModels(): ApiResult<ModelsResponse> = withContext(Dispatchers.IO) {
        try {
            val request = Request.Builder()
                .url("$baseUrl/models")
                .get()
                .build()
            val response = client.newCall(request).execute()
            if (response.isSuccessful) {
                val body = response.body?.string() ?: "{}"
                val models = gson.fromJson(body, ModelsResponse::class.java)
                ApiResult.Success(models)
            } else {
                ApiResult.Error("Server returned ${response.code}")
            }
        } catch (e: Exception) {
            ApiResult.Error(e.message ?: "Connection failed")
        }
    }

    suspend fun getStats(): ApiResult<SystemStats> = withContext(Dispatchers.IO) {
        try {
            val request = Request.Builder()
                .url("$baseUrl/stats")
                .get()
                .build()
            val response = client.newCall(request).execute()
            if (response.isSuccessful) {
                val body = response.body?.string() ?: "{}"
                val stats = gson.fromJson(body, SystemStats::class.java)
                ApiResult.Success(stats)
            } else {
                ApiResult.Error("Server returned ${response.code}")
            }
        } catch (e: Exception) {
            ApiResult.Error(e.message ?: "Connection failed")
        }
    }

    suspend fun pullModel(modelName: String): ApiResult<String> = withContext(Dispatchers.IO) {
        try {
            val request = Request.Builder()
                .url("$baseUrl/models/pull?name=$modelName")
                .post(okhttp3.RequestBody.create(null, ByteArray(0)))
                .build()
            val response = client.newCall(request).execute()
            if (response.isSuccessful) {
                ApiResult.Success("Pull started for $modelName")
            } else {
                ApiResult.Error("Failed to pull model: ${response.code}")
            }
        } catch (e: Exception) {
            ApiResult.Error(e.message ?: "Connection failed")
        }
    }

    suspend fun deleteModel(modelName: String): ApiResult<String> = withContext(Dispatchers.IO) {
        try {
            val request = Request.Builder()
                .url("$baseUrl/models/$modelName")
                .delete()
                .build()
            val response = client.newCall(request).execute()
            if (response.isSuccessful) {
                ApiResult.Success("Deleted $modelName")
            } else {
                ApiResult.Error("Failed to delete: ${response.code}")
            }
        } catch (e: Exception) {
            ApiResult.Error(e.message ?: "Connection failed")
        }
    }

    suspend fun isServerReachable(): Boolean = withContext(Dispatchers.IO) {
        try {
            val request = Request.Builder()
                .url("$baseUrl/health")
                .get()
                .build()
            val response = client.newCall(request).execute()
            response.isSuccessful
        } catch (e: Exception) {
            false
        }
    }
}
