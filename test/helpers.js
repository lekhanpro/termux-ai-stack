'use strict';

const { execFile } = require('child_process');
const fs = require('fs');
const net = require('net');
const os = require('os');
const path = require('path');

const ROOT = path.join(__dirname, '..');

/**
 * A temporary home directory, with the fake Ollama on the PATH and without
 * settings of the real user. Load it before anything from src/lib.
 */
function sandbox() {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'termux-ai-stack-test-'));
  const env = { ...process.env };
  for (const name of Object.keys(env)) {
    if (/^(TERMUX_|OLLAMA_|CHROMADB_|API_|PREFIX$|STACK_DIR$)/.test(name)) delete env[name];
  }
  Object.assign(env, {
    HOME: home,
    STACK_DIR: path.join(home, '.termux-ai-stack'),
    PATH: `${path.join(__dirname, 'fixtures', 'bin')}:${process.env.PATH}`,
    NO_COLOR: '1',
  });

  const run = (file, args) => new Promise((resolve) => {
    execFile(file, args, { env }, (err, stdout, stderr) => {
      resolve({ code: err ? err.code : 0, stdout, stderr, output: stdout + stderr });
    });
  });

  return {
    home,
    env,
    stackDir: env.STACK_DIR,
    run,
    cli: (...args) => run(process.execPath, [path.join(ROOT, 'src', 'cli.js'), ...args]),
    remove: () => fs.rmSync(home, { recursive: true, force: true }),
  };
}

/** Ports that are free right now. */
async function freePorts(count) {
  const servers = await Promise.all(Array.from({ length: count }, () => new Promise((resolve) => {
    const server = net.createServer().listen(0, '127.0.0.1', () => resolve(server));
  })));
  const ports = servers.map((s) => s.address().port);
  await Promise.all(servers.map((s) => new Promise((resolve) => { s.close(resolve); })));
  return ports;
}

module.exports = { ROOT, sandbox, freePorts };
