package com.termuxaistack.util

import androidx.compose.runtime.mutableStateMapOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch

/** Running and failed downloads. They continue when the user leaves the screen. */
object ModelDownloads {

    sealed interface State {
        data object Running : State
        data class Failed(val message: String) : State
    }

    val states = mutableStateMapOf<String, State>()

    private val scope: CoroutineScope = MainScope()

    fun start(client: ApiClient, model: String) {
        if (states[model] == State.Running) return
        states[model] = State.Running
        scope.launch {
            when (val result = client.pullModel(model)) {
                is ApiClient.ApiResult.Success -> states.remove(model)
                is ApiClient.ApiResult.Error -> states[model] = State.Failed(result.message)
            }
        }
    }
}

/** Ollama treats a name without a tag as `name:latest`. */
fun isInstalled(model: String, installed: Collection<String>): Boolean {
    fun full(name: String) = if (':' in name) name else "$name:latest"
    return installed.any { full(it) == full(model) }
}
