# Gerätecode-Flow: fehlende Sperre durch Conditional Access

## Ziel und Nutzerszenario
- Ein gespeicherter Conditional-Access-Bestand wird ausschließlich offline und lesend geprüft.
- Verantwortliche erkennen, ob eine aktivierte Richtlinie den Gerätecode-Flow für alle Benutzer sperrt.
- Fehlt dieser Nachweis, erzeugt die neue Starter-Regel Q019 genau einen bestandsweiten Befund
  mit Schweregrad `high`. Passende Report-Only-Richtlinien erscheinen mit ID und Anzeigename als Evidenz.
- Beim Device-Code-Phishing kann eine Person zur Bestätigung eines fremden Anmeldecodes auf einer
  echten Anmeldeseite verleitet werden; der Angreifer erhält anschließend Zugriffstoken.
- Beispiel: `Invoke-Quorum -ConditionalAccessPolicyPath ./policies.json`.

## Bestandsprüfung und Abgrenzung
- Regeln Q001–Q018, Importpfade und Regelauswertung enthalten bisher keine Prüfung von
  `deviceCodeFlow` beziehungsweise `conditions.authenticationFlows`.
- Q014/Q015 prüfen Policy-Plans; deren Status beweist keine Gerätecode-Sperre.
  Q016 liefert das Muster eines bestandsweiten Auswertungsobjekts.
- Das Thema ist offen; kein Ersatzthema aus ROADMAP.md erforderlich.
- Keine Live-Abfrage, neuen Berechtigungen, Richtlinienänderungen oder Anmeldungssimulationen.
- Policy-Plans, effektive Gruppenmitgliedschaften und die Kombination mehrerer Teilsperren bleiben außen vor.
- Die Umsetzung bleibt offline und erweitert den bestehenden Import-, Regel- und Berichtsvertrag.

## Eingabe und Importvertrag
- Neuer optionaler Parameter `-ConditionalAccessPolicyPath`: JSON-Array oder Objekt mit `value`-Array.
  Ein Array mit einem Element ist gültig; ein unumschlossenes Richtlinienobjekt wird als ungültige
  Struktur abgewiesen und nicht stillschweigend in ein Array umgewandelt.
- Kombiniertes Inventar und Demo unterstützen `conditionalAccessPolicies` als Array.
- Exporthinweis: `GET /v1.0/identity/conditionalAccess/policies`, einschließlich aller Seiten und
  der Felder `id`, `displayName`, `state`, `conditions` und `grantControls`; keine gekürzte Feldauswahl.
- Hilfe und README unterscheiden ausdrücklich einzelne Richtlinien (`-ConditionalAccessPolicyPath`,
  v1.0-Endpunkt) von Policy-Plans (`-ConditionalAccessPlanPath`, bestehender beta-Endpunkt).
- Nicht gelieferte Quelle: kein Policy-Set und keine Q019-Auswertung. Explizites leeres Array:
  gelieferte Quelle mit null Richtlinien, ein Policy-Set und ein Q019-Befund.
- Null, ungültiges JSON, eine ungültige Hülle oder ein nicht als Array geliefertes Inventarfeld
  sind Importfehler; sie dürfen nicht als leerer Bestand behandelt werden.
- In `Public/Invoke-Quorum.ps1` die bisherige Pflicht zu Gerätearrays gezielt erweitern:
  Ein Inventarobjekt mit gültigem `conditionalAccessPolicies`-Array genügt auch ohne `intune`,
  `entra` und `defender`. Fehlende Gerätequellen bleiben nicht geliefert und erzeugen keine Geräte.
  Andere bisher gültige Inventare bleiben gültig; null, ein Array als Inventarwurzel oder ein
  Objekt ohne bisher akzeptierte Gerätequelle und ohne gültige Richtlinienquelle bleiben ungültig.
  Vorhandene ungültige Richtlinienfelder bleiben auch neben gültigen Gerätequellen ein Fehler.
- `-ConditionalAccessPolicyPath` allein wählt den Offline-Importmodus und darf mit bisherigen
  Einzelquellenparametern oder mit `-InventoryPath` kombiniert werden.
