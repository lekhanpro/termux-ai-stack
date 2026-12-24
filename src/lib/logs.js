'use strict';

const fs = require('fs');
const path = require('path');
const { StringDecoder } = require('string_decoder');
const config = require('./config');

const MAX_READ = 32 * 1024;
// Ollama logs each request the dashboard makes while polling.
const NOISE = /\[GIN\].*\sGET\s/;
// eslint-disable-next-line no-control-regex
const ANSI = /\x1b\[[0-9;?]*[A-Za-z]/g;

/**
 * Follow the service logs. The returned function gives the lines written since
 * its last call; the first call returns the end of each log.
 */
function followLogs(services, tail = 5) {
  const files = services.map((service) => ({
    service,
    path: path.join(config.LOGS_DIR, `${service}.log`),
    position: null,
    partial: '',
    decoder: new StringDecoder('utf8'),
  }));

  function readNew(file) {
    let fd;
    try {
      fd = fs.openSync(file.path, 'r');
    } catch {
      file.position = 0; // not created yet: everything will be new
      return [];
    }
    try {
      const { size } = fs.fstatSync(fd);
      const first = file.position === null;
      if (first || size < file.position) { // new to us, or truncated
        file.position = first ? Math.max(0, size - MAX_READ) : 0;
        file.partial = '';
      }
      if (size - file.position > MAX_READ) {
        file.position = size - MAX_READ;
        file.partial = '';
      }
      const buffer = Buffer.alloc(size - file.position);
      const length = fs.readSync(fd, buffer, 0, buffer.length, file.position);
      file.position += length;

      const lines = (file.partial + file.decoder.write(buffer.subarray(0, length))).split('\n');
      file.partial = lines.pop();
      const visible = lines
        .map((line) => line.replace(ANSI, '').trim())
        .filter((line) => line && !NOISE.test(line));
      return (first ? visible.slice(-tail) : visible).map((text) => ({ service: file.service, text }));
    } finally {
      fs.closeSync(fd);
    }
  }

  return () => files.flatMap(readNew);
}

module.exports = { followLogs };
