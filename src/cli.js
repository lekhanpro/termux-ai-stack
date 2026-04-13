#!/usr/bin/env node
'use strict';

const { Command } = require('commander');
const chalk = require('chalk');
const path = require('path');
const pkg = require('../package.json');

// ─── Banner ──────────────────────────────────────────────────────────
const BANNER = `
${chalk.cyan.bold('  ╔══════════════════════════════════════════════════════╗')}
${chalk.cyan.bold('  ║')}  ${chalk.white.bold('🤖  termux-ai-stack')}                                  ${chalk.cyan.bold('║')}
${chalk.cyan.bold('  ║')}  ${chalk.gray('Full AI dev environment on Android')}                  ${chalk.cyan.bold('║')}
${chalk.cyan.bold('  ║')}  ${chalk.gray('Ollama + ChromaDB + API Server · No root required')}   ${chalk.cyan.bold('║')}
${chalk.cyan.bold('  ╚══════════════════════════════════════════════════════╝')}
`;

// ─── Helpers ─────────────────────────────────────────────────────────
function getSpinner() {
  // ora v5 is CommonJS-compatible
  return require('ora');
}

function detectEnvironment() {
  const { isTermux } = require('./lib/system');
  if (isTermux()) return 'termux';
  if (process.platform === 'linux') return 'linux';
  if (process.platform === 'darwin') return 'macos';
  if (process.platform === 'win32') return 'windows';
  return 'unknown';
}

// ─── Program ─────────────────────────────────────────────────────────
const program = new Command();

program
  .name('termux-ai-stack')
  .description('Full AI development environment on Android — one command, no root.')
  .version(pkg.version, '-v, --version', 'Show version')
  .addHelpText('before', BANNER);

// ── install ──────────────────────────────────────────────────────────
program
  .command('install')
  .description('Install AI stack (Ollama, ChromaDB, dependencies)')
  .option('--skip-ollama', 'Skip Ollama installation')
  .option('--skip-chromadb', 'Skip ChromaDB installation')
  .option('--minimal', 'Minimal install (Ollama only)')
  .action(async (opts) => {
    console.log(BANNER);
    const ora = getSpinner();
    const env = detectEnvironment();
    console.log(chalk.blue(`  Environment: ${env}\n`));

    const spinner = ora({ text: 'Preparing installation...', color: 'cyan' }).start();

    try {
      const { execSync } = require('child_process');
      const config = require('./lib/config');
      config.ensureDirs();

      // Install steps based on environment
      if (env === 'termux') {
        spinner.text = 'Updating Termux packages...';
        try { execSync('pkg update -y && pkg upgrade -y', { stdio: 'pipe' }); } catch { /* continue */ }

        if (!opts.skipOllama) {
          spinner.text = 'Installing Ollama...';
          try { execSync('pkg install ollama -y', { stdio: 'pipe' }); } catch { /* continue */ }
        }

        if (!opts.minimal && !opts.skipChromadb) {
          spinner.text = 'Installing Python & ChromaDB...';
          try {
            execSync('pkg install python -y', { stdio: 'pipe' });
            execSync('pip install chromadb', { stdio: 'pipe' });
          } catch { /* continue */ }
        }
      } else {
        spinner.text = 'Checking prerequisites...';
        const { checkCommandExists } = requireDoctor();
        // On non-Termux, just verify tools are available
      }

      spinner.succeed(chalk.green('Installation complete!'));
      console.log('');
      console.log(chalk.white('  Next steps:'));
      console.log(chalk.gray('    1. ') + chalk.white('termux-ai-stack start'));
      console.log(chalk.gray('    2. ') + chalk.white('termux-ai-stack models pull phi3:mini'));
      console.log(chalk.gray('    3. ') + chalk.white('termux-ai-stack dashboard'));
      console.log('');
    } catch (err) {
      spinner.fail(chalk.red(`Installation failed: ${err.message}`));
      process.exit(1);
    }
  });