- Die bisherige Konfliktprüfung aufteilen: `-InventoryPath` bleibt mit den bisherigen
  Einzelquellenparametern unvereinbar; nur der neue Richtlinienpfad erhält die Ausnahme.
  Die Moduswahl berücksichtigt ihn trotzdem als Importquelle. Kombinationen mit Demo oder
  Live-Modus bleiben unzulässig und dürfen keinen Netzwerkzugriff auslösen.
- Bei `-InventoryPath` plus Richtlinienpfad muss `conditionalAccessPolicies` im Inventar fehlen.
  Ist es bereits vorhanden, auch als leeres Array oder null, wird die doppelte Angabe abgewiesen;
  kein stilles Überschreiben und kein Zusammenführen. Ein ungültiges Inventar wird durch den
  zusätzlichen Pfad nicht gültig.
- Die zusätzliche Datei außerhalb des bisherigen Einzelquellen-`else`-Zweigs einlesen, damit
  sie auch neben `-InventoryPath` verarbeitet wird. Vorhandensein getrennt von der Arraylänge führen.

## Fachliche Entscheidung
- Eine passende Sperrrichtlinie erfüllt gleichzeitig:
  - `conditions.authenticationFlows.transferMethods` enthält `deviceCodeFlow`.
  - `conditions.users.includeUsers` enthält `All`; Benutzer-, Gruppen- und Rollenausschlüsse sind leer.
  - Auch ein Ausschluss externer Benutzer darf nicht gesetzt sein.
  - `grantControls.builtInControls` enthält `block`.
  - Zielressourcen umfassen `All` ohne Ausschlüsse; weitere einschränkende Bedingungen fehlen.
- Plattform-, Standort-, Risiko-, Geräte- oder ähnliche Zusatzfilter belegen keine uneingeschränkte
  Sperre. Unbekannte nichtleere Bedingungen zählen ebenfalls nicht als Nachweis.
- Verschachtelte Eigenschaften einschließlich unbekannter Bedingungen nullsicher lesen.
  Fehlende Pflichtmerkmale belegen keine Sperre, verursachen aber keine Ausnahme bei der Auswertung.
- Nur `state: enabled` gilt als durchgesetzt; `enabledForReportingButNotEnforced` zählt separat,
  sofern dieselben fachlichen Kriterien erfüllt sind. `disabled`, fehlender oder unbekannter
  Status belegen keine Sperre.
- Mindestens eine passende aktivierte Richtlinie unterdrückt Q019 unabhängig von Reihenfolge
  und Anzahl weiterer Report-Only-Kandidaten. Report-Only ist Evidenz, kein Unterdrückungskriterium.
- Ohne passende aktivierte Richtlinie entsteht genau ein bestandsweiter Befund, nicht einer pro Gerät.
  Der Text sagt „im Export keine uneingeschränkte Sperre nachgewiesen“, nicht „Anmeldung möglich“.

## Architektur und betroffene Dateien/Funktionen
### Auswertungsobjekt und Regelvertrag
- Neu: `Private/New-QuorumConditionalAccessPolicySet.ps1` mit `New-QuorumConditionalAccessPolicySet`.
  Erstellt über `New-QuorumEvalSubject` genau ein Set je gelieferter Quelle, auch für ein leeres Array.
- Subject: `conditionalAccessPolicySet`; stabile ID: `conditionalAccessPolicySet:deviceCodeFlow`.
- Fakten:
  - `caPolicySet.enforcingDeviceCodeBlockCount`: Anzahl passender aktivierter Sperren.
  - `caPolicySet.reportOnlyDeviceCodeBlockCount`: Anzahl passender Report-Only-Sperren.
  - `caPolicySet.reportOnlyPolicies`: nach ID sortierte ID-/Anzeigename-Paare als lesbarer Text;
    ohne Kandidaten eine leere Zeichenfolge. Die beiden Anzahlen sind dann null als Zahl, nicht null als Wert.
- `Private/Invoke-QuorumRule.ps1`: `conditionalAccessPolicySet` ausdrücklich in die feste
  Subject-Allowlist von `ConvertTo-QuorumRule` aufnehmen. Unbekannte Subjects weiterhin ablehnen.
- `Invoke-QuorumRule` um Set-Übergabe, Faktenregistrierung und Subject-Auswahl erweitern;
  `Public/Invoke-Quorum.ps1` übergibt das Set getrennt von Geräten und bestehenden Governance-Objekten.
