# Device-Code-Flow: fehlende Conditional-Access-Sperre

## Ziel und Nutzerszenario
- Ein gespeicherter Conditional-Access-Bestand soll rein lesend erkennen lassen,
  ob eine aktivierte Richtlinie den Device-Code-Flow für alle Benutzer blockiert.
- Fehlt dieser Nachweis, entsteht genau ein bestandsweiter Befund mit Schweregrad
  `high`. Passende Report-Only-Richtlinien werden im ungeschwärzten Bericht benannt.
- Device-Code-Phishing kann zur Freigabe einer fremdgestarteten Anmeldung verleiten.
  Ein erfüllter MFA-Schritt allein verhindert das nicht.
- Beispiel nach Umsetzung:
  `Invoke-Quorum -ConditionalAccessPolicyPath ./policies.json -RulesPath ./rules/Q019-device-code-not-blocked.yaml`

## Bestandsprüfung und Abgrenzung
- Q014/Q015 und `ConvertTo-QuorumConditionalAccessPlan` prüfen Policy-Plans,
  nicht `conditions.authenticationFlows.transferMethods`.
- Device-Code-Fakten und ein Import eigenständiger CA-Richtlinien fehlen;
  Q019 ist frei. Ein Ersatzthema aus ROADMAP.md ist nicht erforderlich.
- Keine Änderungen am Tenant, Live-Abfragen, neuen Anmelderechte,
  Anmeldesimulationen oder Auswertung von Plan-Regeln.
- Das Ergebnis ist ein konservatives Signal aus dem bereitgestellten Export,
  kein Beweis wirksamer Durchsetzung für jede Anmeldung. Nicht sichtbare fehlende
  Exportteile können nicht erkannt werden; vollständige Bereitstellung ist Voraussetzung.
- Die Umsetzung bleibt auf Offline-Import, Auswertung, Berichtsprojektion,
  Tests und die zugehörige knappe Dokumentation begrenzt.

## Importvertrag und Quellenstatus
- Neuer Einzelimport `-ConditionalAccessPolicyPath`: JSON-Array von
  Richtlinienobjekten oder Objekt mit einem `value`-Array. Auch leere Arrays und
  Arrays mit genau einem Objekt müssen als Arrays erhalten bleiben.
- Kombinierter Bestand: optionale Eigenschaft `conditionalAccessPolicies`,
  ausschließlich als direktes Array, nicht als `value`-Hülle. Mindestens ein
  vorhandenes Gerätearray bleibt Voraussetzung des kombinierten Imports.
- Einzelimport ist ohne Gerätequellen zulässig; DeviceCount bleibt dann 0.
  Der neue Parameter zählt als Offline-Quelle und unterliegt den bestehenden
  Ausschlüssen zwischen Einzelquellen, `-InventoryPath`, Demo und Live-Modus.
- Kein Einzelpfad und fehlende Bestandseigenschaft: Quelle nicht bereitgestellt,
  kein Bestandssubjekt, keine Auswertung und kein Q019-Befund.
- Explizites `[]`: Quelle bereitgestellt und gültig, ein Bestandssubjekt,
  fehlender Sperrnachweis und genau ein Q019-Befund.
- Bei vorhandener Quelle werden folgende Formen mit einer klaren Ausnahme vor
  der Auswertung abgelehnt: oberstes `null`, Skalare, nackte Richtlinienobjekte,
  fehlendes `value` in einer Einzelimport-Hülle sowie `value: null` oder ein
  nicht als Array vorliegendes `value`. Arrayelemente müssen nichtleere Objekte
  sein; `null`, Skalare, Arrays und leere Objekte als Elemente sind ungültig.
- Im kombinierten Bestand ist eine vorhandene Eigenschaft mit `null`, Skalar,
  Objekt oder Hülle ungültig. Abwesenheit und explizites `null` unterscheiden.
