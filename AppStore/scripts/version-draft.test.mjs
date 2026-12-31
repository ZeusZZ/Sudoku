import assert from 'node:assert/strict';
import test from 'node:test';
import { resolveVersion, syncNotes } from './version-draft.mjs';

const cfg = { appId: '123', platform: 'IOS', version: '1.5.3', firstRelease: false };
const write = { apply: true, parts: ['whatsNew'] };
const quiet = () => {};
const row = (versionString, appVersionState) => ({
  id: 'v' + versionString, attributes: { platform: 'IOS', versionString, appVersionState }
});
const prev = row('1.5.2', 'READY_FOR_DISTRIBUTION');
const current = row(cfg.version, 'PREPARE_FOR_SUBMISSION');
function mock(versions = [prev]) {
  const calls = [];
  return {
    calls,
    async list(path) {
      assert.equal(path, '/v1/apps/123/appStoreVersions?filter[platform]=IOS');
      return versions;
    },
    async create(...args) {
      calls.push(args);
      versions.push(current);
      return current;
    }
  };
}

test('1.5.2 live, 1.5.3 absent: preview, create once, reuse on rerun', async () => {
  const api = mock();
  const lines = [];
  assert.equal(await resolveVersion(api, cfg, { ...write, apply: false }, (...args) => lines.push(args.join(' '))), null);
  assert.match(lines.join('\n'), /Plan: create iOS 1.5.3/);
  assert.equal(api.calls.length, 0);
  assert.equal((await resolveVersion(api, cfg, write, quiet)).created, true);
  assert.equal((await resolveVersion(api, cfg, write, quiet)).created, false);
  assert.deepEqual(api.calls, [['appStoreVersions',
    { platform: 'IOS', versionString: '1.5.3', releaseType: 'MANUAL' },
    { app: { data: { type: 'apps', id: '123' } } }
  ]]);
});

test('never create for blocked, duplicate, unknown, equivalent or lower version', async () => {
  for (const history of [
    [], [current, current], [prev, row('1.5.3', 'IN_REVIEW')], [row('1.5.3', 'READY_FOR_SALE')],
    [prev, row('1.6', 'PREPARE_FOR_SUBMISSION')], [prev, row('1.5.1', 'UNKNOWN')],
    [prev, row('1.5.1', 'WAITING_FOR_REVIEW')], [row('1.5.10', 'READY_FOR_DISTRIBUTION')]
  ]) {
    const api = mock(history);
    await assert.rejects(resolveVersion(api, cfg, write, quiet));
    assert.equal(api.calls.length, 0);
  }
  const api = mock([row('1.5', 'READY_FOR_SALE')]);
  await assert.rejects(resolveVersion(api, { ...cfg, version: '1.5.0' }, write, quiet), /greater/);
  assert.equal(api.calls.length, 0);
});

test('first release requires version metadata, never creates for unrelated parts', async () => {
  const first = { ...cfg, firstRelease: true };
  const api = mock([]);
  await assert.rejects(resolveVersion(api, first, write, quiet), /first release/);
  for (const part of ['subscriptions', 'review', 'images', 'info', 'header']) {
    await assert.rejects(resolveVersion(api, first, { apply: true, parts: [part] }, quiet));
  }
  assert.equal(api.calls.length, 0);
  const full = { apply: true, parts: ['info', 'version', 'images'] };
  assert.equal((await resolveVersion(api, first, full, quiet)).created, true);
  await assert.rejects(resolveVersion(mock(), first, full, quiet), /firstRelease/);
});

test('recover a concurrent 409 only on a fresh exact match, never retry the POST', async () => {
  for (const [status, remote, ok] of [[409, current, true], [409, prev, false], [403, current, false]]) {
    const versions = [prev];
    const api = mock(versions);
    let attempts = 0;
    api.create = async () => {
      attempts++;
      versions.push(remote);
      throw Object.assign(new Error('create failed'), { status });
    };
    const result = resolveVersion(api, cfg, write, quiet);
    if (ok) assert.equal((await result).draft.id, current.id);
    else await assert.rejects(result, /create failed/);
    assert.equal(attempts, 1);
  }
  const api = mock();
  api.create = async () => row('1.6', 'PREPARE_FOR_SUBMISSION');
  await assert.rejects(resolveVersion(api, cfg, write, quiet), /Unexpected create result/);
});

test('wait for inherited locales and patch only changed notes', async () => {
  const entries = ['en-US', 'zh-Hans'].map(locale => ({ locale, version: { whatsNew: 'updated' } }));
  const rows = entries.map(({ locale }, i) => ({ id: locale, attributes: { locale, whatsNew: i ? 'old' : 'updated' } }));
  let reads = 0;
  const api = {
    async list(path) {
      assert.equal(path, '/v1/appStoreVersions/v1.5.3/appStoreVersionLocalizations');
      return ++reads === 1 ? rows.slice(0, 1) : rows;
    },
    async patch(type, id, attributes) {
      assert.equal(reads, 2);
      assert.deepEqual([type, id, attributes], ['appStoreVersionLocalizations', 'zh-Hans', { whatsNew: 'updated' }]);
      Object.assign(rows[1].attributes, attributes);
    }
  };
  await syncNotes(api, { draft: current, created: true }, entries, true, quiet);
  assert.equal(reads, 3);
});