- `New-QuorumEvidence`: alle drei neuen Fakten ausdrücklich in die `$wanted`-Tabelle aufnehmen.
  Die Ableitung aus der Regelbedingung allein genügt nicht, da sie nur die aktivierte Sperrenanzahl nennt.
  Beide Anzahlen und die Report-Only-Liste müssen im Befund vorhanden sein, auch bei null Kandidaten.
- Eine Subject-spezifische Faktenliste für genau diese drei Fakten bereitstellen und in
  `Public/Test-QuorumRule.ps1` dem neuen Subject zuordnen. Nicht die globale Gerätefaktenliste erweitern.
  Bedingungs- und `groupBy`-Validierung müssen dieselbe Zuordnung verwenden.
- Neu: `rules/Q019-device-code-flow-not-blocked.yaml`, Subject `conditionalAccessPolicySet`,
  Schweregrad `high`, einzige Bedingung `caPolicySet.enforcingDeviceCodeBlockCount eq 0`.
- Keine neue öffentliche Funktion und keine Änderung an öffentlichen Exporten oder am Modulmanifest.
  Die interne Subject-Allowlist und der Regel-/Faktenvertrag werden dagegen ausdrücklich erweitert.

### Import, Quellenstatus und Berichte
- `Public/Invoke-Quorum.ps1`: Parameter/Hilfe, Modus- und Konfliktprüfung, Inventarvalidierung,
  Einzelimport, Demo und `Read-QuorumGovernanceInventory` gemäß Importvertrag erweitern.
  Richtlinienbestand, Quellenpräsenz und Auswertungs-Set getrennt halten.
- Für die neue Richtlinienquelle einen eigenen Quellenstatus aus den rohen exportierten Richtlinien
  bilden: `Records` enthält diese Richtlinien, nicht das einzelne Set und nicht die Policy-Plans.
  Drei exportierte Richtlinien ergeben drei Quelldatensätze, auch wenn keine passende Sperre vorliegt.
  Ein geliefertes leeres Array ergibt null Quelldatensätze ohne Quellenfehler; eine fehlende Quelle
  erhält keinen erfolgreichen Richtlinien-Quelleneintrag. Bestehende Plan-Zählung unverändert lassen.
- Rohdaten dieser Quelle erst nach der Gerätevereinigung als Berichtsquelle ergänzen;
  sie dürfen weder Gerätezahl noch Geräteabgleich beeinflussen.
- Bestehende Formate JSON, CSV, Markdown und HTML wiederverwenden. Bei `New-QuorumReport` und
  `Private/report-template.html` prüfen, dass alle drei Evidenzschlüssel einschließlich der leeren
  Liste ausgegeben werden; feste Faktenauswahlen bei Bedarf gezielt ergänzen.
- `Private/Protect-QuorumData.ps1`: Richtlinien-`displayName`-Werte ausdrücklich in die Erfassung
  schützenswerter Werte aufnehmen, bevor Rohdaten verworfen oder auf Evidenztext reduziert werden.
  Nicht auf Erkennung als Hostname, E-Mail oder Benutzerkennung vertrauen. Die Werte müssen in
  Report-Only-Evidenz und sämtlichen regulären redigierten Berichtsdateien konsistent ersetzt werden.
  Ein synthetischer Name ohne erkennbare Kennungsmuster dient als Nachweis; bestehende
  Pseudonymisierungs- und Zuordnungsregeln bleiben erhalten.

### Beispieldaten und Dokumentation
- `data/demo-inventory.json`: eine synthetische passende Report-Only-Sperre ergänzen.
- Kleine Bestände unter `data/demo-devicecode/` neu anlegen: aktivierte Sperre, nur Report-Only,
  explizit leer. Nur synthetische Textdaten und feste IDs verwenden.
- Neu: `tests/DeviceCodeFlow.Tests.ps1`; vorhandene Erwartungen in
  `tests/CaPlansAndAgentLifecycle.Tests.ps1` von 44 auf 45 Befunde ändern und Q019 explizit prüfen.
  Weitere betroffene feste Regel-/Befundzahlen gezielt anpassen, keine pauschale Erhöhung aller Zahlen.
