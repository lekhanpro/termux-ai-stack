'use strict';

const config = require('./config');
const { getMemoryInfo } = require('./system');

function getOllamaUrl() {
  return `http://127.0.0.1:${config.get('ollamaPort')}`;
}

async function fetchJSON(urlPath, options = {}) {
  const fetch = require('node-fetch');
  const url = `${getOllamaUrl()}${urlPath}`;
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), options.timeout || 10000);

  try {
    const res = await fetch(url, { ...options, signal: controller.signal });
    clearTimeout(timeout);
    if (!res.ok) {
      const body = await res.text().catch(() => '');
      throw new Error(`Ollama API error ${res.status}: ${body}`);
    }
    return res.json();
  } catch (err) {
    clearTimeout(timeout);
    if (err.code === 'ECONNREFUSED') {
      throw new Error('Ollama is not running. Start it with: termux-ai-stack start');
    }
    throw err;
  }
}

async function listModels() {
  const data = await fetchJSON('/api/tags');
  return (data.models || []).map(m => ({
    name: m.name,
    size: m.size,
    sizeGB: (m.size / (1024 ** 3)).toFixed(2),
    modified: m.modified_at,
    digest: m.digest ? m.digest.substring(0, 12) : '',
    family: m.details ? m.details.family : '',
    parameterSize: m.details ? m.details.parameter_size : '',
    quantization: m.details ? m.details.quantization_level : '',
  }));
}

async function pullModel(modelName, onProgress) {
  const fetch = require('node-fetch');
  const url = `${getOllamaUrl()}/api/pull`;

  const res = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: modelName, stream: true }),
  });

  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`Failed to pull model: ${body}`);
  }

  const lines = [];
  return new Promise((resolve, reject) => {
    let buffer = '';
    res.body.on('data', chunk => {
      buffer += chunk.toString();
      const parts = buffer.split('\n');
      buffer = parts.pop() || '';

      for (const part of parts) {
        if (!part.trim()) continue;
        try {
          const json = JSON.parse(part);
          lines.push(json);
          if (onProgress) onProgress(json);
        } catch {
          // skip malformed lines
        }
      }
    });

    res.body.on('end', () => {
      const last = lines[lines.length - 1];
      if (last && last.status === 'success') {
        resolve({ success: true, model: modelName });
      } else {
        resolve({ success: true, model: modelName, lines });
      }
    });

    res.body.on('error', reject);
  });
}

async function removeModel(modelName) {
  const fetch = require('node-fetch');
  const url = `${getOllamaUrl()}/api/delete`;

  const res = await fetch(url, {
    method: 'DELETE',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: modelName }),
  });

  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`Failed to remove model: ${body}`);
  }

  return { success: true, model: modelName };
}

async function showModel(modelName) {
  return fetchJSON('/api/show', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: modelName }),
    timeout: 15000,
  });
}

async function getRunningModels() {
  try {
    const data = await fetchJSON('/api/ps');
    return data.models || [];
  } catch {
    return [];
  }
}

function recommendModels() {
  const mem = getMemoryInfo();
  const totalGB = parseFloat(mem.totalGB);

  const catalog = [
    { name: 'tinyllama:1.1b', size: '0.6 GB', minRAM: 2, desc: 'Ultra-light, good for testing' },
    { name: 'phi3:mini', size: '2.3 GB', minRAM: 4, desc: 'Best quality/size ratio for mobile' },
    { name: 'gemma:2b', size: '1.4 GB', minRAM: 3, desc: 'Google\'s compact model' },
    { name: 'qwen2:1.5b', size: '0.9 GB', minRAM: 2, desc: 'Alibaba\'s efficient small model' },
    { name: 'llama3.2:1b', size: '0.7 GB', minRAM: 2, desc: 'Meta\'s latest compact model' },
    { name: 'llama3.2:3b', size: '2.0 GB', minRAM: 4, desc: 'Meta\'s capable small model' },
    { name: 'mistral:7b', size: '4.1 GB', minRAM: 6, desc: 'Strong 7B model, needs more RAM' },
    { name: 'codellama:7b', size: '3.8 GB', minRAM: 6, desc: 'Code-specialized model' },
    { name: 'llama3.1:8b', size: '4.7 GB', minRAM: 8, desc: 'Full-size model, flagship quality' },
    { name: 'deepseek-coder:6.7b', size: '3.8 GB', minRAM: 6, desc: 'Excellent for code generation' },
  ];

  return catalog.map(m => ({
    ...m,
    recommended: totalGB >= m.minRAM,
    fits: totalGB >= m.minRAM,
  }));
}

function formatModelList(models) {
  if (!models.length) return 'No models installed.';

  const lines = [''];
  lines.push('  Name                      Size       Quantization   Family');
  lines.push('  ' + '─'.repeat(70));
  for (const m of models) {
    const name = m.name.padEnd(26);
    const size = `${m.sizeGB} GB`.padEnd(11);
    const quant = (m.quantization || '-').padEnd(15);
    const family = m.family || '-';
    lines.push(`  ${name}${size}${quant}${family}`);
  }
  lines.push('');
  return lines.join('\n');
}

module.exports = {
  listModels,
  pullModel,
  removeModel,
  showModel,
  getRunningModels,
  recommendModels,
  formatModelList,
};
