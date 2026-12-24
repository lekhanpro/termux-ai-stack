package com.termuxaistack.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.termuxaistack.ui.components.TerminalOutput
import com.termuxaistack.ui.theme.*
import com.termuxaistack.util.ApiClient
import com.termuxaistack.util.ConnectionSettings
import com.termuxaistack.util.DeviceInfo
import com.termuxaistack.util.TermuxHelper
import kotlinx.coroutines.launch

enum class SetupStep { REQUIREMENTS, INSTALL_TERMUX, RUN_INSTALLER, VERIFY }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SetupScreen(
    onSetupComplete: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val scrollState = rememberScrollState()

    // Saved, because Android may end this app while the installer runs in Termux
    var currentStep by rememberSaveable { mutableStateOf(SetupStep.REQUIREMENTS) }
    var terminalLines by rememberSaveable { mutableStateOf(listOf("$ termux-ai-stack setup")) }

    // Requirements check
    val deviceInfo = remember { DeviceInfo.get(context) }
    val isArm64 = remember { DeviceInfo.isArm64() }
    val hasEnoughRam = remember { DeviceInfo.hasEnoughRam(context) }
    val hasEnoughStorage = remember { DeviceInfo.hasEnoughStorage(context) }
    val termuxInstalled = remember { mutableStateOf(TermuxHelper.isTermuxInstalled(context)) }

    Scaffold(
        containerColor = DarkBackground,
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = "Setup Wizard",
                        style = MaterialTheme.typography.titleLarge,
                        fontFamily = FontFamily.Monospace,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = onSetupComplete) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = DarkBackground,
                    titleContentColor = TextPrimary,
                    navigationIconContentColor = TextPrimary,
                ),
            )
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(scrollState)
                .padding(horizontal = 20.dp)
        ) {
            // Progress indicator
            SetupProgressBar(currentStep)

            Spacer(modifier = Modifier.height(24.dp))

            // Step content
            when (currentStep) {
                SetupStep.REQUIREMENTS -> {
                    StepHeader(
                        step = 1,
                        title = "Check Requirements",
                        description = "Verifying your device meets minimum specs"
                    )
                    Spacer(modifier = Modifier.height(16.dp))

                    RequirementRow(
                        label = "Architecture",
                        value = deviceInfo.architecture,
                        passed = isArm64,
                        requirement = "arm64 required",
                    )
                    RequirementRow(
                        label = "RAM",
                        value = DeviceInfo.formatBytes(deviceInfo.totalRam),
                        passed = hasEnoughRam,
                        requirement = "3 GB minimum",
                    )
                    RequirementRow(
                        label = "Storage",
                        value = "${DeviceInfo.formatBytes(deviceInfo.availableStorage)} free",
                        passed = hasEnoughStorage,
                        requirement = "4 GB minimum",
                    )
                    RequirementRow(
                        label = "Android",
                        value = "API ${deviceInfo.sdkVersion}",
                        passed = deviceInfo.sdkVersion >= 24,
                        requirement = "API 24+ (Android 7.0)",
                    )

                    Spacer(modifier = Modifier.height(20.dp))

                    val allPassed = isArm64 && hasEnoughRam && hasEnoughStorage && deviceInfo.sdkVersion >= 24

                    if (!allPassed) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = ErrorRed.copy(alpha = 0.1f)),
                        ) {
                            Row(modifier = Modifier.padding(14.dp)) {
                                Icon(Icons.Filled.Warning, null, tint = ErrorRed, modifier = Modifier.size(20.dp))
                                Spacer(Modifier.width(10.dp))
                                Text(
                                    "Your device does not meet all requirements. Installation may fail.",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ErrorRed,
                                )
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(20.dp))

                    Button(
                        onClick = {
                            scope.launch {
                                terminalLines = terminalLines +
                                    if (allPassed) "✓ Requirements check passed" else "[WARN] Requirements not met"
                                currentStep = SetupStep.INSTALL_TERMUX
                            }
                        },
                        modifier = Modifier.fillMaxWidth().height(50.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = TerminalGreen, contentColor = OnPrimary),
                    ) {
                        Text("Continue", fontWeight = FontWeight.Bold)
                    }
                }

                SetupStep.INSTALL_TERMUX -> {
                    StepHeader(
                        step = 2,
                        title = "Install Termux",
                        description = "The terminal emulator that powers the AI stack"
                    )
                    Spacer(modifier = Modifier.height(16.dp))

                    if (termuxInstalled.value) {
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(12.dp),
                            colors = CardDefaults.cardColors(containerColor = StatusRunning.copy(alpha = 0.1f)),
                        ) {
                            Row(
                                modifier = Modifier.padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Icon(Icons.Filled.CheckCircle, null, tint = StatusRunning, modifier = Modifier.size(22.dp))
                                Spacer(Modifier.width(10.dp))
                                Text(
                                    "Termux is already installed!",
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = StatusRunning,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }
                    } else {
                        Text(
                            text = "Install Termux from F-Droid (recommended) or GitHub Releases. Do NOT use the Play Store version.",
                            style = MaterialTheme.typography.bodyMedium,
                            color = TextSecondary,
                        )

                        Spacer(modifier = Modifier.height(16.dp))

                        OutlinedButton(
                            onClick = { TermuxHelper.openTermuxInstallPage(context) },
                            modifier = Modifier.fillMaxWidth().height(48.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = CyanAccent),
                            border = androidx.compose.foundation.BorderStroke(1.dp, CyanAccent.copy(alpha = 0.5f)),
                        ) {
                            Icon(Icons.Filled.Download, null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(8.dp))
                            Text("Download from F-Droid")
                        }
                    }

                    Spacer(modifier = Modifier.height(20.dp))

                    Button(
                        onClick = {
                            termuxInstalled.value = TermuxHelper.isTermuxInstalled(context)
                            if (termuxInstalled.value) {
                                terminalLines = terminalLines + "✓ Termux found"
                                currentStep = SetupStep.RUN_INSTALLER
                            } else {
                                terminalLines = terminalLines + "✗ Termux not detected — install it first"
                            }
                        },
                        modifier = Modifier.fillMaxWidth().height(50.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = TerminalGreen, contentColor = OnPrimary),
                    ) {
                        Text("Continue", fontWeight = FontWeight.Bold)
                    }
                }

                SetupStep.RUN_INSTALLER -> {
                    StepHeader(
                        step = 3,
                        title = "Run Installer",
                        description = "Execute the one-line installer in Termux"
                    )
                    Spacer(modifier = Modifier.height(16.dp))

                    val installCmd = TermuxHelper.getInstallCommand(context)

                    // Command display
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(12.dp),
                        colors = CardDefaults.cardColors(containerColor = DarkBackground),
                        border = androidx.compose.foundation.BorderStroke(1.dp, DarkBorder),
                    ) {
                        Row(
                            modifier = Modifier.padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = "$ ",
                                fontFamily = FontFamily.Monospace,
                                fontSize = 12.sp,
                                color = TerminalGreen,
                            )
                            Text(
                                text = installCmd,
                                fontFamily = FontFamily.Monospace,
                                fontSize = 11.sp,
                                color = TextPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            IconButton(
                                onClick = {
                                    TermuxHelper.copyToClipboard(context, installCmd)
                                    terminalLines = terminalLines + "✓ Command copied to clipboard"
                                },
                                modifier = Modifier.size(32.dp),
                            ) {
                                Icon(Icons.Filled.ContentCopy, "Copy command", tint = TextTertiary, modifier = Modifier.size(16.dp))
                            }
                        }
                    }

                    Spacer(modifier = Modifier.height(16.dp))

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        OutlinedButton(
                            onClick = {
                                TermuxHelper.copyToClipboard(context, installCmd)
                                terminalLines = terminalLines + "✓ Command copied to clipboard"
                            },
                            modifier = Modifier.weight(1f).height(48.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = TextPrimary),
                            border = androidx.compose.foundation.BorderStroke(1.dp, DarkBorder),
                        ) {
                            Icon(Icons.Filled.ContentCopy, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("Copy", fontSize = 13.sp)
                        }

                        Button(
                            onClick = {
                                terminalLines = terminalLines + ">>> Launching Termux..."
                                TermuxHelper.copyCommandAndLaunch(context, installCmd)
                            },
                            modifier = Modifier.weight(1f).height(48.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = CyanAccent, contentColor = OnSecondary),
                        ) {
                            Icon(Icons.Filled.Terminal, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("Open Termux", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }

                    Spacer(modifier = Modifier.height(20.dp))

                    Button(
                        onClick = {
                            terminalLines = terminalLines + "[INFO] Proceeding to verification..."
                            currentStep = SetupStep.VERIFY
                        },
                        modifier = Modifier.fillMaxWidth().height(50.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = TerminalGreen, contentColor = OnPrimary),
                    ) {
                        Text("I've Run the Installer", fontWeight = FontWeight.Bold)
                    }
                }

                SetupStep.VERIFY -> {
                    var verifying by remember { mutableStateOf(false) }
                    var verified by remember { mutableStateOf(false) }

                    StepHeader(
                        step = 4,
                        title = "Verify Installation",
                        description = "Run \"termux-ai-stack start\" in Termux, then check the services"
                    )
                    Spacer(modifier = Modifier.height(16.dp))

                    Button(
                        onClick = {
                            scope.launch {
                                verifying = true
                                terminalLines = terminalLines + ">>> Checking API server..."
                                val connection = ConnectionSettings.load(context)
                                when (val health = ApiClient(connection).getHealth()) {
                                    is ApiClient.ApiResult.Success -> {
                                        terminalLines = terminalLines + "✓ API server is running" +
                                            health.data.services.map { service ->
                                                if (service.status == "ok") "✓ ${service.name}: running"
                                                else "✗ ${service.name}: ${service.status}"
                                            }
                                        verified = true
                                    }
                                    is ApiClient.ApiResult.Error -> {
                                        terminalLines = terminalLines +
                                            "✗ Cannot reach the API server on port ${connection.port}" +
                                            "# Run in Termux: termux-ai-stack start"
                                    }
                                }
                                verifying = false
                            }
                        },
                        modifier = Modifier.fillMaxWidth().height(50.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = if (verified) StatusRunning else CyanAccent,
                            contentColor = if (verified) OnPrimary else OnSecondary,
                        ),
                        enabled = !verifying,
                    ) {
                        if (verifying) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(20.dp),
                                strokeWidth = 2.dp,
                                color = OnSecondary,
                            )
                            Spacer(Modifier.width(10.dp))
                        }
                        Text(
                            text = if (verified) "✓ Verified!" else "Verify Now",
                            fontWeight = FontWeight.Bold,
                        )
                    }

                    if (verified) {
                        Spacer(modifier = Modifier.height(16.dp))
                        Button(
                            onClick = onSetupComplete,
                            modifier = Modifier.fillMaxWidth().height(50.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = TerminalGreen, contentColor = OnPrimary),
                        ) {
                            Icon(Icons.Filled.CheckCircle, null, modifier = Modifier.size(20.dp))
                            Spacer(Modifier.width(8.dp))
                            Text("Go to Dashboard", fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(24.dp))

            // Terminal output at the bottom
            TerminalOutput(
                lines = terminalLines,
                title = "setup.log",
            )

            Spacer(modifier = Modifier.height(24.dp))
        }
    }
}

@Composable
private fun SetupProgressBar(currentStep: SetupStep) {
    val steps = SetupStep.entries
    val currentIndex = steps.indexOf(currentStep)

    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        steps.forEachIndexed { index, step ->
            val isCompleted = index < currentIndex
            val isCurrent = index == currentIndex

            // Step circle
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .background(
                        when {
                            isCompleted -> TerminalGreen
                            isCurrent -> CyanAccent
                            else -> DarkSurfaceElevated
                        }
                    )
                    .then(
                        if (isCurrent) Modifier.border(2.dp, CyanAccent, CircleShape)
                        else Modifier
                    ),
                contentAlignment = Alignment.Center,
            ) {
                if (isCompleted) {
                    Icon(
                        Icons.Filled.Check,
                        contentDescription = null,
                        tint = OnPrimary,
                        modifier = Modifier.size(16.dp),
                    )
                } else {
                    Text(
                        text = "${index + 1}",
                        fontFamily = FontFamily.Monospace,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (isCurrent) OnSecondary else TextTertiary,
                    )
                }
            }

            // Connecting line
            if (index < steps.lastIndex) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(2.dp)
                        .background(if (isCompleted) TerminalGreen else DarkBorder)
                )
            }
        }
    }
}

