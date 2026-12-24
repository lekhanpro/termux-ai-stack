package com.termuxaistack.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.termuxaistack.ui.theme.*
import com.termuxaistack.util.ApiClient
import com.termuxaistack.util.ConnectionSettings
import com.termuxaistack.util.DeviceInfo
import com.termuxaistack.util.ModelDownloads
import com.termuxaistack.util.ModelInfo
import com.termuxaistack.util.isInstalled
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

data class AvailableModel(
    val name: String,
    val displayName: String,
    val size: String,
    val quantization: String,
    val description: String,
    val color: androidx.compose.ui.graphics.Color,
)

// Names and download sizes from the Ollama library
private val popularModels = listOf(
    AvailableModel("tinyllama", "TinyLlama", "638 MB", "Q4_0", "Tiny but capable", ModelPurple),
    AvailableModel("qwen2.5:1.5b", "Qwen 2.5 1.5B", "986 MB", "Q4_K_M", "Alibaba's efficient model", CyanAccent),
    AvailableModel("deepseek-r1:1.5b", "DeepSeek R1 1.5B", "1.1 GB", "Q4_K_M", "Reasoning-focused model", TerminalGreen),
    AvailableModel("llama3.2:1b", "Llama 3.2 1B", "1.3 GB", "Q8_0", "Meta's smallest Llama", ModelPink),
    AvailableModel("gemma2:2b", "Gemma 2 2B", "1.6 GB", "Q4_0", "Google's lightweight model", ModelOrange),
    AvailableModel("phi3:mini", "Phi-3 Mini", "2.2 GB", "Q4_0", "Microsoft's compact model, 6 GB+ RAM", ModelBlue),
    AvailableModel("mistral:7b", "Mistral 7B", "4.4 GB", "Q4_K_M", "Best for 8 GB+ RAM", ModelPurple),
    AvailableModel("codellama:7b", "Code Llama 7B", "3.8 GB", "Q4_0", "Code generation, 8 GB+ RAM", ModelBlue),
)

