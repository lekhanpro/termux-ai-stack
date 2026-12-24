'use strict';

const path = require('path');
const os = require('os');
const fs = require('fs');

// The installer and service.sh use the same variable and default.
const CONFIG_DIR = process.env.STACK_DIR || path.join(os.homedir(), '.termux-ai-stack');
const PIDS_DIR = path.join(CONFIG_DIR, 'pids');
const LOGS_DIR = path.join(CONFIG_DIR, 'logs');
const CONFIG_PATH = path.join(CONFIG_DIR, 'config.json');

const DEFAULTS = {
  autostart: false,
  apiHost: '127.0.0.1',
  apiPort: 8000,
  apiKey: '',
  corsOrigins: '',
  rateLimit: 60,
  ollamaPort: 11434,
  chromadbPort: 8100,
  chromadbPath: path.join(CONFIG_DIR, 'chromadb', 'data'),
  defaultModel: 'phi3:mini',
  embeddingModel: 'all-minilm',
  logLevel: 'info',
  dashboardRefreshInterval: 2000,
  maxLogLines: 500,
};

const ALIASES = {
  'api.port': 'apiPort',
  'api.host': 'apiHost',
  'api.key': 'apiKey',
  'model.default': 'defaultModel',
  'model.embedding': 'embeddingModel',
};

const LOG_LEVELS = ['debug', 'info', 'warning', 'error', 'critical'];

function ensureDirs() {
  for (const dir of [CONFIG_DIR, PIDS_DIR, LOGS_DIR]) {
    fs.mkdirSync(dir, { recursive: true });
  }
}

function resolveKey(key) {
  const name = Object.hasOwn(ALIASES, key) ? ALIASES[key] : key;
  if (!Object.hasOwn(DEFAULTS, name)) {
    throw new Error(`Unknown setting "${key}". Available: ${Object.keys(DEFAULTS).join(', ')}`);
  }
  return name;
}

/** Read the settings that differ from the defaults. */
function readOverrides() {
  let text;
  try {
    text = fs.readFileSync(CONFIG_PATH, 'utf8');
  } catch (err) {
    if (err.code === 'ENOENT') return {};
    throw err;
  }

  let data;
  try {
    data = JSON.parse(text);
  } catch (err) {
    throw new Error(`${CONFIG_PATH} is not valid JSON: ${err.message}`, { cause: err });
  }

  // Version 1.0 saved all of its defaults, and its ports clash with ours.
  if (data.autoStart && typeof data.autoStart === 'object') {
    if (data.apiPort === 8080) delete data.apiPort;
    if (data.chromadbPort === 8000) delete data.chromadbPort;
  }
  return Object.fromEntries(Object.entries(data).filter(([key]) => Object.hasOwn(DEFAULTS, key)));
}

function writeOverrides(overrides) {
  ensureDirs();
  // Rename into place, so a full disk cannot leave half a file. The file may
  // contain the API key, so only the owner can read it.
  const temporary = `${CONFIG_PATH}.${process.pid}.tmp`;
  fs.writeFileSync(temporary, `${JSON.stringify(overrides, null, 2)}\n`, { mode: 0o600 });
  fs.renameSync(temporary, CONFIG_PATH);
}

/** Convert a value (a string on the command line) to the type of the setting. */
function parseValue(name, value) {
  const type = typeof DEFAULTS[name];

  if (type === 'boolean') {
    if (value === true || value === 'true') return true;
    if (value === false || value === 'false') return false;
    throw new Error(`${name} must be true or false`);
  }

  if (type === 'number') {
    const number = Number(value);
    const isPort = name.endsWith('Port');
    // The dashboard needs time to finish one refresh before the next.
    const min = name === 'dashboardRefreshInterval' ? 500 : 1;
    if (!Number.isInteger(number) || number < min || (isPort && number > 65535)) {
      throw new Error(`${name} must be a whole number ${isPort ? 'from 1 to 65535' : `of at least ${min}`}`);
    }
    return number;
  }

  const text = String(value).trim();
  if (name === 'logLevel' && !LOG_LEVELS.includes(text)) {
    throw new Error(`${name} must be one of: ${LOG_LEVELS.join(', ')}`);
  }
  // Clients send the key in an HTTP header
  if (name === 'apiKey' && !/^[\x21-\x7e]*$/.test(text)) {
    throw new Error(`${name} may contain only ASCII letters, digits and symbols, without spaces`);
  }
  if (text === '' && DEFAULTS[name] !== '') throw new Error(`${name} must not be empty`);
  return text;
}

function getAll() {
  return { ...DEFAULTS, ...readOverrides() };
}

function get(key) {
  return getAll()[resolveKey(key)];
}

function set(key, value) {
  const name = resolveKey(key);
  const parsed = parseValue(name, value);
  const all = { ...getAll(), [name]: parsed };
  if (name.endsWith('Port')) {
    const other = ['apiPort', 'ollamaPort', 'chromadbPort'].find((k) => k !== name && all[k] === parsed);
    if (other) throw new Error(`Port ${parsed} is already used by ${other}`);
  }
  writeOverrides({ ...readOverrides(), [name]: parsed });
  return parsed;
}

function reset(key) {
  if (!key) {
    writeOverrides({});
    return;
  }
  const overrides = readOverrides();
  delete overrides[resolveKey(key)];
  writeOverrides(overrides);
}

module.exports = {
  get,
  set,
  getAll,
  reset,
  DEFAULTS,
  CONFIG_DIR,
  CONFIG_PATH,
  PIDS_DIR,
  LOGS_DIR,
  ensureDirs,
};
