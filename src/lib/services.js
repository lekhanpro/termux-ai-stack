'use strict';

const { execFile } = require('child_process');
const fs = require('fs');
const path = require('path');
const config = require('./config');

const SERVICE_SCRIPT = path.join(__dirname, '..', '..', 'installer', 'service.sh');
const NOT_INSTALLED = 3; // exit code of service.sh

// In the order in which they start. Paths and process names match service.sh.
const SERVICES = {
  ollama: { name: 'Ollama', port: 'ollamaPort', health: '/api/version', process: 'ollama serve' },
  chromadb: { name: 'ChromaDB', port: 'chromadbPort', health: '/api/v2/heartbeat', process: 'chroma run' },
  api: { name: 'API Server', port: 'apiPort', health: '/health', process: 'uvicorn main:app' },
};

function getService(service) {
  if (!Object.hasOwn(SERVICES, service)) {
    throw new Error(`Unknown service: ${service}. Available: ${Object.keys(SERVICES).join(', ')}`);
  }
  return SERVICES[service];
}

/** The settings as environment variables for service.sh. */
function serviceEnv() {
  const c = config.getAll();
  return {
    STACK_DIR: config.CONFIG_DIR,
    OLLAMA_PORT: String(c.ollamaPort),
    CHROMADB_PORT: String(c.chromadbPort),
    CHROMADB_DATA: c.chromadbPath,
    API_HOST: c.apiHost,
    API_PORT: String(c.apiPort),
    TERMUX_AI_API_KEY: c.apiKey,
    TERMUX_AI_CORS_ORIGINS: c.corsOrigins,
    TERMUX_AI_RATE_LIMIT: String(c.rateLimit),
    TERMUX_AI_LOG_LEVEL: c.logLevel,
    TERMUX_AI_DEFAULT_MODEL: c.defaultModel,
    TERMUX_AI_EMBEDDING_MODEL: c.embeddingModel,
  };
}

/** The PID of a running service, or null. A PID file can outlive a reboot. */
function readPid(service) {
  try {
    const pid = parseInt(fs.readFileSync(path.join(config.PIDS_DIR, `${service}.pid`), 'utf8'), 10);
    if (!(pid > 0)) return null;
    process.kill(pid, 0);
    if (fs.existsSync('/proc/self/cmdline')) {
      const cmdline = fs.readFileSync(`/proc/${pid}/cmdline`, 'utf8').replaceAll('\0', ' ');
      if (![SERVICES[service].process, `service.sh run ${service}`].some((s) => cmdline.includes(s))) {
        return null;
      }
    }
    return pid;
  } catch {
    return null;
  }
}

async function checkHealth(service) {
  const def = getService(service);
  const port = config.get(def.port);
  const pid = readPid(service);

  let healthy = false;
  let error = null;
  try {
    const res = await fetch(`http://127.0.0.1:${port}${def.health}`, { signal: AbortSignal.timeout(3000) });
    await res.body?.cancel();
    healthy = res.ok;
    if (!healthy) error = `HTTP ${res.status}`;
  } catch (err) {
    error = err.cause?.code === 'ECONNREFUSED' ? 'Not running' : err.cause?.message || err.message;
  }

  return { name: def.name, running: healthy || pid !== null, healthy, pid, port, error };
}

/** Run service.sh. Resolves to {ok, installed, message}; never rejects for a failed service. */
function control(action, service) {
  getService(service);
  const env = { ...process.env, ...serviceEnv() };
  return new Promise((resolve) => {
    execFile('bash', [SERVICE_SCRIPT, action, service], { env }, (err, stdout, stderr) => {
      resolve({
        ok: !err,
        installed: err?.code !== NOT_INSTALLED,
        message: `${stderr}${stdout}`.trim() || err?.message || '',
      });
    });
  });
}

async function controlAll(action, services) {
  const results = {};
  for (const service of services) {
    results[service] = await control(action, service);
  }
  return results;
}

const startService = (service) => control('start', service);
const stopService = (service) => control('stop', service);

async function restartService(service) {
  const stopped = await stopService(service);
  return stopped.ok ? startService(service) : stopped;
}

const startAll = () => controlAll('start', Object.keys(SERVICES));
const stopAll = () => controlAll('stop', Object.keys(SERVICES).reverse());

async function restartAll() {
  await stopAll();
  return startAll();
}

async function getAllStatuses() {
  const names = Object.keys(SERVICES);
  const statuses = await Promise.all(names.map(checkHealth));
  return Object.fromEntries(names.map((name, i) => [name, statuses[i]]));
}

module.exports = {
  SERVICES,
  serviceEnv,
  checkHealth,
  startService,
  stopService,
  restartService,
  getAllStatuses,
  startAll,
  stopAll,
  restartAll,
};