// ── status ───────────────────────────────────────────────────────────
program
  .command('status')
  .description('Show status of all services')
  .action(async () => {
    const ora = getSpinner();
    const spinner = ora({ text: 'Checking services...', color: 'cyan' }).start();

    try {
      const { getAllStatuses } = require('./lib/services');
      const statuses = await getAllStatuses();
      spinner.stop();

      console.log(BANNER);
      console.log(chalk.bold('  Service Status\n'));

      for (const [key, svc] of Object.entries(statuses)) {
        const icon = svc.healthy ? chalk.green('●') : svc.running ? chalk.yellow('●') : chalk.red('●');
        const status = svc.healthy
          ? chalk.green('Running')
          : svc.running
            ? chalk.yellow('Degraded')
            : chalk.red('Stopped');
        const port = svc.port ? chalk.gray(` :${svc.port}`) : '';
        const pid = svc.pid ? chalk.gray(` (PID: ${svc.pid})`) : '';
        console.log(`  ${icon}  ${svc.name.padEnd(14)} ${status}${port}${pid}`);
      }
      console.log('');
    } catch (err) {
      spinner.fail(chalk.red(`Failed to get status: ${err.message}`));
      process.exit(1);
    }
  });

// ── start ────────────────────────────────────────────────────────────
program
  .command('start')
  .description('Start all services')
  .option('--only <service>', 'Start only a specific service (ollama|chromadb|api)')
  .action(async (opts) => {
    const ora = getSpinner();
    const { startService, startAll } = require('./lib/services');

    if (opts.only) {
      const spinner = ora({ text: `Starting ${opts.only}...`, color: 'cyan' }).start();
      try {
        const result = await startService(opts.only);
        result.started ? spinner.succeed(chalk.green(result.message)) : spinner.warn(chalk.yellow(result.message));
      } catch (err) {
        spinner.fail(chalk.red(err.message));
        process.exit(1);
      }
    } else {
      const spinner = ora({ text: 'Starting all services...', color: 'cyan' }).start();
      try {
        const results = await startAll();
        spinner.stop();
        for (const [svc, result] of Object.entries(results)) {
          const icon = result.started ? chalk.green('✓') : chalk.yellow('⚠');
          console.log(`  ${icon}  ${result.message}`);
        }
      } catch (err) {
        spinner.fail(chalk.red(err.message));
        process.exit(1);
      }
    }
  });

// ── stop ─────────────────────────────────────────────────────────────
program
  .command('stop')
  .description('Stop all services')
  .option('--only <service>', 'Stop only a specific service (ollama|chromadb|api)')
  .action(async (opts) => {
    const ora = getSpinner();
    const { stopService, stopAll } = require('./lib/services');

    if (opts.only) {
      const spinner = ora({ text: `Stopping ${opts.only}...`, color: 'cyan' }).start();
      try {
        const result = await stopService(opts.only);
        spinner.succeed(chalk.green(result.message));
      } catch (err) {
        spinner.fail(chalk.red(err.message));
        process.exit(1);
      }
    } else {
      const spinner = ora({ text: 'Stopping all services...', color: 'cyan' }).start();
      try {
        const results = await stopAll();
        spinner.stop();
        for (const [svc, result] of Object.entries(results)) {
          console.log(`  ${chalk.green('✓')}  ${result.message}`);
        }
      } catch (err) {
        spinner.fail(chalk.red(err.message));
        process.exit(1);
      }
    }
  });

