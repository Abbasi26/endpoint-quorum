# Spezifikation: Hinweise zu kurzen Handlungsempfehlungen

## 1 Ziel und Nutzerszenario
- `Test-QuorumRule` ergänzt einen nicht blockierenden Hinweis, wenn eine ansonsten ausreichend
  lange `remediation` weniger als zwei abgeschlossene Sätze enthält. Verfasser erkennen so
  knappe Empfehlungen, ohne gültige Regeln abzulehnen; Platzhalter bleiben Fehler.
- Gegenstand ist ausschließlich diese Ergänzung der Regelprüfung, keine neue Device-Code-Regel.

## 2 Abgrenzung
- Keine Änderung an Q019, Regelausführung, Berichten, Exporten oder Demo-Daten.
- Keine fachliche Inhaltsprüfung, Produktnamensprüfung, neue Parameter oder Abhängigkeiten.
- Keine Netzaufrufe, Versionsänderungen oder Änderungen unter `.github/`.

## 3 Annahmen
- Hinweise sind Daten im Feld `Warnings`, keine Ausgaben im Warnungsstrom.
- Eine deterministische Heuristik genügt; sie beansprucht keine vollständige sprachliche Satzanalyse.
- Bestand: `Public/Test-QuorumRule.ps1`, `Test-QuorumRuleRemediation`, prüft nach Trimmen
  mindestens vier durch Leerraum getrennte Wörter und ein beliebiges Vorkommen von `.`, `?`
  oder `!` im Text. Diese Mindestprüfung bleibt unverändert, auch bei Satzzeichen innerhalb eines Wortes.
- Bestand: `Private/Invoke-QuorumRule.ps1`, `ConvertTo-QuorumRule`, lehnt fehlende, null oder
  leere Pflichtfelder vor der Mindestprüfung ab und konvertiert `Remediation` zu `string`.
- Bestand: `Public/Test-QuorumRule.ps1`, `Test-QuorumRule`, sortiert Verzeichnisdateien nach Namen,
  liefert ein Ergebnis je Datei und mit `-Quiet` genau einen booleschen Wert anhand von `Valid`.

## 4 Betroffene Dateien/Funktionen
- Bestehend: `Public/Test-QuorumRule.ps1`, `Test-QuorumRule`: Hinweise, Ergebnisfeld, Hilfetext
  und präzise Fehlermeldung ergänzen; Logik von `Test-QuorumRuleRemediation` unverändert lassen.
- Neu: `Private/Get-QuorumRemediationSentenceCount.ps1`, `Get-QuorumRemediationSentenceCount`.
  `Quorum.psm1` lädt private Dateien bereits im Modulrumpf; seine Exportliste bleibt unverändert.
- Neu: `tests/RemediationWarnings.Tests.ps1`: isolierte Vertrags- und Grenztests.
- Bestehend, nur Regression: `tests/V02Features.Tests.ps1`.
- Bestehend: `README.md`, Abschnitt „Add a rule“; `CHANGELOG.md`, „Unreleased“;
  `docs/designs/DECISIONS.md`: Schwelle, Heuristik und Rückgabevertrag ergänzen.

## 5 Schritte
1. Tests aus Abschnitt 6 zuerst ergänzen; neue Testdaten ausschließlich in einem eigenen
   temporären Testverzeichnis innerhalb des Arbeitsbaums erzeugen und nur diese aufräumen.
2. Private Zählfunktion nimmt `[string]` an und liefert genau einen nicht negativen `int`;
   null, leer oder nur Leerraum ergibt `0`. Den bereits eingelesenen Text trimmen und
   zusammenhängenden Leerraum einschließlich LF/CRLF zu einem Leerzeichen normalisieren.
