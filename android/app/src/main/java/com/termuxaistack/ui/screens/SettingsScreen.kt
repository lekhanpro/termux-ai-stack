package com.termuxaistack.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.termuxaistack.ui.theme.*
import com.termuxaistack.util.TermuxHelper

@Composable
fun SettingsScreen() {
    val context = LocalContext.current
    val scrollState = rememberScrollState()

    var apiPort by remember { mutableStateOf("8000") }
    var autoStart by remember { mutableStateOf(false) }
    var darkTheme by remember { mutableStateOf(true) }
    var defaultModel by remember { mutableStateOf("tinyllama") }
    var showAbout by remember { mutableStateOf(false) }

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
            text = "Configure your AI stack",
            style = MaterialTheme.typography.bodyMedium,
            color = TextSecondary,
        )

        Spacer(modifier = Modifier.height(28.dp))

        // Server Configuration
        SectionHeader(icon = Icons.Filled.Dns, title = "Server")
        Spacer(modifier = Modifier.height(12.dp))

        SettingsCard {
            // API Port
            SettingsTextField(
                label = "API Port",
                value = apiPort,
                onValueChange = { apiPort = it },
                placeholder = "8000",
            )

            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)

            // Default model
            SettingsTextField(
                label = "Default Model",
                value = defaultModel,
                onValueChange = { defaultModel = it },
                placeholder = "tinyllama",
            )
        }

        Spacer(modifier = Modifier.height(24.dp))

        // Preferences
        SectionHeader(icon = Icons.Filled.Tune, title = "Preferences")
        Spacer(modifier = Modifier.height(12.dp))

        SettingsCard {
            // Auto-start
            SettingsToggle(
                icon = Icons.Filled.PlayCircleOutline,
                title = "Auto-start Services",
                subtitle = "Start the AI stack when Termux opens",
                checked = autoStart,
                onCheckedChange = { autoStart = it },
            )

            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)

            // Theme
            SettingsToggle(
                icon = Icons.Filled.DarkMode,
                title = "Dark Theme",
                subtitle = "Terminal-inspired dark appearance",
                checked = darkTheme,
                onCheckedChange = { darkTheme = it },
            )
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
            SettingsInfo(label = "App Version", value = "1.0.0")
            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)
            SettingsInfo(label = "License", value = "MIT")
            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)
            SettingsInfo(label = "Author", value = "lekhanpro")
            HorizontalDivider(color = DarkBorder.copy(alpha = 0.4f), thickness = 0.5.dp)

            // Component versions
            Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                Text(
                    text = "Stack Components",
                    style = MaterialTheme.typography.bodyMedium,
                    color = TextPrimary,
                    fontWeight = FontWeight.SemiBold,
                )
                Spacer(modifier = Modifier.height(8.dp))
                ComponentVersion("Ollama", "Latest")
                ComponentVersion("ChromaDB", "Latest")
                ComponentVersion("FastAPI", "Latest")
                ComponentVersion("Python", "3.x")
            }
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
            modifier = Modifier.width(140.dp),
            textStyle = MaterialTheme.typography.labelMedium.copy(color = TextPrimary),
            placeholder = {
                Text(placeholder, style = MaterialTheme.typography.labelMedium, color = TextTertiary)
            },
            singleLine = true,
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
private fun SettingsToggle(
    icon: ImageVector,
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onCheckedChange(!checked) }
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
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = DarkBackground,
                checkedTrackColor = TerminalGreen,
                uncheckedThumbColor = TextTertiary,
                uncheckedTrackColor = DarkSurfaceElevated,
                uncheckedBorderColor = DarkBorder,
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

@Composable
private fun ComponentVersion(name: String, version: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 3.dp),
    ) {
        Text(
            text = "•",
            style = MaterialTheme.typography.bodySmall,
            color = TerminalGreen,
        )
        Spacer(modifier = Modifier.width(8.dp))
        Text(
            text = name,
            style = MaterialTheme.typography.bodySmall,
            color = TextSecondary,
            modifier = Modifier.weight(1f),
        )
        Text(
            text = version,
            style = MaterialTheme.typography.labelSmall,
            color = TextTertiary,
        )
    }
}
