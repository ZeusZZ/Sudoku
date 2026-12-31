import assert from 'node:assert/strict';
import test from 'node:test';
import { ASC } from './asc.mjs';
import { local, options, sync } from './upload.mjs';

const batch = local(options([]));
const app = '/v1/apps/6753180890';
const versions = app + '/appStoreVersions?filter[platform]=IOS';
const path = '/v1/appStoreVersions/draft/appStoreVersionLocalizations';
const quiet = () => {};

class Mock extends ASC {
  bundle = 'com.zz.sudoku';
  drafts = [{ id: 'draft', attributes: {
    platform: 'IOS', versionString: batch.cfg.version, appVersionState: 'PREPARE_FOR_SUBMISSION'
  } }];
  rows = ['en-US', 'zh-Hans', 'fr-FR'].map(locale => ({
    id: locale, attributes: { locale, whatsNew: 'Old', description: 'Untouched' }
  }));
  writes = [];
  async request(url, body) {
    if (body) {
      const { id, attributes: { whatsNew } } = body.data;
      const type = 'appStoreVersionLocalizations';
      assert.equal(url, '/v1/' + type + '/' + id);
      assert.deepEqual(body, { data: { type, id, attributes: { whatsNew } } });
      this.writes.push(id);
      if (!this.ignore) this.rows.find(r => r.id === id).attributes.whatsNew = whatsNew;
      return {};
    }
    if (url === app) return { data: { attributes: { bundleId: this.bundle } } };
    if (url === versions) return { data: this.drafts };
    if (url === path) return { data: this.rows.slice(0, 1), links: { next: path + '?page=2' } };
    if (url === path + '?page=2') return { data: this.rows.slice(1) };
    assert.fail('Unexpected request ' + url);
  }
}

test('local validation and CLI restrictions', () => {
  assert.deepEqual(batch.entries.map(e => e.locale), ['en-US', 'zh-Hans']);
  assert.throws(() => options(['--check-remote', '--apply']));
  assert.throws(() => options(['--parts', 'version']));
  assert.throws(() => local(options(['--version', '9.9.9'])));
  for (const selected of ['en-US,en-US', 'zh-CN', '', '../en-US']) {
    assert.throws(() => local(options(['--locales', selected])));
  }
  for (const whatsNew of ['', ' ', 'x'.repeat(4001), null]) {
    assert.throws(() => local({}, batch.cfg, () => ({ locale: 'en-US', version: { whatsNew } })), /whatsNew/);
  }
});

test('read-only inspection follows pagination and never writes', async () => {
  const api = new Mock();
  await sync(api, batch, false, quiet);
  assert.deepEqual(api.writes, []);
  await assert.rejects(new ASC().list('https://example.org/next'), /Unexpected/);
});

test('only PATCH whatsNew, read back and skip unchanged locales on rerun', async () => {
  const api = new Mock();
  await sync(api, batch, true, quiet);
  await sync(api, batch, true, quiet);
  assert.deepEqual(api.writes, ['en-US', 'zh-Hans']);
  assert.deepEqual(api.rows.map(r => r.attributes.whatsNew), [...batch.entries.map(e => e.whatsNew), 'Old']);
});

test('single-locale update with legacy state field leaves English unchanged', async () => {
  const api = new Mock();
  const attrs = api.drafts[0].attributes;
  delete attrs.appVersionState;
  attrs.appStoreState = 'DEVELOPER_REJECTED';
  await sync(api, local(options(['--parts', 'whatsNew', '--locales', 'zh-Hans'])), true, quiet);
  assert.deepEqual(api.writes, ['zh-Hans']);
});

test('invalid remote identity, draft or localization fails before any write', async () => {
  for (const change of [
    api => { api.bundle = 'wrong'; },
    api => { api.drafts[0].attributes.versionString = '0.1'; },
    api => { api.drafts[0].attributes.platform = 'MAC_OS'; },
    api => { api.drafts[0].attributes.appVersionState = 'IN_REVIEW'; },
    api => api.drafts.push(api.drafts[0]),
    api => api.rows.splice(1, 1),
    api => api.rows.push(api.rows[1])
  ]) {
    const api = new Mock();
    change(api);
    await assert.rejects(sync(api, batch, true, quiet), /Bundle ID mismatch|Expected one/);
    assert.deepEqual(api.writes, []);
  }
});

test('stale remote data after PATCH cannot report success', async () => {
  const api = new Mock();
  api.ignore = true;
  await assert.rejects(sync(api, batch, true, quiet), /Read-back mismatch/);
});

test('Sudoku flow: one POST before notes, preview and retries never create duplicates', async () => {
  const api = new Mock();
  const [draft] = api.drafts.splice(0);
  api.drafts.push({ id: 'prev', attributes: {
    platform: 'IOS', versionString: '1.5.2', appVersionState: 'READY_FOR_DISTRIBUTION'
  } });
  const request = api.request.bind(api);
  api.request = async (url, body, method) => {
    if (url !== '/v1/appStoreVersions') return request(url, body);
    assert.equal(method, 'POST');
    assert.deepEqual(body.data, {
      type: 'appStoreVersions',
      attributes: { platform: 'IOS', versionString: batch.cfg.version, releaseType: 'MANUAL' },
      relationships: { app: { data: { type: 'apps', id: batch.cfg.appId } } }
    });
    api.writes.push('create');
    api.drafts.push(draft);
    return { data: draft };
  };
  await sync(api, batch, false, quiet);
  assert.deepEqual(api.writes, []);
  await sync(api, batch, true, quiet);
  await sync(api, batch, true, quiet);
  assert.deepEqual(api.writes, ['create', 'en-US', 'zh-Hans']);
});
