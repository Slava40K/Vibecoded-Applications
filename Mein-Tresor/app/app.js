import * as C from './crypto.js';
import * as store from './store.js';
import * as passkey from './passkey.js';
import { mergeVault } from './merge.js';
import { generatePassword, generatePassphrase, strength } from './password.js';
import {
  h, icon, button, iconButton, toast, modal, confirmDialog, closeAllDialogs, secretInput, textInput, colored, formatDate,
} from './ui.js';

const TRASH_DAYS = 30;
const BACKUP_DAYS = 30;
const DAY = 86400000;
const root = document.getElementById('app');
const cover = document.getElementById('cover');
const standalone = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;

const TYPES = {
  login: { label: 'Zugangsdaten', plural: 'Zugangsdaten', fields: [
    ['username', 'Benutzername oder E-Mail'], ['password', 'Passwort', 'secret'], ['url', 'Webseite', 'url']] },
  card: { label: 'Karte', plural: 'Karten', fields: [
    ['holder', 'Name auf der Karte'], ['number', 'Kartennummer', 'secret'], ['expiry', 'Gültig bis (MM/JJ)'],
    ['cvv', 'Prüfziffer (CVV)', 'secret'], ['pin', 'PIN', 'secret']] },
  identity: { label: 'Identität', plural: 'Identitäten', fields: [
    ['fullname', 'Vor- und Nachname'], ['birthday', 'Geburtsdatum'], ['address', 'Adresse', 'multi'], ['phone', 'Telefon'],
    ['email', 'E-Mail'], ['idcard', 'Ausweisnummer', 'secret'], ['tax', 'Steuer-ID', 'secret'],
    ['insurance', 'Krankenversicherungsnummer', 'secret']] },
  note: { label: 'Sichere Notiz', plural: 'Sichere Notizen', fields: [] },
};

const S = {
  record: null, settings: { lockAfter: 5, textSize: 'normal' },
  key: null, vault: null,
  view: 'all', query: '', selected: null, edit: null,
};
let lastActive = Date.now();

// ---------- Speichern ----------

let queue = Promise.resolve();
// Alle Änderungen laufen nacheinander. Erst wenn sie sicher gespeichert sind, zeigt die App sie an.
function change(mutate, patch, { counts = true } = {}) {
  const run = queue.then(async () => {
    if (!S.key) throw new Error('locked');
    const next = {
      ...S.record, ...patch, rev: S.record.rev + 1, savedAt: new Date().toISOString(),
      changes: patch?.changes ?? (S.record.changes ?? 0) + (counts ? 1 : 0),
    };
    let vault = S.vault;
    if (mutate) {
      vault = structuredClone(S.vault);
      mutate(vault);
      next.vault = await C.sealVault(S.key, vault);
    }
    await store.saveRecord(next, S.record.rev);
    S.record = next;
    S.vault = vault;
  });
  queue = run.catch(() => {});
  return run;
}

function saveFailed(e) {
  console.error(e);
  if (e instanceof store.ConflictError) {
    toast('Der Tresor wurde in einem anderen Fenster geändert. Die App lädt neu.', 'error');
    setTimeout(() => location.reload(), 2500);
  } else if (S.key) {
    toast('Speichern hat nicht geklappt. Es wurde nichts geändert. Bitte noch einmal versuchen.', 'error');
  }
}
async function tryChange(...args) {
  try { await change(...args); return true; } catch (e) { saveFailed(e); return false; }
}

const saveSettings = (patch) => {
  Object.assign(S.settings, patch);
  applySettings();
  return store.save('settings', S.settings).catch(saveFailed);
};
const applySettings = () => { document.documentElement.dataset.text = S.settings.textSize; };

// ---------- Sperren ----------

function stashDraft() {
  if (!S.key || !S.edit?.dirty) return Promise.resolve();
  const draft = structuredClone({ item: S.edit.item, isNew: S.edit.isNew });
  return change((v) => { v.draft = draft; }, null, { counts: false }).catch((e) => console.error(e));
}

let locking = false;
async function lock() {
  if (!S.key || locking) return;
  locking = true;
  await stashDraft();
  await queue;
  S.key = null; S.vault = null; S.edit = null; S.selected = null; S.query = ''; S.view = 'all';
  closeAllDialogs();
  locking = false;
  lockScreen();
}

const expired = () => Date.now() - lastActive >= S.settings.lockAfter * 60000;
for (const ev of ['pointerdown', 'keydown', 'input', 'scroll']) {
  addEventListener(ev, () => { if (!document.hidden) lastActive = Date.now(); }, { capture: true, passive: true });
}
setInterval(() => { if (S.key && S.settings.lockAfter > 0 && expired()) lock(); }, 5000);
document.addEventListener('visibilitychange', async () => {
  if (document.hidden) {
    if (S.key) cover.hidden = false;
    stashDraft();
  } else {
    if (S.key && expired()) await lock();
    cover.hidden = true;
  }
});

async function enter(raw, { remind = true } = {}) {
  S.key = await C.importVaultKey(raw);
  try {
    S.vault = await C.openVault(S.key, S.record.vault);
  } catch (e) { S.key = null; throw e; }
  lastActive = Date.now();
  navigator.storage?.persist?.().catch(() => {});
  const limit = Date.now() - TRASH_DAYS * DAY;
  if (S.vault.items.some((i) => i.deleted && Date.parse(i.deleted) < limit)) {
    await tryChange((v) => { v.items = v.items.filter((i) => !i.deleted || Date.parse(i.deleted) >= limit); });
  }
  const { draft } = S.vault;
  if (draft) S.edit = { ...structuredClone(draft), dirty: true };
  mainScreen();
  if (draft) {
    document.body.dataset.pane = 'detail';
    toast('Dein angefangener Eintrag ist noch da. Bitte speichern.');
  } else if (remind) backupReminder();
}

// ---------- Startbildschirme ----------

const screen = (...children) => {
  document.body.dataset.screen = 'gate';
  root.replaceChildren(h('main', { class: 'gate' }, h('img', { src: 'icon-192.png', alt: '', class: 'logo' }), ...children));
};

// Führt eine länger dauernde Aktion aus und sperrt dabei den Knopf.
async function busy(btn, label, fn) {
  const span = btn.querySelector('span');
  const old = span.textContent;
  btn.disabled = true; span.textContent = label;
  await new Promise((r) => setTimeout(r, 30));
  try { return await fn(); } finally { btn.disabled = false; span.textContent = old; }
}

function installScreen() {
  screen(
    h('h1', {}, 'Mein Tresor aufs iPad holen'),
    h('p', {}, 'In drei Schritten liegt der Passwort-Manager wie eine normale App auf deinem Home-Bildschirm.'),
    h('ol', { class: 'steps' },
      h('li', {}, h('span', {}, 'Tippe oben in Safari auf ', h('b', {}, 'Teilen'), ' ', icon('share'), '. Das ist das Quadrat mit dem Pfeil nach oben.')),
      h('li', {}, h('span', {}, 'Wähle ', h('b', {}, 'Zum Home-Bildschirm'), '. Falls du es nicht siehst, wische die Liste nach oben oder tippe auf „Mehr“.')),
      h('li', {}, h('span', {}, 'Falls „Als Web-App öffnen“ angezeigt wird, lass es eingeschaltet. Tippe dann auf ', h('b', {}, 'Hinzufügen'), '.'))),
    h('p', { class: 'hint' }, 'Öffne danach „Mein Tresor“ vom Home-Bildschirm, beim ersten Mal noch mit Internet. Lege deinen Tresor erst dort an: Safari und die App speichern getrennt.'),
    button('Nur hier im Browser ausprobieren', welcomeScreen, { kind: 'link' }),
  );
}