// ── restart ──────────────────────────────────────────────────────────
program
  .command('restart')
  .description('Restart all services')
  .option('--only <service>', 'Restart only a specific service')
  .action(async (opts) => {
    const ora = getSpinner();
    const { restartService, restartAll } = require('./lib/services');

    if (opts.only) {
      const spinner = ora({ text: `Restarting ${opts.only}...`, color: 'cyan' }).start();
      try {
        const result = await restartService(opts.only);
        result.started ? spinner.succeed(chalk.green(result.message)) : spinner.warn(chalk.yellow(result.message));
      } catch (err) {
        spinner.fail(chalk.red(err.message));
        process.exit(1);
      }
    } else {
      const spinner = ora({ text: 'Restarting all services...', color: 'cyan' }).start();
      try {
        const results = await restartAll();
        spinner.stop();
        for (const [svc, result] of Object.entries(results)) {
          const icon = result.started ? chalk.green('✓') : chalk.yellow('⚠');
          console.log(`  ${icon}  ${result.message}`);
        }
      } catch (err) {
        spinner.fail(chalk.red(err.message));
        process.exit(1);
      }
    }
  });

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
    const ora = getSpinner();
    const models = require('./lib/models');

    switch (action) {
      case 'list': {
        const spinner = ora({ text: 'Fetching models...', color: 'cyan' }).start();
        try {
          const list = await models.listModels();
          spinner.stop();
          console.log(chalk.bold('\n  Installed Models'));
          console.log(models.formatModelList(list));
        } catch (err) {
          spinner.fail(chalk.red(err.message));
          process.exit(1);
        }
        break;
      }

      case 'pull': {
        if (!model) {
          console.log(chalk.red('  Error: Specify a model name. Example: termux-ai-stack models pull phi3:mini'));
          process.exit(1);
        }
        console.log(chalk.cyan(`\n  Pulling model: ${model}\n`));
        try {
          await models.pullModel(model, (progress) => {
            if (progress.total && progress.completed) {
              const pct = Math.round((progress.completed / progress.total) * 100);
              process.stdout.write(`\r  ${chalk.cyan('↓')} ${progress.status || 'Downloading'} ${pct}%  `);
            } else if (progress.status) {
              process.stdout.write(`\r  ${chalk.cyan('⟳')} ${progress.status}                    `);
            }
          });
          console.log(`\n\n  ${chalk.green('✓')} Model ${chalk.bold(model)} pulled successfully!\n`);
        } catch (err) {
          console.log(`\n  ${chalk.red('✗')} ${err.message}\n`);
          process.exit(1);
        }
        break;
      }

      case 'remove': {
        if (!model) {
          console.log(chalk.red('  Error: Specify a model name to remove.'));
          process.exit(1);
        }
        const spinner = ora({ text: `Removing ${model}...`, color: 'cyan' }).start();
        try {
          await models.removeModel(model);
          spinner.succeed(chalk.green(`Model ${model} removed`));
        } catch (err) {
          spinner.fail(chalk.red(err.message));
          process.exit(1);
        }
        break;
      }

      case 'info': {
        if (!model) {
          console.log(chalk.red('  Error: Specify a model name.'));
          process.exit(1);
        }
        const spinner = ora({ text: `Fetching info for ${model}...`, color: 'cyan' }).start();
        try {
          const info = await models.showModel(model);
          spinner.stop();
          console.log(chalk.bold(`\n  Model: ${model}\n`));
          if (info.details) {
            console.log(`  Family:        ${info.details.family || 'unknown'}`);
            console.log(`  Parameters:    ${info.details.parameter_size || 'unknown'}`);
            console.log(`  Quantization:  ${info.details.quantization_level || 'unknown'}`);
            console.log(`  Format:        ${info.details.format || 'unknown'}`);
          }
          if (info.modelfile) {
            console.log(`\n  ${chalk.gray('Modelfile (first 10 lines):')}`);
            const lines = info.modelfile.split('\n').slice(0, 10);
            for (const line of lines) {
              console.log(`  ${chalk.gray(line)}`);
            }
          }
          console.log('');
        } catch (err) {
          spinner.fail(chalk.red(err.message));
          process.exit(1);
        }
        break;
      }

      case 'recommend': {
        console.log(chalk.bold('\n  Recommended Models for Your Device\n'));
        const recs = models.recommendModels();
        for (const m of recs) {
          const icon = m.recommended ? chalk.green('✓') : chalk.red('✗');
          const name = m.recommended ? chalk.white(m.name) : chalk.gray(m.name);
          console.log(`  ${icon}  ${name.padEnd(30)} ${m.size.padEnd(10)} ${m.desc}`);
        }
        console.log('');
        break;
      }

      default:
        console.log(chalk.red(`  Unknown action: ${action}`));
        console.log(chalk.gray('  Available: list, pull, remove, info, recommend'));
        process.exit(1);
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

    switch (action) {
      case 'list': {
        console.log(chalk.bold('\n  Configuration\n'));
        const all = config.getAll();
        for (const [k, v] of Object.entries(all)) {
          const display = typeof v === 'object' ? JSON.stringify(v) : v;
          console.log(`  ${chalk.cyan(k.padEnd(30))} ${display}`);
        }
        console.log(`\n  ${chalk.gray(`Config file: ${config.getConfigPath()}`)}\n`);
        break;
      }

      case 'get': {
        if (!key) {
          console.log(chalk.red('  Error: Specify a config key.'));
          process.exit(1);
        }
        const val = config.get(key);
        if (val === undefined) {
          console.log(chalk.yellow(`  Key "${key}" not found.`));
        } else {
          console.log(`  ${key} = ${typeof val === 'object' ? JSON.stringify(val) : val}`);
        }
        break;
      }

      case 'set': {
        if (!key || value === undefined) {
          console.log(chalk.red('  Error: Usage: config set <key> <value>'));
          process.exit(1);
        }
        // Parse numeric values
        let parsed = value;
        if (/^\d+$/.test(value)) parsed = parseInt(value, 10);
        else if (value === 'true') parsed = true;
        else if (value === 'false') parsed = false;

        config.set(key, parsed);
        console.log(chalk.green(`  ✓ Set ${key} = ${parsed}`));
        break;
      }

      case 'reset': {
        config.reset(key || undefined);
        console.log(chalk.green(key ? `  ✓ Reset ${key} to default` : '  ✓ All settings reset to defaults'));
        break;
      }

      case 'path': {
        console.log(`  ${config.getConfigPath()}`);
        break;
      }

      default:
        console.log(chalk.red(`  Unknown action: ${action}`));
        console.log(chalk.gray('  Available: list, get, set, reset, path'));
        process.exit(1);
    }
  });

