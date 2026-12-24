#!/usr/bin/env node
'use strict';

const blessed = require('blessed');

const { createLogViewer, createInfoPanel, createHelpOverlay } = require('./widgets');
const config = require('../lib/config');
const { followLogs } = require('../lib/logs');
const { getFullSystemInfo, getMemoryInfo, getCpuInfo, getDiskInfo } = require('../lib/system');
const { SERVICES, getAllStatuses, startAll, stopAll, restartAll } = require('../lib/services');
const { listModels, getRunningModels } = require('../lib/models');

// Below this width (a phone in portrait) the panels are stacked.
const WIDE = 80;

function createDashboard() {
  const { dashboardRefreshInterval, maxLogLines } = config.getAll();
  const screen = blessed.screen({
    smartCSR: true,
    title: 'termux-ai-stack Dashboard',
    fullUnicode: true,
    forceUnicode: true, // do not depend on LANG, which may lack ".UTF-8"
    autoPadding: true,
  });

  // ─── Header ────────────────────────────────────────────────────────
  const header = blessed.box({
    parent: screen,
    top: 0,
    left: 0,
    width: '100%',
    height: 3,
    tags: true,
    style: { fg: 'white', bg: 'blue' },
  });

  // ─── Main grid area (below header, above footer) ──────────────────
  const mainArea = blessed.box({
    parent: screen,
    top: 3,
    left: 0,
    width: '100%',
    height: '100%-6',
  });

  // ─── Row 1: System Info (left) | Services (right) ─────────────────
  const systemPanel = createInfoPanel(mainArea, {
    top: 0,
    left: 0,
    width: '60%',
    height: '35%',
    label: ' 📱 System Info ',
    data: { Loading: '...' },
  });

  const servicesBox = blessed.box({
    parent: mainArea,
    top: 0,
    left: '60%',
    width: '40%',
    height: '35%',
    label: ' ⚡ Services ',
    tags: true,
    border: { type: 'line' },
    style: {
      border: { fg: 'cyan' },
      label: { fg: 'cyan', bold: true },
      fg: 'white',
    },
    padding: { left: 1, right: 1 },
    content: 'Loading...',
  });

  // ─── Row 2: Model Info (left) | API Stats (right) ─────────────────
  const modelPanel = createInfoPanel(mainArea, {
    top: '35%',
    left: 0,
    width: '60%',
    height: '30%',
    label: ' 🧠 Model Info ',
    data: { Loading: '...' },
  });

  const statsBox = blessed.box({
    parent: mainArea,
    top: '35%',
    left: '60%',
    width: '40%',
    height: '30%',
    label: ' 📊 Resources ',
    tags: true,
    border: { type: 'line' },
    style: {
      border: { fg: 'cyan' },
      label: { fg: 'cyan', bold: true },
      fg: 'white',
    },
    padding: { left: 1, right: 1 },
    content: 'Loading...',
  });

  // ─── Row 3: Logs (full width) ─────────────────────────────────────
  const logViewer = createLogViewer(mainArea, {
    top: '65%',
    left: 0,
    width: '100%',
    height: '35%',
    label: ' 📋 Logs ',
    maxLines: maxLogLines,
  });

  // ─── Footer ────────────────────────────────────────────────────────
  const footer = blessed.box({
    parent: screen,
    bottom: 0,
    left: 0,
    width: '100%',
    height: 3,
    tags: true,
    style: { fg: 'white', bg: 'blue' },
  });

  // ─── Help overlay ──────────────────────────────────────────────────
  const helpOverlay = createHelpOverlay(screen);

  // ─── Layout ────────────────────────────────────────────────────────

  const isWide = () => screen.width >= WIDE;

  function layout() {
    const wide = isWide();
    header.setContent(wide
      ? '{center}{bold} 🤖 termux-ai-stack Dashboard {/bold}  ─  AI Development Environment on Android{/center}'
      : '{center}{bold} 🤖 termux-ai-stack {/bold}{/center}');
    footer.setContent(`{center}${[
      ['q', 'Quit'], ['r', 'Restart'], ['s', 'Stop'], ['t', 'Start'], ['h', 'Help'],
      ...(wide ? [['↑↓', 'Scroll Logs']] : []),
    ].map(([key, text]) => `{bold}${key}{/bold} ${text}`).join(wide ? '  │  ' : ' │ ')}{/center}`);

    systemPanel.hidden = !wide; // `termux-ai-stack info` shows the same
    helpOverlay.width = Math.min(50, screen.width);
    const place = (box, top, left, width, height) => {
      box.position = { ...box.position, top, left, width, height };
    };
    if (wide) {
      place(servicesBox, 0, '60%', '40%', '35%');
      place(modelPanel, '35%', 0, '60%', '30%');
      place(statsBox, '35%', '60%', '40%', '30%');
      place(logViewer, '65%', 0, '100%', '35%');
    } else {
      place(servicesBox, 0, 0, '100%', 5);
      place(statsBox, 5, 0, '100%', 5);
      place(modelPanel, 10, 0, '100%', 5);
      place(logViewer, 15, 0, '100%', '100%-15');
    }
  }

  layout();
  screen.on('resize', () => {
    layout();
    refreshAll();
  });

  // ─── Data update functions ─────────────────────────────────────────

  function updateSystemInfo() {
    try {
      const info = getFullSystemInfo();
      systemPanel.updateData({
        'Device':    info.device,
        'Arch':      info.arch,
        'Platform':  info.termux.isTermux ? `Termux v${info.termux.version}` : info.platform,
        'Android':   info.android || 'N/A',
        'Node.js':   info.nodeVersion,
        'RAM':       `${info.memory.usedGB} / ${info.memory.totalGB} GB (${info.memory.usagePercent}%)`,
        'Storage':   `${info.disk.usedGB} / ${info.disk.totalGB} GB (${info.disk.usagePercent}%)`,
        'CPU':       `${info.cpu.cores} cores @ ${info.cpu.usagePercent}% load`,
        'Uptime':    info.uptime,
      });
    } catch (err) {
      systemPanel.updateData({ Error: err.message });
    }
  }

  async function updateServices() {
    try {
      const statuses = await getAllStatuses();
      const lines = [];
      for (const svc of Object.values(statuses)) {
        const icon = svc.healthy ? '{green-fg}●{/}' : svc.running ? '{yellow-fg}●{/}' : '{red-fg}●{/}';
        const label = svc.healthy ? '{green-fg}✓ Running{/}' : svc.running ? '{yellow-fg}⚠ Degraded{/}' : '{red-fg}✗ Stopped{/}';
        const port = svc.port ? `:${svc.port}` : '';
        lines.push(`${icon}  ${svc.name.padEnd(14)} ${label} ${port}`);
      }
      servicesBox.setContent(lines.join('\n'));
    } catch (err) {
      servicesBox.setContent(`{red-fg}Error: ${blessed.escape(err.message)}{/}`);
    }
  }

  async function updateModels() {
    try {
      const models = await listModels();
      const running = await getRunningModels();

      if (models.length === 0) {
        modelPanel.updateData({
          'Status': 'No models installed',
          'Hint':   'Run: termux-ai-stack models pull phi3:mini',
        });
        return;
      }

      const data = {};
      for (const m of models.slice(0, 5)) {
        const isRunning = running.some(r => r.name === m.name);
        const status = isRunning ? ' {green-fg}(loaded){/}' : '';
        data[m.name] = `${m.sizeGB} GB  ${m.quantization || ''}${status}`;
      }
      if (models.length > 5) {
        data['...'] = `+${models.length - 5} more`;
      }
      modelPanel.updateData(data);
    } catch {
      modelPanel.updateData({
        'Status': '{yellow-fg}Ollama not reachable{/}',
        'Hint':   'Start Ollama to see models',
      });
    }
  }

  function updateResources() {
    try {
      const mem = getMemoryInfo();
      const cpu = getCpuInfo();
      const disk = getDiskInfo();

      const memBar = buildBar('RAM', mem.usagePercent);
      const cpuBar = buildBar('CPU', cpu.usagePercent);
      const diskBar = buildBar('Disk', disk.usagePercent);

      statsBox.setContent([memBar, cpuBar, diskBar].join(isWide() ? '\n\n' : '\n'));
    } catch (err) {
      statsBox.setContent(`Error: ${blessed.escape(err.message)}`);
    }
  }

  function buildBar(label, percent) {
    const clamped = Math.max(0, Math.min(100, percent));
    const width = 18;
    const filled = Math.round((clamped / 100) * width);
    const empty = width - filled;
    const color = clamped > 85 ? 'red' : clamped > 65 ? 'yellow' : 'green';
    return `${label.padEnd(5)} {${color}-fg}${'█'.repeat(filled)}{/}${'░'.repeat(empty)} ${clamped}%`;
  }

  const readServiceLogs = followLogs(Object.keys(SERVICES));

  function updateLogs() {
    for (const { service, text } of readServiceLogs()) {
      logViewer.addLog(`${service}: ${text}`, 'debug');
    }
  }

  let refreshing = false;

  async function refreshAll() {
    // A slow phone may need longer than one interval
    if (refreshing) return;
    refreshing = true;
    try {
      updateSystemInfo();
      updateResources();
      updateLogs();
      await updateServices();
      await updateModels();
    } catch (err) {
      logViewer.addLog(`Refresh error: ${err.message}`, 'error');
    } finally {
      refreshing = false;
    }
    screen.render();
  }

  // ─── Keyboard bindings ─────────────────────────────────────────────

  function quit() {
    clearInterval(refreshTimer);
    screen.destroy();
    process.exit(0);
  }

  screen.key(['q', 'C-c'], quit);

  screen.key(['escape'], () => {
    if (helpOverlay.hidden) {
      quit();
    } else {
      helpOverlay.hide();
      screen.render();
    }
  });

  screen.key(['h', '?'], () => {
    helpOverlay.toggle();
    screen.render();
  });

  let busy = false;

  /** Run one long action at a time: stopping while starting confuses both. */
  async function runAction(title, level, action) {
    if (busy) {
      logViewer.addLog('Still busy with the previous action', 'warning');
      screen.render();
      return;
    }
    busy = true;
    logViewer.addLog(title, level);
    screen.render();
    try {
      await action();
    } catch (err) {
      logViewer.addLog(`Failed: ${err.message}`, 'error');
    } finally {
      busy = false;
    }
    await refreshAll();
  }

  function logResults(results) {
    for (const { ok, installed, message } of Object.values(results)) {
      logViewer.addLog(message, ok ? 'success' : installed ? 'error' : 'warning');
    }
  }

  screen.key(['r'], () => runAction('Restarting all services...', 'warning', async () => {
    logResults(await restartAll());
  }));

  screen.key(['s'], () => runAction('Stopping all services...', 'warning', async () => {
    logResults(await stopAll());
  }));

  screen.key(['t'], () => runAction('Starting all services...', 'info', async () => {
    logResults(await startAll());
  }));

  screen.key(['d'], () => runAction('Running diagnostics...', 'info', async () => {
    const { runAllChecks } = require('../lib/doctor');
    for (const c of await runAllChecks()) {
      const level = c.passed ? 'success' : c.severity === 'warning' ? 'warning' : 'error';
      logViewer.addLog(`${c.icon} ${c.name}: ${c.detail}`, level);
    }
  }));

  screen.key(['tab'], () => {
    const focusable = [logViewer, systemPanel, servicesBox, modelPanel, statsBox].filter((box) => !box.hidden);
    const current = focusable.indexOf(screen.focused);
    const next = (current + 1) % focusable.length;
    focusable[next].focus();
    screen.render();
  });

  // ─── Startup ───────────────────────────────────────────────────────

  logViewer.addLog('Dashboard started', 'success');
  logViewer.addLog('Press h for help, q to quit', 'info');
  logViewer.focus(); // so that the arrow keys scroll the logs

  const refreshTimer = setInterval(refreshAll, dashboardRefreshInterval);
  refreshAll();

  screen.render();
  return screen;
}

// Run if executed directly
if (require.main === module) {
  createDashboard();
}

module.exports = { createDashboard };
