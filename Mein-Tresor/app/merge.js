// Abgleich beim Import: führt die Einträge einer Sicherung mit dem Tresor zusammen.
//
// - Gleicher Eintrag (gleiche Kennung): Die neuere Fassung gewinnt.
// - Gleicher Inhalt unter anderer Kennung: wird übersprungen.
// - Gleiches Konto unter anderer Kennung: wird zu einem Eintrag vereint, das ältere Passwort
//   bleibt unter „Frühere Passwörter“ erhalten.
// - Alles andere ist neu. Der Import löscht nie etwas.
const HISTORY = 5;
const norm = (s) => (s ?? '').trim().toLocaleLowerCase('de');
const time = (s) => Date.parse(s) || 0;

const content = (i) => JSON.stringify([
  i.type, norm(i.name), (i.notes ?? '').trim(),
  Object.entries(i.fields).filter(([, v]) => v).sort(([a], [b]) => (a < b ? -1 : 1)),
]);

function site(url) {
  const host = norm(url).replace(/^[a-z][a-z\d+.-]*:\/\//, '').split(/[/?#]/)[0];
  return host.replace(/^www\./, '');
}

// Woran sich dasselbe Konto erkennen lässt. Ohne eindeutiges Merkmal: null.
function account(i) {
  const f = i.fields;
  if (i.type === 'login' && norm(f.username)) return `login|${site(f.url) || norm(i.name)}|${norm(f.username)}`;
  if (i.type === 'card' && f.number?.replace(/\D/g, '')) return `card|${f.number.replace(/\D/g, '')}`;
  return null;
}

function mergeHistory(winner, loser) {
  const all = [...(winner.history ?? []), ...(loser.history ?? [])];
  if (loser.fields.password) all.push({ pw: loser.fields.password, at: winner.updated });
  const seen = new Set([winner.fields.password]);
  return all.sort((a, b) => time(b.at) - time(a.at))
    .filter((x) => !seen.has(x.pw) && seen.add(x.pw)).slice(0, HISTORY);
}

// Vereint zwei getrennt angelegte Einträge desselben Kontos, ohne Angaben zu verlieren.
function combine(own, other) {
  const [winner, loser] = time(other.updated) > time(own.updated) ? [other, own] : [own, other];
  const fields = { ...winner.fields };
  for (const [k, v] of Object.entries(loser.fields)) if (!fields[k]) fields[k] = v;
  const a = (winner.notes ?? '').trim();
  const b = (loser.notes ?? '').trim();
  const notes = !b || a.includes(b) ? winner.notes : a ? `${a}\n\n${b}` : loser.notes;
  return {
    ...winner, id: own.id, created: own.created, folder: own.folder || other.folder, fav: own.fav || other.fav,
    fields, notes, history: mergeHistory({ ...winner, fields }, loser),
  };
}

// Ändert `vault` und meldet, was passiert ist.
export function mergeVault(vault, backup) {
  const result = { added: 0, updated: 0, same: 0, trashed: 0 };
  const folderName = new Map(backup.folders.map((f) => [f.id, f.name]));
  const folderFor = (id) => {
    if (!folderName.has(id)) return '';
    const known = vault.folders.find((f) => f.id === id) ?? vault.folders.find((f) => norm(f.name) === norm(folderName.get(id)));
    if (known) return known.id;
    vault.folders.push({ id, name: folderName.get(id) });
    vault.folders.sort((a, b) => a.name.localeCompare(b.name, 'de'));
    return id;
  };
  const put = (old, next) => { vault.items[vault.items.indexOf(old)] = next; };
  const withFolder = (i) => ({ ...i, folder: folderFor(i.folder) });

  const incoming = backup.items.filter((i) => !i.deleted);
  const ids = new Set(incoming.map((i) => i.id));
  const count = new Map();
  for (const i of incoming) { const k = account(i); if (k) count.set(k, (count.get(k) ?? 0) + 1); }

  // Zuerst alle Einträge mit bekannter Kennung, damit die übrigen gegen den neuen Stand geprüft werden.
  const rest = [];
  for (const item of incoming) {
    const own = vault.items.find((x) => x.id === item.id);
    if (!own) { rest.push(item); continue; }
    if (own.deleted) {
      if (time(item.updated) > time(own.deleted)) { put(own, withFolder(item)); result.updated++; } else result.trashed++;
    } else if (time(item.updated) > time(own.updated)) {
      const next = { ...withFolder(item), fav: own.fav || item.fav, history: mergeHistory(item, own) };
      put(own, next);
      if (content(own) === content(item)) result.same++; else result.updated++;
    } else result.same++;
  }

  for (const item of rest) {
    const live = vault.items.filter((x) => !x.deleted);
    if (live.some((x) => content(x) === content(item))) { result.same++; continue; }
    const key = account(item);
    const twins = key ? live.filter((x) => account(x) === key) : [];
    // Nur vereinen, wenn die Zuordnung auf beiden Seiten eindeutig ist.
    if (twins.length === 1 && count.get(key) === 1 && !ids.has(twins[0].id)) {
      const next = combine(twins[0], withFolder(item));
      const changed = content(next) !== content(twins[0]) || next.history.length !== (twins[0].history?.length ?? 0);
      put(twins[0], next);
      if (changed) result.updated++; else result.same++;
      continue;
    }
    vault.items.push(withFolder(item));
    result.added++;
  }
  return result;
}
