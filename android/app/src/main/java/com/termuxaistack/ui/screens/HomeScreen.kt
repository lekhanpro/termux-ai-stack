package com.termuxaistack.ui.screens

import androidx.compose.animation.core.*
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.termuxaistack.ui.components.ServiceStatus
import com.termuxaistack.ui.components.StatusCard
import com.termuxaistack.ui.theme.*
import com.termuxaistack.util.ApiClient
import com.termuxaistack.util.DeviceInfo
import com.termuxaistack.util.TermuxHelper
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun HomeScreen(
    onNavigateToSetup: () -> Unit,
    onNavigateToModels: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val apiClient = remember { ApiClient() }
    val scrollState = rememberScrollState()

    var termuxInstalled by remember { mutableStateOf(TermuxHelper.isTermuxInstalled(context)) }
    var ollamaStatus by remember { mutableStateOf(ServiceStatus.CHECKING) }
    var chromaStatus by remember { mutableStateOf(ServiceStatus.CHECKING) }
    var apiStatus by remember { mutableStateOf(ServiceStatus.CHECKING) }
    var deviceInfo by remember { mutableStateOf<com.termuxaistack.util.DeviceInfoData?>(null) }

    // Load device info and check statuses
    LaunchedEffect(Unit) {
        deviceInfo = DeviceInfo.get(context)
        while (true) {
            termuxInstalled = TermuxHelper.isTermuxInstalled(context)
            when (val result = apiClient.getHealth()) {
                is ApiClient.ApiResult.Success -> {
                    ollamaStatus = if (result.data.ollama == "running") ServiceStatus.RUNNING else ServiceStatus.STOPPED
                    chromaStatus = if (result.data.chromadb == "running") ServiceStatus.RUNNING else ServiceStatus.STOPPED
                    apiStatus = ServiceStatus.RUNNING
                }
                is ApiClient.ApiResult.Error -> {
                    ollamaStatus = ServiceStatus.STOPPED
                    chromaStatus = ServiceStatus.STOPPED
                    apiStatus = ServiceStatus.STOPPED
                }
            }
            delay(8000)
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(scrollState)
            .padding(horizontal = 20.dp)
    ) {
        Spacer(modifier = Modifier.height(16.dp))

        // Hero Header
        HeroHeader()

        Spacer(modifier = Modifier.height(28.dp))

        // Quick Actions
        QuickActionsSection(
            termuxInstalled = termuxInstalled,
            apiRunning = apiStatus == ServiceStatus.RUNNING,
            onSetup = onNavigateToSetup,
            onOpenTerminal = {
                val cmd = TermuxHelper.getInstallCommand()
                TermuxHelper.launchTermuxWithCommand(context, cmd)
            },
            onViewDashboard = {
                TermuxHelper.openInBrowser(context, "http://localhost:8000/docs")
            },
        )

        Spacer(modifier = Modifier.height(24.dp))

        // Status Cards Section
        Text(
            text = "Services",
            style = MaterialTheme.typography.headlineMedium,
            color = TextPrimary,
        )
        Spacer(modifier = Modifier.height(12.dp))

        StatusCard(
            serviceName = "Termux",
            status = if (termuxInstalled) ServiceStatus.RUNNING else ServiceStatus.STOPPED,
            icon = Icons.Filled.Terminal,
            subtitle = if (termuxInstalled) "Installed" else "Not installed",
            actionLabel = if (!termuxInstalled) "Install" else null,
            onAction = if (!termuxInstalled) {{ TermuxHelper.openTermuxInstallPage(context) }} else null,
        )
        Spacer(modifier = Modifier.height(10.dp))

        StatusCard(
            serviceName = "Ollama",
            status = ollamaStatus,
            icon = Icons.Filled.SmartToy,
            subtitle = "LLM Engine",
            actionLabel = if (ollamaStatus == ServiceStatus.RUNNING) "Models" else null,
            onAction = if (ollamaStatus == ServiceStatus.RUNNING) onNavigateToModels else null,
        )
        Spacer(modifier = Modifier.height(10.dp))

        StatusCard(
            serviceName = "ChromaDB",
            status = chromaStatus,
            icon = Icons.Filled.Storage,
            subtitle = "Vector Store",
        )
        Spacer(modifier = Modifier.height(10.dp))

        StatusCard(
            serviceName = "API Server",
            status = apiStatus,
            icon = Icons.Filled.Api,
            subtitle = "FastAPI :8000",
            actionLabel = if (apiStatus == ServiceStatus.RUNNING) "Docs" else null,
            onAction = if (apiStatus == ServiceStatus.RUNNING) {{
                TermuxHelper.openInBrowser(context, "http://localhost:8000/docs")
            }} else null,
        )

        Spacer(modifier = Modifier.height(28.dp))

        // Device Info Card
        deviceInfo?.let { info ->
            DeviceInfoCard(info)
        }

        Spacer(modifier = Modifier.height(24.dp))

        // Footer
        PoweredByFooter()

        Spacer(modifier = Modifier.height(24.dp))
    }
}

@Composable
private fun HeroHeader() {
    val infiniteTransition = rememberInfiniteTransition(label = "hero")
    val shimmerOffset by infiniteTransition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(3000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "shimmer"
    )

    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        // Terminal prompt aesthetic
        Text(
            text = "$ _",
            fontFamily = FontFamily.Monospace,
            fontSize = 14.sp,
            color = TerminalGreen.copy(alpha = 0.6f),
        )

        Spacer(modifier = Modifier.height(8.dp))

        Text(
            text = "termux-ai-stack",
            fontFamily = FontFamily.Monospace,
            fontWeight = FontWeight.Bold,
            fontSize = 28.sp,
            color = TerminalGreen,
            textAlign = TextAlign.Center,
        )

        Spacer(modifier = Modifier.height(6.dp))

        Text(
            text = "One-command AI dev environment",
            style = MaterialTheme.typography.bodyMedium,
            color = TextSecondary,
            textAlign = TextAlign.Center,
        )

        Spacer(modifier = Modifier.height(4.dp))

        Text(
            text = "for Android via Termux",
            style = MaterialTheme.typography.bodySmall,
            color = CyanAccent.copy(alpha = 0.7f),
            textAlign = TextAlign.Center,
        )

        Spacer(modifier = Modifier.height(12.dp))

        // Decorative gradient bar
        Box(
            modifier = Modifier
                .width(120.dp)
                .height(3.dp)
                .clip(RoundedCornerShape(2.dp))
                .background(
                    Brush.horizontalGradient(
                        colors = listOf(
                            TerminalGreen.copy(alpha = 0f),
                            TerminalGreen,
                            CyanAccent,
                            CyanAccent.copy(alpha = 0f),
                        )
                    )
                )
        )
    }
}