- README.md: Nutzen und Phishing-Risiko, Eingabeformen, kombinierter Aufruf, Abgrenzung zu Plans,
  Regel-/Faktentabellen und legitime Gerätecode-Anmeldungen samt Zertifikatsalternative knapp erläutern.
- CHANGELOG.md: Eintrag unter `Unreleased`; docs/designs/DECISIONS.md: Set-Subject,
  konservativen Nachweis, Quellenpräsenz und Konfliktentscheidung bei doppelter Quelle festhalten.

## Schritte und konkrete Testfälle
1. Zuerst neue Tests offline und deterministisch schreiben und ihr Scheitern nachweisen.
   Feste IDs/Zeitpunkte verwenden; temporäre Testdateien ausschließlich im dafür freigegebenen
   temporären Verzeichnis innerhalb des Arbeitsbaums ablegen. Keine Netzwerkaufrufe zulassen.
2. Kernfälle mit isolierter Q019:
   - Aktivierte vollständige Sperre: kein Befund; aktivierte Sperrenanzahl eins.
   - Nur Report-Only: genau ein Befund mit `high`; alle drei Evidenzschlüssel vorhanden,
     aktivierte Anzahl null, Report-Only-Anzahl eins sowie exportierte ID und Anzeigename enthalten.
   - Kein Kandidat oder leeres Array: genau ein hoher Befund; beide Anzahlen null und Liste leer.
   - Aktivierte und Report-Only-Sperre zusammen: kein Befund, unabhängig von Eingabereihenfolge.
   - Mehrere Report-Only-Kandidaten: korrekte Anzahl und stabile Sortierung nach ID.
3. Negative Nachweise: deaktiviert, unbekannter Status, anderer Flow, kein `block`, Benutzergruppe
   statt `All`, Benutzer-/Gruppen-/Rollen-/Gastausschluss, begrenzte Ressourcen und Zusatzfilter.
   Fehlende verschachtelte Felder und unbekannte nichtleere Bedingungen verursachen keine Ausnahme
   und belegen keine Sperre.
4. Importintegration:
   - Array und `value`-Hülle mit null, einer und mehreren Richtlinien; null meint hier die Anzahl.
   - Richtlinien-only-Inventar einschließlich leerem Array: Import erfolgreich, null Geräte,
     genau ein Set; Q019 folgt allein dem Richtlinieninhalt.
   - Fehlende Quelle: keine Q019-Auswertung; explizit leere Quelle: ein Q019-Befund.
   - Ungültiges JSON, null als Dokument/Feld/Hülle, falsche Typen und unzulässige Inventarwurzel:
     Importfehler, auch wenn daneben eine gültige Gerätequelle vorliegt.
   - Neuer Richtlinienpfad allein und neben bisherigen Einzelquellen funktionieren offline.
   - Gültiges Geräteinventar plus neuer Richtlinienpfad funktioniert; doppelte Richtlinienquelle
     einschließlich leerem/null Inventarfeld wird abgewiesen.
   - Bisherige Konflikte von Inventar und Einzelquellen sowie Demo-/Live-Konflikte bleiben wirksam.
   - Drei rohe Richtlinien ergeben drei Quelldatensätze statt eines Sets; leer ergibt null ohne Fehler.
     Keine Richtlinie wird zu einem Gerät; Status von Policy-Plans bleibt unverändert.
5. Regelvertrag: Q019 einzeln und gesamtes Verzeichnis sind mit `Test-QuorumRule`, auch `-Quiet`, gültig.
   Jeden neuen Fakt mit einer passenden Prüfregel akzeptieren; unbekannte Subjects, unbekannte Fakten,
   Gerätefakten beim Set-Subject und Set-Fakten bei Geräte-Subjects weiterhin ablehnen.
6. Erst danach Konverter, Validierung, Importübergabe, Auswertung und YAML umsetzen; anschließend Demo/Doku.
7. Demo: unverändert 51 Geräte, genau ein zusätzlicher Q019-Befund, insgesamt 45 statt 44 Befunde.
   Die bisherigen 44 Befunde bleiben inhaltlich identisch. Alle drei neuen Evidenzwerte in JSON,
   CSV, Markdown und HTML prüfen. Mit `-Redact` darf der synthetische Anzeigename in keiner regulären
   Berichtsdatei im Klartext stehen; IDs und Anzahlen bleiben fachlich nachvollziehbar.
