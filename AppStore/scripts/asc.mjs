// Pane's team-key flow, with iOS draft creation and release note updates.
import assert from 'node:assert/strict';
import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { setTimeout as pause } from 'node:timers/promises';

const base = 'https://api.appstoreconnect.apple.com';

function token() {
  const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss, ASC_KEY_PATH: file } = process.env;
  assert(kid && file && iss, 'Set ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (team API key).');
  const key = createPrivateKey(readFileSync(file));
  assert.equal(key.asymmetricKeyDetails?.namedCurve, 'prime256v1', 'Expected a P-256 App Store Connect key');
  const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
  const iat = Math.floor(Date.now() / 1000);
  const input = encode({ alg: 'ES256', kid, typ: 'JWT' }) + '.' +
    encode({ iss, iat, exp: iat + 600, aud: 'appstoreconnect-v1' });
  return input + '.' + sign('sha256', Buffer.from(input), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url');
}

export class ASC {
  async request(path, body, method = body ? 'PATCH' : 'GET') {
    const url = new URL(path, base);
    assert.equal(url.origin, base, 'Unexpected App Store Connect host');
    const headers = { Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' };
    for (let attempt = 0; ; attempt++) {
      const res = await fetch(url, {
        method, headers, body: JSON.stringify(body), redirect: 'error', signal: AbortSignal.timeout(90000)
      });
      if (res.ok) return res.status === 204 ? {} : res.json();
      if (!body && attempt < 3 && (res.status === 429 || res.status >= 500)) {
        await res.body?.cancel();
        await pause(1000 * Math.min(120, Number(res.headers.get('retry-after')) || 2 ** attempt));
        continue;
      }
      const error = new Error(method + ' ' + url.pathname + ' HTTP ' + res.status + ' ' + (await res.text()).slice(0, 1500));
      error.status = res.status;
      throw error;
    }
  }

  async list(path) {
    const rows = [];
    while (path) {
      const page = await this.request(path);
      assert(Array.isArray(page.data), 'Expected a list from App Store Connect');
      rows.push(...page.data);
      path = page.links?.next;
    }
    return rows;
  }

  async create(type, attributes, relationships) {
    return (await this.request('/v1/' + type, { data: { type, attributes, relationships } }, 'POST')).data;
  }

  async patch(type, id, attributes) {
    await this.request('/v1/' + type + '/' + encodeURIComponent(id), { data: { type, id, attributes } }, 'PATCH');
  }
}