@Composable
fun ModelsScreen() {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val apiClient = remember { ApiClient(ConnectionSettings.load(context)) }

    var installedModels by remember { mutableStateOf<List<ModelInfo>>(emptyList()) }
    var isLoading by remember { mutableStateOf(true) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    var deleteError by remember { mutableStateOf<String?>(null) }
    val downloads = ModelDownloads.states

    suspend fun refresh() {
        when (val result = apiClient.getModels()) {
            is ApiClient.ApiResult.Success -> {
                installedModels = result.data
                errorMessage = null
            }
            is ApiClient.ApiResult.Error -> {
                installedModels = emptyList()
                errorMessage = result.message
            }
        }
        isLoading = false
    }

    // Also when a download ends, to show its model at once
    val runningDownloads = downloads.values.count { it == ModelDownloads.State.Running }
    LaunchedEffect(runningDownloads) {
        while (true) {
            refresh()
            delay(10000)
        }
    }

    val installedNames = installedModels.map { it.name }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // Header
        item {
            Text(
                text = "AI Models",
                style = MaterialTheme.typography.displayMedium,
                color = TextPrimary,
            )
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                text = "Manage your local AI models",
                style = MaterialTheme.typography.bodyMedium,
                color = TextSecondary,
            )
        }

        // Storage indicator
        item {
            Spacer(modifier = Modifier.height(4.dp))
            StorageUsageCard(
                when {
                    isLoading -> "Checking..."
                    errorMessage != null -> "Unknown"
                    installedModels.isEmpty() -> "No models installed"
                    else -> DeviceInfo.formatBytes(installedModels.sumOf { it.sizeBytes })
                }
            )
        }

        // Connection status
        if (errorMessage != null) {
            item {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(12.dp),
                    colors = CardDefaults.cardColors(containerColor = StatusWarning.copy(alpha = 0.1f)),
                ) {
                    Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Filled.WifiOff, null, tint = StatusWarning, modifier = Modifier.size(20.dp))
                        Spacer(Modifier.width(10.dp))
                        Column {
                            Text(
                                "Cannot load the models",
                                style = MaterialTheme.typography.bodyMedium,
                                fontWeight = FontWeight.SemiBold,
                                color = StatusWarning,
                            )
                            Text(
                                "$errorMessage\nIn Termux, run: termux-ai-stack start",
                                style = MaterialTheme.typography.bodySmall,
                                color = TextSecondary,
                            )
                        }
                    }
                }
            }
        }

        // Installed models section
        if (installedModels.isNotEmpty()) {
            item {
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = "Installed",
                    style = MaterialTheme.typography.headlineMedium,
                    color = TextPrimary,
                )
            }
            // Keys are unique in the whole list, and a model can be in both sections
            items(installedModels, key = { "installed ${it.name}" }) { model ->
                InstalledModelCard(
                    model = model,
                    onDelete = {
                        scope.launch {
                            val result = apiClient.deleteModel(model.name)
                            deleteError = (result as? ApiClient.ApiResult.Error)?.message
                            refresh()
                        }
                    },
                )
            }
        }

        deleteError?.let { message ->
            item {
                Text(message, style = MaterialTheme.typography.bodySmall, color = ErrorRed)
            }
        }

        // Available models section
        item {
            Spacer(modifier = Modifier.height(8.dp))
            Text(
                text = "Available Models",
                style = MaterialTheme.typography.headlineMedium,
                color = TextPrimary,
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = "Optimized for mobile devices",
                style = MaterialTheme.typography.bodySmall,
                color = TextTertiary,
            )
        }

        items(popularModels, key = { "available ${it.name}" }) { model ->
            val download = downloads[model.name]

            AvailableModelCard(
                model = model,
                isInstalled = isInstalled(model.name, installedNames),
                isPulling = download == ModelDownloads.State.Running,
                error = (download as? ModelDownloads.State.Failed)?.message,
                canPull = !isLoading && errorMessage == null,
                onPull = { ModelDownloads.start(apiClient, model.name) },
            )
        }

        item { Spacer(modifier = Modifier.height(16.dp)) }
    }
}

@Composable
private fun StorageUsageCard(usage: String) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = DarkSurfaceVariant),
        border = androidx.compose.foundation.BorderStroke(1.dp, DarkBorder.copy(alpha = 0.5f)),
    ) {
        Row(
            modifier = Modifier.padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .size(40.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(CyanAccent.copy(alpha = 0.12f)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(Icons.Filled.SdStorage, null, tint = CyanAccent, modifier = Modifier.size(22.dp))
            }
            Spacer(Modifier.width(14.dp))
            Column {
                Text(
                    text = "Models Storage",
                    style = MaterialTheme.typography.titleMedium,
                    color = TextPrimary,
                )
                Text(
                    text = usage,
                    style = MaterialTheme.typography.bodySmall,
                    fontFamily = FontFamily.Monospace,
                    color = CyanAccent,
                )
            }
        }
    }
}