- Eine vorhandene Eigenschaft `@odata.nextLink` an einer Einzelimport-Hülle,
  am kombinierten Wurzelobjekt oder an einer dort gelieferten CA-Hülle führt
  zur Ablehnung, auch bei leerem oder `null`-Wert. Keine Folgeseiten abrufen.
  Eine solche Hülle ist im kombinierten Bestand ohnehin nicht zulässig.
- Vorhandene JSON-/gzip-Dekodierung wiederverwenden, aber die CA-spezifische
  Struktur und Seitigkeit vor jeder verlustbehafteten Collection-Normalisierung
  prüfen. Insbesondere reicht `Get-QuorumExportItems` nicht als Validator:
  dieser unterscheidet derzeit `null` nicht von leer und prüft weder Arraytyp
  noch Folgeseiten. Sein Verhalten für bestehende Quellen bleibt unverändert.
- Fehlende fachliche Felder innerhalb eines ansonsten gültigen Richtlinienobjekts
  führen nicht zum Absturz, sondern zu keinem Sperrnachweis. Fehlertexte nennen
  Feld und erwartete Form, nicht den gelieferten Inhalt oder Richtliniennamen.

## Konservative Definition einer globalen Sperre
Alle Anforderungen müssen innerhalb derselben Richtlinie erfüllt sein.
Werte werden exakt und ohne Teilstringvergleich erkannt; Zeichenketten werden
nicht in Arrays umgedeutet. Falsche Typen oder unbekannte Felder innerhalb von
`conditions` und seinen Unterobjekten liefern keinen globalen Nachweis.
Unbekannte Richtlinienmetadaten außerhalb von `conditions` werden nicht als
zusätzliche Scope-Bedingung interpretiert.

### Erforderlicher Kern
- `conditions`, `conditions.users`, `conditions.applications` und
  `conditions.authenticationFlows` sind Objekte.
- `authenticationFlows.transferMethods` ist das Array `["deviceCodeFlow"]`.
  Andere oder zusätzliche Werte werden in diesem Starter nicht anerkannt.
- `users.includeUsers` ist das Array `["All"]`.
- `applications.includeApplications` ist das Array `["All"]`.
- `grantControls.builtInControls` ist ein Array und enthält `block`.
- Nur `state: enabled` zählt als aktivierte Sperre.
  `enabledForReportingButNotEnforced` zählt bei identischem Scope ausschließlich
  als Report-Only; `disabled`, fehlende und unbekannte Zustände zählen nicht.

### Vollständige Positivliste für `conditions`
Die folgende Liste ist geschlossen. Ein unbekannter Schlüssel disqualifiziert
die Richtlinie auch dann, wenn sein Wert leer oder `null` ist.

| Feld | Anerkannte Form neben dem erforderlichen Kern |
| --- | --- |
| `users` | Nur die unten aufgeführten Benutzerfelder |
| `applications` | Nur die unten aufgeführten Ressourcenfelder |
| `authenticationFlows` | Ausschließlich `transferMethods` wie oben |
| `clientAppTypes` | Fehlend, `null`, `[]` oder exakt `["all"]` |
| `platforms` | Fehlend, `null`, `{}` oder Objekt nur mit `includePlatforms` und `excludePlatforms`, jeweils fehlend, `null` oder `[]` |
| `locations` | Fehlend, `null`, `{}` oder Objekt nur mit `includeLocations` und `excludeLocations`, jeweils fehlend, `null` oder `[]` |
| `devices` | Fehlend, `null`, `{}` oder Objekt nur mit `includeDevices`, `excludeDevices` (fehlend, `null`, `[]`) und `deviceFilter` (siehe Filterform) |
| `userRiskLevels` | Fehlend, `null` oder `[]` |
| `signInRiskLevels` | Fehlend, `null` oder `[]` |
| `servicePrincipalRiskLevels` | Fehlend, `null` oder `[]` |
| `insiderRiskLevels` | Fehlend oder `null`; jeder gesetzte Wert disqualifiziert |
| `clientApplications` | Fehlend, `null`, `{}` oder Objekt nur mit `includeServicePrincipals`, `excludeServicePrincipals` (fehlend, `null`, `[]`) und `servicePrincipalFilter` (siehe Filterform) |

