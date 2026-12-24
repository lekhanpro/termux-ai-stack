#!/usr/bin/env node
'use strict';

const path = require('path');
const { spawn } = require('child_process');
const { Command, Option } = require('commander');
const { default: chalk } = require('chalk');
const { default: ora } = require('ora');
const pkg = require('../package.json');

// ─── Banner ──────────────────────────────────────────────────────────
const BANNER = `
${chalk.cyan.bold('  ╔══════════════════════════════════════════════════════╗')}
${chalk.cyan.bold('  ║')}  ${chalk.white.bold('🤖  termux-ai-stack')}                                 ${chalk.cyan.bold('║')}
${chalk.cyan.bold('  ║')}  ${chalk.gray('Full AI dev environment on Android')}                  ${chalk.cyan.bold('║')}
${chalk.cyan.bold('  ║')}  ${chalk.gray('Ollama + ChromaDB + API Server · No root required')}   ${chalk.cyan.bold('║')}
${chalk.cyan.bold('  ╚══════════════════════════════════════════════════════╝')}
`;

// ─── Helpers ─────────────────────────────────────────────────────────
function detectEnvironment() {
  const { isTermux } = require('./lib/system');
  if (isTermux()) return 'termux';
  return { linux: 'linux', darwin: 'macos', win32: 'windows' }[process.platform] || 'unknown';
}

/** Print an error and make the command fail. */
function fail(message) {
  console.error(`  ${chalk.red('✗')}  ${message}`);
  process.exitCode = 1;
}

/** Show a spinner while a task runs. Its error ends the command. */
async function withSpinner(text, task) {
  const spinner = ora({ text, color: 'cyan' }).start();
  try {
    return await task();
  } finally {
    spinner.stop();
  }
}

/** Run one of the installer scripts in this terminal and exit with its code. */
function runInstallerScript(script, args) {
  const file = path.join(__dirname, '..', 'installer', script);
  const child = spawn('bash', [file, ...args], { stdio: 'inherit' });
  return new Promise((resolve, reject) => {
    child.on('error', (err) => reject(
      err.code === 'ENOENT' ? new Error('bash is required. Run this in Termux or on Linux.') : err
    ));
    child.on('close', (code) => {
      process.exitCode = code ?? 1;
      resolve();
    });
  });
}

/** Print what service.sh reported for each service. */
function printResults(results) {
  for (const { ok, installed, message } of Object.values(results)) {
    const icon = ok ? chalk.green('✓') : installed ? chalk.red('✗') : chalk.yellow('⚠');
    console.log(`  ${icon}  ${message.replaceAll('\n', '\n     ')}`);
    // A stack without ChromaDB is fine, a service that fails to start is not
    if (!ok && installed) process.exitCode = 1;
  }
}

// ─── Program ─────────────────────────────────────────────────────────
const program = new Command();

program
  .name('termux-ai-stack')
  .description('Full AI development environment on Android — one command, no root.')
  .version(pkg.version, '-v, --version', 'Show version')
  .addHelpText('beforeAll', BANNER)
  .showHelpAfterError('(add --help for usage)');

