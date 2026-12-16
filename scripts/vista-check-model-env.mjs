// Compare a Vista deployment's provider environment with vista.openmaic.yml.
//
// Read-only. Prints variable names, non-secret values (model lists, model
// references, endpoints with any credentials removed) and, for keys, only
// whether they are set and which ones are equal to each other. Never prints a
// key's value.
//
// Runs on the image's own Node, so the server needs nothing installed:
//
//   # what the running container sees
//   docker exec -i vista-app node --input-type=module - env < scripts/vista-check-model-env.mjs
//   # what the next deploy will see (.env.local on the host)
//   docker run --rm -i -v "$PWD/.env.local:/envfile:ro" --entrypoint node \
//     "$(docker inspect -f '{{.Config.Image}}' vista-app)" --input-type=module - file /envfile \
//     < scripts/vista-check-model-env.mjs
//
// Keep EXPECTED in step with vista.openmaic.yml.
import crypto from 'node:crypto';
import fs from 'node:fs';

const EXPECTED = {
  // Every ${VAR} vista.openmaic.yml names: must be set and non-empty.
  referenced: {
    keys: [
      'OPENAI_API_KEY',
      'OPENROUTER_API_KEY',
      'TTS_OPENROUTER_API_KEY',
      'IMAGE_OPENROUTER_API_KEY',
      'VIDEO_OPENROUTER_API_KEY',
      'WEB_SEARCH_CLAUDE_API_KEY',
    ],
    urls: [
      'OPENAI_BASE_URL',
      'OPENROUTER_BASE_URL',
      'TTS_OPENROUTER_BASE_URL',
      'IMAGE_OPENROUTER_BASE_URL',
      'VIDEO_OPENROUTER_BASE_URL',
      'WEB_SEARCH_CLAUDE_BASE_URL',
    ],
  },
  // What the legacy variables must hold for the file to match them.
  legacy: {
    DEFAULT_MODEL: 'openai:mittr-1-0-max',
    DEFAULT_IMAGE_PROVIDER: 'openrouter-image',
    OPENAI_MODELS: 'mittr-1-0-max,mittr-luna,mittr-1-0',
    OPENROUTER_MODELS: 'anthropic/claude-sonnet-5.5,openai/gpt-5.6-luna,google/gemini-2.5-pro',
    TTS_OPENROUTER_MODELS:
      'google/gemini-3.8-flash-lite-tts,openai/gpt-audio-mini,openai/gpt-audio,hexgrad/kokoro-82m',
    IMAGE_OPENROUTER_MODELS:
      'google/gemini-3.1-flash-lite-image,openai/gpt-5-image-mini,bytedance-seed/seedream-4.5,black-forest-labs/flux.2-klein-4b',
    VIDEO_OPENROUTER_MODELS: 'google/veo-3.1,bytedance/seedance-2.0,alibaba/wan-2.7',
    WEB_SEARCH_CLAUDE_MODELS: 'claude-opus-5',
    IMAGE_OPENAI_MODELS: '',
    MODEL_FALLBACK: '',
    MODEL_ROUTES: '',
  },
  // In the legacy configuration these turned providers on or fell back to
  // other variables; reported so a difference can be explained.
  informational: ['TTS_OPENROUTER_ENABLED', 'OPENMAIC_CONFIG'],
};

function readEnvFile(path) {
  const env = {};
  for (const line of fs.readFileSync(path, 'utf8').split(/\r?\n/)) {
    const match = line.match(/^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=(.*)$/);
    if (!match) continue;
    let value = match[2].trim();
    if (/^(['"]).*\1$/.test(value)) value = value.slice(1, -1);
    else value = value.replace(/\s+#.*$/, '');
    env[match[1]] = value;
  }
  return env;
}

const [mode, file] = process.argv.slice(2);
if (mode !== 'env' && mode !== 'file') {
  console.error('usage: node --input-type=module - env | file <path>');
  process.exit(2);
}
const env = mode === 'env' ? process.env : readEnvFile(file);

const get = (name) => (env[name] ?? '').trim();
const normList = (value) =>
  value
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean)
    .join(',');
// An endpoint without credentials, query or fragment.
function safeUrl(value) {
  try {
    const url = new URL(value);
    return `${url.protocol}//${url.host}${url.pathname}`;
  } catch {
    return value ? '(not a URL)' : '';
  }
}
const isSecretName = (name) => /(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL)/.test(name);
const fingerprint = (value) => crypto.createHash('sha256').update(value).digest('hex');

const out = [];
const problems = [];
const line = (text = '') => out.push(text);

line(`source: ${mode === 'env' ? 'running container environment' : `file ${file}`}`);
line();

line('== Variables vista.openmaic.yml requires ==');
const groups = new Map();
for (const name of EXPECTED.referenced.keys) {
  const value = get(name);
  if (!value) {
    line(`  MISSING  ${name}`);
    problems.push(`${name} is unset or empty`);
    continue;
  }
  const print = fingerprint(value);
  if (!groups.has(print)) groups.set(print, []);
  groups.get(print).push(name);
  line(`  ok       ${name} (set)`);
}
for (const name of EXPECTED.referenced.urls) {
  const value = get(name);
  if (!value) {
    line(`  MISSING  ${name}`);
    problems.push(`${name} is unset or empty`);
  } else line(`  ok       ${name} = ${safeUrl(value)}`);
}
line();
line('  keys holding the same value:');
for (const names of groups.values()) line(`    ${names.join(' = ')}`);

line();
line('== Legacy values the file must reproduce ==');
for (const [name, expected] of Object.entries(EXPECTED.legacy)) {
  const value = get(name);
  const isList = name.endsWith('_MODELS');
  const actual = isList ? normList(value) : value;
  if (actual === expected) {
    line(`  same     ${name}${expected ? ` = ${expected}` : ' (unset)'}`);
  } else {
    line(`  DIFF     ${name}`);
    line(`             server: ${actual || '(unset)'}`);
    line(`             file:   ${expected || '(unset)'}`);
    problems.push(`${name} differs from vista.openmaic.yml`);
  }
}

line();
line('== Other settings ==');
for (const name of EXPECTED.informational) {
  const value = get(name);
  line(`  ${name} = ${value || '(unset)'}`);
}

// Provider variables the file does not cover: another provider the legacy
// configuration would have loaded, which the file would drop.
const covered = new Set([
  ...EXPECTED.referenced.keys,
  ...EXPECTED.referenced.urls,
  ...Object.keys(EXPECTED.legacy),
  ...EXPECTED.informational,
]);
const extras = Object.keys(env)
  .filter((name) =>
    /_(API_KEY|BASE_URL|MODELS|ENABLED|ACCESS_KEY_ID|SECRET_ACCESS_KEY)$/.test(name),
  )
  .filter((name) => !covered.has(name) && get(name))
  .sort();
line();
line('== Provider-like variables not in vista.openmaic.yml ==');
if (!extras.length) line('  (none)');
for (const name of extras) {
  const value = get(name);
  const shown = isSecretName(name) ? '(set)' : name.endsWith('_BASE_URL') ? safeUrl(value) : value;
  line(`  REVIEW   ${name} = ${shown}`);
  problems.push(`${name} is set but vista.openmaic.yml does not use it`);
}

line();
line(
  problems.length
    ? `RESULT: ${problems.length} item(s) to review`
    : 'RESULT: matches vista.openmaic.yml',
);
for (const problem of problems) line(`  - ${problem}`);
console.log(out.join('\n'));