Benutzerfelder neben `includeUsers`: `includeGroups`, `includeRoles`,
`excludeUsers`, `excludeGroups` und `excludeRoles` sind ausschließlich fehlend,
`null` oder `[]` zulässig. `includeGuestsOrExternalUsers` und
`excludeGuestsOrExternalUsers` sind nur fehlend, `null` oder `{}` zulässig.
Jede befüllte Auswahl, jeder Ausschluss und jedes weitere Benutzerfeld
disqualifiziert, selbst wenn gleichzeitig `All` angegeben ist.

Ressourcenfelder neben `includeApplications`: `excludeApplications`,
`includeUserActions` und `includeAuthenticationContextClassReferences` sind nur
fehlend, `null` oder `[]` zulässig. `applicationFilter` folgt der Filterform.
Jeder befüllte Wert außerhalb von `includeApplications` disqualifiziert.

Filterform: fehlend, `null`, `{}` oder Objekt ausschließlich mit `mode` und
`rule`, deren Werte jeweils fehlen, `null` oder die leere Zeichenkette sind.
Ein gesetzter Modus oder eine nichtleere Regel, auch nur Leerraum,
disqualifiziert. Andere Typen, Schlüssel und Formen disqualifizieren ebenfalls.
Ein leeres Objekt ist kein Ersatz für ein Array und umgekehrt.

Damit zählen etwa Plattformauswahl, benannte oder vertrauenswürdige Standorte,
Gerätefilter, Client-App-Teilmengen, Risikostufen und eingeschränkte
Dienstidentitäten nicht als globale Sperre. Auch möglicherweise äquivalente
Sonderformen werden bewusst nicht als Nachweis anerkannt.

## Auswertung und Evidence-Vertrag
- Genau ein stabiles Bestandssubjekt mit `subject: conditionalAccessPolicySet`
  über `New-QuorumEvalSubject` erzeugen; keine Geräte aus Richtlinien ableiten.
- Fakten: `caPolicySet.hasEnabledDeviceCodeBlock`,
  `caPolicySet.reportOnlyDeviceCodeBlockCount`, `caPolicySet.reportOnlyPolicies`,
  `caPolicySet.reportOnlyState` und `caPolicySet.assessment`. Die letzten beiden
  Werte sind feste Evidence-Texte und enthalten keine Richtlinienmetadaten.
- Sobald mindestens eine passende aktivierte Sperre existiert, kein Q019-Befund,
  unabhängig von zusätzlich vorhandenen Report-Only-Richtlinien.
- Andernfalls genau ein hoher Befund. Evidence enthält den fehlenden aktiven
  Nachweis, die Anzahl passender Report-Only-Richtlinien und den Hinweis auf
  das konservative, exportbasierte Signal. Anzahl zählt Richtlinienobjekte,
  nicht die Anzahl ihrer Namen oder IDs.
- Ohne `-Redact` enthält `reportOnlyPolicies` ausschließlich `id`, `displayName`
  und `state` der passenden Richtlinien; keine Kopie des Rohobjekts. Stabile
  Sortierung ordinal nach ID, dann Name, bei Gleichheit Eingabereihenfolge.
  Fehlende ID oder fehlender Name bleiben `null`; kein Rohobjekt als Ersatz.
- Mit `-Redact` werden Namen und IDs nicht durch die bestehende allgemeine
  Schwärzung als geschützt vorausgesetzt. Stattdessen wird vor Übernahme in
  das auszugebende Berichtsmodell eine Q019-spezifische Projektion angewendet:
  `reportOnlyPolicies` wird weggelassen, Anzahl und der feste Zustand
  `enabledForReportingButNotEnforced` bei Anzahl > 0 bleiben erhalten.
  Ein fester Hinweis erklärt, dass Richtliniendetails ausgeblendet sind.