3. Satzgrenze ist eine maximale Folge `[.!?]+` unmittelbar vor Leerraum oder Textende.
   Innere Punkte ohne anschließenden Leerraum sind keine Grenze: `Hello.World` zählt `0`,
   `Hello.World.` zählt `1`; `example.test`, `v1.0` und `7.6` werden nicht aufgetrennt.
   Eine Grenze aus genau einem Punkt am Ende eines durch Leerraum begrenzten Tokens,
   das vollständig `(?:\p{L}\.){2,}` entspricht, ignorieren, etwa `e.g.`, `i.e.`, `z.B.`.
   Jede übrige Grenze zählt nur, wenn das Segment seit der letzten gezählten Grenze
   mindestens einen Buchstaben oder eine Ziffer (`[\p{L}\p{N}]`) enthält.
   Wiederholte Satzzeichen zählen einmal; ein unvollständiger Rest zählt nicht.
4. Je Datei vor dem Einlesen eine leere `List[string]` für Hinweise initialisieren.
   Nach erfolgreicher Konvertierung und bestandener Mindestprüfung bei Satzanzahl kleiner zwei
   genau `remediation should contain at least two complete sentences.` hinzufügen.
   Andere gesammelte Prüfungsfehler unterdrücken den Hinweis nicht; Einlese-/Schemafehler schon.
5. Bei fehlgeschlagener Mindestprüfung lautet die Meldung exakt:
   `remediation is too short to be actionable. Use at least four whitespace-separated words and include '.', '?' or '!'.`
   Keine Inhaltsprüfung versprechen; Pflichtfeldmeldungen aus `ConvertTo-QuorumRule` bleiben erhalten.
6. Ergebnis `Quorum.RuleCheck` behält `Path`, `Id`, `Valid`, `Errors` und ergänzt `Warnings`.
   `Errors` und `Warnings` über `.ToArray()` der jeweiligen `List[string]` setzen: stets
   `string[]`, auch bei null oder einem Eintrag. `Valid` hängt ausschließlich von Fehlern ab.
   Kein `Write-Warning`, keine neuen Exceptions, keine zusätzlichen Erfolgsausgaben oder Exit-Codes.
   Fehlender Pfad wirft weiterhin `Rules path not found: <Pfad>`, leeres Verzeichnis
   `No YAML rules found in <Pfad>`; YAML-/Schemafehler bleiben ungültige Dateiergebnisse.
7. Im vorhandenen README-Beispiel nur den Prüfaufruf um `| Select-Object Id, Valid, Warnings`
   erweitern; keinen zweiten Abschnitt anlegen. Feld, Schwelle, Heuristik und `-Quiet` erklären.
8. Vollständige vorhandene Tests auf Laufzeiten 5.1, 7.6 und 7.7 sowie die vorhandenen
   statischen Prüfungen aus `AGENTS.md` ohne Fehler abschließen; keine fremden Dateien ändern.

## 6 Testfälle
Alle neuen Fälle laufen offline und deterministisch; gültige Grundregeln verwenden fiktive Daten.
1. `Open the access console.` ohne abschließenden Leerraum: `Valid=true`, leere Fehler,
   exakt ein Hinweis; auch mit `-WarningAction Stop` kein Fehler, `-Quiet` genau einmal `true`.
2. Zwei vollständige Sätze: null Hinweise. Varianten mit `?`, `!`, `!!!`, abschließendem
   Leerraum und drei Sätzen prüfen; reine Folge `!!!` zählt privat `0`, nicht drei Sätze.
3. Identischer Zwei-Satz-Text als YAML `>` und `|`, LF und CRLF; Zeilenumbruch zusätzlich
   mitten im ersten Satz: stets zwei Sätze, keine Hinweise. Parser nicht verändern
   (`Private/ConvertFrom-QuorumYaml.ps1`, `Read-QuorumYamlBlockScalar`).
4. Private Zählung: null/leer/Leerraum/`Hello.World` → 0, `Hello.World.` → 1;
   `Open example.test using v1.0 and 7.6.` → 1; `Use e.g. the access console.` → 1.
   Varianten mit `i.e.`/`z.B.` sowie angehängtem `Check the exported policy.` → 2.
   Ein vollständiger Satz plus unvollständiger Rest → 1; `Öffne die Konsole jetzt.` → 1.