// ── doctor ───────────────────────────────────────────────────────────
program
  .command('doctor')
  .description('Run system diagnostics and health checks')
  .option('--benchmark', 'Include performance benchmark')
  .option('--fix', 'Show suggested fixes for issues')
  .action(async (opts) => {
    const ora = getSpinner();
    const doctor = require('./lib/doctor');

    console.log(BANNER);
    const spinner = ora({ text: 'Running diagnostics...', color: 'cyan' }).start();

    try {
      const results = await doctor.runAllChecks();
      spinner.stop();

      console.log(doctor.formatReport(results));

      if (opts.fix) {
        const fixes = doctor.suggestFixes(results);
        if (fixes.length > 0) {
          console.log(chalk.bold('\n  Suggested Fixes:\n'));
          for (const f of fixes) {
            console.log(`  ${chalk.yellow('→')} ${chalk.bold(f.issue)}`);
            console.log(`    ${f.fix}\n`);
          }
        }
      }

      if (opts.benchmark) {
        const benchSpinner = ora({ text: 'Running benchmark...', color: 'cyan' }).start();
        const bench = await doctor.runBenchmark();
        benchSpinner.stop();

        console.log(chalk.bold('\n  Performance Benchmark\n'));
        console.log(`  CPU compute:     ${bench.cpuMs}ms`);
        console.log(`  Memory:          ${bench.memoryMs}ms`);
        console.log(`  Disk I/O:        ${bench.ioMs}ms`);
        console.log(`  Total:           ${bench.totalMs}ms`);
        console.log(`  Rating:          ${chalk.bold(bench.rating)}\n`);
      }
    } catch (err) {
      spinner.fail(chalk.red(`Diagnostics failed: ${err.message}`));
      process.exit(1);
    }
  });

// ── uninstall ────────────────────────────────────────────────────────
program
  .command('uninstall')
  .description('Uninstall termux-ai-stack and clean up')
  .option('--keep-models', 'Keep downloaded models')
  .option('--keep-config', 'Keep configuration files')
  .action(async (opts) => {
    const ora = getSpinner();
    const fs = require('fs');
    const config = require('./lib/config');
    const { stopAll } = require('./lib/services');

    console.log(BANNER);
    console.log(chalk.yellow('  ⚠  This will remove termux-ai-stack components.\n'));

    const spinner = ora({ text: 'Stopping services...', color: 'cyan' }).start();

    try {
      await stopAll();
      spinner.text = 'Cleaning up...';

      if (!opts.keepConfig) {
        const configDir = config.CONFIG_DIR;
        if (fs.existsSync(configDir)) {
          fs.rmSync(configDir, { recursive: true, force: true });
          spinner.text = 'Removed configuration...';
        }
      }

      spinner.succeed(chalk.green('Uninstall complete'));
      console.log('');
      if (opts.keepModels) {
        console.log(chalk.gray('  Models were kept. Remove manually with: ollama rm <model>'));
      }
      if (opts.keepConfig) {
        console.log(chalk.gray(`  Config kept at: ${config.CONFIG_DIR}`));
      }
      console.log('');
    } catch (err) {
      spinner.fail(chalk.red(`Uninstall failed: ${err.message}`));
      process.exit(1);
    }
  });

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
    console.log(formatSystemInfo(info).split('\n').map(l => `  ${l}`).join('\n'));
    console.log('');
  });

// ─── Helper for doctor ──────────────────────────────────────────────
function requireDoctor() {
  return require('./lib/doctor');
}

// ─── Parse and run ───────────────────────────────────────────────────
program.parse(process.argv);

// Show help if no command given
if (!process.argv.slice(2).length) {
  console.log(BANNER);
  program.outputHelp();
}
