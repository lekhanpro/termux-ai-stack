#!/usr/bin/env node
'use strict';

const blessed = require('blessed');
const contrib = require('blessed-contrib');
const path = require('path');

const { createStatusIndicator, createResourceGauge, createLogViewer, createInfoPanel, createHelpOverlay } = require('./widgets');
const { getFullSystemInfo, getMemoryInfo, getCpuInfo, getDiskInfo } = require('../lib/system');
const { getAllStatuses, startAll, stopAll, restartAll } = require('../lib/services');
const { listModels, getRunningModels } = require('../lib/models');

const REFRESH_INTERVAL = 2000;
let refreshTimer = null;

function createDashboard() {
  const screen = blessed.screen({
    smartCSR: true,
    title: 'termux-ai-stack Dashboard',
    fullUnicode: true,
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
    content: '{center}{bold} 🤖 termux-ai-stack Dashboard {/bold}  ─  AI Development Environment on Android{/center}',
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
    padding: { left: 1, right: 1, top: 1 },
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
    content: '{center} {bold}q{/bold} Quit  │  {bold}r{/bold} Restart  │  {bold}s{/bold} Stop  │  {bold}t{/bold} Start  │  {bold}h{/bold} Help  │  {bold}↑↓{/bold} Scroll Logs {/center}',
  });

  // ─── Help overlay ──────────────────────────────────────────────────
  const helpOverlay = createHelpOverlay(screen);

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
      for (const [key, svc] of Object.entries(statuses)) {
        const icon = svc.healthy ? '{green-fg}●{/}' : svc.running ? '{yellow-fg}●{/}' : '{red-fg}●{/}';
        const label = svc.healthy ? '{green-fg}✓ Running{/}' : svc.running ? '{yellow-fg}⚠ Degraded{/}' : '{red-fg}✗ Stopped{/}';
        const port = svc.port ? `:${svc.port}` : '';
        lines.push(`${icon}  ${svc.name.padEnd(14)} ${label}${port}`);
      }
      servicesBox.setContent(lines.join('\n'));
    } catch (err) {
      servicesBox.setContent(`{red-fg}Error: ${err.message}{/}`);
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

      statsBox.setContent([memBar, '', cpuBar, '', diskBar].join('\n'));
    } catch (err) {
      statsBox.setContent(`Error: ${err.message}`);
    }
  }

  function buildBar(label, percent) {
    const clamped = Math.max(0, Math.min(100, percent));
    const width = 18;
    const filled = Math.round((clamped / width * 100) > 100 ? width : (clamped / 100) * width);
    const empty = width - filled;
    const color = clamped > 85 ? 'red' : clamped > 65 ? 'yellow' : 'green';
    return `${label.padEnd(5)} {${color}-fg}${'█'.repeat(filled)}{/}${'░'.repeat(empty)} ${clamped}%`;
  }

  async function refreshAll() {
    updateSystemInfo();
    updateResources();
    await updateServices();
    await updateModels();
    screen.render();
  }

  // ─── Keyboard bindings ─────────────────────────────────────────────

  screen.key(['q', 'C-c'], () => {
    cleanup();
    process.exit(0);
  });

  screen.key(['escape'], () => {
    if (!helpOverlay.hidden) {
      helpOverlay.hide();
      screen.render();
    } else {
      cleanup();
      process.exit(0);
    }
  });

  screen.key(['h', '?'], () => {
    if (helpOverlay.hidden) {
      helpOverlay.show();
      helpOverlay.focus();
    } else {
      helpOverlay.hide();
    }
    screen.render();
  });

  screen.key(['r'], async () => {
    logViewer.addLog('Restarting all services...', 'warning');
    screen.render();
    try {
      const results = await restartAll();
      for (const [svc, result] of Object.entries(results)) {
        logViewer.addLog(result.message, result.started ? 'success' : 'error');
      }
    } catch (err) {
      logViewer.addLog(`Restart failed: ${err.message}`, 'error');
    }
    await refreshAll();
  });

  screen.key(['s'], async () => {
    logViewer.addLog('Stopping all services...', 'warning');
    screen.render();
    try {
      const results = await stopAll();
      for (const [svc, result] of Object.entries(results)) {
        logViewer.addLog(result.message, result.stopped ? 'success' : 'error');
      }
    } catch (err) {
      logViewer.addLog(`Stop failed: ${err.message}`, 'error');
    }
    await refreshAll();
  });

  screen.key(['t'], async () => {
    logViewer.addLog('Starting all services...', 'info');
    screen.render();
    try {
      const results = await startAll();
      for (const [svc, result] of Object.entries(results)) {
        logViewer.addLog(result.message, result.started ? 'success' : 'warning');
      }
    } catch (err) {
      logViewer.addLog(`Start failed: ${err.message}`, 'error');
    }
    await refreshAll();
  });

  screen.key(['d'], async () => {
    logViewer.addLog('Running diagnostics...', 'info');
    screen.render();
    try {
      const { runAllChecks } = require('../lib/doctor');
      const checks = await runAllChecks();
      for (const c of checks) {
        const level = c.passed ? 'success' : c.severity === 'warning' ? 'warning' : 'error';
        logViewer.addLog(`${c.icon} ${c.name}: ${c.detail}`, level);
      }
    } catch (err) {
      logViewer.addLog(`Diagnostics failed: ${err.message}`, 'error');
    }
    screen.render();
  });

  screen.key(['tab'], () => {
    const focusable = [logViewer, systemPanel, servicesBox, modelPanel, statsBox];
    const current = focusable.indexOf(screen.focused);
    const next = (current + 1) % focusable.length;
    focusable[next].focus();
    screen.render();
  });

  // ─── Startup ───────────────────────────────────────────────────────

  function cleanup() {
    if (refreshTimer) {
      clearInterval(refreshTimer);
      refreshTimer = null;
    }
  }

  logViewer.addLog('Dashboard started', 'success');
  logViewer.addLog('Press h for help, q to quit', 'info');

  // Initial data load
  refreshAll().catch(err => {
    logViewer.addLog(`Refresh error: ${err.message}`, 'error');
    screen.render();
  });

  // Periodic refresh
  refreshTimer = setInterval(() => {
    refreshAll().catch(err => {
      logViewer.addLog(`Refresh error: ${err.message}`, 'error');
      screen.render();
    });
  }, REFRESH_INTERVAL);

  screen.render();
  return screen;
}

// Run if executed directly
if (require.main === module) {
  createDashboard();
}

module.exports = { createDashboard };
