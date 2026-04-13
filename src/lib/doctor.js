'use strict';

const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const config = require('./config');
const { isTermux, getFullSystemInfo, getMemoryInfo, getDiskInfo } = require('./system');
const { checkHealth } = require('./services');

const CHECK_PASS = '✓';
const CHECK_FAIL = '✗';
const CHECK_WARN = '⚠';

function check(name, passed, detail, severity = 'error') {
  return {
    name,
    passed,
    detail,
    severity: passed ? 'ok' : severity,
    icon: passed ? CHECK_PASS : severity === 'warning' ? CHECK_WARN : CHECK_FAIL,
  };
}

function checkCommandExists(cmd) {
  try {
    if (process.platform === 'win32') {
      execSync(`where ${cmd}`, { stdio: 'pipe', encoding: 'utf8' });
    } else {
      execSync(`command -v ${cmd}`, { stdio: 'pipe', encoding: 'utf8' });
    }
    return true;
  } catch {
    return false;
  }
}

function getCommandVersion(cmd, flag = '--version') {
  try {
    return execSync(`${cmd} ${flag}`, { stdio: 'pipe', encoding: 'utf8' }).trim().split('\n')[0];
  } catch {
    return null;
  }
}

async function runAllChecks() {
  const results = [];

  // --- Environment checks ---
  results.push(check(
    'Node.js version',
    parseInt(process.version.slice(1), 10) >= 18,
    `Found: ${process.version} (need >=18)`
  ));

  results.push(check(
    'Platform detection',
    true,
    isTermux() ? 'Running in Termux' : `Running on ${process.platform}`
  ));

  // --- Prerequisite checks ---
  const ollamaInstalled = checkCommandExists('ollama');
  results.push(check(
    'Ollama installed',
    ollamaInstalled,
    ollamaInstalled ? `Version: ${getCommandVersion('ollama', '--version') || 'detected'}` : 'Not found. Install: curl -fsSL https://ollama.ai/install.sh | sh'
  ));

  const pythonCmd = checkCommandExists('python3') ? 'python3' : checkCommandExists('python') ? 'python' : null;
  results.push(check(
    'Python installed',
    !!pythonCmd,
    pythonCmd ? `Version: ${getCommandVersion(pythonCmd, '--version') || 'detected'}` : 'Not found. Install: pkg install python',
    'warning'
  ));

  const chromaInstalled = checkCommandExists('chroma');
  results.push(check(
    'ChromaDB installed',
    chromaInstalled,
    chromaInstalled ? 'chroma CLI found' : 'Not found. Install: pip install chromadb',
    'warning'
  ));

  const gitInstalled = checkCommandExists('git');
  results.push(check(
    'Git installed',
    gitInstalled,
    gitInstalled ? `Version: ${getCommandVersion('git', '--version') || 'detected'}` : 'Not found. Install: pkg install git',
    'warning'
  ));

  // --- Resource checks ---
  const mem = getMemoryInfo();
  const totalGB = parseFloat(mem.totalGB);
  results.push(check(
    'Memory (RAM)',
    totalGB >= 2,
    `${mem.totalGB} GB total, ${mem.freeGB} GB free (min 2 GB recommended)`
  ));

  const disk = getDiskInfo();
  const freeGB = parseFloat(disk.freeGB);
  results.push(check(
    'Storage space',
    freeGB >= 5 || disk.freeGB === '?',
    disk.freeGB === '?' ? 'Could not determine' : `${disk.freeGB} GB free (min 5 GB recommended)`,
    freeGB >= 2 ? 'warning' : 'error'
  ));

  // --- Configuration checks ---
  const configPath = config.getConfigPath();
  results.push(check(
    'Config file',
    fs.existsSync(configPath),
    fs.existsSync(configPath) ? `Found: ${configPath}` : 'Not found (will be created on first use)'
  ));

  const pidsDir = config.PIDS_DIR;
  results.push(check(
    'PID directory',
    fs.existsSync(pidsDir),
    fs.existsSync(pidsDir) ? `Found: ${pidsDir}` : 'Will be created on service start',
    'warning'
  ));

  // --- Service health checks ---
  for (const svc of ['ollama', 'chromadb', 'api']) {
    try {
      const status = await checkHealth(svc);
      results.push(check(
        `${status.name} health`,
        status.healthy,
        status.healthy
          ? `Running on port ${status.port} (PID: ${status.pid || 'n/a'})`
          : status.error || 'Not running',
        'warning'
      ));
    } catch (err) {
      results.push(check(`${svc} health`, false, err.message, 'warning'));
    }
  }

  // --- Network checks ---
  try {
    const fetch = require('node-fetch');
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 5000);
    await fetch('https://registry.ollama.ai', { signal: controller.signal });
    clearTimeout(timeout);
    results.push(check('Internet connectivity', true, 'Can reach Ollama registry'));
  } catch {
    results.push(check(
      'Internet connectivity',
      false,
      'Cannot reach Ollama registry (needed for model downloads)',
      'warning'
    ));
  }

  return results;
}