function welcomeScreen() {
  screen(
    h('h1', {}, 'Willkommen bei Mein Tresor'),
    h('p', {}, 'Hier bewahrst du alle Passwörter sicher auf. Du merkst dir nur noch ein einziges: dein Master-Passwort.'),
    h('div', { class: 'stack' },
      button('Neuen Tresor anlegen', setupPassword, { kind: 'primary big' }),
      button('Sicherung wiederherstellen', restoreBackup, { kind: 'big' })),
    h('p', { class: 'hint' }, 'Alles bleibt verschlüsselt auf diesem iPad. Es gibt kein Konto und keinen Server.'),
  );
}

// Zwei Felder für ein neues Master-Passwort. submit(password, button) wird nur mit gültiger Eingabe aufgerufen.
function newPasswordForm(label, submit) {
  const meter = h('div', { class: 'meter', 'data-level': 0 }, h('i'), h('i'), h('i'), h('i'), h('span', {}, 'Mindestens 12 Zeichen'));
  const update = (v) => {
    const s = strength(v);
    meter.dataset.level = v.length < 12 ? Math.min(s.level, 1) : s.level;
    meter.lastChild.textContent = v.length < 12 ? 'Mindestens 12 Zeichen' : s.label;
  };
  const a = secretInput({ id: 'new1', masterPassword: true, oninput: update });
  const b = secretInput({ id: 'new2', masterPassword: true });
  const error = h('p', { class: 'error', role: 'alert' });
  const go = h('button', { class: 'btn primary big' }, h('span', {}, label));
  return h('form', {
    class: 'stack',
    onsubmit: (e) => {
      e.preventDefault();
      if (go.disabled) return;
      const pw = a.input.value;
      error.textContent = pw.length < 12 ? 'Das Master-Passwort braucht mindestens 12 Zeichen.'
        : strength(pw).level < 3 ? 'Dieses Passwort ist zu leicht zu erraten. Tipp: Nimm mehrere zufällige Wörter.'
          : C.normalizePassword(pw) !== C.normalizePassword(b.input.value) ? 'Die beiden Eingaben sind nicht gleich.' : '';
      if (!error.textContent) submit(pw, go, error);
    },
  },
  h('label', { for: 'new1' }, 'Master-Passwort'), a.el, meter,
  button('Leicht merkbares Passwort vorschlagen', () => {
    a.input.value = generatePassphrase({ words: 6 });
    b.input.value = '';
    a.reveal(true); update(a.input.value);
  }, { ico: 'dice', kind: 'link' }),
  h('label', { for: 'new2' }, 'Master-Passwort wiederholen'), b.el, error, go);
}

function setupPassword() {
  screen(
    h('h1', {}, 'Dein Master-Passwort'),
    h('p', {}, 'Damit öffnest du deinen Tresor. Niemand kann es für dich zurücksetzen, also schreib es auf und bewahre den Zettel zu Hause sicher auf.'),
    newPasswordForm('Weiter', (pw) => setupRecovery(pw)),
    button('Zurück', welcomeScreen, { kind: 'link' }),
  );
}

const recoveryBox = (code) => h('div', { class: 'recovery', 'data-code': code }, code.split('-').map((p) => h('span', {}, p)));

function setupRecovery(password) {
  const code = C.newRecoveryCode();
  const check = h('input', { type: 'checkbox', id: 'wrote', onchange: () => { go.disabled = !check.checked; } });
  const go = button('Tresor anlegen', () => busy(go, 'Wird verschlüsselt …', async () => {
    const { record, key } = await C.createRecord(password, code, { items: [], folders: [] });
    record.changes = 0;
    try { await store.saveRecord(record, null); } catch (e) {
      console.error(e);
      toast('Der Tresor konnte nicht gespeichert werden. Ist auf dem iPad noch Speicher frei?', 'error');
      return;
    }
    S.record = record; S.key = key; S.vault = { items: [], folders: [] };
    lastActive = Date.now();
    navigator.storage?.persist?.().catch(() => {});
    mainScreen();
  }), { kind: 'primary big', disabled: true });
  screen(
    h('h1', {}, 'Dein Notfallcode'),
    h('p', {}, 'Falls du dein Master-Passwort vergisst, kommst du nur mit diesem Code wieder in deinen Tresor. Schreib ihn auf Papier ab.'),
    recoveryBox(code),
    h('label', { class: 'checkrow', for: 'wrote' }, check, h('span', {}, 'Ich habe den Notfallcode aufgeschrieben und sicher verwahrt.')),
    go,
  );
}

function lockScreen() {
  const pw = secretInput({ id: 'master', masterPassword: true });
  const error = h('p', { class: 'error', role: 'alert' });
  const go = h('button', { class: 'btn primary big' }, h('span', {}, 'Entsperren'));
  const form = h('form', {
    class: 'stack',
    onsubmit: (e) => {
      e.preventDefault();
      if (go.disabled || !pw.input.value) return;
      error.textContent = '';
      busy(go, 'Wird geöffnet …', async () => {
        try {
          await enter(await C.unwrap(S.record, 'password', pw.input.value));
        } catch (e2) {
          if (!(e2 instanceof C.WrongSecretError)) console.error(e2);
          error.textContent = e2 instanceof C.WrongSecretError && e2.message === 'password'
            ? 'Das Master-Passwort stimmt nicht. Achte auf Groß- und Kleinschreibung.'
            : 'Der Tresor lässt sich nicht öffnen. Die gespeicherten Daten sind beschädigt. Stelle bitte eine Sicherung wieder her.';
          pw.input.select();
        }
      });
    },
  }, h('label', { for: 'master' }, 'Master-Passwort'), pw.el, error, go);

  const touch = S.record.passkey && button('Mit Touch ID oder Face ID öffnen', async () => {
    error.textContent = '';
    try {
      await enter(await C.unwrapWithPrf(S.record.passkey, await passkey.evaluate(S.record.passkey.id)));
    } catch (e) {
      console.error(e);
      error.textContent = 'Das hat nicht geklappt. Bitte nimm dein Master-Passwort.';
    }
  }, { ico: 'finger', kind: 'big' });

  screen(
    h('h1', {}, 'Tresor ist gesperrt'),
    form, touch,
    button('Master-Passwort vergessen?', forgotScreen, { kind: 'link' }),
  );
  if (!touch) pw.input.focus();
}

