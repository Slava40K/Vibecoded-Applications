# Falz & Fehde

Ein Kartenduell für den Browser. Wesen aus gefaltetem und geschnittenem Papier treten auf einer
Schneidematte gegeneinander an. Du spielst gegen den Computer.

Das Spielgefühl orientiert sich an den Sammelkartenduellen um 2005: langsames Tempo, wenige
Ressourcen, verdeckte Karten, Opferbeschwörung und Verschmelzung, keine späteren
Beschwörungsarten. Name, Karten, Texte, Bilder, Spielfeld und Musik sind eigenständig entworfen.

> Entstanden als „vibecoded“ Projekt: Die Anwendung wurde im Dialog mit einer KI
> (Claude) entworfen und programmiert.

## Starten

`app/index.html` doppelklicken. Es gibt keine Installation, keinen Server und keine Verbindung nach außen.

## Was drin ist

- 51 Karten in vier Völkern (Tusche, Glut, Moos, Packpapier) und drei fertige Decks mit je 40 Karten
- Zugphasen, verdeckte Wesen mit Aufdeck-Effekt, Opfer, Fusionsstapel, Zauber, Fallen, Konter
- Reaktionsketten, bei denen das Letzte zuerst wirkt
- Computergegner, der nur nutzt, was er sehen darf
- Laufendes Duell wird im Browser gespeichert und lässt sich fortsetzen
- Rechner und Handy (Hochformat), Geräusche und Musik abschaltbar

Die Regeln stehen im Spiel unter „Regeln“.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `app/engine.js` | Regeln, ohne Bezug zur Oberfläche |
| `app/cards.js` | Karten und Decks |
| `app/ai.js` | Computergegner |
| `app/art.js` | Kartenbilder als SVG-Scherenschnitte |
| `app/sound.js` | Geräusche und Musik, live erzeugt |
| `app/ui.js`, `app/style.css` | Oberfläche |

Neue Karten kommen in `cards.js` dazu und brauchen ein Bild in `art.js`. Nutzt der Computer sie als
Zauber oder Falle, gehört eine Bewertung in `ai.js`. Ändern sich Karten oder Regeln, `SAVE_VERSION`
in `ui.js` erhöhen, weil Spielstände aus Startwert und Antworten nachgespielt werden.

## Tests

```
node --test tests/rules.test.js
node tests/simulation.js 100
```

Die Simulation lässt den Computer gegen sich selbst spielen, prüft nach jedem Ereignis, ob alle
Karten am richtigen Platz sind, und zeigt die Siegquoten der Decks.

## Vereinfachungen

- Während des Zusammenstoßes selbst kann nicht reagiert werden, nur bei der Ansage des Angriffs.
- Beim Ablegen am Handlimit lösen keine Effekte aus.

## Lizenzen

Schriften: Grenze Gotisch und Alegreya Sans, beide SIL Open Font License (Texte in `app/fonts/`).
