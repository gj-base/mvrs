const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const { webcrypto } = require('node:crypto');
const source = fs.readFileSync(require('node:path').join(__dirname, '..', 'visitor-tracking.js'), 'utf8');
const flush = () => new Promise(resolve => setImmediate(resolve));

function browser(options = {}) {
  const storage = options.storage || new Map();
  const events = {};
  const calls = [];
  let now = '2026-09-29T14:59:59Z';
  let ok = options.ok !== false;
  const document = {
    visibilityState: options.hidden ? 'hidden' : 'visible',
    addEventListener: (name, fn) => { events[name] = fn; }
  };
  class Clock extends Date { static now() { return new Date(now).getTime(); } }
  const window = {
    crypto: webcrypto,
    localStorage: {
      getItem(key) { if (options.blockedStorage) throw Error('blocked'); return storage.get(key) || null; },
      setItem(key, value) { storage.set(key, value); }
    },
    addEventListener: (name, fn) => { events[name] = fn; },
    async fetch(url, init) {
      calls.push({ url, ...init });
      if (options.networkError) throw Error('offline');
      return { ok, json: async () => new Date(Clock.now() + 9 * 3600000).toISOString().slice(0, 10) };
    }
  };
  vm.runInNewContext(source, { window, document, Date: Clock, SUPABASE_URL: 'https://example.supabase.co', SUPABASE_ANON_KEY: 'public-key' });
  return { storage, calls, events, document, setNow(value) { now = value; }, setOk(value) { ok = value; } };
}

(async () => {
  const first = browser();
  await flush();
  assert.equal(first.calls.length, 1);
  const body = JSON.parse(first.calls[0].body);
  assert.deepEqual(Object.keys(body), ['p_visitor_id']);
  assert.match(body.p_visitor_id, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
  assert.equal(first.calls[0].credentials, 'omit');
  assert.equal(first.calls[0].referrerPolicy, 'no-referrer');
  const refresh = browser({ storage: first.storage });
  await flush();
  assert.equal(refresh.calls.length, 0, 'same-day refresh/navigation is cached');
  first.setNow('2026-09-29T15:00:01Z');
  await first.events.visibilitychange();
  assert.equal(first.calls.length, 2, 'Korea midnight begins another day');
  assert.equal(JSON.parse(first.calls[1].body).p_visitor_id, body.p_visitor_id);

  const failed = browser({ ok: false });
  await flush();
  assert.equal([...failed.storage.entries()].some(([key, value]) => key.endsWith(':date') && value), false);
  failed.setOk(true);
  await failed.events.online();
  assert.equal(failed.calls.length, 2, 'failed requests may be retried');
  const offline = browser({ networkError: true });
  await flush();
  assert.equal([...offline.storage.entries()].some(([key, value]) => key.endsWith(':date') && value), false);
  const blocked = browser({ blockedStorage: true });
  assert.equal(blocked.calls.length, 0, 'blocked storage must not inflate counts');
  const hidden = browser({ hidden: true });
  assert.equal(hidden.calls.length, 0);
  hidden.document.visibilityState = 'visible';
  await hidden.events.visibilitychange();
  assert.equal(hidden.calls.length, 1);
  const independent = browser();
  await flush();
  assert.notEqual(JSON.parse(independent.calls[0].body).p_visitor_id, body.p_visitor_id);

  for (const name of ['index', 'login', 'signup', 'booking', 'my-reservations']) {
    const html = fs.readFileSync(require('node:path').join(__dirname, '..', name + '.html'), 'utf8');
    assert.equal((html.match(/src="visitor-tracking.js"/g) || []).length, 1);
    assert.ok(html.indexOf('src="config.js"') < html.indexOf('src="visitor-tracking.js"'));
  }
  console.log('PASS: anonymous payload, daily deduplication, Korea midnight, retries, storage failure, visibility, independent browsers and page integration');
})().catch(error => { console.error(error); process.exitCode = 1; });