@Composable
private fun StepHeader(step: Int, title: String, description: String) {
    Column {
        Text(
            text = "Step $step",
            style = MaterialTheme.typography.labelMedium,
            color = CyanAccent,
        )
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = title,
            style = MaterialTheme.typography.headlineLarge,
            color = TextPrimary,
        )
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = description,
            style = MaterialTheme.typography.bodyMedium,
            color = TextSecondary,
        )
    }
}

@Composable
private fun RequirementRow(
    label: String,
    value: String,
    passed: Boolean,
    requirement: String,
) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp),
        shape = RoundedCornerShape(10.dp),
        colors = CardDefaults.cardColors(
            containerColor = if (passed) StatusRunning.copy(alpha = 0.06f) else ErrorRed.copy(alpha = 0.06f)
        ),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                imageVector = if (passed) Icons.Filled.CheckCircle else Icons.Filled.Cancel,
                contentDescription = null,
                tint = if (passed) StatusRunning else ErrorRed,
                modifier = Modifier.size(20.dp),
            )
            Spacer(Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = label,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = TextPrimary,
                )
                Text(
                    text = requirement,
                    style = MaterialTheme.typography.bodySmall,
                    color = TextTertiary,
                )
            }
            Text(
                text = value,
                style = MaterialTheme.typography.labelMedium,
                color = if (passed) StatusRunning else ErrorRed,
            )
        }
    }
}
