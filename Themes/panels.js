// History, Settings and About for every theme. This file owns behavior; the theme's CSS owns every pixel.
// The theme supplies an empty <div id="panels"> and nav buttons with data-a="test|history|settings|about".
(() => {
  const root = document.getElementById('panels');
  const post = m => window.webkit.messageHandlers.wms.postMessage(m);
  const el = (tag, cls, props = {}) => {
    const { data, aria, ...rest } = props, e = Object.assign(document.createElement(tag), { className: cls || '' }, rest);
    for (const k in data) e.dataset[k] = data[k];
    for (const k in aria) e.setAttribute(k === 'role' ? 'role' : 'aria-' + k, aria[k]);
    return e;
  };
  const panel = (name, title) => {
    const p = el('section', 'panel panel-' + name, { aria: { label: title } });
    root.append(p);
    return p;
  };
  const history = panel('history', 'History'), settings = panel('settings', 'Settings'), about = panel('about', 'About');
  let state = null, tab = 'hours', open = null;

  // ---- Settings
  const rows = new Map();
  const list = el('div', 'scroll settings-list');
  settings.append(list);

  function makeRow(row) {
    const box = el('div', 'row row-' + row.kind, { data: { key: row.key } });
    const id = 'set-' + row.key, label = el('span', 'row-label', { id });
    const control = el('button', { toggle: 'switch', choice: 'choice', button: 'clear row-action' }[row.kind], { type: 'button', data: { key: row.key } });
    const value = el('span', 'choice-value', { id: id + '-value' });
    if (row.kind === 'button') {
      control.setAttribute('aria-describedby', id);
      control.textContent = row.button;
      control.onclick = () => post({ action: 'clearHistory' });
    } else if (row.kind === 'toggle') {
      control.setAttribute('role', 'switch');
      control.setAttribute('aria-labelledby', id);
      control.append(el('span', 'switch-knob'));
      control.onclick = () => post({ action: 'set', key: row.key, value: !rows.get(row.key).row.value });
    } else {
      control.setAttribute('aria-haspopup', 'listbox');
      control.setAttribute('aria-expanded', 'false');
      control.setAttribute('aria-labelledby', id + ' ' + id + '-value');
      control.append(value, el('span', 'choice-arrow', { aria: { hidden: 'true' } }));
      control.onclick = () => open && open.key === row.key ? closeMenu() : openMenu(row.key);
    }
    const error = el('p', 'row-error', { hidden: true, aria: { role: 'alert' } });
    box.append(label, control, error);
    const entry = { box, label, control, value, error, row };
    rows.set(row.key, entry);
    return entry;
  }

  function drawSettings(groups) {
    for (const g of groups) {
      let group = list.querySelector(`[data-group="${g.title}"]`);
      if (!group) {
        group = el('div', 'group', { data: { group: g.title } });
        group.append(el('h2', 'group-title', { textContent: g.title }), el('div', 'group-rows'));
        list.append(group);
      }
      for (const row of g.rows) {
        const e = rows.get(row.key) || makeRow(row);
        if (!e.box.parentNode) group.lastChild.append(e.box);
        e.row = row;
        e.label.textContent = row.label;
        e.control.disabled = !!row.disabled;
        e.box.classList.toggle('disabled', !!row.disabled);
        if (row.kind === 'toggle') e.control.setAttribute('aria-checked', String(!!row.value));
        else if (row.kind === 'choice') e.value.textContent = (row.options.find(o => o.value === row.value) || { title: '' }).title;
        e.error.hidden = !row.error;
        e.error.textContent = row.error || '';
      }
    }
  }

  // ---- Pop-up menu for a choice. Placed inside #panels so the theme can style and clip it.
  function openMenu(key) {
    closeMenu();
    const e = rows.get(key), menu = el('div', 'menu', { aria: { role: 'listbox', labelledby: 'set-' + key } });
    e.row.options.forEach((o, i) => {
      const item = el('div', 'menu-item', { id: 'opt-' + i, aria: { role: 'option', selected: String(o.value === e.row.value) } });
      item.append(el('span', 'menu-check', { aria: { hidden: 'true' } }), el('span', 'menu-title', { textContent: o.title }));
      item.onmousemove = () => mark(i);
      item.onclick = () => choose(i);
      menu.append(item);
    });
    root.append(menu);
    e.control.setAttribute('aria-expanded', 'true');
    open = { key, menu, control: e.control, index: 0, top: list.scrollTop };
    const r = root.getBoundingClientRect(), c = e.control.getBoundingClientRect();
    menu.style.minWidth = c.width + 'px';
    menu.style.maxHeight = r.height - 16 + 'px';
    const h = menu.offsetHeight, below = c.bottom - r.top + 4;
    menu.style.top = Math.max(8, below + h <= r.height - 8 ? below : Math.min(c.top - r.top - h - 4, r.height - h - 8)) + 'px';
    menu.style.left = Math.max(8, Math.min(c.right - r.left - menu.offsetWidth, r.width - menu.offsetWidth - 8)) + 'px';
    mark(Math.max(0, e.row.options.findIndex(o => o.value === e.row.value)));
  }
  function mark(i) {
    const items = open.menu.children;
    open.index = (i + items.length) % items.length;
    [...items].forEach((m, n) => m.classList.toggle('active', n === open.index));
    items[open.index].scrollIntoView({ block: 'nearest' });
    open.control.setAttribute('aria-activedescendant', 'opt-' + open.index);
  }
  function choose(i) {
    const { key, control } = open, value = rows.get(key).row.options[i].value;
    closeMenu();
    control.focus();
    if (value !== rows.get(key).row.value) post({ action: 'set', key, value });
  }
  function closeMenu() {
    if (!open) return;
    open.menu.remove();
    open.control.setAttribute('aria-expanded', 'false');
    open.control.removeAttribute('aria-activedescendant');
    open = null;
  }
  addEventListener('mousedown', e => { if (open && !open.menu.contains(e.target) && !open.control.contains(e.target)) closeMenu(); }, true);
  list.addEventListener('scroll', () => { if (open && list.scrollTop !== open.top) closeMenu(); }); // a late event from before it opened is ignored
  addEventListener('keydown', e => {
    if (!state || state.screen === 'test') return;
    if (['Enter', 'Escape', ' '].includes(e.key)) e.stopPropagation(); // never starts or stops a test from here
    if (!open) {
      const key = document.activeElement && document.activeElement.classList.contains('choice') && document.activeElement.dataset.key;
      if (key && (e.key === 'ArrowDown' || e.key === 'ArrowUp')) { e.preventDefault(); openMenu(key); }
      return;
    }
    const n = open.menu.children.length;
    const go = { ArrowDown: () => mark(open.index + 1), ArrowUp: () => mark(open.index - 1), Home: () => mark(0), End: () => mark(n - 1),
                 Enter: () => choose(open.index), ' ': () => choose(open.index), Escape: closeMenu }[e.key];
    if (go) { e.preventDefault(); go(); } else if (e.key === 'Tab') closeMenu();
  }, true);

  // ---- History
  const TABS = { hours: ['By Hour', 'Hour'], days: ['By Day', 'Day'], tests: ['Speed Tests', 'Date'] };
  const EMPTY = { usage: ['No usage yet', 'Usage appears here as your Mac uses the network.'], tests: ['No speed tests yet', 'Finished tests are saved here.'] };
  const tabs = el('div', 'tabs', { aria: { role: 'tablist', label: 'View' } });
  const table = el('div', 'scroll history-table', { tabIndex: 0, aria: { role: 'tabpanel' } });
  const foot = el('div', 'history-foot');
  for (const k in TABS) tabs.append(el('button', 'tab', { type: 'button', textContent: TABS[k][0], data: { tab: k }, aria: { role: 'tab' }, onclick: () => { tab = k; table.scrollTop = 0; drawHistory(); } }));
  tabs.onkeydown = e => {
    const keys = Object.keys(TABS), d = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
    if (d) { const b = tabs.children[(keys.indexOf(tab) + d + keys.length) % keys.length]; b.click(); b.focus(); }
  };
  const record = el('button', 'switch', { type: 'button', aria: { role: 'switch', labelledby: 'record-label' }, onclick: () => post({ action: 'set', key: 'history_enabled', value: !state.history.enabled }) });
  record.append(el('span', 'switch-knob'));
  const recordBox = el('div', 'record');
  recordBox.append(record, el('span', 'row-label', { id: 'record-label', textContent: 'Record usage' }));
  const clear = el('button', 'clear', { type: 'button', textContent: 'Clear History…', onclick: () => post({ action: 'clearHistory' }) });
  foot.append(recordBox, clear);
  history.append(tabs, table, foot);
  let drawn = '';

  function drawHistory() {
    const h = state.history, isTests = tab === 'tests', data = h[tab];
    [...tabs.children].forEach(b => { b.setAttribute('aria-selected', String(b.dataset.tab === tab)); b.tabIndex = b.dataset.tab === tab ? 0 : -1; });
    record.setAttribute('aria-checked', String(!!h.enabled));
    clear.disabled = !h.canClear;
    const signature = tab + JSON.stringify(data);
    if (signature === drawn) return; // keeps the scroll position while the numbers haven't changed
    drawn = signature;
    table.replaceChildren();
    if (!data.length) {
      const [title, detail] = EMPTY[isTests ? 'tests' : 'usage'], box = el('div', 'empty');
      box.append(el('p', 'empty-title', { textContent: title }), el('p', 'empty-detail', { textContent: detail }));
      table.append(box);
      return;
    }
    const t = el('table', isTests ? 'tests' : 'usage'), head = el('tr'), body = el('tbody'), thead = el('thead');
    for (const c of [TABS[tab][1], ...(isTests ? ['Download', 'Upload', 'Ping'] : ['Downloaded', 'Uploaded', 'Peak download'])]) head.append(el('th', '', { textContent: c, scope: 'col' }));
    for (const d of data) {
      const tr = el('tr');
      const cell = (text, range) => {
        const td = el('td');
        td.append(el('span', 'cell-main', { textContent: text }));
        if (range) td.append(el('span', 'cell-range', { textContent: range, title: 'Lowest and peak speed during the test' }));
        tr.append(td);
      };
      cell(d.when);
      cell(d.down, d.downRange);
      cell(d.up, d.upRange);
      cell(isTests ? d.ping : d.peak);
      body.append(tr);
    }
    thead.append(head);
    t.append(thead, body);
    table.append(t);
  }

  // ---- About
  const icon = el('img', 'about-icon', { alt: '' }), version = el('p', 'about-version');
  const text = el('div', 'about-text');
  text.append(el('h1', 'about-name', { textContent: 'WhatsMySpeed' }), version,
    el('p', 'about-credit', { textContent: 'An unofficial Mac port of WhatsMySpeed for Windows by Shubham Bhamare, used under the MIT License.' }),
    el('button', 'about-link', { type: 'button', textContent: 'Original project on GitHub', aria: { role: 'link' }, onclick: () => post({ action: 'openProject' }) }),
    el('p', 'about-privacy', { textContent: 'Usage history stays on this Mac. The app contacts the speed test service when you run a test, and GitHub to check for updates. Only M-Lab publishes your results, and the app asks before using it.' }));
  about.append(icon, text);

  window.wmsPanels = {
    update(next) {
      const moved = !state || state.screen !== next.screen;
      state = { ...state, ...next }; // the app only sends what the screen needs
      if (moved) {
        closeMenu();
        document.documentElement.dataset.screen = next.screen;
        root.hidden = next.screen === 'test';
        history.hidden = next.screen !== 'history';
        settings.hidden = next.screen !== 'settings';
        about.hidden = next.screen !== 'about';
        document.querySelectorAll('[data-a]').forEach(b => {
          if (['test', 'history', 'settings', 'about'].includes(b.dataset.a)) b.dataset.a === next.screen ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current');
        });
        dispatchEvent(new CustomEvent('wms-screen', { detail: next.screen }));
      }
      if (next.settings) drawSettings(next.settings);
      if (next.history) drawHistory();
      if (next.about) {
        version.textContent = 'Mac version ' + next.about.version;
        if (icon.src !== next.about.icon) icon.src = next.about.icon;
      }
    }
  };
})();
