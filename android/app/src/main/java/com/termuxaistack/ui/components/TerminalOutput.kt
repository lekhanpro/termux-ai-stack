package com.termuxaistack.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.termuxaistack.ui.theme.*

@Composable
fun TerminalOutput(
    lines: List<String>,
    modifier: Modifier = Modifier,
    title: String = "terminal",
    maxHeight: Int = 260,
) {
    val scrollState = rememberScrollState()

    // Auto-scroll to bottom when new lines are added
    LaunchedEffect(lines.size) {
        scrollState.animateScrollTo(scrollState.maxValue)
    }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(DarkBackground)
            .border(1.dp, DarkBorder, RoundedCornerShape(12.dp))
    ) {
        // Title bar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(DarkSurfaceElevated)
                .padding(horizontal = 14.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            // Window buttons
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                WindowDot(color = StatusStopped)
                WindowDot(color = StatusWarning)
                WindowDot(color = StatusRunning)
            }
            Spacer(modifier = Modifier.width(12.dp))
            Text(
                text = title,
                style = MaterialTheme.typography.labelSmall,
                color = TextTertiary,
            )
        }

        // Terminal content
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 80.dp, max = maxHeight.dp)
                .padding(12.dp)
                .verticalScroll(scrollState)
        ) {
            Column {
                lines.forEach { line ->
                    TerminalLine(text = line)
                }
                // Blinking cursor
                Text(
                    text = "▋",
                    fontFamily = FontFamily.Monospace,
                    fontSize = 13.sp,
                    color = TerminalGreen,
                    fontWeight = FontWeight.Bold,
                )
            }
        }
    }
}

@Composable
private fun TerminalLine(text: String) {
    val color = when {
        text.startsWith("$") -> TerminalGreen
        text.startsWith("✓") || text.startsWith("[OK]") -> StatusRunning
        text.startsWith("✗") || text.startsWith("[ERROR]") || text.startsWith("ERROR") -> StatusStopped
        text.startsWith("[WARN]") || text.startsWith("WARN") -> StatusWarning
        text.startsWith("[INFO]") || text.startsWith(">>>") -> CyanAccent
        text.startsWith("#") -> TextTertiary
        else -> TextSecondary
    }

    Text(
        text = text,
        fontFamily = FontFamily.Monospace,
        fontSize = 12.sp,
        lineHeight = 18.sp,
        color = color,
        modifier = Modifier.padding(vertical = 1.dp),
    )
}

@Composable
private fun WindowDot(color: androidx.compose.ui.graphics.Color) {
    Box(
        modifier = Modifier
            .size(10.dp)
            .clip(androidx.compose.foundation.shape.CircleShape)
            .background(color.copy(alpha = 0.8f))
    )
}
