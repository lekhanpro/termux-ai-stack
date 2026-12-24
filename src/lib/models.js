'use strict';

const config = require('./config');
const { getMemoryInfo } = require('./system');

// Download sizes from registry.ollama.ai. minRAM is the size printed on the box.
const CATALOG = [
  { name: 'tinyllama:1.1b', size: '0.6 GB', minRAM: 3, desc: 'Ultra-light, good for testing' },
  { name: 'qwen2.5:1.5b', size: '1.0 GB', minRAM: 3, desc: 'Alibaba\'s efficient small model' },
  { name: 'llama3.2:1b', size: '1.3 GB', minRAM: 4, desc: 'Meta\'s compact model' },
  { name: 'gemma2:2b', size: '1.6 GB', minRAM: 4, desc: 'Google\'s compact model' },
  { name: 'llama3.2:3b', size: '2.0 GB', minRAM: 6, desc: 'Meta\'s capable small model' },
  { name: 'phi3:mini', size: '2.2 GB', minRAM: 6, desc: 'Best quality/size ratio for mobile' },
  { name: 'deepseek-coder:6.7b', size: '3.8 GB', minRAM: 8, desc: 'Code generation' },
  { name: 'codellama:7b', size: '3.8 GB', minRAM: 8, desc: 'Code-specialized model' },
  { name: 'mistral:7b', size: '4.4 GB', minRAM: 8, desc: 'Strong 7B model, needs more RAM' },
  { name: 'llama3.1:8b', size: '4.9 GB', minRAM: 12, desc: 'Full-size model' },
];

// Android reports less memory than advertised: a "4 GB" phone shows about 3.6 GB.
const REPORTED_RAM = 0.85;

async function request(urlPath, { timeout = 10000, ...options } = {}) {
  let res;
  try {
    res = await fetch(`http://127.0.0.1:${config.get('ollamaPort')}${urlPath}`, {
      headers: { 'Content-Type': 'application/json' },
      signal: timeout ? AbortSignal.timeout(timeout) : undefined,
      ...options,
    });
  } catch (err) {
    if (err.cause?.code === 'ECONNREFUSED') {
      throw new Error('Ollama is not running. Start it with: termux-ai-stack start', { cause: err });
    }
    throw err.cause ?? err;
  }

  if (!res.ok) {
    const body = await res.text().catch(() => '');
    let message = body.trim();
    try {
      message = JSON.parse(body).error || message;
    } catch {
      // not JSON
    }
    throw new Error(message || `Ollama answered with HTTP ${res.status}`);
  }
  return res;
}

async function listModels() {
  const data = await (await request('/api/tags')).json();
  return (data.models || []).map((m) => ({
    name: m.name,
    size: m.size,
    sizeGB: (m.size / 1e9).toFixed(2),
    family: m.details?.family || '',
    parameterSize: m.details?.parameter_size || '',
    quantization: m.details?.quantization_level || '',
  }));
}

async function pullModel(model, onProgress = () => {}) {
  const res = await request('/api/pull', {
    method: 'POST',
    body: JSON.stringify({ model, stream: true }),
    timeout: 0, // models are gigabytes
  });

  const decoder = new TextDecoder();
  let buffer = '';
  let status;
  const read = (line) => {
    if (!line.trim()) return;
    const message = JSON.parse(line);
    // Errors arrive inside a stream that started with "200 OK"
    if (message.error) throw new Error(message.error);
    status = message.status;
    onProgress(message);
  };

  for await (const chunk of res.body) {
    buffer += decoder.decode(chunk, { stream: true });
    const lines = buffer.split('\n');
    buffer = lines.pop();
    lines.forEach(read);
  }
  read(buffer);

  if (status !== 'success') throw new Error('The download ended early. Run the command again to continue.');
}

async function removeModel(model) {
  await request('/api/delete', { method: 'DELETE', body: JSON.stringify({ model }) });
}

async function showModel(model) {
  return (await request('/api/show', { method: 'POST', body: JSON.stringify({ model }) })).json();
}

async function getRunningModels() {
  const data = await (await request('/api/ps')).json();
  return data.models || [];
}

function recommendModels(totalBytes = getMemoryInfo().total) {
  const totalGB = totalBytes / 1024 ** 3;
  return CATALOG.map((m) => ({ ...m, recommended: totalGB >= m.minRAM * REPORTED_RAM }));
}

function formatModelList(models) {
  if (!models.length) return '\n  No models installed.\n';

  const lines = [''];
  lines.push('  Name                      Size       Quantization   Family');
  lines.push(`  ${'─'.repeat(70)}`);
  for (const m of models) {
    const name = m.name.padEnd(25);
    const size = `${m.sizeGB} GB`.padEnd(10);
    const quant = (m.quantization || '-').padEnd(14);
    lines.push(`  ${name} ${size} ${quant} ${m.family || '-'}`);
  }
  lines.push('');
  return lines.join('\n');
}

module.exports = {
  CATALOG,
  listModels,
  pullModel,
  removeModel,
  showModel,
  getRunningModels,
  recommendModels,
  formatModelList,
};