function forgotScreen() {
  const code = textInput({ id: 'code', class: 'mono', placeholder: 'XXXXX-XXXXX-XXXXX-XXXXX-XXXXX' });
  const error = h('p', { class: 'error', role: 'alert' });
  const go = h('button', { class: 'btn primary big' }, h('span', {}, 'Weiter'));
  screen(
    h('h1', {}, 'Mit Notfallcode öffnen'),
    h('p', {}, 'Gib den Code von deinem Zettel ein. Danach legst du ein neues Master-Passwort fest.'),
    h('form', {
      class: 'stack',
      onsubmit: (e) => {
        e.preventDefault();
        if (go.disabled) return;
        error.textContent = '';
        busy(go, 'Wird geprüft …', async () => {
          try {
            const raw = await C.unwrap(S.record, 'recovery', code.value);
            resetPassword(raw);
          } catch { error.textContent = 'Der Notfallcode stimmt nicht. Er hat 25 Zeichen.'; }
        });
      },
    }, h('label', { for: 'code' }, 'Notfallcode'), code, error, go),
    button('Zurück', lockScreen, { kind: 'link' }),
    button('Stattdessen eine Sicherung wiederherstellen', restoreBackup, { kind: 'link' }),
    button('Tresor löschen und neu anfangen', startOver, { kind: 'link bad' }),
  );
}

// Letzter Ausweg ohne Master-Passwort und Notfallcode. Das abgetippte Wort schützt vor versehentlichem Löschen.
async function startOver() {
  const ok = await modal('Tresor löschen und neu anfangen?', (close) => {
    const word = textInput({ id: 'confirmword', oninput: () => { go.disabled = !matches(); } });
    const matches = () => word.value.trim().toLocaleUpperCase('de') === 'LÖSCHEN';
    const go = h('button', { class: 'btn danger', disabled: true }, h('span', {}, 'Endgültig löschen'));
    return h('form', { class: 'stack', onsubmit: (e) => { e.preventDefault(); if (matches()) close(true); } },
      h('p', { class: 'warn' }, 'Alle Einträge auf diesem Gerät werden endgültig gelöscht. Niemand kann sie zurückholen.'),
      h('p', {}, 'Mach das nur, wenn du weder das Master-Passwort noch den Notfallcode hast. Sicherungsdateien, die du schon gespeichert hast, bleiben erhalten.'),
      h('label', { for: 'confirmword' }, 'Tippe zur Bestätigung das Wort LÖSCHEN ein'), word,
      h('div', { class: 'row end' }, button('Abbrechen', () => close()), go));
  });
  if (!ok) return;
  try { await store.clearAll(); } catch (e) {
    console.error(e);
    toast('Das Löschen hat nicht geklappt. Bitte versuche es noch einmal.', 'error');
    return;
  }
  S.record = null;
  S.settings = { lockAfter: 5, textSize: S.settings.textSize };
  welcomeScreen();
  toast('Der Tresor ist gelöscht. Du kannst jetzt neu anfangen.');
}

function resetPassword(raw) {
  screen(
    h('h1', {}, 'Neues Master-Passwort'),
    h('p', {}, 'Der Notfallcode stimmt. Lege jetzt ein neues Master-Passwort fest. Dein Notfallcode bleibt gültig.'),
    newPasswordForm('Speichern und öffnen', (pw, btn, error) => busy(btn, 'Wird gespeichert …', async () => {
      try {
        const next = { ...S.record, rev: S.record.rev + 1, changes: (S.record.changes ?? 0) + 1, password: await C.wrap(raw, 'password', pw) };
        await store.saveRecord(next, S.record.rev);
        S.record = next;
        await enter(raw);
      } catch (e) {
        console.error(e);
        error.textContent = 'Das hat nicht geklappt. Bitte versuche es noch einmal.';
      }
    })),
  );
}

// ---------- Sicherung ----------

