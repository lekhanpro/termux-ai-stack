'use strict';

const { execSync, spawn } = require('child_process');
const fs = require('fs');
const path = require('path');
const config = require('./config');
const { isTermux } = require('./system');

const SERVICE_DEFS = {
  ollama: {
    name: 'Ollama',
    pidFile: 'ollama.pid',
    healthUrl: () => `http://127.0.0.1:${config.get('ollamaPort')}/api/tags`,
    startCmd: () => (isTermux() ? 'ollama serve' : 'ollama serve'),
    defaultPort: () => config.get('ollamaPort'),
  },
  chromadb: {
    name: 'ChromaDB',
    pidFile: 'chromadb.pid',
    healthUrl: () => `http://127.0.0.1:${config.get('chromadbPort')}/api/v1/heartbeat`,
    startCmd: () => {
      const dataPath = config.get('chromadbPath');
      const port = config.get('chromadbPort');
      return `chroma run --host 0.0.0.0 --port ${port} --path "${dataPath}"`;
    },
    defaultPort: () => config.get('chromadbPort'),
  },
  api: {
    name: 'API Server',
    pidFile: 'api.pid',
    healthUrl: () => `http://127.0.0.1:${config.get('apiPort')}/health`,
    startCmd: () => `node ${path.join(__dirname, '..', 'api', 'server.js')}`,
    defaultPort: () => config.get('apiPort'),
  },
};

function getPidPath(service) {
  return path.join(config.PIDS_DIR, SERVICE_DEFS[service].pidFile);
}

function readPid(service) {
  const pidPath = getPidPath(service);
  try {
    if (fs.existsSync(pidPath)) {
      return parseInt(fs.readFileSync(pidPath, 'utf8').trim(), 10);
    }
  } catch {
    // ignore
  }
  return null;
}

function writePid(service, pid) {
  config.ensureDirs();
  fs.writeFileSync(getPidPath(service), String(pid), 'utf8');
}

function removePid(service) {
  const pidPath = getPidPath(service);
  try {
    if (fs.existsSync(pidPath)) fs.unlinkSync(pidPath);
  } catch {
    // ignore
  }
}

function isProcessRunning(pid) {
  if (!pid) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
}

async function checkHealth(service) {
  const def = SERVICE_DEFS[service];
  if (!def) return { running: false, healthy: false, error: 'Unknown service' };

  const pid = readPid(service);
  const processAlive = isProcessRunning(pid);

  let healthy = false;
  let statusCode = null;
  let error = null;

  try {
    const fetch = require('node-fetch');
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 3000);

    const res = await fetch(def.healthUrl(), { signal: controller.signal });
    clearTimeout(timeout);
    statusCode = res.status;
    healthy = res.ok;
  } catch (err) {
    error = err.code === 'ECONNREFUSED' ? 'Connection refused' : err.message;
  }

  return {
    name: def.name,
    running: processAlive || healthy,
    healthy,
    pid: processAlive ? pid : null,
    port: def.defaultPort(),
    statusCode,
    error: healthy ? null : error,
  };
}

async function startService(service) {
  const def = SERVICE_DEFS[service];
  if (!def) throw new Error(`Unknown service: ${service}`);

  const existing = await checkHealth(service);
  if (existing.healthy) {
    return { started: false, message: `${def.name} is already running`, pid: existing.pid };
  }

  config.ensureDirs();

  const logPath = path.join(config.LOGS_DIR, `${service}.log`);
  const logStream = fs.openSync(logPath, 'a');

  const cmdParts = def.startCmd().split(' ');
  const child = spawn(cmdParts[0], cmdParts.slice(1), {
    detached: true,
    stdio: ['ignore', logStream, logStream],
    env: {
      ...process.env,
      OLLAMA_HOST: `0.0.0.0:${config.get('ollamaPort')}`,
    },
  });

  child.unref();
  writePid(service, child.pid);
  fs.closeSync(logStream);

  // Wait briefly for process to start
  await new Promise(resolve => setTimeout(resolve, 1500));

  const alive = isProcessRunning(child.pid);
  return {
    started: alive,
    message: alive ? `${def.name} started (PID: ${child.pid})` : `${def.name} failed to start`,
    pid: alive ? child.pid : null,
  };
}

async function stopService(service) {
  const def = SERVICE_DEFS[service];
  if (!def) throw new Error(`Unknown service: ${service}`);

  const pid = readPid(service);
  if (!pid || !isProcessRunning(pid)) {
    removePid(service);
    return { stopped: true, message: `${def.name} is not running` };
  }

  try {
    // Attempt graceful shutdown
    process.kill(pid, 'SIGTERM');
    await new Promise(resolve => setTimeout(resolve, 2000));

    if (isProcessRunning(pid)) {
      process.kill(pid, 'SIGKILL');
      await new Promise(resolve => setTimeout(resolve, 500));
    }

    removePid(service);
    return { stopped: true, message: `${def.name} stopped (PID: ${pid})` };
  } catch (err) {
    removePid(service);
    return { stopped: true, message: `${def.name} process ended`, error: err.message };
  }
}

async function restartService(service) {
  await stopService(service);
  await new Promise(resolve => setTimeout(resolve, 500));
  return startService(service);
}

async function getAllStatuses() {
  const results = {};
  for (const svc of Object.keys(SERVICE_DEFS)) {
    results[svc] = await checkHealth(svc);
  }
  return results;
}

async function startAll() {
  const results = {};
  for (const svc of Object.keys(SERVICE_DEFS)) {
    results[svc] = await startService(svc);
  }
  return results;
}

async function stopAll() {
  const results = {};
  const services = Object.keys(SERVICE_DEFS).reverse();
  for (const svc of services) {
    results[svc] = await stopService(svc);
  }
  return results;
}

async function restartAll() {
  await stopAll();
  await new Promise(resolve => setTimeout(resolve, 1000));
  return startAll();
}

module.exports = {
  SERVICE_DEFS,
  checkHealth,
  startService,
  stopService,
  restartService,
  getAllStatuses,
  startAll,
  stopAll,
  restartAll,
  readPid,
  isProcessRunning,
};