- Die Projektion gilt für sämtliche Q019-Berichtsfelder, nicht nur die sichtbare
  Evidence: Subject-ID und Titel sind feste, bestandsweite Werte ohne Quell-ID
  oder Namen. Keine CA-Rohobjekte oder internen Faktenlisten in das auszugebende
  Modell übernehmen. Meldungen und Quellenstatus enthalten keine Richtliniendetails.
  Keine neue Rückzuordnungsliste für ausgeblendete Richtliniendaten erzeugen.
- HTML, Markdown, CSV und JSON werden aus demselben projizierten Modell
  erzeugt. Die bestehende allgemeine Schwärzung bleibt für andere Daten bestehen;
  eine Erweiterung ihrer Erkennungsregeln ist für Q019 nicht erforderlich.

## Betroffene Dateien und Funktionen
- Neu `rules/Q019-device-code-not-blocked.yaml`: Starter-Regel auf fehlende
  aktive Sperre mit dem neuen Bestandssubject.
- Neu `Private/ConvertTo-QuorumConditionalAccessPolicy.ps1`:
  CA-spezifische Strukturprüfung, `New-QuorumConditionalAccessPolicySet`,
  Faktenliste und Scope-Prüfung entsprechend der geschlossenen Positivliste.
- `Public/Invoke-Quorum.ps1`: Parameter, Modusprüfung, Import einschließlich
  `Read-QuorumGovernanceInventory`, Demo, Quellenstatus, Auswertung und
  Übergabe der Schwärzungsentscheidung an die Q019-Berichtsprojektion.
- `Private/Invoke-QuorumRule.ps1`: Subject-Zulassung in `ConvertTo-QuorumRule`,
  Routing/Fakten in `Invoke-QuorumRule`, Evidence in `New-QuorumEvidence`.
  Die Q019-Projektion vor Ausgabe in das Berichtsmodell integrieren.
- `Public/Test-QuorumRule.ps1`: Subject-spezifische Faktenzulassung.
- `data/demo-inventory.json`: passende Report-Only-Richtlinie ergänzen.
- Neu `tests/DeviceCodeRules.Tests.ps1`; Demo-/Import-Erwartungen in
  `tests/CaPlansAndAgentLifecycle.Tests.ps1` und `tests/V02Features.Tests.ps1` anpassen;
  den Starter-Regelzähler in `tests/Quorum.Tests.ps1` auf 19 erhöhen.
- `README.md`: Nutzen, Beispielaufruf, Exportformen und -vollständigkeit,
  Quellen-/Subject-/Faktentabellen, Q019 und geschwärzte Evidence dokumentieren.
- `CHANGELOG.md`: Unreleased-Eintrag; `docs/designs/DECISIONS.md`:
  Bestandssubjekt, strenge Importprüfung, Scope-Positivliste und Projektion begründen.
- Kein neuer öffentlicher Befehl; private Dateien werden bereits geladen.
  Gemeinsamer Collection-Leser und allgemeine Schwärzung bleiben unverändert.

## Schritte und konkrete Testfälle
1. Zuerst offline deterministische Tests schreiben und deren Fehlschläge nachweisen.
2. Mit isolierter Q019-Regel und festen synthetischen Daten auswerten:
   - Globaler aktivierter Block: 0 Befunde und bei reinem CA-Import 0 Geräte.
   - Identische Report-Only-Richtlinie: ein hoher Befund mit Anzahl, ID, Name,
     Zustand und Exportvorbehalt; mehrere Richtlinien stabil sortiert.
   - Leeres Array oder nur fachfremde Richtlinie: ein Befund, Report-Only-Zahl 0.
   - Aktivierte plus Report-Only-Sperre: 0 Befunde; deaktivierter oder unbekannter
     Zustand: ein Befund. Fehlender Kern, falscher Flow, Teilstring und fehlendes
     `block` liefern keinen Nachweis.