function formatReport(results) {
  const lines = [];
  lines.push('');
  lines.push('  ╔══════════════════════════════════════════════╗');
  lines.push('  ║       termux-ai-stack Doctor Report          ║');
  lines.push('  ╚══════════════════════════════════════════════╝');
  lines.push('');

  const passed = results.filter(r => r.passed).length;
  const warnings = results.filter(r => !r.passed && r.severity === 'warning').length;
  const errors = results.filter(r => !r.passed && r.severity === 'error').length;

  for (const r of results) {
    const icon = r.passed ? '\x1b[32m✓\x1b[0m' : r.severity === 'warning' ? '\x1b[33m⚠\x1b[0m' : '\x1b[31m✗\x1b[0m';
    lines.push(`  ${icon}  ${r.name.padEnd(25)} ${r.detail}`);
  }

  lines.push('');
  lines.push(`  Summary: ${passed} passed, ${warnings} warnings, ${errors} errors (${results.length} total)`);

  if (errors > 0) {
    lines.push('');
    lines.push('  \x1b[31mAction required:\x1b[0m Fix errors above before using termux-ai-stack.');
  } else if (warnings > 0) {
    lines.push('');
    lines.push('  \x1b[33mOptional:\x1b[0m Some warnings detected. Core features should still work.');
  } else {
    lines.push('');
    lines.push('  \x1b[32mAll checks passed!\x1b[0m Your system is ready.');
  }

  lines.push('');
  return lines.join('\n');
}

function suggestFixes(results) {
  const fixes = [];
  for (const r of results) {
    if (r.passed) continue;

    switch (r.name) {
      case 'Ollama installed':
        fixes.push({
          issue: r.name,
          fix: isTermux()
            ? 'Run: pkg install ollama'
            : 'Run: curl -fsSL https://ollama.ai/install.sh | sh',
        });
        break;
      case 'Python installed':
        fixes.push({
          issue: r.name,
          fix: isTermux() ? 'Run: pkg install python' : 'Install Python 3.8+ from python.org',
        });
        break;
      case 'ChromaDB installed':
        fixes.push({ issue: r.name, fix: 'Run: pip install chromadb' });
        break;
      case 'Memory (RAM)':
        fixes.push({
          issue: r.name,
          fix: 'Close other apps to free memory. Use smaller models (tinyllama, qwen2:1.5b).',
        });
        break;
      case 'Storage space':
        fixes.push({ issue: r.name, fix: 'Free up disk space. Models require 1-5 GB each.' });
        break;
      case 'Internet connectivity':
        fixes.push({ issue: r.name, fix: 'Check your internet connection. Needed to download models.' });
        break;
      default:
        if (r.severity === 'error') {
          fixes.push({ issue: r.name, fix: r.detail });
        }
    }
  }
  return fixes;
}

async function runBenchmark() {
  const results = {};

  // Memory throughput estimate
  const memStart = Date.now();
  const buf = Buffer.alloc(50 * 1024 * 1024); // 50MB
  buf.fill(0xAA);
  const memSum = buf.reduce((a, b) => a + b, 0);
  results.memoryMs = Date.now() - memStart;

  // Simple CPU benchmark (fibonacci)
  const cpuStart = Date.now();
  let a = 0n, b = 1n;
  for (let i = 0; i < 10000; i++) {
    [a, b] = [b, a + b];
  }
  results.cpuMs = Date.now() - cpuStart;

  // File I/O
  const testPath = path.join(config.CONFIG_DIR, '.bench_test');
  const ioStart = Date.now();
  const testData = Buffer.alloc(10 * 1024 * 1024).fill(0x55);
  try {
    fs.writeFileSync(testPath, testData);
    fs.readFileSync(testPath);
    fs.unlinkSync(testPath);
  } catch {
    // ignore
  }
  results.ioMs = Date.now() - ioStart;

  // Rating
  const totalMs = results.memoryMs + results.cpuMs + results.ioMs;
  if (totalMs < 500) results.rating = 'Excellent';
  else if (totalMs < 1500) results.rating = 'Good';
  else if (totalMs < 3000) results.rating = 'Fair';
  else results.rating = 'Slow';

  results.totalMs = totalMs;
  return results;
}

module.exports = {
  runAllChecks,
  formatReport,
  suggestFixes,
  runBenchmark,
};
