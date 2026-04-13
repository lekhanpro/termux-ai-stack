'use strict';

const blessed = require('blessed');

/**
 * StatusIndicator — colored dot with label for service health.
 * Returns a blessed text element: "● ServiceName"
 */
function createStatusIndicator(parent, options = {}) {
  const {
    top = 0,
    left = 0,
    label = 'Service',
    status = 'unknown',
  } = options;

  const colors = {
    running: 'green',
    stopped: 'red',
    degraded: 'yellow',
    unknown: 'gray',
  };

  const icons = {
    running: '●',
    stopped: '●',
    degraded: '●',
    unknown: '○',
  };

  const statusLabels = {
    running: '✓ Running',
    stopped: '✗ Stopped',
    degraded: '⚠ Degraded',
    unknown: '? Unknown',
  };

  const element = blessed.text({
    parent,
    top,
    left,
    content: `{${colors[status] || 'gray'}-fg}${icons[status] || '○'}{/} ${label}  {bold}${statusLabels[status] || status}{/bold}`,
    tags: true,
    style: { fg: 'white' },
  });

  element.updateStatus = function (newStatus) {
    const c = colors[newStatus] || 'gray';
    const i = icons[newStatus] || '○';
    const s = statusLabels[newStatus] || newStatus;
    this.setContent(`{${c}-fg}${i}{/} ${label}  {bold}${s}{/bold}`);
  };

  return element;
}

/**
 * ResourceGauge — progress bar with percentage label.
 * Uses blessed's built-in gauge.
 */
function createResourceGauge(parent, options = {}) {
  const {
    top = 0,
    left = 0,
    width = '100%',
    height = 3,
    label = 'Resource',
    percent = 0,
    barColor = 'green',
  } = options;

  function getColor(pct) {
    if (pct > 85) return 'red';
    if (pct > 65) return 'yellow';
    return barColor;
  }

  const container = blessed.box({
    parent,
    top,
    left,
    width,
    height,
    content: '',
  });

  const labelEl = blessed.text({
    parent: container,
    top: 0,
    left: 0,
    content: `${label}:`,
    style: { fg: 'white', bold: true },
    tags: true,
  });

  const barWidth = 20;

  const barEl = blessed.text({
    parent: container,
    top: 0,
    left: label.length + 2,
    content: '',
    tags: true,
    style: { fg: 'white' },
  });

  function render(pct) {
    const clamped = Math.max(0, Math.min(100, pct));
    const filled = Math.round((clamped / 100) * barWidth);
    const empty = barWidth - filled;
    const color = getColor(clamped);
    const bar = `{${color}-fg}${'█'.repeat(filled)}{/}${'░'.repeat(empty)} ${clamped}%`;
    barEl.setContent(bar);
  }

  render(percent);
  container.updatePercent = render;
  return container;
}

/**
 * LogViewer — scrollable, timestamped log display.
 */
function createLogViewer(parent, options = {}) {
  const {
    top = 0,
    left = 0,
    width = '100%',
    height = '100%',
    label = ' Logs ',
    maxLines = 200,
  } = options;

  const box = blessed.log({
    parent,
    top,
    left,
    width,
    height,
    label,
    tags: true,
    border: { type: 'line' },
    style: {
      border: { fg: 'cyan' },
      label: { fg: 'cyan', bold: true },
      fg: 'white',
    },
    scrollable: true,
    alwaysScroll: true,
    scrollbar: {
      style: { bg: 'cyan' },
    },
    mouse: true,
    keys: true,
    vi: true,
    bufferLength: maxLines,
  });

  box.addLog = function (message, level = 'info') {
    const now = new Date();
    const ts = `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}:${String(now.getSeconds()).padStart(2, '0')}`;

    const colors = {
      info: 'white',
      success: 'green',
      warning: 'yellow',
      error: 'red',
      debug: 'gray',
    };
    const color = colors[level] || 'white';
    this.log(`{gray-fg}[${ts}]{/} {${color}-fg}${message}{/}`);
  };

  return box;
}

/**
 * InfoPanel — key-value pair display.
 */
function createInfoPanel(parent, options = {}) {
  const {
    top = 0,
    left = 0,
    width = '100%',
    height = '100%',
    label = ' Info ',
    data = {},
  } = options;

  const box = blessed.box({
    parent,
    top,
    left,
    width,
    height,
    label,
    tags: true,
    border: { type: 'line' },
    style: {
      border: { fg: 'cyan' },
      label: { fg: 'cyan', bold: true },
      fg: 'white',
    },
    padding: { left: 1, right: 1 },
  });

  box.updateData = function (newData) {
    const lines = [];
    const maxKeyLen = Math.max(...Object.keys(newData).map(k => k.length), 0);
    for (const [key, value] of Object.entries(newData)) {
      lines.push(`{bold}${key.padEnd(maxKeyLen)}{/bold}  ${value}`);
    }
    this.setContent(lines.join('\n'));
  };

  box.updateData(data);
  return box;
}

/**
 * HelpOverlay — modal help dialog.
 */
function createHelpOverlay(screen) {
  const help = blessed.box({
    parent: screen,
    top: 'center',
    left: 'center',
    width: 50,
    height: 18,
    label: ' {bold}Keyboard Shortcuts{/bold} ',
    tags: true,
    border: { type: 'line' },
    style: {
      border: { fg: 'yellow' },
      label: { fg: 'yellow' },
      fg: 'white',
      bg: 'black',
    },
    padding: { left: 2, right: 2, top: 1 },
    hidden: true,
    content: [
      '{bold}Navigation{/bold}',
      '  Tab        Cycle focus between panels',
      '  ↑/↓        Scroll logs',
      '',
      '{bold}Actions{/bold}',
      '  r          Restart all services',
      '  s          Stop all services',
      '  t          Start all services',
      '  d          Run diagnostics',
      '',
      '{bold}General{/bold}',
      '  h / ?      Toggle this help',
      '  q / Esc    Quit dashboard',
      '',
      '{gray-fg}Press any key to close{/}',
    ].join('\n'),
  });

  help.on('keypress', () => {
    help.hide();
    screen.render();
  });

  return help;
}

module.exports = {
  createStatusIndicator,
  createResourceGauge,
  createLogViewer,
  createInfoPanel,
  createHelpOverlay,
};