3. Importgrenzen getrennt für Klartext und gzip sowie beide Importwege prüfen:
   - Fehlender Export bzw. fehlende Bestandseigenschaft: kein Q019-Befund.
   - `[]`, Array mit einem Objekt und mehrere Objekte bleiben unterscheidbar;
     Einzelimport-Array, gültige `value`-Hülle und kombinierter Bestand sind fachlich gleich.
   - Oberstes `null`, nacktes Objekt, Skalar, fehlendes `value`, `value: null`,
     skalares oder objektförmiges `value`: jeweils Ausnahme.
   - Kombinierter Bestand mit `conditionalAccessPolicies: null`, Skalar,
     Objekt oder `value`-Hülle: jeweils Ausnahme; fehlendes Gerätearray ebenso.
   - `value`-Seite mit `@odata.nextLink`: Ausnahme, auch bei `null` oder leerem
     Linkwert; entsprechender Marker an der kombinierten Wurzel ebenso.
   - Ungültige Arrayelemente sowie Moduskonflikte: Ausnahme ohne Quellinhalte.
     Bestehende Importe anderer Quellen behalten ihr bisheriges Verhalten.
4. Scope-Positivliste tabellarisch absichern:
   - Für jedes optionale Feld separat fehlend, `null` und jede ausdrücklich
     erlaubte Leerform testen; `clientAppTypes: ["all"]` positiv testen.
   - Je ein Negativfall pro Benutzer-/Gruppen-/Rollen-/Gast-Einschluss und
     -Ausschluss, Ressourcenausschluss, Benutzeraktion und Authentifizierungskontext.
   - Je ein Negativfall pro Client-App-Teilmenge, Plattform-Ein-/Ausschluss,
     Standort-Ein-/Ausschluss, Geräte-Ein-/Ausschluss und Gerätefilter.
   - Je ein Negativfall für Benutzer-, Anmelde-, Dienstidentitäts- und internes
     Risiko sowie Dienstidentitäts-Ein-/Ausschluss und deren Filter.
   - Befüllter Anwendungsfilter; unbekannter Schlüssel auf `conditions` und
     jeder erlaubten Unterobjektebene, auch mit `null` oder Leerwert; falsche
     Typen und zusätzliche Kernwerte: jeweils kein globaler Nachweis.
   - Jeden Einschränkungsfall mit aktivierter und Report-Only-Richtlinie prüfen:
     weder aktiver Nachweis noch Aufnahme in die passende Report-Only-Liste.
5. Berichte mit und ohne `-Redact` für HTML, Markdown, CSV und JSON prüfen:
   - Gleiche Befundzahl, Schwere und Report-Only-Anzahl in allen vier Formaten.
   - Ohne Schwärzung ID, Name und Zustand in Evidence; fehlende Metadaten sicher.
   - Mit Schwärzung keine ursprünglichen Namen oder IDs in sämtlichen Berichten,
     auch nicht in serialisierten Fakten, Subject, Meldungen oder versteckten
     HTML-Inhalten. Nach Dekodierung formatbedingter Escapes ebenfalls prüfen.
   - Testnamen ohne UPN-/IP-/Hostname-Muster und kurze synthetische IDs verwenden,
     damit die vorhandene allgemeine Schwärzung den Test nicht zufällig erfüllt.
   - Report-Only-Anzahl 0, 1 und mehrere sowie Namen mit Sonderzeichen prüfen.
6. `Test-QuorumRule` akzeptiert Q019 einzeln und den ganzen Regelordner;
   Tippfehler in CA-Fakten und Gerätefakten im neuen Subject werden abgelehnt.
