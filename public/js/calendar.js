'use strict';
(() => {
  const de = (new URLSearchParams(location.search).get('lang') || navigator.language).startsWith('de');
  const t = (german, english) => de ? german : english;
  const locale = de ? 'de-DE' : 'en-GB';
  const byId = id => document.getElementById(id);
  const days = byId('days');
  const status = byId('status');
  const monthFormat = new Intl.DateTimeFormat(locale, {month: 'long', year: 'numeric'});
  const dayFormat = new Intl.DateTimeFormat(locale, {weekday: 'short', day: 'numeric', month: 'short'});
  const pad = n => String(n).padStart(2, '0');
  const key = d => [d.getFullYear(), pad(d.getMonth() + 1), pad(d.getDate())].join('-');
  const first = () => {
    const now = new Date();
    return new Date(now.getFullYear(), now.getMonth(), 1, 12);
  };
  let month = first();
  let active;
  document.documentElement.lang = de ? 'de' : 'en';
  document.title = t('Projektkalender', 'Project calendar');
  byId('previous').ariaLabel = t('Vorheriger Monat', 'Previous month');
  byId('next').ariaLabel = t('Nächster Monat', 'Next month');
  byId('today').textContent = t('Heute', 'Today');
  byId('reload').textContent = t('Aktualisieren', 'Refresh');

  function element(tag, text, cls) {
    const node = document.createElement(tag);
    node.textContent = text;
    if (cls) node.className = cls;
    return node;
  }

  function render(entries) {
    // Match date-only strings directly. UTC conversion would move dates in some zones.
    const groups = new Map();
    for (const entry of entries) {
      for (const field of ['startDate', 'dueDate']) {
        const date = entry[field];
        if (!date) continue;
        if (!groups.has(date)) groups.set(date, []);
        groups.get(date).push([field, entry]);
      }
    }
    const list = document.createDocumentFragment();
    let count = 0;
    for (let d = new Date(month); d.getMonth() === month.getMonth(); d.setDate(d.getDate() + 1)) {
      const date = key(d);
      if (!groups.has(date)) continue;
      const section = element('section', '');
      const time = element('time', dayFormat.format(d));
      time.dateTime = date;
      if (date === key(new Date())) time.setAttribute('aria-current', 'date');
      section.append(time);
      const events = element('ul', '');
      for (const [field, entry] of groups.get(date)) {
        const row = element('li', '');
        row.append(element('span', field === 'dueDate' ? t('Fällig', 'Due') : 'Start', field),
                   element('b', entry.key), element('span', entry.title));
        events.append(row);
        count++;
      }
      section.append(events);
      list.append(section);
    }
    days.replaceChildren(list);
    status.textContent = count ? t('Termine · ', 'Dates · ') + count :
      t('Keine Termine in diesem Monat.', 'No dates this month.');
  }

  function clear(message = '') {
    active?.abort();
    active = null;
    days.replaceChildren();
    status.textContent = message;
  }

  async function refresh() {
    clear(t('Laden …', 'Loading …'));
    byId('period').textContent = monthFormat.format(month);
    if (document.hidden) return;
    const controller = active = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 8000);
    try {
      const response = await fetch('/api/me/calendar', {
        signal: controller.signal, cache: 'no-store', credentials: 'same-origin', redirect: 'error'
      });
      if (active !== controller) return;
      if (response.status === 401 || response.status === 403) {
        clear(t('Bitte in Neko Projects anmelden.', 'Please sign in to Neko Projects.'));
        return;
      }
      if (!response.ok) throw new Error();
      const entries = await response.json();
      if (active === controller) render(entries);
    } catch {
      if (active === controller) clear(t('Projektdaten nicht verfügbar.', 'Project data unavailable.'));
    } finally {
      clearTimeout(timeout);
    }
  }

  for (const [id, delta] of [['previous', -1], ['next', 1]]) {
    byId(id).onclick = () => { month.setMonth(month.getMonth() + delta); refresh(); };
  }
  byId('today').onclick = () => { month = first(); refresh(); };
  byId('reload').onclick = refresh;
  addEventListener('pagehide', () => clear());
  addEventListener('pageshow', refresh);
  addEventListener('offline', () => clear(t('Keine Verbindung.', 'Offline.')));
  addEventListener('online', refresh);
  document.addEventListener('visibilitychange', () => document.hidden ? clear() : refresh());
  setInterval(() => { if (!document.hidden && navigator.onLine) refresh(); }, 60000);
})();
