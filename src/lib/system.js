'use strict';

const os = require('os');
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

function isTermux() {
  return (
    !!process.env.TERMUX_VERSION ||
    !!process.env.PREFIX && process.env.PREFIX.includes('com.termux') ||
    fs.existsSync('/data/data/com.termux')
  );
}

function getArch() {
  return os.arch();
}

function getAndroidVersion() {
  if (!isTermux()) return null;
  try {
    return execSync('getprop ro.build.version.release', { encoding: 'utf8' }).trim();
  } catch {
    return 'unknown';
  }
}

function getDeviceModel() {
  if (!isTermux()) return os.hostname();
  try {
    const brand = execSync('getprop ro.product.brand', { encoding: 'utf8' }).trim();
    const model = execSync('getprop ro.product.model', { encoding: 'utf8' }).trim();
    return `${brand} ${model}`;
  } catch {
    return 'unknown';
  }
}

function getMemoryInfo() {
  const totalBytes = os.totalmem();
  const freeBytes = os.freemem();
  const usedBytes = totalBytes - freeBytes;
  return {
    total: totalBytes,
    free: freeBytes,
    used: usedBytes,
    totalGB: (totalBytes / (1024 ** 3)).toFixed(1),
    freeGB: (freeBytes / (1024 ** 3)).toFixed(1),
    usedGB: (usedBytes / (1024 ** 3)).toFixed(1),
    usagePercent: Math.round((usedBytes / totalBytes) * 100),
  };
}

function getCpuInfo() {
  const cpus = os.cpus();
  const load = os.loadavg();
  return {
    model: cpus[0] ? cpus[0].model.trim() : 'unknown',
    cores: cpus.length,
    loadAvg1m: load[0],
    loadAvg5m: load[1],
    loadAvg15m: load[2],
    usagePercent: Math.min(100, Math.round((load[0] / cpus.length) * 100)),
  };
}

function getDiskInfo() {
  const homeDir = os.homedir();
  try {
    if (process.platform === 'win32') {
      const drive = homeDir.substring(0, 2);
      const out = execSync(`wmic logicaldisk where "DeviceID='${drive}'" get Size,FreeSpace /format:csv`, {
        encoding: 'utf8',
      });
      const lines = out.trim().split('\n').filter(l => l.trim());
      if (lines.length >= 2) {
        const parts = lines[lines.length - 1].split(',');
        const free = parseInt(parts[1], 10);
        const total = parseInt(parts[2], 10);
        return {
          total,
          free,
          used: total - free,
          totalGB: (total / (1024 ** 3)).toFixed(1),
          freeGB: (free / (1024 ** 3)).toFixed(1),
          usedGB: ((total - free) / (1024 ** 3)).toFixed(1),
          usagePercent: Math.round(((total - free) / total) * 100),
        };
      }
    } else {
      const out = execSync(`df -B1 "${homeDir}" | tail -1`, { encoding: 'utf8' });
      const parts = out.trim().split(/\s+/);
      const total = parseInt(parts[1], 10);
      const used = parseInt(parts[2], 10);
      const free = parseInt(parts[3], 10);
      return {
        total,
        free,
        used,
        totalGB: (total / (1024 ** 3)).toFixed(1),
        freeGB: (free / (1024 ** 3)).toFixed(1),
        usedGB: (used / (1024 ** 3)).toFixed(1),
        usagePercent: Math.round((used / total) * 100),
      };
    }
  } catch {
    // fallback
  }
  return {
    total: 0, free: 0, used: 0,
    totalGB: '?', freeGB: '?', usedGB: '?',
    usagePercent: 0,
  };
}

function getUptime() {
  const secs = os.uptime();
  const days = Math.floor(secs / 86400);
  const hours = Math.floor((secs % 86400) / 3600);
  const mins = Math.floor((secs % 3600) / 60);
  if (days > 0) return `${days}d ${hours}h ${mins}m`;
  if (hours > 0) return `${hours}h ${mins}m`;
  return `${mins}m`;
}

function getTermuxInfo() {
  if (!isTermux()) {
    return { isTermux: false, version: null, prefix: null, home: os.homedir() };
  }
  return {
    isTermux: true,
    version: process.env.TERMUX_VERSION || 'unknown',
    prefix: process.env.PREFIX || '/data/data/com.termux/files/usr',
    home: process.env.HOME || os.homedir(),
  };
}

function getFullSystemInfo() {
  return {
    device: getDeviceModel(),
    arch: getArch(),
    platform: process.platform,
    android: getAndroidVersion(),
    memory: getMemoryInfo(),
    cpu: getCpuInfo(),
    disk: getDiskInfo(),
    uptime: getUptime(),
    termux: getTermuxInfo(),
    nodeVersion: process.version,
  };
}

function formatSystemInfo(info) {
  const lines = [];
  lines.push(`Device:   ${info.device}`);
  lines.push(`Arch:     ${info.arch}`);
  if (info.android) lines.push(`Android:  ${info.android}`);
  lines.push(`Node:     ${info.nodeVersion}`);
  lines.push(`RAM:      ${info.memory.usedGB}/${info.memory.totalGB} GB (${info.memory.usagePercent}%)`);
  lines.push(`Storage:  ${info.disk.usedGB}/${info.disk.totalGB} GB (${info.disk.usagePercent}%)`);
  lines.push(`CPU:      ${info.cpu.cores} cores (${info.cpu.usagePercent}% load)`);
  lines.push(`Uptime:   ${info.uptime}`);
  if (info.termux.isTermux) {
    lines.push(`Termux:   v${info.termux.version}`);
  }
  return lines.join('\n');
}

module.exports = {
  isTermux,
  getArch,
  getAndroidVersion,
  getDeviceModel,
  getMemoryInfo,
  getCpuInfo,
  getDiskInfo,
  getUptime,
  getTermuxInfo,
  getFullSystemInfo,
  formatSystemInfo,
};