function backupName() {
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  return `Mein-Tresor-Sicherung-${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
}

async function makeBackup() {
  const { rev, changes = 0 } = S.record;
  const text = C.toBackup(S.record);
  const file = [['.json', 'application/json'], ['.txt', 'text/plain']]
    .map(([ext, type]) => new File([text], backupName() + ext, { type }))
    .find((f) => navigator.canShare?.({ files: [f] }));
  if (file) {
    try { await navigator.share({ files: [file] }); } catch (e) {
      if (e.name === 'AbortError') return;
      console.error(e);
      downloadBackup(text);
    }
  } else downloadBackup(text);
  if (!S.key) return;
  const later = S.record.rev === rev ? 0 : Math.max(0, (S.record.changes ?? 0) - changes);
  if (await tryChange(null, { changes: later, backupAt: new Date().toISOString() })) {
    toast('Sicherung erstellt');
    renderList();
  }
}
function downloadBackup(text) {
  const url = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
  h('a', { href: url, download: backupName() + '.json' }).click();
  setTimeout(() => URL.revokeObjectURL(url), 60000);
}

function pickFile() {
  return new Promise((resolve) => {
    const input = h('input', { type: 'file', class: 'offscreen', onchange: () => { resolve(input.files[0]); input.remove(); } });
    input.addEventListener('cancel', () => { resolve(null); input.remove(); });
    document.body.append(input);
    input.click();
  });
}

async function readBackup() {
  const file = await pickFile();
  if (!file) return null;
  try {
    if (file.size > 50e6) throw new C.InvalidFileError('size');
    return C.parseBackup(await file.text());
  } catch (e) {
    console.error(e);
    toast('Das ist keine gültige Sicherung von Mein Tresor.', 'error');
    return null;
  }
}

// Fragt das Passwort der Sicherung ab und übergibt Schlüssel und Inhalt an done(). Meldet done() einen Text, bleibt der Dialog offen.
function openBackup(title, record, { note, label, kind = 'primary' }, done) {
  return modal(title, (close) => {
    const pw = secretInput({ id: 'restorepw', masterPassword: true });
    const error = h('p', { class: 'error', role: 'alert' });
    const go = h('button', { class: `btn ${kind}` }, h('span', {}, label));
    return h('form', {
      class: 'stack',
      onsubmit: (e) => {
        e.preventDefault();
        if (go.disabled) return;
        error.textContent = '';
        busy(go, 'Wird geprüft …', async () => {
          const isCode = C.normalizeRecoveryCode(pw.input.value).length === 25;
          let raw;
          for (const purpose of isCode ? ['password', 'recovery'] : ['password']) {
            try { raw = await C.unwrap(record, purpose, pw.input.value); break; } catch { /* nächster Versuch */ }
          }
          if (!raw) { error.textContent = 'Das Passwort passt nicht zu dieser Sicherung.'; return; }
          try {
            await done(raw, await C.openVault(await C.importVaultKey(raw), record.vault), close);
          } catch (e2) {
            console.error(e2);
            error.textContent = 'Die Sicherung lässt sich nicht übernehmen. Dein bisheriger Tresor ist unverändert.';
          }
        });
      },
    },
    h('p', {}, `Sicherung vom ${formatDate(record.savedAt, true)}.`), note,
    h('label', { for: 'restorepw' }, 'Master-Passwort oder Notfallcode der Sicherung'), pw.el, error,
    h('div', { class: 'row end' }, button('Abbrechen', () => close()), go));
  });
}

// Auf einem neuen iPad oder bei gesperrtem Tresor: übernimmt die Sicherung als Ganzes, samt Master-Passwort.
async function restoreBackup() {
  const record = await readBackup();
  if (!record) return;
  await openBackup('Sicherung wiederherstellen', record, {
    label: 'Wiederherstellen', kind: S.record ? 'danger' : 'primary',
    note: S.record && h('p', { class: 'warn' }, 'Alle Einträge, die jetzt im Tresor sind, werden durch diese Sicherung ersetzt.'),
  }, async (raw, vault, close) => {
    const next = { ...record, changes: 0, backupAt: record.savedAt };
    await store.saveRecord(next, null);
    S.record = next; S.key = null; S.edit = null; S.selected = null; S.view = 'all'; S.query = '';
    close();
    await enter(raw, { remind: false });
    toast(`Wiederhergestellt: ${S.vault.items.filter((i) => !i.deleted).length} Einträge`);
  });
}

// Im geöffneten Tresor: gleicht die Sicherung ab und ergänzt nur, was fehlt oder neuer ist.
async function importBackup() {
  const record = await readBackup();
  if (!record || !S.key) return;
  let backup;
  await openBackup('Sicherung importieren', record, { label: 'Abgleichen' }, async (raw, vault, close) => { backup = vault; close(); });
  if (!backup || !S.key) return;
  guard(async () => {
    const r = mergeVault(structuredClone(S.vault), backup);
    const line = (n, one, many) => n > 0 && h('li', {}, h('b', {}, n), ` ${n === 1 ? one : many}`);
    const nothing = !r.added && !r.updated;
    const ok = await modal('Ergebnis des Abgleichs', (close) => [
      nothing && h('p', {}, 'Es gibt nichts zu importieren. Dein Tresor ist schon auf dem neuesten Stand.'),
      h('ul', { class: 'result' },
        line(r.added, 'Eintrag ist neu und wird hinzugefügt', 'Einträge sind neu und werden hinzugefügt'),
        line(r.updated, 'Eintrag wird aktualisiert oder ergänzt', 'Einträge werden aktualisiert oder ergänzt'),
        line(r.same, 'Eintrag ist schon vorhanden und bleibt, wie er ist', 'Einträge sind schon vorhanden und bleiben, wie sie sind'),
        line(r.trashed, 'Eintrag liegt im Papierkorb. Dort kannst du ihn zurückholen', 'Einträge liegen im Papierkorb. Dort kannst du sie zurückholen')),
      h('p', { class: 'hint' }, 'Es wird nichts gelöscht. Dein Master-Passwort bleibt gleich.'),
      h('div', { class: 'row end' }, nothing ? button('Fertig', () => close(), { kind: 'primary' })
        : [button('Abbrechen', () => close()), button('Importieren', () => close(true), { kind: 'primary' })]),
    ]);
    if (!ok || !S.key) { renderDetail(); return; }
    if (await tryChange((v) => { mergeVault(v, backup); })) { render(); toast('Import abgeschlossen'); }
  });
}

const backupDue = () => {
  const { backupAt } = S.record;
  return S.vault.items.some((i) => !i.deleted) && (!backupAt || Date.now() - Date.parse(backupAt) >= BACKUP_DAYS * DAY);
};
// Safari lässt keine Datei ohne Antippen speichern. Deshalb fragt die App beim Öffnen nach, sobald ein Monat um ist.
function backupReminder() {
  if (!backupDue() || Date.now() < (S.settings.remindAfter ?? 0)) return;
  const { backupAt } = S.record;
  modal('Zeit für die monatliche Sicherung', (close) => h('div', { class: 'stack' },
    h('p', {}, backupAt ? `Die letzte Sicherung ist vom ${formatDate(backupAt)}.` : 'Es gibt noch keine Sicherung deiner Passwörter.'),
    h('p', {}, 'Tippe auf „Jetzt sichern“ und dann auf „In Dateien sichern“. Die Datei ist verschlüsselt.'),
    button('Jetzt sichern', () => { makeBackup(); close(); }, { ico: 'save', kind: 'primary big' }),
    button('Morgen erinnern', () => { saveSettings({ remindAfter: Date.now() + DAY }); close(); }, { kind: 'link' })));
}

// ---------- Hauptansicht ----------

let sidebar; let list; let detail; let search;

function mainScreen() {
  document.body.dataset.screen = 'main';
  document.body.dataset.pane = 'list';
  sidebar = h('nav', { class: 'sidebar', 'aria-label': 'Bereiche' });
  list = h('div', { class: 'items' });
  detail = h('section', { class: 'detail' });
  search = h('input', {
    type: 'search', placeholder: 'Suchen', 'aria-label': 'Tresor durchsuchen', autocomplete: 'off', autocorrect: 'off',
    value: S.query, oninput: () => { S.query = search.value; renderList(); },
  });
  root.replaceChildren(h('div', { class: 'shell' },
    sidebar,
    h('div', { class: 'scrim', onclick: () => drawer(false) }),
    h('section', { class: 'list' },
      h('header', { class: 'bar' },
        iconButton('menu', 'Bereiche anzeigen', () => drawer(true), { class: 'iconbtn menubtn' }),
        h('div', { class: 'searchwrap' }, icon('search'), search),
        iconButton('plus', 'Neuer Eintrag', () => guard(chooseType), { class: 'iconbtn add' })),
      list),
    detail));
  render();
}
const drawer = (open) => { document.body.classList.toggle('drawer', open); };

function render() {
  if (!S.vault) return;
  renderSidebar(); renderList(); renderDetail();
}

// Fragt nach, bevor ungespeicherte Eingaben verloren gehen.
async function guard(next) {
  if (S.edit?.dirty && !await confirmDialog('Änderungen verwerfen?', 'Du hast diesen Eintrag noch nicht gespeichert.', 'Verwerfen', { danger: true })) return;
  if (S.edit) await endEdit();
  next();
}
async function endEdit() {
  S.edit = null;
  if (S.vault?.draft) await tryChange((v) => { delete v.draft; }, null, { counts: false });
}

const active = () => S.vault.items.filter((i) => !i.deleted);

function weakReport() {
  const byPw = new Map();
  const logins = active().filter((i) => i.type === 'login' && i.fields.password);
  for (const i of logins) byPw.set(i.fields.password, (byPw.get(i.fields.password) ?? 0) + 1);
  const report = new Map();
  for (const i of logins) {
    const n = byPw.get(i.fields.password);
    const parts = [];
    if (n > 1) parts.push(`${n}-mal verwendet`);
    if (strength(i.fields.password).level < 2) parts.push('Schwaches Passwort');
    if (parts.length) report.set(i.id, parts.join(', '));
  }
  return report;
}

const VIEWS = {
  all: ['Alle Einträge', 'all'], fav: ['Favoriten', 'star'], login: [TYPES.login.plural, 'login'], card: [TYPES.card.plural, 'card'],
  identity: [TYPES.identity.plural, 'identity'], note: [TYPES.note.plural, 'note'], trash: ['Papierkorb', 'trash'], check: ['Passwort-Check', 'health'],
};
const viewTitle = () => VIEWS[S.view]?.[0] ?? S.vault.folders.find((f) => f.id === S.view)?.name ?? 'Alle Einträge';

function inView(view) {
  if (view === 'trash') return S.vault.items.filter((i) => i.deleted);
  if (view === 'fav') return active().filter((i) => i.fav);
  if (view in TYPES) return active().filter((i) => i.type === view);
  if (view === 'check') { const r = weakReport(); return active().filter((i) => r.has(i.id)); }
  if (view === 'all') return active();
  return active().filter((i) => i.folder === view);
}

function renderSidebar() {
  const entry = (id, label, ico) => h('button', {
    type: 'button', class: 'nav', 'aria-current': S.view === id ? 'true' : undefined,
    onclick: () => guard(() => {
      S.view = id; S.selected = null; S.query = ''; search.value = '';
      drawer(false); document.body.dataset.pane = 'list'; render();
    }),
  }, icon(ico), h('span', { class: 'grow' }, label), h('span', { class: 'count' }, inView(id).length || ''));
  const tool = (label, ico, fn) => h('button', { type: 'button', class: 'nav', onclick: () => { drawer(false); fn(); } }, icon(ico), h('span', { class: 'grow' }, label));
  const views = (...ids) => ids.map((id) => entry(id, ...VIEWS[id]));
  sidebar.replaceChildren(
    h('div', { class: 'brand' }, h('img', { src: 'icon-192.png', alt: '' }), 'Mein Tresor'),
    h('div', { class: 'navs' },
      views('all', 'fav'),
      h('h3', {}, 'Arten'), views('login', 'card', 'identity', 'note'),
      h('h3', {}, 'Ordner', iconButton('plus', 'Neuer Ordner', async () => { if (await newFolder()) renderSidebar(); })),
      S.vault.folders.length ? S.vault.folders.map((f) => entry(f.id, f.name, 'folder')) : h('p', { class: 'none' }, 'Noch keine Ordner'),
      h('h3', {}, 'Werkzeuge'),
      tool('Passwort erzeugen', 'dice', () => generatorDialog()),
      views('check', 'trash')),
    h('div', { class: 'navfoot' }, tool('Einstellungen', 'gear', settingsDialog), tool('Sperren', 'lock', lock)),
  );
}

async function nameDialog(title, value = '') {
  return modal(title, (close) => {
    const input = textInput({ id: 'fname', value, maxlength: 60, autocapitalize: 'sentences' });
    return h('form', { class: 'stack', onsubmit: (e) => { e.preventDefault(); if (input.value.trim()) close(input.value.trim()); } },
      h('label', { for: 'fname' }, 'Name'), input,
      h('div', { class: 'row end' }, button('Abbrechen', () => close()), h('button', { class: 'btn primary' }, 'Speichern')));
  });
}
async function newFolder() {
  const name = await nameDialog('Neuer Ordner');
  if (!name) return null;
  const id = crypto.randomUUID();
  return await tryChange((v) => {
    v.folders.push({ id, name });
    v.folders.sort((a, b) => a.name.localeCompare(b.name, 'de'));
  }) ? id : null;
}

function subtitle(i) {
  const f = i.fields;
  if (i.type === 'login') return f.username || f.url || '';
  if (i.type === 'card') return f.number ? `•••• ${f.number.replace(/\s/g, '').slice(-4)}` : f.holder || '';
  if (i.type === 'identity') return f.fullname || '';
  return (i.notes || '').split('\n')[0];
}

function backupHint() {
  const { changes = 0, backupAt } = S.record;
  if (!changes || !S.vault.items.length) return null;
  const old = backupAt && Date.now() - Date.parse(backupAt) > BACKUP_DAYS * DAY;
  if (backupAt && !old && changes < 5) return null;
  return h('div', { class: 'banner' },
    h('p', {}, backupAt ? `${changes} ${changes === 1 ? 'Änderung ist' : 'Änderungen sind'} noch nicht gesichert.` : 'Es gibt noch keine Sicherung. Geht das iPad verloren, sind sonst auch die Passwörter weg.'),
    button('Jetzt sichern', makeBackup, { ico: 'save', kind: 'primary' }));
}

function renderList() {
  if (!S.vault) return;
  const q = S.query.trim().toLocaleLowerCase('de');
  const report = S.view === 'check' ? weakReport() : null;
  // Geheime Felder werden bewusst nicht durchsucht.
  const text = (i) => [i.name, i.notes, ...TYPES[i.type].fields.filter(([, , k]) => k !== 'secret').map(([k]) => i.fields[k])].join('\n').toLocaleLowerCase('de');
  const items = inView(S.view).filter((i) => !q || text(i).includes(q))
    .sort((a, b) => a.name.localeCompare(b.name, 'de', { sensitivity: 'base', numeric: true }));
  const folder = S.vault.folders.find((f) => f.id === S.view);
  list.replaceChildren(...[
    backupHint(),
    h('div', { class: 'listhead' }, h('h1', {}, viewTitle()),
      folder && iconButton('edit', 'Ordner umbenennen', async () => {
        const name = await nameDialog('Ordner umbenennen', folder.name);
        if (name && await tryChange((v) => { v.folders.find((f) => f.id === folder.id).name = name; })) render();
      }),
      folder && iconButton('trash', 'Ordner löschen', async () => {
        if (!await confirmDialog('Ordner löschen?', `„${folder.name}“ wird gelöscht. Die Einträge darin bleiben erhalten.`, 'Löschen', { danger: true })) return;
        if (await tryChange((v) => {
          v.folders = v.folders.filter((f) => f.id !== folder.id);
          v.items.forEach((i) => { if (i.folder === folder.id) i.folder = ''; });
        })) { S.view = 'all'; render(); }
      }),
      S.view === 'trash' && items.length > 0 && button('Leeren', async () => {
        if (!await confirmDialog('Papierkorb leeren?', 'Die Einträge werden endgültig gelöscht.', 'Endgültig löschen', { danger: true })) return;
        if (await tryChange((v) => { v.items = v.items.filter((i) => !i.deleted); })) { S.selected = null; render(); }
      }, { kind: 'link' })),
    S.view === 'trash' && h('p', { class: 'none' }, `Gelöschte Einträge verschwinden nach ${TRASH_DAYS} Tagen endgültig.`),
    ...items.map((i) => h('button', {
      type: 'button', class: 'item', 'aria-current': S.selected === i.id ? 'true' : undefined,
      onclick: () => guard(() => { S.selected = i.id; document.body.dataset.pane = 'detail'; renderList(); renderDetail(); }),
    },
    h('span', { class: `avatar t-${i.type}` }, i.type === 'login' ? ([...i.name][0] ?? '?').toUpperCase() : icon(i.type)),
    h('span', { class: 'grow' }, h('b', {}, i.name), h('small', { class: report ? 'bad' : '' }, report?.get(i.id) ?? subtitle(i))),
    i.fav && icon('star'))),
    !items.length && h('div', { class: 'empty' }, h('p', {}, q ? `Nichts gefunden für „${S.query.trim()}“.`
      : S.view === 'check' ? 'Alles gut. Kein Passwort ist schwach oder doppelt verwendet.'
        : S.view === 'trash' ? 'Der Papierkorb ist leer.' : 'Hier ist noch nichts gespeichert.'),
    !q && !['check', 'trash'].includes(S.view) && button('Neuen Eintrag anlegen', () => guard(chooseType), { ico: 'plus', kind: 'primary' })),
  ].filter(Boolean));
}

async function copy(text, label) {
  try {
    await navigator.clipboard.writeText(text);
    toast(`${label} kopiert`);
  } catch (e) {
    console.error(e);
    toast('Kopieren hat nicht geklappt.', 'error');
  }
}

function safeUrl(value) {
  try {
    const u = new URL(/^[a-z][a-z\d+.-]*:/i.test(value) && !/^[^/]+:\d+(\/|$)/.test(value) ? value : `https://${value}`);
    return ['http:', 'https:'].includes(u.protocol) ? u.href : null;
  } catch { return null; }
}