// ── install ──────────────────────────────────────────────────────────
program
  .command('install')
  .description('Install the AI stack (Ollama, ChromaDB, API server, dashboard)')
  .option('--skip-ollama', 'Skip Ollama and the model downloads')
  .option('--skip-chromadb', 'Skip ChromaDB (no RAG)')
  .option('--minimal', 'Install only Ollama and this CLI')
  .option('--model <name>', 'Default model (chosen by RAM if omitted)')
  .option('--port <number>', 'API server port')
  .option('-y, --yes', 'Skip the confirmation prompt')
  .option('--verbose', 'Show debug output')
  .action((opts) => {
    const args = [];
    for (const [name, value] of Object.entries(opts)) {
      const flag = `--${name.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`)}`;
      args.push(...(value === true ? [flag] : [flag, value]));
    }
    return runInstallerScript('install.sh', args);
  });

// ── status ───────────────────────────────────────────────────────────
program
  .command('status')
  .description('Show status of all services')
  .action(async () => {
    const { getAllStatuses } = require('./lib/services');
    const statuses = await withSpinner('Checking services...', getAllStatuses);

    console.log(BANNER);
    console.log(chalk.bold('  Service Status\n'));
    for (const svc of Object.values(statuses)) {
      const color = svc.healthy ? chalk.green : svc.running ? chalk.yellow : chalk.red;
      const status = svc.healthy ? 'Running' : svc.running ? 'Degraded' : 'Stopped';
      const pid = svc.pid ? chalk.gray(` (PID: ${svc.pid})`) : '';
      console.log(`  ${color('●')}  ${svc.name.padEnd(14)} ${color(status)}${chalk.gray(` :${svc.port}`)}${pid}`);
    }
    console.log('');
  });

// ── start / stop / restart ───────────────────────────────────────────
for (const [action, verb] of [['start', 'Starting'], ['stop', 'Stopping'], ['restart', 'Restarting']]) {
  program
    .command(action)
    .description(`${action[0].toUpperCase()}${action.slice(1)} all services`)
    .addOption(
      new Option('--only <service>', `${action} only this service`).choices(['ollama', 'chromadb', 'api'])
    )
    .action(async (opts) => {
      const services = require('./lib/services');
      const results = await withSpinner(`${verb} ${opts.only || 'all services'}...`, async () => (
        opts.only
          ? { [opts.only]: await services[`${action}Service`](opts.only) }
          : services[`${action}All`]()
      ));
      printResults(results);
      if (Object.values(results).every((r) => !r.ok)) process.exitCode = 1;
    });
}

// ── dashboard ────────────────────────────────────────────────────────
program
  .command('dashboard')
  .description('Launch interactive TUI dashboard')
  .action(() => {
    const { createDashboard } = require('./tui/dashboard');
    createDashboard();
  });

// ── models ───────────────────────────────────────────────────────────
program
  .command('models')
  .description('Manage Ollama models')
  .argument('[action]', 'Action: list, pull, remove, info, recommend', 'list')
  .argument('[model]', 'Model name (for pull/remove/info)')
  .action(async (action, model) => {
    const models = require('./lib/models');

    if (['pull', 'remove', 'info'].includes(action) && !model) {
      fail(`Specify a model name. Example: termux-ai-stack models ${action} phi3:mini`);
      return;
    }

    switch (action) {
      case 'list': {
        const list = await withSpinner('Fetching models...', models.listModels);
        console.log(chalk.bold('\n  Installed Models'));
        console.log(models.formatModelList(list));
        break;
      }

      case 'pull': {
        console.log(chalk.cyan(`\n  Pulling model: ${model}\n`));
        let last = '';
        await models.pullModel(model, ({ status, total, completed }) => {
          const percent = total && completed ? ` ${Math.floor((completed / total) * 100)}%` : '';
          const text = `${status}${percent}`;
          if (text === last) return;
          last = text;
          // Without a terminal, "\r" would put everything on one endless line
          if (process.stdout.isTTY) process.stdout.write(`\r\x1b[K  ${chalk.cyan('↓')} ${text}`);
          else if (!percent) console.log(`  ${text}`);
        });
        console.log(`\n\n  ${chalk.green('✓')} Model ${chalk.bold(model)} pulled successfully!\n`);
        break;
      }

      case 'remove': {
        await withSpinner(`Removing ${model}...`, () => models.removeModel(model));
        console.log(`  ${chalk.green('✓')} Model ${model} removed`);
        break;
      }

      case 'info': {
        const info = await withSpinner(`Fetching info for ${model}...`, () => models.showModel(model));
        console.log(chalk.bold(`\n  Model: ${model}\n`));
        if (info.details) {
          console.log(`  Family:        ${info.details.family || 'unknown'}`);
          console.log(`  Parameters:    ${info.details.parameter_size || 'unknown'}`);
          console.log(`  Quantization:  ${info.details.quantization_level || 'unknown'}`);
          console.log(`  Format:        ${info.details.format || 'unknown'}`);
        }
        if (info.modelfile) {
          console.log(`\n  ${chalk.gray('Modelfile (first 10 lines):')}`);
          for (const line of info.modelfile.split('\n').slice(0, 10)) {
            console.log(`  ${chalk.gray(line)}`);
          }
        }
        console.log('');
        break;
      }

      case 'recommend': {
        console.log(chalk.bold('\n  Recommended Models for Your Device\n'));
        for (const m of models.recommendModels()) {
          const icon = m.recommended ? chalk.green('✓') : chalk.red('✗');
          const name = m.name.padEnd(22);
          console.log(`  ${icon}  ${m.recommended ? name : chalk.gray(name)} ${m.size.padEnd(8)} ${m.desc}`);
        }
        console.log('');
        break;
      }

      default:
        fail(`Unknown action: ${action}. Available: list, pull, remove, info, recommend`);
    }
  });

// ── config ───────────────────────────────────────────────────────────
program
  .command('config')
  .description('View or modify configuration')
  .argument('[action]', 'Action: get, set, list, reset, path', 'list')
  .argument('[key]', 'Config key')
  .argument('[value]', 'Config value (for set)')
  .action((action, key, value) => {
    const config = require('./lib/config');
    const mask = (name, val) => (name === 'apiKey' && val ? '********' : val);

    switch (action) {
      case 'list': {
        console.log(chalk.bold('\n  Configuration\n'));
        for (const [name, val] of Object.entries(config.getAll())) {
          console.log(`  ${chalk.cyan(name.padEnd(26))} ${mask(name, val)}`);
        }
        console.log(`\n  ${chalk.gray(`Config file: ${config.CONFIG_PATH}`)}\n`);
        break;
      }

      case 'get': {
        if (!key) {
          fail('Usage: config get <key>');
          return;
        }
        console.log(String(config.get(key))); // plain, for use in scripts
        break;
      }

      case 'set': {
        if (!key || value === undefined) {
          fail('Usage: config set <key> <value>');
          return;
        }
        config.set(key, value);
        console.log(`  ${chalk.green('✓')} Saved ${key}. Running services use it after: termux-ai-stack restart`);
        break;
      }

      case 'reset': {
        config.reset(key);
        console.log(chalk.green(key ? `  ✓ Reset ${key} to default` : '  ✓ All settings reset to defaults'));
        break;
      }

      case 'path': {
        console.log(`  ${config.CONFIG_PATH}`);
        break;
      }

      default:
        fail(`Unknown action: ${action}. Available: list, get, set, reset, path`);
    }
  });

// ── doctor ───────────────────────────────────────────────────────────
program
  .command('doctor')
  .description('Run system diagnostics and health checks')
  .option('--benchmark', 'Include performance benchmark')
  .option('--fix', 'Show suggested fixes for issues')
  .action(async (opts) => {
    const doctor = require('./lib/doctor');

    console.log(BANNER);
    const results = await withSpinner('Running diagnostics...', doctor.runAllChecks);
    console.log(doctor.formatReport(results));
    if (results.some((r) => r.severity === 'error')) process.exitCode = 1;

    if (opts.fix) {
      const fixes = doctor.suggestFixes(results);
      if (fixes.length > 0) {
        console.log(chalk.bold('  Suggested Fixes:\n'));
        for (const f of fixes) {
          console.log(`  ${chalk.yellow('→')} ${chalk.bold(f.issue)}`);
          console.log(`    ${f.fix}\n`);
        }
      }
    }

    if (opts.benchmark) {
      const bench = await withSpinner('Running benchmark...', doctor.runBenchmark);
      console.log(chalk.bold('  Performance Benchmark\n'));
      console.log(`  CPU compute:     ${bench.cpuMs}ms`);
      console.log(`  Memory:          ${bench.memoryMs}ms`);
      console.log(`  Disk I/O:        ${bench.ioMs}ms`);
      console.log(`  Total:           ${bench.totalMs}ms`);
      console.log(`  Rating:          ${chalk.bold(bench.rating)}\n`);
    }
  });

// ── uninstall ────────────────────────────────────────────────────────
program
  .command('uninstall')
  .description('Uninstall termux-ai-stack and clean up')
  .option('--keep-models', 'Keep downloaded models')
  .option('--keep-config', 'Keep the configuration file')
  .option('--remove-proot', 'Also remove the Ubuntu container of proot-distro')
  .option('-y, --yes', 'Skip the confirmation prompt')
  .action((opts) => runInstallerScript('uninstall.sh', [
    ...(opts.keepModels ? ['--keep-models'] : []),
    ...(opts.keepConfig ? ['--keep-config'] : []),
    ...(opts.removeProot ? ['--remove-proot'] : []),
    ...(opts.yes ? ['--yes'] : []),
  ]));

// ── version (enhanced) ──────────────────────────────────────────────
program
  .command('info')
  .description('Show detailed version and environment info')
  .action(() => {
    const { getFullSystemInfo, formatSystemInfo } = require('./lib/system');

    console.log(BANNER);
    console.log(chalk.bold(`  Version: ${pkg.version}`));
    console.log(chalk.gray(`  Environment: ${detectEnvironment()}\n`));

    const info = getFullSystemInfo();
    console.log(formatSystemInfo(info).replace(/^/gm, '  '));
    console.log('');
  });

// ─── Parse and run ───────────────────────────────────────────────────
if (process.argv.length <= 2) {
  program.outputHelp();
} else {
  program.parseAsync().catch((err) => fail(err.message));
}
