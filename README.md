# h_da Moodle — Nativer macOS-Wrapper (v2.0)

Ein schneller, nativer macOS-Wrapper (Swift + AppKit + WebKit) für **[https://lernen.h-da.de](https://lernen.h-da.de)** mit komplett überarbeitetem Light- & Dark-Mode CSS im modernen macOS-Stil.

## Highlights in Version 2.0

- **Aufgeräumtes CSS (Hell & Dunkel) inkl. aller Unterseiten:**
  - Ersetzt das überladene h_da Boost-Union-Design (grelles Orange, lila Infobanner, `hyphens: auto`-Silbentrennung, harte Schatten, neon-blaue Darkmode-Glows, unleserliche Aktivitätstitel im Dark Mode).
  - Neutralisiert automatisch das fehleranfällige h_da-eigene `.darkmode`-Skript und repariert hartcodierte weiße Boxen/dunkle Schriften in Kursinhalten im Dark Mode.
  - Vollständiger Feinschliff für **Abgaben** (`.path-mod-assign`), **Datei-Upload / Dropzones**, **Tests & Quiz-Navigation** (inkl. Floating-Timer), **Notenübersicht**, **Kalender-Pills** und **Mitteilungs-Popovers** mit Milchglas-Optik.
- **Native macOS-Tabs (`⌘T`):**
  - Echte macOS-Tableiste (`+`-Button, `⌘T`, `⌘W`, `⌃⇥`, `⌘⇧\`), bereinigte Tab-Titel ohne „| Moodlekurse der Hochschule Darmstadt“-Ballast sowie `⌘`-Klick / Mittelklick zum Öffnen interner Moodle-Links in neuen Tabs.
- **Spotlight-artiger Kurs-Switcher (`⌘K`):**
  - Schnellsuche über deine eingeschriebenen Moodle-Kurse (automatisch erkannt & gecacht) sowie Direktbefehle (Startseite, Meine Kurse, Kalender, Nachrichten, Notenübersicht, Einstellungen, Theme-Wechsel). Mit `⏎` im aktuellen Tab oder `⌘⏎` im neuen Tab öffnen.
- **Einstellungen (`⌘,`) & frei wählbare Akzentfarbe:**
  - Natives Einstellungsfenster mit **6 Farb-Presets** (*macOS Blau*, *h_da Orange*, *Indigo*, *Smaragd*, *Beere*, *Schiefer*) plus freiem macOS-Farbwähler (`NSColorWell`), **Breitem Seitenlayout** (bis `1440px` für große Monitore), **Fokus-Modus**, **Standard-Zoom**, **Startseiten-Auswahl** und Schnellzugriff auf `custom.css`.
- **Live-Dock-Badge:**
  - Synchronisiert ungelesene Moodle-Benachrichtigungen & Nachrichten automatisch mit dem macOS-Dock-Icon (in `⌘,` ein-/ausschaltbar).
- **Apple Passwörter & Schlüsselbund im Anmeldefenster (`⌘⇧L`):**
  - Öffnet auf der Login-Seite automatisch (sowie jederzeit per Schlüssel-Button oder `⌘⇧L`) ein natives AppKit-Anmeldefenster (`NSTextField` / `NSSecureTextField`), in dem **Apple Passwörter (Touch ID / AutoFill)** nativ funktioniert.
- **Nativer Download-Manager:**
  - PDFs, Folien, ZIPs und Aufgabenblätter landen direkt in `~/Downloads` inklusive Toast-Benachrichtigung mit **Öffnen** & **Finder**.

## Tastaturkürzel

| Kürzel | Funktion |
| --- | --- |
| `⌘K` | Kurs-Switcher & Schnellbefehle (`⏎` öffnen, `⌘⏎` neuer Tab) |
| `⌘T` / `⌘W` | Neuer Tab / Aktuellen Tab schließen |
| `⌃⇥` / `⌃⇧⇥` | Nächster / Vorheriger Tab |
| `⌘⇧\` | Alle Tabs in der Übersicht anzeigen |
| `⌘,` | Einstellungen öffnen (Design, Akzentfarbe, Layout, Zoom) |
| `⌘⇧L` | Natives Anmeldefenster (Apple Passwörter / Touch ID) |
| `⌘1` – `⌘7` | Startseite / – / Meine Kurse / Kalender / Nachrichten / Notenübersicht / Motion-Pictures-Kurse |
| `⌘[` / `⌘]` | Zurück / Vorwärts |
| `⌘R` / `⌘⇧R` | Seite neu laden / CSS live neu laden |
| `⌘⇧C` | Clean CSS ein-/ausschalten (Original-Vergleich) |
| `⌘⇧B` | Fokus-Modus (Startseiten-Banner ausblenden) umschalten |
| `⌘F` / `⌘G` / `⌘⇧G` | Auf Seite suchen / weiter / zurück |
| `⌘S` | Aktuelle Datei / PDF herunterladen |
| `⌘⇧O` | Aktuelle Seite im Standardbrowser öffnen |
| `⌘⌥L` | Downloads-Ordner öffnen |
| `⌘N` | Neues Fenster |
| `⌘+` / `⌘-` / `⌘0` | Zoom vergrößern / verkleinern / zurücksetzen |

## Bauen & Installieren

- **Neu bauen** (z. B. nach Änderungen an `Resources/moodle-clean.css` oder `Sources/`):
  ```zsh
  ./build.sh
  ```
- **In `/Applications` (Programme-Ordner) installieren / aktualisieren:**
  ```zsh
  ./install.sh
  ```
- **Installer-Disk-Image (`h_da Moodle.dmg`) erstellen:**
  ```zsh
  ./package_dmg.sh
  ```
