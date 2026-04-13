'use strict';

const Conf = require('conf');
const path = require('path');
const os = require('os');
const fs = require('fs');

const CONFIG_DIR = path.join(os.homedir(), '.termux-ai-stack');
const PIDS_DIR = path.join(CONFIG_DIR, 'pids');
const LOGS_DIR = path.join(CONFIG_DIR, 'logs');

const DEFAULTS = {
  apiPort: 8080,
  ollamaPort: 11434,
  chromadbPort: 8000,
  defaultModel: 'phi3:mini',
  chromadbPath: path.join(CONFIG_DIR, 'chromadb-data'),
  autoStart: {
    ollama: true,
    chromadb: true,
    api: true,
  },
  logLevel: 'info',
  dashboardRefreshInterval: 2000,
  maxLogLines: 500,
};

let store;

function ensureDirs() {
  for (const dir of [CONFIG_DIR, PIDS_DIR, LOGS_DIR]) {
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
  }
}

function getStore() {
  if (!store) {
    ensureDirs();
    store = new Conf({
      projectName: 'termux-ai-stack',
      cwd: CONFIG_DIR,
      configName: 'config',
      defaults: DEFAULTS,
    });
  }
  return store;
}

function get(key) {
  return getStore().get(key);
}

function set(key, value) {
  getStore().set(key, value);
}

function getAll() {
  return getStore().store;
}

function reset(key) {
  if (key) {
    if (key in DEFAULTS) {
      getStore().set(key, DEFAULTS[key]);
    } else {
      getStore().delete(key);
    }
  } else {
    getStore().clear();
    getStore().set(DEFAULTS);
  }
}

function getConfigPath() {
  return getStore().path;
}

module.exports = {
  get,
  set,
  getAll,
  reset,
  getConfigPath,
  DEFAULTS,
  CONFIG_DIR,
  PIDS_DIR,
  LOGS_DIR,
  ensureDirs,
};
