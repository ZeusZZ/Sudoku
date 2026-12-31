// Each AppStore directory is distributed independently. Keep this module identical.
import assert from 'node:assert/strict';
import { setTimeout as pause } from 'node:timers/promises';

export const stateOf = ({ attributes: a }) => a.state ?? a.appVersionState ?? a.appStoreState;
export const editable = row => ['PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED',
  'METADATA_REJECTED', 'INVALID_BINARY', 'READY_FOR_REVIEW'].includes(stateOf(row));
const distributed = row => ['READY_FOR_DISTRIBUTION', 'READY_FOR_SALE'].includes(stateOf(row));
const historical = row => distributed(row) ||
  ['REMOVED_FROM_SALE', 'DEVELOPER_REMOVED_FROM_SALE', 'REPLACED_WITH_NEW_VERSION'].includes(stateOf(row));

function numericVersion(value) {
  assert(typeof value === 'string' && /^\d+(\.\d+){0,2}$/.test(value), 'Invalid iOS version ' + value);
  const parts = value.split('.').map(Number);
  assert(parts.every(Number.isSafeInteger), 'Invalid iOS version ' + value);
  return [parts[0], parts[1] ?? 0, parts[2] ?? 0];
}

function compare(left, right) {
  const a = numericVersion(left), b = numericVersion(right);
  return a[0] - b[0] || a[1] - b[1] || a[2] - b[2];
}

// Call only after verifying the remote Bundle ID. null means a read-only creation plan.
export async function resolveVersion(api, cfg, options, log = console.log) {
  const { version, appId, firstRelease } = cfg;
  const { apply, parts } = options;
  assert.equal(cfg.platform, 'IOS');
  numericVersion(version);
  if (parts.includes('whatsNew')) assert(!firstRelease, 'No whatsNew on first release');
  const path = '/v1/apps/' + appId + '/appStoreVersions?filter[platform]=IOS';
  const list = async () => (await api.list(path)).filter(v => (v.attributes.platform ?? 'IOS') === 'IOS');
  const all = await list();
  const matches = rows => rows.filter(v => v.attributes.versionString === version);
  const available = all.map(v => v.attributes.versionString + ' (' + stateOf(v) + ')').join(', ') || 'none';
  const existing = matches(all);
  const problem = 'Expected one editable iOS ' + version + ', found ' + existing.filter(editable).length +
    '. Remote versions: ' + available;
  if (firstRelease) assert(!all.some(historical), 'Existing release detected, check firstRelease');
  if (existing.length) {
    const [draft] = existing;
    assert(existing.length === 1 && draft.id && editable(draft), problem);
    log('Matched iOS', version, stateOf(draft), draft.id);
    return { draft, created: false };
  }

  // Unrelated uploads must never open an iOS release.
  assert(parts.includes('version') || parts.includes('whatsNew'), problem);
  assert(all.every(historical), problem + '. Resolve the other pending or unknown version first.');
  assert(firstRelease || all.some(distributed), problem + '. No distributed predecessor.');
  assert(all.every(v => compare(version, v.attributes.versionString) > 0),
    'New iOS version must be greater than previous versions: ' + available);
  const releaseType = cfg.releaseType ?? 'MANUAL';
  assert(['MANUAL', 'AFTER_APPROVAL'].includes(releaseType), 'Check releaseType before creating the draft');
  if (!apply) {
    log('Plan: create iOS', version, releaseType, 'then sync', parts.join(','));
    log('Localization and asset checks deferred until the draft exists.');
    return null;
  }

  log('POST /v1/appStoreVersions', appId, 'IOS', version, releaseType);
  let draft;
  try {
    draft = await api.create('appStoreVersions', { platform: 'IOS', versionString: version, releaseType },
      { app: { data: { type: 'apps', id: appId } } });
  } catch (error) {
    // Another uploader may have created this exact draft since our GET. Never repeat the POST.
    if (error.status !== 409) throw error;
    const concurrent = matches(await list());
    if (concurrent.length !== 1 || !editable(concurrent[0])) throw error;
    [draft] = concurrent;
  }
  assert(draft?.id && draft.attributes?.platform === 'IOS' &&
    draft.attributes.versionString === version && editable(draft),
    'Unexpected create result. Recheck the iOS draft before uploading.');
  log('Resolved iOS draft', version, stateOf(draft), draft.id);
  return { draft, created: true };
}

export async function syncNotes(api, { draft, created }, entries, apply, log = console.log) {
  const path = '/v1/appStoreVersions/' + encodeURIComponent(draft.id) + '/appStoreVersionLocalizations';
  let rows = await api.list(path);
  // Apple may still be copying localizations from the last release.
  if (created) {
    for (const delay of [500, 1500, 3000]) {
      if (entries.every(e => rows.some(row => row.attributes.locale === e.locale))) break;
      await pause(delay);
      rows = await api.list(path);
    }
  }
  const changes = [];
  for (const { locale, version: { whatsNew } } of entries) {
    const found = rows.filter(row => row.attributes.locale === locale);
    assert(found.length === 1 && found[0].id, 'Expected one version locale ' + locale +
      '. Remote locales: ' + (rows.map(row => row.attributes.locale).join(', ') || 'none'));
    const [row] = found;
    const changed = row.attributes.whatsNew !== whatsNew;
    log(locale, changed ? 'PATCH whatsNew' : 'Already in sync');
    if (changed) changes.push({ id: row.id, locale, whatsNew });
  }
  if (!apply || !changes.length) return;
  for (const { id, locale, whatsNew } of changes) {
    await api.patch('appStoreVersionLocalizations', id, { whatsNew });
    log(locale, 'updated');
  }
  const fresh = await api.list(path);
  for (const item of changes) {
    assert(fresh.some(r => r.id === item.id && r.attributes.whatsNew === item.whatsNew),
      'Read-back mismatch for ' + item.locale + '. Retry --check-remote.');
  }
}
