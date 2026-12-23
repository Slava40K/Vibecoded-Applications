// Kleine Helfer für die Oberfläche. Text landet immer als Text im Dokument, nie als HTML.
export function h(tag, props = {}, ...children) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v === undefined || v === null || v === false) continue;
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'class') el.className = v;
    else if (['value', 'checked', 'disabled', 'selected', 'hidden'].includes(k)) el[k] = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  el.append(...children.flat(Infinity).filter((c) => c !== undefined && c !== null && c !== false));
  return el;
}

const ICONS = {
  all: 'M4 5h16v5H4zM4 14h16v5H4zM8 7.5h.01M8 16.5h.01',
  star: 'M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9-5.2-2.8-5.2 2.8 1-5.9L3.500 9.700l5.900-.8z',
  login: 'M12 3a9 9 0 100 18 9 9 0 000-18zM3 12h18M12 3c5 5 5 13 0 18M12 3c-5 5-5 13 0 18',
  card: 'M3 6h18v12H3zM3 10h18M7 15h4',
  identity: 'M3 5h18v14H3zM9 9.500a1.800 1.800 0 100 3.600 1.800 1.800 0 000-3.600M5.800 16.500c.6-2 5.800-2 6.400 0M15 10h3M15 14h3',
  note: 'M6 3h8l5 5v13H6zM14 3v5h5M9 13h7M9 17h5',
  folder: 'M3 6h6l2 2h10v11H3z',
  trash: 'M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6M14 11v6',
  check: 'M4 13l5 5L20 7',
  health: 'M3 12h4l3-7 4 14 3-7h4',
  dice: 'M4 4h16v16H4zM8.500 8.500h.01M15.500 8.500h.01M12 12h.01M8.500 15.500h.01M15.500 15.500h.01',
  gear: 'M4 7h9M17 7h3M4 17h3M11 17h9M15 5v4M9 15v4',
  lock: 'M5 11h14v10H5zM8 11V8a4 4 0 018 0v3M12 15v2',
  copy: 'M9 9h11v11H9zM5 15H4V4h11v1',
  eye: 'M2 12c4-8 16-8 20 0-4 8-16 8-20 0zM12 9a3 3 0 100 6 3 3 0 000-6',
  open: 'M14 4h6v6M20 4l-9 9M18 14v6H4V6h6',
  edit: 'M4 20l1-4L16 5l3 3L8 19z',
  plus: 'M12 5v14M5 12h14',
  menu: 'M4 7h16M4 12h16M4 17h16',
  back: 'M15 5l-7 7 7 7',
  close: 'M6 6l12 12M18 6L6 18',
  search: 'M11 4a7 7 0 100 14 7 7 0 000-14M16 16l5 5',
  refresh: 'M20 12a8 8 0 11-2.500-5.800M20 3v5h-5',
  save: 'M12 3v12M7 10l5 5 5-5M4 20h16',
  share: 'M12 15V3M8 7l4-4 4 4M7 11H5v10h14V11h-2',
  finger: 'M7 20c-2-3-2-7-1-10a6 6 0 0112 0c.5 3 .5 6-.5 9M12 10v4c0 2 0 4-1 7M9 11a3 3 0 016 0c.3 3 .2 6-.5 9',
};
export function icon(name) {
  const NS = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(NS, 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('class', 'icon');
  svg.setAttribute('aria-hidden', 'true');
  const p = document.createElementNS(NS, 'path');
  p.setAttribute('d', ICONS[name]);
  svg.append(p);
  return svg;
}

export const button = (label, onclick, { kind = '', ico, ...rest } = {}) =>
  h('button', { type: 'button', class: `btn ${kind}`, onclick, ...rest }, ico && icon(ico), h('span', {}, label));
export const iconButton = (ico, label, onclick, rest = {}) =>
  h('button', { type: 'button', class: 'iconbtn', 'aria-label': label, title: label, onclick, ...rest }, icon(ico));

let toastTimer;
export function toast(text, kind = '') {
  const el = document.getElementById('toast');
  // Ein offener Dialog liegt über allem, deshalb muss der Hinweis dort hinein.
  const dialogs = document.querySelectorAll('dialog[open]');
  (dialogs[dialogs.length - 1] ?? document.body).append(el);
  el.textContent = text;
  el.className = `show ${kind}`;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.className = ''; }, kind === 'error' ? 6000 : 2500);
}

// Öffnet einen Dialog. build(close) liefert den Inhalt, das Ergebnis kommt als Promise zurück.
export function modal(title, build, { wide } = {}) {
  return new Promise((resolve) => {
    let result;
    const dlg = h('dialog', { class: wide ? 'wide' : '', 'aria-label': title });
    const close = (value) => { result = value; dlg.close(); };
    dlg.addEventListener('close', () => {
      document.body.append(document.getElementById('toast'));
      dlg.remove();
      resolve(result);
    });
    dlg.append(
      h('header', { class: 'dlg-head' }, h('h2', {}, title), iconButton('close', 'Schließen', () => close())),
      h('div', { class: 'dlg-body' }, build(close)),
    );
    document.body.append(dlg);
    dlg.showModal();
  });
}

export const confirmDialog = (title, text, yes, { danger } = {}) =>
  modal(title, (close) => [
    h('p', {}, text),
    h('div', { class: 'row end' },
      button('Abbrechen', () => close(false)),
      button(yes, () => close(true), { kind: danger ? 'danger' : 'primary' })),
  ]);

export const closeAllDialogs = () => document.querySelectorAll('dialog[open]').forEach((d) => d.close());

const PLAIN = { autocomplete: 'off', autocapitalize: 'off', autocorrect: 'off', spellcheck: 'false' };

// Eingabefeld mit Auge-Knopf.
export function secretInput({ id, value = '', oninput, masterPassword = false, ...rest }) {
  const input = h('input', {
    id, value, ...PLAIN, class: 'secret masked', type: masterPassword ? 'password' : 'text', ...rest,
  });
  input.addEventListener('input', () => {
    if (!masterPassword) {
      const fixed = input.value.replace(/[„“”]/g, '"').replace(/[‚‘’]/g, "'").replace(/—/g, '--').replace(/–/g, '-');
      if (fixed !== input.value) input.value = fixed;
    }
    oninput?.(input.value);
  });
  const reveal = (on) => {
    input.classList.toggle('masked', !on);
    if (masterPassword) input.type = on ? 'text' : 'password';
    eye.setAttribute('aria-pressed', on);
  };
  const eye = iconButton('eye', 'Anzeigen oder verbergen', () => reveal(input.classList.contains('masked')), { 'aria-pressed': 'false' });
  const el = h('div', { class: 'inputwrap' }, input, eye);
  return { el, input, reveal };
}
export const textInput = (props) => h('input', { type: 'text', ...PLAIN, ...props });

// Passwort mit farbigen Ziffern und Sonderzeichen.
export const colored = (pw) => h('span', { class: 'pw' }, [...pw].map((c) =>
  h('span', { class: /\d/.test(c) ? 'c-digit' : /[\p{L}]/u.test(c) ? '' : 'c-symbol' }, c)));

export const formatDate = (iso, withTime) => {
  const d = new Date(iso);
  return Number.isNaN(+d) ? 'unbekannt' : d.toLocaleString('de-DE', withTime ? { dateStyle: 'medium', timeStyle: 'short' } : { dateStyle: 'medium' });
};
