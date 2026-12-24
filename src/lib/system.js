'use strict';

const os = require('os');
const fs = require('fs');
const { execFileSync } = require('child_process');

function isTermux() {
  return (
    !!process.env.TERMUX_VERSION ||
    !!process.env.PREFIX?.includes('com.termux') ||
    fs.existsSync('/data/data/com.termux')
  );
}

function getprop(name) {
  return execFileSync('getprop', [name], { encoding: 'utf8' }).trim();
}

function getArch() {
  return os.arch();
}

function getAndroidVersion() {
  if (!isTermux()) return null;
  try {
    return getprop('ro.build.version.release');
  } catch {
    return 'unknown';
  }
}

function getDeviceModel() {
  if (!isTermux()) return os.hostname();
  try {
    return `${getprop('ro.product.brand')} ${getprop('ro.product.model')}`;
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
  // os.cpus() is empty on Android, where apps cannot read /proc/stat
  const cores = os.cpus().length || os.availableParallelism();
  const load = os.loadavg();
  return {
    cores,
    loadAvg1m: load[0],
    usagePercent: Math.min(100, Math.round((load[0] / cores) * 100)),
  };
}

function getDiskInfo() {
  try {
    const stats = fs.statfsSync(os.homedir());
    const total = stats.blocks * stats.bsize;
    const free = stats.bavail * stats.bsize;
    const used = total - stats.bfree * stats.bsize;
    return {
      total,
      free,
      used,
      totalGB: (total / (1024 ** 3)).toFixed(1),
      freeGB: (free / (1024 ** 3)).toFixed(1),
      usedGB: (used / (1024 ** 3)).toFixed(1),
      // Like df: relative to what this user can write
      usagePercent: Math.round((used / (used + free)) * 100),
    };
  } catch {
    return {
      total: 0, free: 0, used: 0,
      totalGB: '?', freeGB: '?', usedGB: '?',
      usagePercent: 0,
    };
  }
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