function valueRow(label, value, kind) {
  let shown = kind !== 'secret';
  const out = h('div', { class: 'value' });
  const paint = () => {
    out.replaceChildren(!shown ? '••••••••••' : kind === 'secret' ? colored(value) : value);
    if (eye) eye.setAttribute('aria-pressed', shown);
  };
  const eye = kind === 'secret' && iconButton('eye', `${label} anzeigen oder verbergen`, () => { shown = !shown; paint(); });
  paint();
  const url = kind === 'url' && safeUrl(value);
  return h('div', { class: 'field' },
    h('div', { class: 'grow' }, h('div', { class: 'label' }, label), out),
    eye,
    url && h('a', { class: 'iconbtn', href: url, target: '_blank', rel: 'noopener noreferrer', 'aria-label': 'Webseite öffnen', title: 'Webseite öffnen' }, icon('open')),
    iconButton('copy', `${label} kopieren`, () => copy(value, label)));
}

function renderDetail() {
  if (S.edit) { renderEditor(); return; }
  const back = iconButton('back', 'Zurück zur Liste', () => { document.body.dataset.pane = 'list'; }, { class: 'iconbtn backbtn' });
  const i = S.vault.items.find((x) => x.id === S.selected);
  if (!i) {
    document.body.dataset.pane = 'list';
    detail.replaceChildren(h('div', { class: 'placeholder' }, icon('lock'), h('p', {}, 'Wähle links einen Eintrag aus.')));
    return;
  }
  const update = (fn) => tryChange((v) => fn(v.items.find((x) => x.id === i.id), v)).then((ok) => { if (ok) render(); return ok; });
  const folder = S.vault.folders.find((f) => f.id === i.folder);
  const rows = TYPES[i.type].fields.filter(([k]) => i.fields[k]).map(([k, label, kind]) => valueRow(label, i.fields[k], kind));
  const pw = i.type === 'login' && i.fields.password;
  detail.replaceChildren(
    h('header', { class: 'bar' }, back, h('span', { class: 'grow' }),
      i.deleted ? [
        button('Wiederherstellen', () => update((x) => { delete x.deleted; }), { ico: 'refresh' }),
        button('Endgültig löschen', async () => {
          if (await confirmDialog('Endgültig löschen?', `„${i.name}“ lässt sich danach nicht mehr zurückholen.`, 'Löschen', { danger: true })) {
            update((x, v) => { v.items = v.items.filter((y) => y !== x); });
          }
        }, { kind: 'danger', ico: 'trash' }),
      ] : [
        iconButton('star', i.fav ? 'Aus Favoriten entfernen' : 'Zu Favoriten', () => update((x) => { x.fav = !x.fav; }), { 'aria-pressed': String(!!i.fav) }),
        iconButton('trash', 'In den Papierkorb', async () => {
          if (await confirmDialog('Eintrag löschen?', `„${i.name}“ kommt für ${TRASH_DAYS} Tage in den Papierkorb.`, 'Löschen', { danger: true })
            && await update((x) => { x.deleted = new Date().toISOString(); })) toast('In den Papierkorb verschoben');
        }),
        button('Bearbeiten', () => startEdit(i), { ico: 'edit', kind: 'primary' }),
      ]),
    h('div', { class: 'scroll' },
      h('div', { class: 'title' }, h('span', { class: `avatar big t-${i.type}` }, i.type === 'login' ? ([...i.name][0] ?? '?').toUpperCase() : icon(i.type)),
        h('div', {}, h('h1', {}, i.name), h('p', {}, TYPES[i.type].label, folder && ` in ${folder.name}`))),
      rows.length > 0 && h('div', { class: 'group' }, rows),
      pw && strength(pw).level < 2 && h('p', { class: 'warn' }, 'Dieses Passwort ist leicht zu erraten. Ändere es am besten auf der Webseite und dann hier.'),
      i.notes && h('div', { class: 'group' }, valueRow('Notizen', i.notes)),
      i.history?.length > 0 && h('details', { class: 'group history' }, h('summary', {}, `Frühere Passwörter (${i.history.length})`),
        i.history.map((x) => valueRow(`Bis ${formatDate(x.at, true)}`, x.pw, 'secret'))),
      h('p', { class: 'meta' }, `Geändert am ${formatDate(i.updated, true)}. Angelegt am ${formatDate(i.created, true)}.`)));
}

