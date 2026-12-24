'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { after, test } = require('node:test');

const { sandbox } = require('./helpers');

const box = sandbox();
process.env.STACK_DIR = box.stackDir;
const config = require('../src/lib/config');
const { followLogs } = require('../src/lib/logs');
const { recommendModels, CATALOG } = require('../src/lib/models');
const { getDiskInfo, getCpuInfo } = require('../src/lib/system');

after(box.remove);

test('recommends models that fit in memory', () => {
  const names = (gb) => recommendModels(gb * 1024 ** 3).filter((m) => m.recommended).map((m) => m.name);
  assert.deepEqual(names(1), []);
  assert.ok(names(3.6).includes('llama3.2:1b')); // what a "4 GB" phone reports
  assert.ok(!names(3.6).includes('phi3:mini'));
  assert.ok(names(5.4).includes('phi3:mini'));
  assert.equal(names(16).length, CATALOG.length);
});

test('system information has usable numbers', () => {
  const disk = getDiskInfo();
  assert.ok(disk.total > disk.free && disk.free > 0);
  assert.ok(disk.usagePercent >= 0 && disk.usagePercent <= 100);
  assert.ok(getCpuInfo().cores > 0);
  assert.ok(Number.isInteger(getCpuInfo().usagePercent));
});

test('followLogs returns the tail, then only what is new', () => {
  config.ensureDirs();
  const file = path.join(config.LOGS_DIR, 'api.log');
  fs.writeFileSync(file, 'one\ntwo\nthree\n');
  const read = followLogs(['api', 'ollama'], 2);
  assert.deepEqual(read(), [{ service: 'api', text: 'two' }, { service: 'api', text: 'three' }]);
  assert.deepEqual(read(), []);

  fs.appendFileSync(file, '\x1b[31mfour\x1b[0m\n[GIN] 200 | 1ms | GET "/api/tags"\nfi');
  assert.deepEqual(read().map((l) => l.text), ['four']);
  fs.appendFileSync(file, 've\n');
  assert.deepEqual(read().map((l) => l.text), ['five']);

  fs.writeFileSync(file, 'new\n'); // truncated by service.sh
  assert.deepEqual(read().map((l) => l.text), ['new']);

  fs.writeFileSync(path.join(config.LOGS_DIR, 'ollama.log'), 'a\nb\nc\n'); // created later
  assert.deepEqual(read().map((l) => l.text), ['a', 'b', 'c']);
});
