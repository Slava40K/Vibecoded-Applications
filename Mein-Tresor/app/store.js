// Lokaler Speicher (IndexedDB). Hier landet nur der bereits verschlüsselte Tresor.
let dbPromise;
function db() {
  dbPromise ??= new Promise((resolve, reject) => {
    const req = indexedDB.open('mein-tresor', 1);
    req.onupgradeneeded = () => req.result.createObjectStore('kv');
    req.onsuccess = () => {
      req.result.onclose = () => { dbPromise = undefined; };
      resolve(req.result);
    };
    req.onerror = () => { dbPromise = undefined; reject(req.error); };
  });
  return dbPromise;
}

export class ConflictError extends Error {}

export async function load(name) {
  const d = await db();
  return new Promise((resolve, reject) => {
    const req = d.transaction('kv').objectStore('kv').get(name);
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

export async function save(name, value) {
  const d = await db();
  return new Promise((resolve, reject) => {
    const tx = d.transaction('kv', 'readwrite', { durability: 'strict' });
    tx.objectStore('kv').put(value, name);
    tx.oncomplete = () => resolve();
    tx.onabort = tx.onerror = () => reject(tx.error);
  });
}

// Speichert den Tresor nur, wenn ihn seit dem Laden kein anderes Fenster geändert hat.
export async function saveRecord(record, expectedRev) {
  const d = await db();
  return new Promise((resolve, reject) => {
    let conflict = false;
    const tx = d.transaction('kv', 'readwrite', { durability: 'strict' });
    const kv = tx.objectStore('kv');
    const get = kv.get('record');
    get.onsuccess = () => {
      if (expectedRev !== null && get.result?.rev !== expectedRev) { conflict = true; tx.abort(); return; }
      kv.put(record, 'record');
    };
    tx.oncomplete = () => resolve();
    tx.onabort = () => reject(conflict ? new ConflictError() : tx.error);
  });
}

export async function clearAll() {
  const d = await db();
  return new Promise((resolve, reject) => {
    const tx = d.transaction('kv', 'readwrite', { durability: 'strict' });
    tx.objectStore('kv').clear();
    tx.oncomplete = () => resolve();
    tx.onabort = tx.onerror = () => reject(tx.error);
  });
}
