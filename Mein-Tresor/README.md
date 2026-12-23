# Mein Tresor

Ein Offline-Passwort-Manager für das iPad, gebaut als Web-App für den Home-Bildschirm.
Aufbau und Funktionen orientieren sich an Bitwarden.

Alle Einträge liegen verschlüsselt auf dem Gerät. Es gibt keinen Server mit Daten und kein
Konto. Nach dem ersten Start läuft die App ohne Internet.

> Entstanden als „vibecoded“ Projekt: Die Anwendung wurde im Dialog mit einer KI
> (Claude) entworfen und programmiert. Die Verschlüsselung wurde nicht unabhängig geprüft.

## Funktionen

- **Einträge**: Zugangsdaten, Karten, Identitäten und sichere Notizen, mit Ordnern,
  Favoriten, Suche und Papierkorb (30 Tage).
- **Passwort-Generator** für zufällige Zeichen oder Wörter und ein **Passwort-Check**.
- **Entsperren** mit Master-Passwort oder, ab iPadOS 18, mit Touch ID / Face ID.
  Ein Notfallcode hilft, wenn das Master-Passwort vergessen wurde.
- **Automatische Sperre** nach einstellbarer Zeit.
- **Sicherung** als verschlüsselte Datei. Die App erinnert nach 30 Tagen an die nächste.
- **Import mit Abgleich**: Vorhandenes wird übersprungen, bei zwei Fassungen gilt die neuere.
  Der Import löscht nichts.

## Aufs iPad bringen

1. Den Inhalt des Ordners `app/` über HTTPS bereitstellen, zum Beispiel mit
   [Netlify Drop](https://app.netlify.com/drop). Die Datei `_headers` enthält
   Sicherheitseinstellungen für Netlify.
2. Die Adresse auf dem iPad in Safari öffnen und den angezeigten Schritten zum
   Home-Bildschirm folgen.
3. Die App beim ersten Mal noch mit Internet vom Home-Bildschirm starten und den Tresor dort anlegen.

Zum Ausprobieren am Rechner: `python -m http.server 8430 -d app` und dann
`http://localhost:8430` öffnen. Ein Doppelklick auf `index.html` reicht nicht.

## Sicherheit

- Ein zufälliger Schlüssel verschlüsselt den Tresor mit AES-256-GCM. Er ist mit dem
  Master-Passwort und dem Notfallcode geschützt (PBKDF2-HMAC-SHA256, 600.000 Runden).
- Die App nutzt nur die im Browser eingebaute Kryptografie (WebCrypto) und keine fremden
  Bibliotheken.
- Ohne Master-Passwort und ohne Notfallcode sind die Daten verloren. Unter „Master-Passwort
  vergessen?“ lässt sich der Tresor dann löschen und neu anlegen.
- Wer die bereitgestellten Dateien ändern kann, kann auch die App verändern. Das Konto beim
  Anbieter sollte deshalb gut geschützt sein.
- **Bitte keine Sicherungsdateien in ein Repository hochladen.**

## Aufbau

| Datei in `app/` | Aufgabe |
|---|---|
| `index.html`, `app.css` | Grundgerüst und Gestaltung |
| `app.js` | Ansichten, Einstellungen, Sicherung und Import |
| `ui.js` | Bausteine der Oberfläche |
| `crypto.js` | Verschlüsselung, Notfallcode, Format der Sicherungsdatei |
| `store.js` | Speichern auf dem Gerät (IndexedDB) |
| `merge.js` | Abgleich beim Import |
| `password.js`, `words.js` | Passwort-Generator, Stärke-Schätzung und Wortliste ([dys2p](https://github.com/dys2p/wordlists-de), CC0) |
| `passkey.js` | Entsperren mit Touch ID / Face ID |
| `sw.js` | Offline-Betrieb |
| `manifest.webmanifest`, `icon-*.png` | Name und Symbole für den Home-Bildschirm |

Nach jeder Änderung an einer Datei die `VERSION` in `app/sw.js` erhöhen, sonst lädt das iPad
die neue Fassung nicht.

## Grenzen

- Kein automatisches Ausfüllen in anderen Apps oder Webseiten. Passwörter werden kopiert.
- Keine Synchronisation zwischen Geräten. Übertragen wird per Sicherungsdatei.
- Wird die App vom Home-Bildschirm gelöscht, ist auch der Tresor weg.
- Bisher in Chrome in iPad-Größe getestet, nicht auf einem echten iPad.