@Composable
private fun QuickActionsSection(
    termuxInstalled: Boolean,
    apiRunning: Boolean,
    onSetup: () -> Unit,
    onOpenTerminal: () -> Unit,
    onViewDashboard: () -> Unit,
) {
    // One-Tap Setup — big prominent button
    Button(
        onClick = onSetup,
        modifier = Modifier
            .fillMaxWidth()
            .height(56.dp),
        shape = RoundedCornerShape(16.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = TerminalGreen,
            contentColor = OnPrimary,
        ),
        elevation = ButtonDefaults.buttonElevation(
            defaultElevation = 6.dp,
            pressedElevation = 2.dp,
        ),
    ) {
        Icon(
            imageVector = Icons.Filled.RocketLaunch,
            contentDescription = null,
            modifier = Modifier.size(22.dp),
        )
        Spacer(modifier = Modifier.width(10.dp))
        Text(
            text = "One-Tap Setup",
            fontWeight = FontWeight.Bold,
            fontSize = 16.sp,
        )
    }

    Spacer(modifier = Modifier.height(12.dp))

    // Secondary action row
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        OutlinedButton(
            onClick = onOpenTerminal,
            modifier = Modifier
                .weight(1f)
                .height(48.dp),
            shape = RoundedCornerShape(12.dp),
            colors = ButtonDefaults.outlinedButtonColors(contentColor = TextPrimary),
            border = androidx.compose.foundation.BorderStroke(1.dp, DarkBorder),
            enabled = termuxInstalled,
        ) {
            Icon(
                imageVector = Icons.Filled.Terminal,
                contentDescription = null,
                modifier = Modifier.size(18.dp),
            )
            Spacer(modifier = Modifier.width(6.dp))
            Text("Terminal", fontSize = 13.sp)
        }

        OutlinedButton(
            onClick = onViewDashboard,
            modifier = Modifier
                .weight(1f)
                .height(48.dp),
            shape = RoundedCornerShape(12.dp),
            colors = ButtonDefaults.outlinedButtonColors(contentColor = TextPrimary),
            border = androidx.compose.foundation.BorderStroke(1.dp, DarkBorder),
            enabled = apiRunning,
        ) {
            Icon(
                imageVector = Icons.Filled.Dashboard,
                contentDescription = null,
                modifier = Modifier.size(18.dp),
            )
            Spacer(modifier = Modifier.width(6.dp))
            Text("Dashboard", fontSize = 13.sp)
        }
    }
}

