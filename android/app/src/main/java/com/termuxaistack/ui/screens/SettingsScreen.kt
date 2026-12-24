package com.termuxaistack.ui.screens

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.termuxaistack.BuildConfig
import com.termuxaistack.ui.theme.*
import com.termuxaistack.util.ConnectionSettings
import com.termuxaistack.util.TermuxHelper

private val termuxCommands = listOf(
    Triple(Icons.Filled.PlayArrow, "Start Services", "termux-ai-stack start"),
    Triple(Icons.Filled.Stop, "Stop Services", "termux-ai-stack stop"),
    Triple(
        Icons.Filled.PlayCircleOutline,
        "Start Services with Termux",
        "termux-ai-stack config set autostart true",
    ),
    Triple(Icons.Filled.MonitorHeart, "Find Problems", "termux-ai-stack doctor --fix"),
)

@Composable
fun SettingsScreen() {
    val context = LocalContext.current
    val scrollState = rememberScrollState()

    var connection by remember { mutableStateOf(ConnectionSettings.load(context)) }
    var portText by remember { mutableStateOf(connection.port.toString()) }

    fun update(changed: ConnectionSettings) {
        connection = changed
        changed.save(context)
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(scrollState)
            .padding(horizontal = 20.dp)
    ) {
        Spacer(modifier = Modifier.height(16.dp))

        Text(
            text = "Settings",
            style = MaterialTheme.typography.displayMedium,
            color = TextPrimary,
        )
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = "Connect to your AI stack",
            style = MaterialTheme.typography.bodyMedium,
            color = TextSecondary,
        )

        Spacer(modifier = Modifier.height(28.dp))

        // Server Configuration
        SectionHeader(icon = Icons.Filled.Dns, title = "Server")
        Spacer(modifier = Modifier.height(12.dp))

        SettingsCard {
            SettingsTextField(
                label = "API Port",
                value = portText,
                onValueChange = { text ->
                    portText = text
                    ConnectionSettings.parsePort(text)?.let { update(connection.copy(port = it)) }
                },
                placeholder = ConnectionSettings.DEFAULT_PORT.toString(),
                isError = ConnectionSettings.parsePort(portText) == null,
                keyboardType = KeyboardType.Number,
            )

            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)

            SettingsTextField(
                label = "API Key",
                value = connection.apiKey,
                onValueChange = { update(connection.copy(apiKey = it.trim())) },
                placeholder = "None",
                keyboardType = KeyboardType.Password,
            )
        }
        Spacer(modifier = Modifier.height(8.dp))
        Text(
            text = "Use the values that are set in Termux with \"termux-ai-stack config\".",
            style = MaterialTheme.typography.bodySmall,
            color = TextTertiary,
        )

        Spacer(modifier = Modifier.height(24.dp))

        // Commands
        SectionHeader(icon = Icons.Filled.Terminal, title = "Run in Termux")
        Spacer(modifier = Modifier.height(12.dp))

        SettingsCard {
            termuxCommands.forEachIndexed { index, (icon, title, command) ->
                if (index > 0) {
                    HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)
                }
                SettingsLink(
                    icon = icon,
                    title = title,
                    subtitle = command,
                    onClick = { TermuxHelper.copyCommandAndLaunch(context, command) },
                )
            }
        }

        Spacer(modifier = Modifier.height(24.dp))

        // Links
        SectionHeader(icon = Icons.Filled.Link, title = "Links")
        Spacer(modifier = Modifier.height(12.dp))

        SettingsCard {
            SettingsLink(
                icon = Icons.Filled.Code,
                title = "GitHub Repository",
                subtitle = "lekhanpro/termux-ai-stack",
                onClick = {
                    TermuxHelper.openInBrowser(context, "https://github.com/lekhanpro/termux-ai-stack")
                },
            )

            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)

            SettingsLink(
                icon = Icons.Filled.BugReport,
                title = "Report Issue",
                subtitle = "Found a bug? Let us know",
                onClick = {
                    TermuxHelper.openInBrowser(context, "https://github.com/lekhanpro/termux-ai-stack/issues/new")
                },
            )

            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)

            SettingsLink(
                icon = Icons.Filled.Description,
                title = "Documentation",
                subtitle = "Setup guides and API reference",
                onClick = {
                    TermuxHelper.openInBrowser(context, "https://github.com/lekhanpro/termux-ai-stack#readme")
                },
            )
        }

        Spacer(modifier = Modifier.height(24.dp))

        // About
        SectionHeader(icon = Icons.Filled.Info, title = "About")
        Spacer(modifier = Modifier.height(12.dp))

        SettingsCard {
            SettingsInfo(label = "App Version", value = BuildConfig.VERSION_NAME)
            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)
            SettingsInfo(label = "License", value = "MIT")
            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)
            SettingsInfo(label = "Author", value = "lekhanpro")
        }

        Spacer(modifier = Modifier.height(32.dp))

        // Footer branding
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                text = "termux-ai-stack",
                fontFamily = FontFamily.Monospace,
                fontSize = 12.sp,
                color = TerminalGreen.copy(alpha = 0.5f),
            )
            Text(
                text = "Built with ❤ for Android AI developers",
                style = MaterialTheme.typography.bodySmall,
                color = TextTertiary.copy(alpha = 0.5f),
            )
        }

        Spacer(modifier = Modifier.height(24.dp))
    }
}

@Composable
private fun SectionHeader(icon: ImageVector, title: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = CyanAccent,
            modifier = Modifier.size(18.dp),
        )
        Spacer(modifier = Modifier.width(8.dp))
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
            color = TextPrimary,
        )
    }
}

@Composable
private fun SettingsCard(content: @Composable ColumnScope.() -> Unit) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = DarkSurfaceVariant),
        border = androidx.compose.foundation.BorderStroke(1.dp, DarkBorder.copy(alpha = 0.5f)),
    ) {
        Column(content = content)
    }
}

@Composable
private fun SettingsTextField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    keyboardType: KeyboardType,
    isError: Boolean = false,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodyMedium,
            color = TextPrimary,
            modifier = Modifier.weight(1f),
        )
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            modifier = Modifier
                .width(140.dp)
                .semantics { contentDescription = label },
            textStyle = MaterialTheme.typography.labelMedium.copy(color = TextPrimary),
            placeholder = {
                Text(placeholder, style = MaterialTheme.typography.labelMedium, color = TextTertiary)
            },
            singleLine = true,
            isError = isError,
            keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
            visualTransformation = if (keyboardType == KeyboardType.Password) {
                PasswordVisualTransformation()
            } else {
                VisualTransformation.None
            },
            shape = RoundedCornerShape(8.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = CyanAccent,
                unfocusedBorderColor = DarkBorder,
                cursorColor = TerminalGreen,
            ),
        )
    }
}

@Composable
private fun SettingsLink(
    icon: ImageVector,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = TextTertiary,
            modifier = Modifier.size(22.dp),
        )
        Spacer(modifier = Modifier.width(14.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                style = MaterialTheme.typography.bodyMedium,
                color = TextPrimary,
            )
            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = TextTertiary,
            )
        }
        Icon(
            Icons.Filled.ChevronRight,
            contentDescription = null,
            tint = TextTertiary,
            modifier = Modifier.size(20.dp),
        )
    }
}

@Composable
private fun SettingsInfo(label: String, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodyMedium,
            color = TextPrimary,
            modifier = Modifier.weight(1f),
        )
        Text(
            text = value,
            style = MaterialTheme.typography.labelMedium,
            color = CyanAccent,
        )
    }
}