// ---------- Bearbeiten ----------

function chooseType() {
  modal('Was möchtest du speichern?', (close) => h('div', { class: 'types' }, Object.entries(TYPES).map(([type, t]) =>
    h('button', { type: 'button', class: 'typebtn', onclick: () => {
      close();
      startEdit({
        type, name: '', fav: S.view === 'fav', folder: S.vault.folders.some((f) => f.id === S.view) ? S.view : '', fields: {}, notes: '',
      }, true);
    } }, icon(type), t.label))));
}

function startEdit(item, isNew = false) {
  S.edit = { item: structuredClone(item), isNew, dirty: false };
  document.body.dataset.pane = 'detail';
  renderDetail();
  if (isNew) document.getElementById('f-name')?.focus();
}

function renderEditor() {
  const { item, isNew } = S.edit;
  const type = TYPES[item.type];
  const set = (fn) => (v) => { fn(v); S.edit.dirty = true; };
  const field = ([key, label, kind]) => {
    const id = `f-${key}`;
    const oninput = set((v) => { item.fields[key] = v; });
    let control;
    if (kind === 'secret') {
      const s = secretInput({ id, value: item.fields[key], oninput });
      if (key === 'password') {
        s.el.append(iconButton('dice', 'Passwort erzeugen', async () => {
          const pw = await generatorDialog(true);
          if (pw && S.edit) { s.input.value = pw; oninput(pw); s.reveal(true); }
        }));
      }
      control = s.el;
    } else if (kind === 'multi') control = h('textarea', { id, rows: 3, value: item.fields[key] ?? '', oninput: (e) => oninput(e.target.value) });
    else control = textInput({ id, value: item.fields[key] ?? '', inputmode: { url: 'url', email: 'email', phone: 'tel' }[key], oninput: (e) => oninput(e.target.value) });
    return [h('label', { for: id }, label), control];
  };
  const folderSelect = h('select', { id: 'f-folder', onchange: async () => {
    if (folderSelect.value === '+') {
      const id = await newFolder();
      if (!S.edit) return;
      if (id) { item.folder = id; S.edit.dirty = true; }
      renderSidebar(); fillFolders();
    } else set((v) => { item.folder = v; })(folderSelect.value);
  } });
  const fillFolders = () => {
    folderSelect.replaceChildren(
      h('option', { value: '' }, 'Kein Ordner'), ...S.vault.folders.map((f) => h('option', { value: f.id }, f.name)), h('option', { value: '+' }, 'Neuer Ordner …'));
    folderSelect.value = item.folder || '';
  };
  fillFolders();
  const error = h('p', { class: 'error', role: 'alert' });
  let saving = false;
  const save = async (e) => {
    e.preventDefault();
    if (saving) return;
    item.name = item.name.trim();
    if (!item.name) { error.textContent = 'Bitte gib einen Namen ein, zum Beispiel „Amazon“.'; document.getElementById('f-name').focus(); return; }
    saving = true;
    const id = isNew ? crypto.randomUUID() : item.id;
    const ok = await tryChange((v) => {
      const now = new Date().toISOString();
      delete v.draft;
      const old = v.items.find((x) => x.id === id);
      const next = { ...item, id, created: old?.created ?? now, updated: now };
      if (old?.fields.password && old.fields.password !== next.fields.password) {
        next.history = [{ pw: old.fields.password, at: now }, ...(old.history ?? [])].slice(0, 5);
      }
      if (old) v.items[v.items.indexOf(old)] = next; else v.items.push(next);
    });
    saving = false;
    if (!ok || !S.vault) return;
    S.edit = null; S.selected = id;
    if (!inView(S.view).some((x) => x.id === id)) S.view = 'all';
    render();
    toast('Gespeichert');
  };
  detail.replaceChildren(h('form', { class: 'editor', onsubmit: save },
    h('header', { class: 'bar' },
      button('Abbrechen', () => guard(renderDetail)), h('span', { class: 'grow' }),
      h('button', { class: 'btn primary' }, icon('check'), h('span', {}, 'Speichern'))),
    h('div', { class: 'scroll' },
      h('h1', {}, isNew ? `${type.label} anlegen` : 'Eintrag bearbeiten'), error,
      h('label', { for: 'f-name' }, 'Name'),
      textInput({ id: 'f-name', value: item.name, autocapitalize: 'sentences', oninput: (e) => set((v) => { item.name = v; })(e.target.value) }),
      type.fields.map(field),
      h('label', { for: 'f-notes' }, item.type === 'note' ? 'Notiz' : 'Notizen'),
      h('textarea', { id: 'f-notes', rows: item.type === 'note' ? 12 : 4, value: item.notes ?? '', oninput: (e) => set((v) => { item.notes = v; })(e.target.value) }),
      h('label', { for: 'f-folder' }, 'Ordner'), folderSelect,
      h('label', { class: 'checkrow' }, h('input', { type: 'checkbox', checked: !!item.fav, onchange: (e) => set((v) => { item.fav = v; })(e.target.checked) }), h('span', {}, 'Als Favorit markieren')))));
}

