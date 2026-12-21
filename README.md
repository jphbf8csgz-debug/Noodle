# Noodle — inoffizieller macOS-Client für das Moodle der h_da (v2.0)

<img src="Resources/AppIconSource.png" alt="Noodle-App-Icon" width="128">

Ein schneller, nativer macOS-Wrapper (Swift + AppKit + WebKit) für **[https://lernen.h-da.de](https://lernen.h-da.de)** mit komplett überarbeitetem Light- & Dark-Mode CSS im modernen macOS-Stil.

> **Inoffizielles Projekt.** Diese App ist ein privates Studierendenprojekt und steht in keiner Verbindung zur Hochschule Darmstadt (h_da) oder zu Moodle Pty Ltd. „h_da“ und „Hochschule Darmstadt“ sind Namen der Hochschule, „Moodle“ ist eine Marke von Moodle Pty Ltd. Die App zeigt nur die normale Moodle-Webseite der h_da an und gestaltet sie lokal auf deinem Mac um.

## Download

**[⬇ Noodle herunterladen (DMG)](https://github.com/jphbf8csgz-debug/H-da_Moodle_MakeUp/releases/latest/download/Noodle.dmg)** · [alle Versionen](https://github.com/jphbf8csgz-debug/H-da_Moodle_MakeUp/releases)

Voraussetzung: macOS 13 (Ventura) oder neuer.

1. DMG öffnen und **Noodle** in den Ordner **Programme** ziehen.
2. Die App ist nicht bei Apple notarisiert. Beim ersten Start meldet macOS deshalb, dass die App nicht geprüft werden kann. So öffnest du sie trotzdem:
   - **Systemeinstellungen → Datenschutz & Sicherheit**, ganz nach unten scrollen und bei „Noodle“ auf **Dennoch öffnen** klicken, oder
   - im Terminal: `xattr -dr com.apple.quarantine "/Applications/Noodle.app"`
3. Mit deinem h_da-Account anmelden. Deine Zugangsdaten bleiben auf deinem Mac (Cookies im App-Container, optional im macOS-Schlüsselbund) und gehen nur an die h_da selbst (Moodle-Login bzw. VPN-Anmeldung).

**Hinweis zum VPN:** Wenn Moodle nur über das h_da-VPN erreichbar ist, kann die App das VPN über den [Cisco Secure Client](https://vpn.h-da.de) automatisch verbinden (abschaltbar in den Einstellungen, `⌘,`). Dafür müssen der Cisco Secure Client installiert und deine Zugangsdaten im Schlüsselbund gespeichert sein.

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

## Selbst bauen

Zum Bauen brauchst du einen Mac mit den Xcode Command Line Tools (`xcode-select --install`).

- **Neu bauen** (z. B. nach Änderungen an `Resources/moodle-clean.css` oder `Sources/`):
  ```zsh
  ./build.sh
  ```
- **In `/Applications` (Programme-Ordner) installieren / aktualisieren:**
  ```zsh
  ./install.sh
  ```
- **Installer-Disk-Image (`Noodle.dmg`) erstellen** (für ein neues Release unter genau diesem Namen hochladen, damit der Download-Link oben passt):
  ```zsh
  ./package_dmg.sh
  ```

## Lizenz

Alle Rechte vorbehalten. Der Code ist öffentlich einsehbar, darf aber ohne Erlaubnis nicht kopiert, verändert oder weiterverbreitet werden. Die App aus den [Releases](https://github.com/jphbf8csgz-debug/H-da_Moodle_MakeUp/releases) darfst du für dich selbst nutzen. Details in [LICENSE](LICENSE).
