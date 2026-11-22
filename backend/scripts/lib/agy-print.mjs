#!/usr/bin/env node
/**
 * Read-only headless runner for Antigravity CLI via `agy acp --stdio`.
 * Sends prompt + input payload over JSON-RPC stdin (avoids Linux 128KB MAX_ARG_STRLEN),
 * auto-denies any permission requests, and writes the final assistant text to --output.
 */
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (!a.startsWith('--')) continue;
    const eq = a.indexOf('=');
    if (eq > 0) {
      out[a.slice(2, eq)] = a.slice(eq + 1);
    } else if (i + 1 < argv.length && !argv[i + 1].startsWith('--')) {
      out[a.slice(2)] = argv[++i];
    } else {
      out[a.slice(2)] = 'true';
    }
  }
  return out;
}

const args = parseArgs(process.argv.slice(2));
const promptFile = args['prompt-file'];
const inputFile = args['input-file'];
const outputFile = args.output;
const modelId = args.model || process.env.KW_AGY_MODEL || 'gemini-3.8-flash-medium';
const timeoutSec = Number(args.timeout || 240);
const agyBin = args.bin || process.env.KW_AGY_BIN || path.join(os.homedir(), '.local', 'bin', 'agy');

if (!promptFile || !outputFile) {
  console.error('Usage: agy-print.mjs --prompt-file <path> [--input-file <path>] --output <path> [--model <id>] [--timeout <sec>]');
  process.exit(2);
}

const promptText = fs.readFileSync(promptFile, 'utf8');
const inputText = inputFile ? fs.readFileSync(inputFile, 'utf8') : '';
const combinedPrompt = inputText
  ? `${promptText}\n\n---\n\n以下是只读输入数据包（不要调用任何工具，直接按上方要求输出最终文本）：\n\n${inputText}`
  : promptText;

const child = spawn(agyBin, ['acp', '--stdio'], {
  cwd: process.cwd(),
  env: { ...process.env },
  stdio: ['pipe', 'pipe', 'pipe'],
});

let buf = '';
let nextId = 1;
const pending = new Map();
let sessionId = '';
let outputChunks = '';

const sendReq = (method, params) => new Promise((resolve, reject) => {
  const id = nextId++;
  pending.set(id, { resolve, reject });
  child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
});

const sendRes = (id, result) => {
  child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, result })}\n`);
};

child.stderr.on('data', (chunk) => {
  process.stderr.write(chunk);
});

child.stdout.on('data', (chunk) => {
  buf += chunk.toString('utf8');
  const lines = buf.split('\n');
  buf = lines.pop() || '';
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    let msg;
    try {
      msg = JSON.parse(trimmed);
    } catch {
      continue;
    }
    if (msg.id != null && !msg.method && pending.has(msg.id)) {
      const entry = pending.get(msg.id);
      pending.delete(msg.id);
      if (msg.error) {
        entry.reject(new Error(msg.error.message || JSON.stringify(msg.error)));
      } else {
        entry.resolve(msg.result);
      }
      continue;
    }
    // Strict read-only: auto-deny any permission request
    if (msg.method === 'session/request_permission') {
      const opts = msg.params?.options || [];
      const denyOpt = opts.find((o) => o.kind === 'reject_once') || opts.find((o) => o.kind === 'reject_always');
      sendRes(
        msg.id,
        denyOpt
          ? { outcome: { outcome: 'selected', optionId: denyOpt.optionId } }
          : { outcome: { outcome: 'cancelled' } },
      );
      continue;
    }
    if (msg.method === 'session/update') {
      const u = msg.params?.update;
      if (u?.sessionUpdate === 'agent_message_chunk' && u.content?.type === 'text' && u.content.text) {
        outputChunks += u.content.text;
      }
    }
  }
});

const timer = setTimeout(() => {
  console.error(`[agy-print] timed out after ${timeoutSec}s`);
  child.kill('SIGTERM');
  process.exit(124);
}, timeoutSec * 1000);

try {
  await sendReq('initialize', {
    protocolVersion: 1,
    clientCapabilities: {},
    clientInfo: { name: 'kw_agy_print', version: '0.1.0' },
  });
  const created = await sendReq('session/new', {
    cwd: process.cwd(),
    mcpServers: [],
  });
  sessionId = created?.sessionId || '';
  if (!sessionId) throw new Error('session/new did not return sessionId');

  if (modelId) {
    await sendReq('session/set_model', { sessionId, modelId });
  }
  await sendReq('session/prompt', {
    sessionId,
    prompt: [{ type: 'text', text: combinedPrompt }],
  });

  if (!outputChunks.trim()) {
    throw new Error('agy produced empty output');
  }
  fs.writeFileSync(outputFile, `${outputChunks.trim()}\n`, 'utf8');
  clearTimeout(timer);
  child.kill('SIGTERM');
  process.exit(0);
} catch (err) {
  clearTimeout(timer);
  console.error(`[agy-print] error: ${err.message}`);
  child.kill('SIGTERM');
  process.exit(1);
}
