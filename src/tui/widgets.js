'use strict';

const blessed = require('blessed');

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
    this.log(`{gray-fg}[${ts}]{/} {${color}-fg}${blessed.escape(message)}{/}`);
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
      '{gray-fg}Press h or Esc to close{/}',
    ].join('\n'),
  });

  return help;
}

module.exports = {
  createLogViewer,
  createInfoPanel,
  createHelpOverlay,
};
