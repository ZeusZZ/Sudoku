import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { ASC } from './asc.mjs';

const root = new URL('../', import.meta.url);
const json = file => JSON.parse(readFileSync(new URL(file, root), 'utf8'));
const editable = new Set(['PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED',
  'METADATA_REJECTED', 'INVALID_BINARY', 'READY_FOR_REVIEW']);
const state = ({ attributes: a }) => a.state ?? a.appVersionState ?? a.appStoreState;

export function options(args) {
  const { values: o } = parseArgs({ args, options: {
    'check-remote': { type: 'boolean' }, apply: { type: 'boolean' }, help: { type: 'boolean' },
    parts: { type: 'string', default: 'whatsNew' }, locales: { type: 'string' }, version: { type: 'string' }
  } });
  assert(!(o.apply && o['check-remote']), 'Choose either --check-remote or --apply');
  assert.equal(o.parts, 'whatsNew', 'Only --parts whatsNew is supported');
  return o;
}

export function local(o, cfg = json('release.json'), read = json) {
  assert.equal(cfg.bundleId, 'com.zz.sudoku', 'Unexpected Sudoku Bundle ID');
  assert.equal(cfg.platform, 'IOS');
  assert(typeof cfg.appId === 'string' && /^[1-9]\d+$/.test(cfg.appId), 'Invalid Apple ID');
  assert(typeof cfg.version === 'string' && /^\d+(\.\d+){1,2}$/.test(cfg.version), 'Invalid version');
  if (o.version !== undefined) assert.equal(o.version, cfg.version, 'Check --version and release.json');
  const base = new URL('../Base.xcconfig', root);
  if (existsSync(base)) {
    const version = readFileSync(base, 'utf8').match(/^MARKETING_VERSION\s*=\s*(\S+)/m)?.[1];
    assert.equal(cfg.version, version, 'Check release.json and Base.xcconfig MARKETING_VERSION');
  }
  const locales = o.locales === undefined ? cfg.locales : o.locales.split(',').map(x => x.trim());
  assert(Array.isArray(cfg.locales) && locales.length && new Set(locales).size === locales.length &&
    locales.every(l => /^[a-z]{2,3}(-[A-Za-z0-9]+)*$/.test(l) && cfg.locales.includes(l)), 'Invalid locales');
  const entries = locales.map(locale => {
    const entry = read('metadata/' + locale + '.json');
    assert.equal(entry.locale, locale, 'Locale mismatch in ' + locale);
    const text = entry.version?.whatsNew;
    assert(typeof text === 'string' && text.trim() && text === text.trim() && [...text].length <= 4000,
      locale + ' whatsNew must be 1–4000 characters without outer whitespace');
    return { locale, whatsNew: text };
  });
  return { cfg, entries };
}

export async function sync(api, { cfg, entries }, apply = false, log = console.log) {
  const app = '/v1/apps/' + cfg.appId;
  const { data } = await api.request(app);
  assert.equal(data.attributes.bundleId, cfg.bundleId, 'Remote Bundle ID mismatch');
  const versions = await api.list(app + '/appStoreVersions?filter[platform]=IOS');
  const matches = versions.filter(v => v.attributes.platform === cfg.platform &&
    v.attributes.versionString === cfg.version && editable.has(state(v)));
  const available = versions.map(v => v.attributes.versionString + ' (' + state(v) + ')');
  assert(matches.length === 1 && matches[0].id,
    'Expected one editable iOS ' + cfg.version + '. Remote versions: ' + (available.join(', ') || 'none'));
  const [draft] = matches;
  log('Matched iOS', cfg.version, state(draft), draft.id);
  const path = '/v1/appStoreVersions/' + encodeURIComponent(draft.id) + '/appStoreVersionLocalizations';
  const rows = await api.list(path);
  // Resolve every requested locale before the first PATCH. Never create a partial localization.
  const plan = entries.map(({ locale, whatsNew }) => {
    const found = rows.filter(r => r.attributes.locale === locale);
    assert(found.length === 1 && found[0].id, 'Expected one ' + locale + ' localization. Remote locales: ' +
      (rows.map(r => r.attributes.locale).join(', ') || 'none'));
    const [row] = found;
    const changed = row.attributes.whatsNew !== whatsNew;
    log(locale, changed ? 'PATCH whatsNew' : 'Already in sync');
    return { locale, id: row.id, whatsNew, changed };
  });
  if (!apply) return;
  for (const item of plan) {
    if (!item.changed) continue;
    await api.updateNotes(item.id, item.whatsNew);
    log(item.locale, 'updated');
  }
  if (plan.some(item => item.changed)) {
    const fresh = await api.list(path);
    for (const item of plan) {
      assert(fresh.some(r => r.id === item.id && r.attributes.whatsNew === item.whatsNew),
        'Read-back mismatch for ' + item.locale + '. Retry --check-remote.');
    }
  }
}

async function main() {
  const o = options(process.argv.slice(2));
  if (o.help) return console.log('./upload.sh [--check-remote | --apply] [--parts whatsNew] [--version VERSION] [--locales en-US,zh-Hans]');
  const batch = local(o);
  console.log('SudokuSSS', batch.cfg.bundleId, batch.cfg.version, 'whatsNew');
  for (const entry of batch.entries) console.log(entry.locale, entry.whatsNew);
  if (o.apply || o['check-remote']) await sync(new ASC(), batch, o.apply);
  const message = o.apply ? 'Verified. Release notes are in sync.' :
    o['check-remote'] ? 'Remote check complete. No writes.' : 'Local check passed. No network requests.';
  console.log(process.stdout.isTTY && !process.env.NO_COLOR ? '\x1b[32m' + message + '\x1b[0m' : message);
}

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  main().catch(error => {
    const message = 'STOP: ' + error.message;
    console.error(process.stderr.isTTY && !process.env.NO_COLOR ? '\x1b[31m' + message + '\x1b[0m' : message);
    process.exitCode = 1;
  });
}