7. Nach Umsetzung alle Tests erneut ausführen, Demo und Dokumentation abgleichen:
   ein zusätzlicher hoher Demo-Befund bei unverändert 51 Geräten; Zahlen bestätigen.

## Akzeptanzkriterien und Risiken
- Alle beschriebenen Fälle bestehen unter Windows PowerShell 5.1 sowie pwsh 7.6
  und 7.7. Bestehende Pester-Tests und die vorgeschriebenen Qualitätsprüfungen
  bleiben grün; Formatgleichheit und Schwärzungsfreiheit sind explizit nachgewiesen.
- Weniger als 300 geänderte Codezeilen bleiben Zielgröße, kein Abnahmekriterium.
  Strukturprüfung, Scope-Negativfälle und Datenschutz werden dafür nicht gekürzt.
- Keine Workflow-, Versions-, Tag- oder Releaseänderungen vorgesehen.
- Nur synthetische Daten; keine Secrets, echten Hostnamen, Personendaten oder
  Firmen-, Kunden- und Behördennamen. Keine Binärdateien erforderlich.
  Temporäre Testdateien bleiben im vorgesehenen temporären Testverzeichnis
  innerhalb des Arbeitsbaums.
- Konservative Prüfung kann Sonderformen als fehlenden Nachweis melden.
  Unbekannte Bedingungen bestätigen keinen Schutz; erkennbare unvollständige
  oder ungültige Exporte führen zur Ausnahme, nicht zu einem Leerbestand.
- Eine Sperre kann legitime Gerätecode-Anmeldungen verhindern, auch die bisherige
  delegierte Live-Anmeldung; README nennt den Zielkonflikt ohne Änderungsvorschlag.

## Entscheidungen
- **Major: Evidence und Schwärzung.** Ungeschwärzte Evidence benennt passende
  Report-Only-Richtlinien. Mit `-Redact` entfallen Namen und IDs vollständig vor
  der Ausgabe; Anzahl und fester Zustand bleiben. Die vorhandene allgemeine
  Schwärzung schützt beliebige Richtliniennamen nicht zuverlässig. Deshalb sind
  Inhaltsprüfungen über alle vier Berichtsformate verbindlich.
- **Major: CA-spezifische Exportvalidierung.** Vor Collection-Normalisierung
  werden Arraytyp, explizites `null`, Elemente und Folgeseitenmarker geprüft,
  einschließlich der abweichenden Form des kombinierten Bestands. Der gemeinsame
  Leser bleibt unverändert, um bestehende Importe nicht unbeabsichtigt zu ändern.
- **Major: Geschlossene Scope-Positivliste.** Nur die beschriebenen Kernwerte
  und Leerformen zählen. Jede zusätzliche Einschränkung und jedes unbekannte
  Bedingungsfeld verhindert den globalen Nachweis; einzelne Negativtests sichern
  jede Einschränkung ab. Das Ergebnis bleibt ausdrücklich ein konservatives
  Exportsignal statt eines Beweises wirksamer Durchsetzung.
- **Nit: Umfangsziel.** Die 300-Codezeilen-Grenze wird zur Zielgröße statt zur
  Abnahmehürde. Offline-Verhalten, Datenschutz und versionsübergreifende Tests
  bleiben ohne Einschränkung verbindlich.
- **Nit: Fester Report-Only-Zustand.** `caPolicySet.reportOnlyState` hält bei
  mindestens einem passenden Report-Only-Objekt ausschließlich den festen Wert
  `enabledForReportingButNotEnforced`. So bleibt der Zustand nach dem Entfernen
  von `reportOnlyPolicies` unter `-Redact` eindeutig und ohne Quelldaten erhalten.
- **Nit: Starter-Regelzähler.** Der bestehende Test für die Anzahl ausgelieferter
  Regeln wird zusammen mit Q019 von 18 auf 19 aktualisiert.
