'use strict';

const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const config = require('./config');
const { isTermux, getMemoryInfo, getDiskInfo } = require('./system');
const { SERVICES, checkHealth } = require('./services');

const NODE_MIN_MAJOR = 22;
const REINSTALL = 'Run: termux-ai-stack install';

function check(name, passed, detail, { severity = 'error', fix = null } = {}) {
  return {
    name,
    passed,
    detail,
    severity: passed ? 'ok' : severity,
    icon: passed ? '✓' : severity === 'warning' ? '⚠' : '✗',
    fix: passed ? null : fix,
  };
}

/** The first line of `<command> --version`, or null if it does not run. */
function getCommandVersion(command) {
  try {
    const output = execFileSync(command, ['--version'], { stdio: 'pipe', encoding: 'utf8', timeout: 10000 });
    return output.trim().split('\n').pop();
  } catch {
    return null;
  }
}

function checkInstalled() {
  const ollama = getCommandVersion('ollama');
  const git = getCommandVersion('git');
  // On Termux these files belong to the Ubuntu container, so test that they
  // exist instead of running them.
  const venv = path.join(config.CONFIG_DIR, 'venv', 'bin');
  const api = fs.existsSync(path.join(venv, 'uvicorn'));
  const chroma = fs.existsSync(path.join(venv, 'chroma'));

  return [
    check('Ollama installed', !!ollama, ollama || 'Not found', {
      fix: isTermux() ? 'Run: pkg install ollama' : 'Install it from https://ollama.com/download',
    }),
    check('API server installed', api, api ? venv : 'Not found', { severity: 'warning', fix: REINSTALL }),
    check('ChromaDB installed', chroma, chroma ? venv : 'Not found', { severity: 'warning', fix: REINSTALL }),
    check('Git installed', !!git, git || 'Not found', {
      severity: 'warning',
      fix: isTermux() ? 'Run: pkg install git' : 'Install git with your package manager',
    }),
  ];
}

function checkResources() {
  const mem = getMemoryInfo();
  const disk = getDiskInfo();
  const freeGB = parseFloat(disk.freeGB);
  return [
    // A "3 GB" phone reports a bit less
    check('Memory (RAM)', mem.total >= 2.5 * 1024 ** 3, `${mem.totalGB} GB total, ${mem.freeGB} GB free (3 GB needed)`, {
      fix: 'Close other apps and use a small model, such as tinyllama:1.1b.',
    }),
    check(
      'Storage space',
      disk.freeGB === '?' || freeGB >= 4,
      disk.freeGB === '?' ? 'Could not determine' : `${disk.freeGB} GB free (4 GB recommended)`,
      { severity: freeGB >= 2 ? 'warning' : 'error', fix: 'Free up disk space. Most models need 1-5 GB.' }
    ),
  ];
}

function checkConfig() {
  try {
    config.getAll();
    const exists = fs.existsSync(config.CONFIG_PATH);
    return check('Config file', true, exists ? config.CONFIG_PATH : 'None, using the defaults');
  } catch (err) {
    return check('Config file', false, err.message, { fix: `Correct or delete ${config.CONFIG_PATH}` });
  }
}

async function checkServices() {
  return Promise.all(Object.entries(SERVICES).map(async ([service, def]) => {
    const status = await checkHealth(service);
    const pid = status.pid ? ` (PID ${status.pid})` : '';
    return check(
      `${def.name} health`,
      status.healthy,
      status.healthy ? `Running on port ${status.port}${pid}` : status.error,
      { severity: 'warning', fix: `Run: termux-ai-stack start --only ${service}` }
    );
  }));
}

async function checkInternet() {
  let reachable = true;
  try {
    const res = await fetch('https://registry.ollama.ai', { signal: AbortSignal.timeout(5000) });
    await res.body?.cancel();
  } catch {
    reachable = false;
  }
  return check(
    'Internet connectivity',
    reachable,
    reachable ? 'Can reach the Ollama registry' : 'Cannot reach the Ollama registry (needed for downloads only)',
    { severity: 'warning', fix: 'Check your internet connection.' }
  );
}

async function runAllChecks() {
  const configCheck = checkConfig();
  return [
    check('Node.js version', parseInt(process.versions.node, 10) >= NODE_MIN_MAJOR,
      `${process.version} (${NODE_MIN_MAJOR} or newer needed)`,
      { fix: isTermux() ? 'Run: pkg install nodejs-lts' : 'Install a current version from https://nodejs.org' }),
    check('Platform', true, isTermux() ? 'Running in Termux' : `Running on ${process.platform}`),
    ...checkInstalled(),
    ...checkResources(),
    configCheck,
    // The ports come from the configuration
    ...(configCheck.passed ? await checkServices() : []),
    await checkInternet(),
  ];
}

function formatReport(results) {
  const lines = [];
  lines.push('');
  lines.push('  ╔══════════════════════════════════════════════╗');
  lines.push('  ║       termux-ai-stack Doctor Report          ║');
  lines.push('  ╚══════════════════════════════════════════════╝');
  lines.push('');

  const passed = results.filter((r) => r.passed).length;
  const warnings = results.filter((r) => r.severity === 'warning').length;
  const errors = results.filter((r) => r.severity === 'error').length;

  for (const r of results) {
    const color = r.passed ? 32 : r.severity === 'warning' ? 33 : 31;
    lines.push(`  \x1b[${color}m${r.icon}\x1b[0m  ${r.name.padEnd(25)} ${r.detail}`);
  }

  lines.push('');
  lines.push(`  Summary: ${passed} passed, ${warnings} warnings, ${errors} errors (${results.length} total)`);
  lines.push('');

  if (errors > 0) {
    lines.push('  \x1b[31mAction required:\x1b[0m Fix the errors above. See: termux-ai-stack doctor --fix');
  } else if (warnings > 0) {
    lines.push('  \x1b[33mWarnings:\x1b[0m Some features may not work. See: termux-ai-stack doctor --fix');
  } else {
    lines.push('  \x1b[32mAll checks passed!\x1b[0m Your system is ready.');
  }

  lines.push('');
  return lines.join('\n');
}

function suggestFixes(results) {
  return results.filter((r) => r.fix).map((r) => ({ issue: r.name, fix: r.fix }));
}

function runBenchmark() {
  const time = (work) => {
    const start = performance.now();
    work();
    return Math.round(performance.now() - start);
  };

  const memoryMs = time(() => {
    const buf = Buffer.alloc(50 * 1024 * 1024, 0xAA);
    buf.reduce((a, b) => a + b, 0);
  });

  // Big-integer Fibonacci
  const cpuMs = time(() => {
    let a = 0n, b = 1n;
    for (let i = 0; i < 10000; i++) {
      [a, b] = [b, a + b];
    }
  });

  config.ensureDirs();
  const testPath = path.join(config.CONFIG_DIR, '.bench_test');
  const ioMs = time(() => {
    try {
      fs.writeFileSync(testPath, Buffer.alloc(10 * 1024 * 1024, 0x55));
      fs.readFileSync(testPath);
    } finally {
      fs.rmSync(testPath, { force: true });
    }
  });

  const totalMs = memoryMs + cpuMs + ioMs;
  let rating = 'Slow';
  if (totalMs < 500) rating = 'Excellent';
  else if (totalMs < 1500) rating = 'Good';
  else if (totalMs < 3000) rating = 'Fair';

  return { memoryMs, cpuMs, ioMs, totalMs, rating };
}

module.exports = {
  runAllChecks,
  formatReport,
  suggestFixes,
  runBenchmark,
};
