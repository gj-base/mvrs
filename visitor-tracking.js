/** Anonymous browser visits. Dates and deduplication are enforced by the DB. */
(function () {
  'use strict';

  if (typeof SUPABASE_URL === 'undefined' || typeof SUPABASE_ANON_KEY === 'undefined' ||
      !window.fetch || !window.crypto || !window.crypto.getRandomValues) return;

  var storagePrefix = 'mvrs:visits:' + SUPABASE_URL + ':';
  var visitorId;
  var pending = false;
  var recordedDate = '';
  var uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

  function createId() {
    var bytes = new Uint8Array(16);
    window.crypto.getRandomValues(bytes);
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    var hex = Array.from(bytes, function (b) { return b.toString(16).padStart(2, '0'); }).join('');
    return hex.slice(0, 8) + '-' + hex.slice(8, 12) + '-' + hex.slice(12, 16) + '-' +
      hex.slice(16, 20) + '-' + hex.slice(20);
  }

  try {
    visitorId = window.localStorage.getItem(storagePrefix + 'id');
    if (!uuidPattern.test(visitorId || '')) {
      visitorId = createId();
      window.localStorage.setItem(storagePrefix + 'id', visitorId);
      window.localStorage.setItem(storagePrefix + 'date', '');
    }
  } catch (_) {
    // Without persistent storage, skip instead of counting each refresh as a new visitor.
    return;
  }

  function todayInSeoul() {
    return new Date(Date.now() + 9 * 60 * 60 * 1000).toISOString().slice(0, 10);
  }

  async function recordVisit() {
    if (document.visibilityState === 'hidden' || pending) return;
    var today = todayInSeoul();
    var cachedDate = recordedDate;
    try { cachedDate = window.localStorage.getItem(storagePrefix + 'date') || cachedDate; } catch (_) {}
    if (cachedDate === today) return;

    pending = true;
    try {
      // Always use the public key: no account, name, contact info or page URL is sent.
      var response = await window.fetch(SUPABASE_URL + '/rest/v1/rpc/record_daily_visit', {
        method: 'POST',
        headers: {
          apikey: SUPABASE_ANON_KEY,
          Authorization: 'Bearer ' + SUPABASE_ANON_KEY,
          'Content-Type': 'application/json'
        },
        body: JSON.stringify({ p_visitor_id: visitorId }),
        keepalive: true,
        credentials: 'omit',
        referrerPolicy: 'no-referrer'
      });
      if (!response.ok) return;
      var serverDate = await response.json();
      if (typeof serverDate !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(serverDate)) return;
      recordedDate = serverDate;
      try { window.localStorage.setItem(storagePrefix + 'date', serverDate); } catch (_) {}
    } catch (_) {
      // Tracking must never interrupt login or booking. Retry on the next visit/focus/online event.
    } finally {
      pending = false;
    }
  }

  document.addEventListener('visibilitychange', recordVisit);
  window.addEventListener('online', recordVisit);
  window.addEventListener('pageshow', recordVisit);
  recordVisit();
})();
