package com.termuxaistack.util

import com.termuxaistack.util.ApiClient.ApiResult
import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The responses are copied from the API server in src/api. */
class ApiClientTest {

    @get:Rule
    val server = MockWebServer()

    private val client by lazy { ApiClient(server.url("/")) }

    private fun respond(body: String, code: Int = 200) {
        server.enqueue(MockResponse().setResponseCode(code).setBody(body))
    }

    @Test
    fun `reads the health of each service`() = runBlocking {
        respond(
            """{"status":"degraded","services":[{"name":"ollama","status":"ok"},""" +
                """{"name":"chromadb","status":"unavailable"}]}"""
        )
        val health = (client.getHealth() as ApiResult.Success).data
        assertTrue(health.isRunning("ollama"))
        assertFalse(health.isRunning("chromadb"))
        assertEquals("/health", server.takeRequest().path)
    }

    @Test
    fun `lists models with their size in bytes`() = runBlocking {
        respond(
            """[{"name":"phi3:mini","size":"2.0 GB","size_bytes":2176178913,"modified_at":"2026-01-01",""" +
                """"digest":"4f2222927938","parameter_size":"3.8B","quantization":"Q4_0"}]"""
        )
        val models = (client.getModels() as ApiResult.Success).data
        assertEquals(listOf(ModelInfo("phi3:mini", 2176178913, "Q4_0", "3.8B")), models)
        assertEquals("/v1/models", server.takeRequest().path)
    }

    @Test
    fun `pulls with a JSON body and deletes names with slashes`() = runBlocking {
        respond("""{"model":"tinyllama","status":"success"}""")
        respond("", code = 204)
        assertTrue(client.pullModel("tinyllama") is ApiResult.Success)
        assertTrue(client.deleteModel("hf.co/user/model:q4") is ApiResult.Success)

        val pull = server.takeRequest()
        assertEquals("POST /v1/models/pull", "${pull.method} ${pull.path}")
        assertEquals("""{"model":"tinyllama"}""", pull.body.readUtf8())
        assertTrue(pull.getHeader("Content-Type")!!.startsWith("application/json"))
        assertNull(pull.getHeader("Authorization"))

        val delete = server.takeRequest()
        assertEquals("DELETE /v1/models/hf.co/user/model:q4", "${delete.method} ${delete.path}")
    }

    @Test
    fun `sends the API key`() = runBlocking {
        respond("[]")
        ApiClient(server.url("/"), apiKey = "secret").getModels()
        assertEquals("Bearer secret", server.takeRequest().getHeader("Authorization"))
    }

    @Test
    fun `an API key that cannot be sent is an error, not a crash`() = runBlocking {
        val result = ApiClient(server.url("/"), apiKey = "clé").getHealth()
        assertTrue((result as ApiResult.Error).message.contains("Settings"))
        assertEquals(0, server.requestCount)
    }

    @Test
    fun `shows the reason the server gives`() = runBlocking {
        respond("""{"detail":"model 'x' not found"}""", code = 404)
        assertEquals(ApiResult.Error("model 'x' not found"), client.deleteModel("x"))
        respond("""{"detail":[{"msg":"validation error"}]}""", code = 422)
        assertEquals(ApiResult.Error("Server returned 422"), client.pullModel(""))
        respond("""{"error":"unauthorized"}""", code = 401)
        assertTrue((client.getModels() as ApiResult.Error).message.contains("Settings"))
    }

    @Test
    fun `another server on the port is an error, not a crash`() = runBlocking {
        respond("<html>hello</html>")
        assertTrue(client.getModels() is ApiResult.Error)
        respond("")
        assertTrue(client.getHealth() is ApiResult.Error)
    }

    @Test
    fun `only the exact tag counts as installed`() {
        assertTrue(isInstalled("tinyllama", listOf("tinyllama:latest")))
        assertTrue(isInstalled("llama3.2:1b", listOf("llama3.2:1b")))
        assertFalse(isInstalled("llama3.2:1b", listOf("llama3.2:3b")))
    }

    @Test
    fun `validates ports`() {
        assertEquals(8080, ConnectionSettings.parsePort(" 8080 "))
        listOf("", "0", "65536", "80a", "-1").forEach { assertNull(it, ConnectionSettings.parsePort(it)) }
    }
}