@Composable
private fun InstalledModelCard(
    model: ModelInfo,
    onDelete: () -> Unit,
) {
    var showDeleteConfirm by remember { mutableStateOf(false) }

    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = DarkSurfaceVariant),
        border = androidx.compose.foundation.BorderStroke(1.dp, TerminalGreen.copy(alpha = 0.2f)),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier
                        .size(40.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(TerminalGreen.copy(alpha = 0.12f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Filled.SmartToy, null, tint = TerminalGreen, modifier = Modifier.size(22.dp))
                }
                Spacer(Modifier.width(12.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = model.name,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                        color = TextPrimary,
                    )
                    Row {
                        Text(
                            text = DeviceInfo.formatBytes(model.sizeBytes),
                            style = MaterialTheme.typography.labelSmall,
                            color = TextTertiary,
                        )
                        if (model.quantization.isNotEmpty()) {
                            Text(" · ", style = MaterialTheme.typography.labelSmall, color = TextTertiary)
                            Text(
                                text = model.quantization,
                                style = MaterialTheme.typography.labelSmall,
                                color = CyanAccent,
                            )
                        }
                        if (model.parameterSize.isNotEmpty()) {
                            Text(" · ", style = MaterialTheme.typography.labelSmall, color = TextTertiary)
                            Text(
                                text = model.parameterSize,
                                style = MaterialTheme.typography.labelSmall,
                                color = ModelPurple,
                            )
                        }
                    }
                }

                IconButton(onClick = { showDeleteConfirm = !showDeleteConfirm }) {
                    Icon(
                        Icons.Filled.DeleteOutline,
                        contentDescription = "Delete ${model.name}",
                        tint = TextTertiary,
                    )
                }
            }

            AnimatedVisibility(visible = showDeleteConfirm) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 12.dp),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        "Delete this model?",
                        style = MaterialTheme.typography.bodySmall,
                        color = ErrorRed,
                        modifier = Modifier.weight(1f),
                    )
                    TextButton(onClick = { showDeleteConfirm = false }) {
                        Text("Cancel", color = TextSecondary)
                    }
                    Spacer(Modifier.width(8.dp))
                    Button(
                        onClick = {
                            onDelete()
                            showDeleteConfirm = false
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = ErrorRed, contentColor = OnError),
                        shape = RoundedCornerShape(8.dp),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 6.dp),
                    ) {
                        Text("Delete", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                    }
                }
            }
        }
    }
}

@Composable
private fun AvailableModelCard(
    model: AvailableModel,
    isInstalled: Boolean,
    isPulling: Boolean,
    error: String?,
    canPull: Boolean,
    onPull: () -> Unit,
) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = DarkSurfaceVariant),
        border = androidx.compose.foundation.BorderStroke(
            1.dp,
            if (isInstalled) TerminalGreen.copy(alpha = 0.15f) else DarkBorder.copy(alpha = 0.5f)
        ),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .size(44.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(model.color.copy(alpha = 0.12f)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Filled.SmartToy,
                    contentDescription = null,
                    tint = model.color,
                    modifier = Modifier.size(24.dp),
                )
            }

            Spacer(Modifier.width(14.dp))

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = model.displayName,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = TextPrimary,
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    text = model.description,
                    style = MaterialTheme.typography.bodySmall,
                    color = TextSecondary,
                )
                Spacer(Modifier.height(4.dp))
                Row {
                    ModelTag(text = model.size)
                    Spacer(Modifier.width(6.dp))
                    ModelTag(text = model.quantization)
                }
                if (error != null) {
                    Spacer(Modifier.height(4.dp))
                    Text(text = error, style = MaterialTheme.typography.bodySmall, color = ErrorRed)
                }
            }

            Spacer(Modifier.width(8.dp))

            if (isInstalled) {
                Icon(
                    Icons.Filled.CheckCircle,
                    contentDescription = "Installed",
                    tint = TerminalGreen,
                    modifier = Modifier.size(24.dp),
                )
            } else if (isPulling) {
                CircularProgressIndicator(
                    modifier = Modifier.size(24.dp),
                    strokeWidth = 2.5.dp,
                    color = model.color,
                )
            } else {
                FilledTonalButton(
                    onClick = onPull,
                    enabled = canPull,
                    shape = RoundedCornerShape(10.dp),
                    colors = ButtonDefaults.filledTonalButtonColors(
                        containerColor = model.color.copy(alpha = 0.15f),
                        contentColor = model.color,
                    ),
                    contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                ) {
                    Icon(Icons.Filled.Download, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("Pull", fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                }
            }
        }
    }
}

@Composable
private fun ModelTag(text: String) {
    Text(
        text = text,
        fontFamily = FontFamily.Monospace,
        fontSize = 10.sp,
        color = TextTertiary,
        modifier = Modifier
            .clip(RoundedCornerShape(4.dp))
            .background(DarkSurfaceElevated)
            .padding(horizontal = 6.dp, vertical = 2.dp),
    )
}
