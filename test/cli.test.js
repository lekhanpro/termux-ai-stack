'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { after, before, test } = require('node:test');

const { sandbox, freePorts } = require('./helpers');
const { version } = require('../package.json');

const box = sandbox();

before(async () => {
  const [ollamaPort, chromadbPort, apiPort] = await freePorts(3);
  fs.mkdirSync(box.stackDir);
  fs.writeFileSync(
    path.join(box.stackDir, 'config.json'),
    JSON.stringify({ ollamaPort, chromadbPort, apiPort })
  );
});

after(async () => {
  await box.cli('stop');
  box.remove();
});

test('prints the version, and help without arguments', async () => {
  assert.equal((await box.cli('--version')).stdout.trim(), version);
  const help = await box.cli();
  assert.equal(help.code, 0);
  assert.match(help.stdout, /Usage: termux-ai-stack/);
});

test('mistakes fail with a message', async () => {
  for (const args of [
    ['strat'],
    ['start', '--only', 'nginx'],
    ['config', 'set', 'nope', '1'],
    ['models', 'fly'],
    ['models', 'pull'],
  ]) {
    const { code, output } = await box.cli(...args);
    assert.equal(code, 1, args.join(' '));
    assert.doesNotMatch(output, /at .*\.js:\d+/, 'no stack trace');
  }
});

test('config get prints only the value, config list hides the API key', async () => {
  await box.cli('config', 'set', 'api.key', 'hunter2');
  assert.equal((await box.cli('config', 'get', 'api.key')).stdout, 'hunter2\n');
  assert.doesNotMatch((await box.cli('config', 'list')).stdout, /hunter2/);
});

test('says that Ollama is not running', async () => {
  const { code, output } = await box.cli('models', 'list');
  assert.equal(code, 1);
  assert.match(output, /Ollama is not running/);
});

test('services that are not installed do not start', async () => {
  const { code, output } = await box.cli('start', '--only', 'api');
  assert.equal(code, 1);
  assert.match(output, /API Server is not installed/);
});

test('a PID file left over from before a reboot is ignored', async () => {
  const pids = path.join(box.stackDir, 'pids');
  fs.mkdirSync(pids, { recursive: true });
  // This process is alive, but it is not Ollama
  fs.writeFileSync(path.join(pids, 'ollama.pid'), String(process.pid));
  assert.match((await box.cli('status')).stdout, /Ollama\s+Stopped/);
  assert.match((await box.cli('stop', '--only', 'ollama')).output, /Ollama is not running/);
});

test('start, use, restart and stop Ollama', async (t) => {
  // Without ChromaDB and the API, starting everything still succeeds
  const start = await box.cli('start');
  assert.equal(start.code, 0, start.output);
  assert.match(start.stdout, /Ollama started \(PID \d+\)/);

  await t.test('status', async () => {
    assert.match((await box.cli('status')).stdout, /Ollama\s+Running/);
    assert.match((await box.cli('start', '--only', 'ollama')).stdout, /already running/);
  });

  await t.test('list models', async () => {
    assert.match((await box.cli('models', 'list')).stdout, /phi3:mini\s+2\.18 GB\s+Q4_0\s+phi3/);
  });

  await t.test('pull', async () => {
    const ok = await box.cli('models', 'pull', 'phi3:mini');
    assert.equal(ok.code, 0, ok.output);
    assert.match(ok.stdout, /pulled successfully/);
  });

  await t.test('a failed or interrupted pull is an error', async () => {
    const missing = await box.cli('models', 'pull', 'missing');
    assert.equal(missing.code, 1);
    assert.match(missing.output, /file does not exist/);
    const cutOff = await box.cli('models', 'pull', 'cut-off');
    assert.equal(cutOff.code, 1);
    assert.match(cutOff.output, /ended early/);
  });

  await t.test('remove', async () => {
    assert.equal((await box.cli('models', 'remove', 'phi3:mini')).code, 0);
    const unknown = await box.cli('models', 'remove', 'other');
    assert.equal(unknown.code, 1);
    assert.match(unknown.output, /model 'other' not found/);
  });

  await t.test('restart gives a new process', async () => {
    const pidFile = path.join(box.stackDir, 'pids', 'ollama.pid');
    const before = fs.readFileSync(pidFile, 'utf8');
    assert.equal((await box.cli('restart', '--only', 'ollama')).code, 0);
    assert.notEqual(fs.readFileSync(pidFile, 'utf8'), before);
  });

  await t.test('stop', async () => {
    assert.match((await box.cli('stop')).stdout, /Ollama stopped/);
    assert.match((await box.cli('status')).stdout, /Ollama\s+Stopped/);
  });
});