8. Gesamte Testsuite, Regelprüfung, Skriptanalyse und Prüfungen aus CONTRIBUTING.md ausführen.

## Akzeptanzkriterien und Risiken
- Alle genannten Fälle bestehen unter Windows PowerShell 5.1 sowie pwsh 7.6 und 7.7.
- Weniger als 300 Zeilen Code-Diff; keine neuen Abhängigkeiten, Versions- oder Releaseänderungen.
- Bestehende Ablaufdefinitionen unverändert lassen; nötige Referenzänderungen ausschließlich mit
  vollständiger Commit-SHA. Keine Repository-Einstellungen ändern.
- Keine Secrets, realen Hostnamen, Personendaten, Firmen-, Kunden- oder Behördennamen;
  ausschließlich synthetische Textdaten, keine neuen Binärdateien.
- Unvollständige Exporte und bewusste Ausnahmen können Warnungen erzeugen; diese Grenze klar benennen.
- Eine globale Sperre kann legitime Gerätecode-Anmeldungen einschließlich des bestehenden
  delegierten Zugangs verhindern; Empfehlung deshalb prüfen lassen, niemals selbst umsetzen.

## Entscheidungen
- **Blocker 1 – Subject-Allowlist:** `conditionalAccessPolicySet` wird in `ConvertTo-QuorumRule`
  zugelassen und durchgehend an die Regelauswertung übergeben; unbekannte Subjects bleiben ungültig.
- **Blocker 2 – Inventarvalidierung:** Ein gültiges `conditionalAccessPolicies`-Array genügt ohne
  Gerätearrays. Fehlend, explizit leer und ungültig werden getrennt behandelt und getestet.
- **Blocker 3 – Parameterkonflikte:** Der neue Richtlinienpfad zählt zur Importmoduswahl und darf
  neben einem gültigen Inventar ohne eigene Richtlinienquelle stehen. Doppelte Quellen werden
  abgewiesen; bestehende Konflikte anderer Einzelquellen sowie Demo/Live bleiben bestehen.
- **Major 4 – Evidenz:** Alle drei `caPolicySet.*`-Fakten werden ausdrücklich in `$wanted`
  aufgenommen und in allen vier Berichtsformaten geprüft, nicht nur aus der Bedingung abgeleitet.
- **Major 5 – Quellenzahl:** Der neue Quellenstatus zählt rohe Richtlinien statt Set- oder
  Plan-Objekte. Richtlinien bleiben außerhalb der Gerätevereinigung; leer zählt erfolgreich als null.
- **Major 6 – Redigierung:** Richtlinien-Anzeigenamen werden ausdrücklich als schützenswerte Werte
  erfasst und in allen regulären redigierten Berichtsdateien ersetzt, auch ohne Kennungsmuster.
- **Major 7 – Faktenvalidierung:** Eine eigene Faktenliste und Subject-Zuordnung gelten für
  Bedingung und `groupBy`; positive und negative Prüfregeln sichern die Abgrenzung ab.
- **Major 8 – Demo-Erwartungen:** Die konkrete Erwartung in `tests/CaPlansAndAgentLifecycle.Tests.ps1`
  steigt von 44 auf 45 Befunde; Q019 wird explizit geprüft, die Gerätezahl bleibt 51.
- **Ergänzende Klarstellungen:** Interne Schemaerweiterung ist erforderlich, öffentliche Exporte
  bleiben unverändert. Richtlinien und Plans sind in Hilfe und Exporthinweisen getrennt beschrieben.
  Nullsichere Auswertung, alleinige Unterdrückung durch aktivierte Sperren, neue kleine Beispieldateien
  und vollständige Evidenzausgabe sind verbindliche Prüfziele.
- **Strikte Eingabehüllen:** Ein nacktes Richtlinienobjekt, `null` und eine `value`-Eigenschaft ohne
  Array werden abgewiesen. Ein gesetztes `excludeGuestsOrExternalUsers` gilt als Ausschluss und
  verhindert den Nachweis einer uneingeschränkten Sperre.