// ---------- Generator ----------

function generatorDialog(forField = false) {
  const o = { mode: 'password', length: 16, upper: true, lower: true, digits: true, symbols: true, words: 6 };
  return modal('Passwort erzeugen', (close) => {
    let current;
    const out = h('div', { class: 'genout' });
    const opts = h('div', { class: 'stack' });
    const roll = () => {
      current = o.mode === 'password' ? generatePassword(o) : generatePassphrase(o);
      out.replaceChildren(colored(current));
    };
    const slider = (key, label, min, max) => {
      const num = h('b', {}, o[key]);
      return h('label', { class: 'slider' }, h('span', {}, label, ' ', num),
        h('input', { type: 'range', min, max, value: o[key], oninput: (e) => { o[key] = +e.target.value; num.textContent = o[key]; roll(); } }));
    };
    const toggle = (key, label) => h('label', { class: 'checkrow' }, h('input', { type: 'checkbox', checked: o[key], onchange: (e) => {
      o[key] = e.target.checked;
      if (!(o.upper || o.lower || o.digits || o.symbols)) { o[key] = true; e.target.checked = true; }
      roll();
    } }), h('span', {}, label));
    const mode = (m, label) => h('button', { type: 'button', 'aria-pressed': String(o.mode === m), onclick: () => { o.mode = m; paint(); } }, label);
    const seg = h('div', { class: 'segment' });
    const paint = () => {
      seg.replaceChildren(mode('password', 'Zeichen'), mode('phrase', 'Merkbare Wörter'));
      opts.replaceChildren(...(o.mode === 'password'
        ? [slider('length', 'Länge', 8, 64), toggle('upper', 'Großbuchstaben (A–Z)'), toggle('lower', 'Kleinbuchstaben (a–z)'), toggle('digits', 'Ziffern (2–9)'), toggle('symbols', 'Sonderzeichen (!@#$)')]
        : [slider('words', 'Anzahl Wörter', 4, 10)]));
      roll();
    };
    paint();
    return h('div', { class: 'stack' }, seg, out,
      h('div', { class: 'row' }, button('Neu würfeln', roll, { ico: 'refresh' }), button('Kopieren', () => copy(current, 'Passwort'), { ico: 'copy' })),
      opts, forField && button('Dieses Passwort verwenden', () => close(current), { kind: 'primary big' }));
  });
}

// ---------- Einstellungen ----------

// Fragt das Master-Passwort ab und liefert den Tresorschlüssel.
function askMaster(title, text) {
  return modal(title, (close) => {
    const pw = secretInput({ id: 'askpw', masterPassword: true });
    const error = h('p', { class: 'error', role: 'alert' });
    const go = h('button', { class: 'btn primary' }, h('span', {}, 'Weiter'));
    return h('form', { class: 'stack', onsubmit: (e) => {
      e.preventDefault();
      if (go.disabled) return;
      busy(go, 'Wird geprüft …', async () => {
        try { close(await C.unwrap(S.record, 'password', pw.input.value)); } catch { error.textContent = 'Das Master-Passwort stimmt nicht.'; }
      });
    } }, h('p', {}, text), h('label', { for: 'askpw' }, 'Master-Passwort'), pw.el, error,
    h('div', { class: 'row end' }, button('Abbrechen', () => close()), go));
  });
}

async function changePassword() {
  const raw = await askMaster('Master-Passwort ändern', 'Gib zuerst dein bisheriges Master-Passwort ein.');
  if (!raw || !S.key) return;
  await modal('Neues Master-Passwort', (close) => [
    h('p', { class: 'hint' }, 'Ältere Sicherungen öffnest du weiterhin mit dem alten Passwort. Erstelle danach eine neue Sicherung.'),
    newPasswordForm('Speichern', (pw, btn) => busy(btn, 'Wird gespeichert …', async () => {
      if (await tryChange(null, { password: await C.wrap(raw, 'password', pw) })) { close(); toast('Master-Passwort geändert'); renderList(); }
    }))]);
}