5. Fehlende/null/leere Empfehlung: bestehende Pflichtfeldmeldung; Leerraum, `fix it`,
   `one two three.` und vier Wörter ohne Satzzeichen am Ende (`open the console now`):
   neue exakte Mindestfehlermeldung.
   Jeweils ungültig, leere Hinweise, `-Quiet=false`; vier Wörter mit nur innerem Punkt
   (`Open example.test console now`) bleiben gültig, erhalten wegen null Sätzen einen Hinweis.
6. Dateien a/b/c mit eindeutigen IDs: ein Satz/zwei Sätze/unbekannter Fakt plus ein Satz.
   Reihenfolge a/b/c, Hinweisanzahlen 1/0/1, nur c ungültig, `-Quiet` genau einmal `false`.
   Zusätzlich doppelte ID: bestehender Fehler plus Hinweis; alle fünf Felder und Typnamen prüfen,
   Beide Listen als `string[]` mit null/einem Eintrag prüfen, `Errors` zusätzlich mit mehreren Fehlern.
7. Fehlerhaftes YAML, etwa Tab-Einrückung: ein ungültiges Ergebnis, Fehler, leere Hinweise;
   fehlender Pfad und leeres Verzeichnis werfen die Meldungen aus Schritt 6, auch mit `-Quiet`.
8. Alle ausgelieferten Regeln bleiben gültig; `tests/V02Features.Tests.ps1` besteht unverändert.
   Private Zählfunktion erscheint nach Modulimport nicht in der öffentlichen Exportliste.
9. README-Prüfbeispiel mit isolierter gültiger Regel offline ausführen; Feld, Schwelle und
   Heuristik stimmen zwischen Hilfe und allen drei Dokumentationsorten überein.

## 7 Akzeptanzkriterien
1. Kurze Empfehlungen erhalten genau einen nicht blockierenden Hinweis (T1, T4–T6, T8).
2. Satzheuristik und Eingabegrenzen sind einschließlich Blockstil und Zeilenenden erfüllt (T2–T5).
3. Feldtypen, insbesondere `Warnings` als `string[]`, Reihenfolge, Fehlerverträge und ausschließlich
   fehlerabhängiges `-Quiet` bleiben stabil (T1, T5–T8).
4. Öffentliche Exporte bleiben unverändert; Regressionen bestehen (T8).
5. Fehlermeldung und Dokumentation beschreiben nur tatsächlich geprüfte Eigenschaften (T5, T9).

## 8 Risiken
- Nicht erfasste Abkürzungen oder abschließende Anführungszeichen können zu abweichender
  Satzzählung führen; die oben definierte Grenze gilt bewusst ohne weitere Sonderregeln.
- Das additive Feld und die präzisierte Fehlermeldung können textvergleichende Verbraucher betreffen.
- Textumfang beweist keine fachliche Qualität; Hinweise verändern weder Regelgültigkeit noch Befunde.

## Entscheidungen
- Die Änderung bleibt auf Remediation-Hinweise begrenzt; Device-Code-Regeln und deren Tests sind nicht Teil dieser Spec.
- Die Zählfunktion bleibt privat; die öffentliche Exportliste ändert sich nicht.
- Textende, innere Punkte, Abkürzungstokens, Satzzeichenfolgen und gefalteter Text sind ausdrücklich geregelt.
- Die bestehende Mindestprüfung bleibt unverändert. Ihre Fehlermeldung ändert sich bewusst und beschreibt nun exakt
  die tatsächlich geprüften vier durch Leerraum getrennten Wörter und das beliebige Vorkommen von `.`, `?` oder `!`.
- `Errors` und `Warnings` sind auch leer oder mit einem Eintrag stets `string[]`; `Valid` und `-Quiet` ignorieren Hinweise.