@Composable
private fun DeviceInfoCard(info: com.termuxaistack.util.DeviceInfoData) {
    Text(
        text = "Device",
        style = MaterialTheme.typography.headlineMedium,
        color = TextPrimary,
    )
    Spacer(modifier = Modifier.height(12.dp))

    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = DarkSurfaceVariant),
        border = androidx.compose.foundation.BorderStroke(1.dp, DarkBorder.copy(alpha = 0.5f)),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            DeviceInfoRow("Device", "${info.manufacturer} ${info.model}")
            DeviceInfoRow("Android", "${info.androidVersion} (SDK ${info.sdkVersion})")
            DeviceInfoRow("Arch", info.architecture)

            Spacer(modifier = Modifier.height(12.dp))
            HorizontalDivider(color = DarkBorder, thickness = 0.5.dp)
            Spacer(modifier = Modifier.height(12.dp))

            // RAM usage bar
            ResourceBar(
                label = "RAM",
                used = info.totalRam - info.availableRam,
                total = info.totalRam,
                color = CyanAccent,
            )
            Spacer(modifier = Modifier.height(10.dp))
            // Storage usage bar
            ResourceBar(
                label = "Storage",
                used = info.totalStorage - info.availableStorage,
                total = info.totalStorage,
                color = TerminalGreen,
            )
        }
    }
}

@Composable
private fun DeviceInfoRow(label: String, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 3.dp),
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodySmall,
            color = TextTertiary,
            modifier = Modifier.width(72.dp),
        )
        Text(
            text = value,
            style = MaterialTheme.typography.bodySmall,
            fontFamily = FontFamily.Monospace,
            color = TextPrimary,
        )
    }
}

@Composable
private fun ResourceBar(
    label: String,
    used: Long,
    total: Long,
    color: Color,
) {
    val fraction = if (total > 0) (used.toFloat() / total.toFloat()).coerceIn(0f, 1f) else 0f

    Column {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = label,
                style = MaterialTheme.typography.bodySmall,
                color = TextSecondary,
            )
            Text(
                text = "${DeviceInfo.formatBytes(used)} / ${DeviceInfo.formatBytes(total)}",
                style = MaterialTheme.typography.labelSmall,
                color = TextTertiary,
            )
        }
        Spacer(modifier = Modifier.height(4.dp))
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(6.dp)
                .clip(RoundedCornerShape(3.dp))
                .background(DarkBorder)
        ) {
            Box(
                modifier = Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(fraction)
                    .clip(RoundedCornerShape(3.dp))
                    .background(
                        Brush.horizontalGradient(
                            colors = listOf(color.copy(alpha = 0.7f), color)
                        )
                    )
            )
        }
    }
}

@Composable
private fun PoweredByFooter() {
    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            text = "Powered by",
            style = MaterialTheme.typography.bodySmall,
            color = TextTertiary,
        )
        Spacer(modifier = Modifier.height(10.dp))
        Row(
            horizontalArrangement = Arrangement.spacedBy(20.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            FooterChip(icon = Icons.Filled.SmartToy, label = "Ollama")
            FooterChip(icon = Icons.Filled.Storage, label = "ChromaDB")
            FooterChip(icon = Icons.Filled.Api, label = "FastAPI")
        }
        Spacer(modifier = Modifier.height(14.dp))
        Text(
            text = "github.com/lekhanpro/termux-ai-stack",
            fontFamily = FontFamily.Monospace,
            fontSize = 10.sp,
            color = TextTertiary.copy(alpha = 0.6f),
        )
    }
}

@Composable
private fun FooterChip(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(DarkSurfaceElevated)
            .padding(horizontal = 10.dp, vertical = 6.dp),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = label,
            tint = TextTertiary,
            modifier = Modifier.size(14.dp),
        )
        Spacer(modifier = Modifier.width(5.dp))
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = TextSecondary,
        )
    }
}