async function changeRecovery() {
  const raw = await askMaster('Neuer Notfallcode', 'Der bisherige Notfallcode wird ungültig. Ältere Sicherungen behalten ihren alten Code.');
  if (!raw || !S.key) return;
  const code = C.newRecoveryCode();
  await modal('Dein neuer Notfallcode', (close) => {
    const go = button('Aufgeschrieben und übernehmen', () => busy(go, 'Wird gespeichert …', async () => {
      if (await tryChange(null, { recovery: await C.wrap(raw, 'recovery', code) })) { close(); toast('Neuer Notfallcode gilt ab jetzt'); renderList(); }
    }), { kind: 'primary big' });
    return h('div', { class: 'stack' }, h('p', {}, 'Schreib den Code auf Papier ab. Er gilt erst, wenn du unten bestätigst.'), recoveryBox(code), go);
  });
}

async function togglePasskey() {
  if (S.record.passkey) {
    if (await tryChange(null, { passkey: undefined }, { counts: false })) toast('Touch ID und Face ID sind ausgeschaltet');
    return;
  }
  const raw = await askMaster('Touch ID oder Face ID einrichten', 'Bestätige mit deinem Master-Passwort. Danach fragt das iPad zweimal nach deinem Finger oder Gesicht.');
  if (!raw || !S.key) return;
  await modal('Touch ID oder Face ID', (close) => {
    const error = h('p', { class: 'error', role: 'alert' });
    let id;
    // Safari verlangt für jeden Schritt ein eigenes Antippen.
    const go = button('Schritt 1: Passkey anlegen', async () => {
      error.textContent = '';
      try {
        if (!id) {
          id = await passkey.register();
          go.querySelector('span').textContent = 'Schritt 2: Bestätigen';
          return;
        }
        const box = { id, ...await C.wrapWithPrf(raw, await passkey.evaluate(id)) };
        if (await tryChange(null, { passkey: box }, { counts: false })) { close(); toast('Eingerichtet'); }
      } catch (e) {
        console.error(e);
        error.textContent = e.message === 'prf-unsupported'
          ? 'Dieses iPad unterstützt das noch nicht. Nötig ist iPadOS 18 oder neuer. Dein Master-Passwort funktioniert wie bisher.'
          : 'Das hat nicht geklappt. Dein Master-Passwort funktioniert wie bisher.';
      }
    }, { ico: 'finger', kind: 'primary big' });
    return h('div', { class: 'stack' }, h('p', {}, 'Merke dir dein Master-Passwort trotzdem gut. Du brauchst es für Sicherungen und auf einem neuen iPad.'), error, go);
  });
}

async function deleteVault() {
  if (!await askMaster('Tresor löschen', 'Alle Einträge auf diesem iPad werden endgültig gelöscht. Bestätige mit deinem Master-Passwort.') || !S.key) return;
  if (!await confirmDialog('Wirklich alles löschen?', 'Ohne Sicherung gibt es keinen Weg zurück.', 'Alles löschen', { danger: true })) return;
  await queue;
  S.edit = null;
  try { await store.clearAll(); location.reload(); } catch (e) { saveFailed(e); }
}

async function settingsDialog() {
  const [touch, persisted, offline] = await Promise.all([
    passkey.available(), navigator.storage?.persisted?.().catch(() => false), offlineReady()]);
  if (!S.key) return;
  modal('Einstellungen', (close) => {
    const run = (fn) => async () => { close(); await fn(); };
    const select = (id, label, value, options, onchange) => h('div', { class: 'setting' }, h('label', { for: id }, label),
      h('select', { id, onchange: (e) => onchange(e.target.value) }, options.map(([v, l]) => h('option', { value: v, selected: v === value }, l))));
    return h('div', { class: 'stack settings' },
      h('h3', {}, 'Sicherung'),
      h('p', {}, S.record.backupAt ? `Letzte Sicherung: ${formatDate(S.record.backupAt, true)}. Seitdem geändert: ${S.record.changes ?? 0}.` : 'Es gibt noch keine Sicherung.'),
      h('p', { class: 'hint' }, 'Die Datei ist verschlüsselt. Speichere sie über „In Dateien sichern“, am besten in iCloud Drive. Die App erinnert dich einmal im Monat daran.'),
      h('div', { class: 'row' }, button('Sicherung erstellen', () => { const p = makeBackup(); close(); return p; }, { ico: 'save', kind: 'primary' }), button('Sicherung importieren', () => { importBackup(); close(); }, { ico: 'refresh' })),
      h('h3', {}, 'Sicherheit'),
      select('s-lock', 'Automatisch sperren', String(S.settings.lockAfter), [['0', 'Sofort beim Verlassen'], ['1', 'Nach 1 Minute'], ['5', 'Nach 5 Minuten'], ['15', 'Nach 15 Minuten'], ['60', 'Nach 1 Stunde']], (v) => saveSettings({ lockAfter: +v })),
      (touch || S.record.passkey) && button(S.record.passkey ? 'Touch ID / Face ID ausschalten' : 'Touch ID / Face ID einrichten', run(togglePasskey), { ico: 'finger' }),
      button('Master-Passwort ändern', run(changePassword), { ico: 'lock' }),
      button('Neuen Notfallcode erstellen', run(changeRecovery), { ico: 'note' }),
      h('h3', {}, 'Darstellung'),
      select('s-text', 'Schriftgröße', S.settings.textSize, [['normal', 'Normal'], ['large', 'Groß'], ['xlarge', 'Sehr groß']], (v) => saveSettings({ textSize: v })),
      h('h3', {}, 'Status'),
      h('p', {}, offline ? 'Die App ist vollständig auf dem Gerät und läuft ohne Internet.' : 'Die App ist noch nicht vollständig geladen. Öffne sie einmal mit Internet.'),
      h('p', {}, persisted ? 'Der Speicher ist gegen automatisches Aufräumen geschützt.' : 'Das Gerät hat den Speicher nicht dauerhaft zugesagt. Mach deshalb regelmäßig eine Sicherung.'),
      h('p', { class: 'warn' }, 'Wenn du die App vom Home-Bildschirm löschst, löschst du auch den Tresor. Mach vorher eine Sicherung.'),
      button('Tresor auf diesem Gerät löschen', run(deleteVault), { ico: 'trash', kind: 'danger' }));
  }, { wide: true });
}

async function offlineReady() {
  try {
    const reg = await navigator.serviceWorker?.getRegistration();
    return !!reg?.active;
  } catch { return false; }
}

// ---------- Start ----------

async function start() {
  if (window.top !== window.self) return;
  if (!window.isSecureContext || !window.crypto?.subtle) {
    screen(h('h1', {}, 'So kann die App nicht starten'), h('p', {}, 'Mein Tresor muss über eine Adresse geöffnet werden, die mit https:// beginnt.'));
    return;
  }
  navigator.serviceWorker?.register('sw.js').catch((e) => console.error(e));
  try {
    S.record = await store.load('record') ?? null;
    Object.assign(S.settings, await store.load('settings'));
  } catch (e) {
    console.error(e);
    screen(h('h1', {}, 'Der Speicher ist nicht erreichbar'), h('p', {}, 'Schließe die App ganz und öffne sie noch einmal. Im privaten Modus von Safari funktioniert sie nicht.'));
    return;
  }
  applySettings();
  if (S.record) lockScreen(); else if (standalone) welcomeScreen(); else installScreen();
}
start();
