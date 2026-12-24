'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const { after, beforeEach, test } = require('node:test');

const { sandbox } = require('./helpers');

const box = sandbox();
process.env.STACK_DIR = box.stackDir;
const config = require('../src/lib/config');

beforeEach(() => fs.rmSync(config.CONFIG_PATH, { force: true }));
after(box.remove);

test('uses the defaults without a file, and does not create one', () => {
  assert.equal(config.get('apiPort'), 8000);
  assert.equal(config.get('chromadbPort'), 8100);
  assert.equal(fs.existsSync(config.CONFIG_PATH), false);
});

test('converts command-line strings and accepts the documented names', () => {
  config.set('api.port', '8080');
  config.set('model.default', 'llama3.2:1b');
  config.set('autostart', 'true');
  assert.equal(config.get('apiPort'), 8080);
  assert.equal(config.get('api.port'), 8080);
  assert.equal(config.get('defaultModel'), 'llama3.2:1b');
  // The shell integration searches for exactly this text
  assert.match(fs.readFileSync(config.CONFIG_PATH, 'utf8'), /"autostart": true/);
});

test('a numeric API key stays a string', () => {
  config.set('apiKey', '123456');
  assert.equal(config.get('apiKey'), '123456');
  assert.equal(fs.statSync(config.CONFIG_PATH).mode & 0o777, 0o600);
});

for (const [key, value, message] of [
  ['api.prot', '1', /Unknown setting "api.prot"/],
  ['constructor', '1', /Unknown setting/],
  ['apiPort', '70000', /from 1 to 65535/],
  ['apiPort', 'abc', /whole number/],
  ['apiPort', '8100', /already used by chromadbPort/],
  ['autostart', 'yes', /true or false/],
  ['logLevel', 'loud', /one of/],
  ['apiKey', 'clé', /only ASCII/],
  ['apiKey', 'two words', /without spaces/],
  ['defaultModel', ' ', /must not be empty/],
  ['dashboardRefreshInterval', '0', /at least 500/],
]) {
  test(`rejects ${key} = "${value}"`, () => {
    assert.throws(() => config.set(key, value), message);
    assert.equal(fs.existsSync(config.CONFIG_PATH), false);
  });
}

test('reset restores one setting or all of them', () => {
  config.set('apiPort', 9000);
  config.set('logLevel', 'debug');
  config.reset('api.port');
  assert.equal(config.get('apiPort'), 8000);
  assert.equal(config.get('logLevel'), 'debug');
  config.reset();
  assert.deepEqual(config.getAll(), config.DEFAULTS);
});

test('drops the clashing default ports that version 1.0 saved', () => {
  config.ensureDirs();
  const old = { apiPort: 8080, chromadbPort: 8000, ollamaPort: 9999, autoStart: { api: true } };
  fs.writeFileSync(config.CONFIG_PATH, JSON.stringify(old));
  assert.equal(config.get('apiPort'), 8000);
  assert.equal(config.get('chromadbPort'), 8100);
  assert.equal(config.get('ollamaPort'), 9999);
  assert.equal('autoStart' in config.getAll(), false);
});

test('names the file when it is not valid JSON', () => {
  config.ensureDirs();
  fs.writeFileSync(config.CONFIG_PATH, '{oops');
  assert.throws(() => config.get('apiPort'), /config\.json is not valid JSON/);
});
