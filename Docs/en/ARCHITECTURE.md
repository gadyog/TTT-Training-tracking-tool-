# Architecture

[Version française](../ARCHITECTURE.md)

Type and file names are in French in the code.

## Overview

```mermaid
flowchart LR
  subgraph APP["App (SwiftUI, macOS)"]
    V["Views"] --> M["AppModel, AssistantModel,<br/>ConversationModel, ImportModel"]
    M --> S["ServicePDF, ServiceIA,<br/>Reseau, Trousseau, Notifications"]
  end
  subgraph COEUR["Coeur (pure Swift, tested)"]
    G["Magasin<br/>the only way to write"] --> B["Bibliotheque<br/>reading and computing"]
    G --> Q["BaseSQLite"]
    I["Import<br/>analysis, normalisation, report"]
    F["AI<br/>providers, adapters"]
    X["Excel, backup,<br/>search"]
  end
  M --> G
  M --> I
  M --> F
  S --> F
  M --> X
  Q --> D[("donnees.sqlite")]
```

The **Coeur** (core) module knows nothing about the interface, so it can be tested on its own.

## A write, from end to end

```mermaid
sequenceDiagram
  participant V as View
  participant A as AppModel
  participant G as Magasin
  participant D as SQLite
  V->>A: modifier(...)
  A->>G: enregistrer(...)
  G->>D: transaction
  alt success
    D-->>G: committed
    G->>G: recomputes totals
    A-->>V: the whole interface updates
  else error
    D-->>G: rolled back, nothing changes
    A-->>V: error message
  end
```

## Why no time is counted twice

```mermaid
flowchart TB
  C["Chapter<br/>direct 10 min<br/><b>total 60 min</b>"] --> A["Sub-chapter<br/><b>30 min</b>"]
  C --> E["Exercise<br/><b>20 min</b>"]
```

A session belongs to a single item. Totals are never stored: they are recomputed in one pass, from the leaves to the root.

## PDF import

```mermaid
flowchart LR
  P["PDF"] --> S["ServicePDF<br/>check, copy, text per page"]
  S --> L["Batches of pages"]
  L --> R["Local rules"]
  L --> A["AnalyseurIA"]
  R & A --> N["Assembly<br/>then Normalisation"]
  N --> B["Base + pending<br/>changes"] --> V["Approved report"] --> C["ValidateurSchema"] --> G["Magasin"]
```

- The whole state fits in `BrouillonImport`, saved at each step: an interrupted import can be resumed. A successful batch is never redone.
- The detected **base** is never modified. The result is the base plus the changes that were not rejected, replayed in order (`rejouer`). Rejecting a change voids those that depend on it.
- Each item keeps its `Origine` (document and page). A merged document keeps its composition, which links its pages to those of the originals.
- Every title suggested by an AI is looked up in the document. If absent, it becomes an uncertain item to confirm.
- The internal format is `SchemaFormation`, version 1.0. It is the reference; the PDF remains a source document.

Other formats (Word, Excel, Markdown, text) go through `Extracteur` and `ImportView`.

## Updating a course

```mermaid
flowchart LR
  E["Existing course<br/>same identifiers"] --> C["Comparison"]
  N["New analysed PDFs"] --> C
  C --> A["Additions, missing durations,<br/>likely duplicates"] --> V["Approval"] --> S["Backup"] --> M["Magasin.mettreAJour"]
```

`mettreAJour` refuses any structure in which an existing item would be missing, then compares tracking before and after, in the same transaction. At the slightest difference, everything is cancelled.

## AI

```mermaid
flowchart LR
  M{"MoteurIA"} --> A["MoteurApple<br/>FoundationModels"]
  M --> C["ClientIA"]
  C --> D{"AdaptateurIA"}
  D --> D1["OpenAI and compatible"]
  D --> D2["Anthropic"]
  D --> D3["Gemini"]
  D --> D4["Ollama"]
  C --> T["TransportHTTP"]
  C --> R["RegistreUsage<br/>limits and costs"]
```

| Subject | Rule | Where |
|---|---|---|
| Key | In the Keychain only; hidden in error messages | `Trousseau`, `ClientIA.masquer` |
| Address | https required outside this Mac; no redirection followed | `AdresseIA`, `Reseau` |
| Approval | Requested before anything leaves the Mac | `ServiceIA.accord` |
| Limits | Requests per day, tokens and budget per month | `LimitesIA` |
| Errors | Two retries at most, if the service is overloaded or down | `ClientIA.envoyer` |
| Models | Always read from the provider, no list in the code | `ClientIA.modeles` |

## Chat

```mermaid
flowchart LR
  Q["Question"] --> P["Most useful pages<br/>of the chapter or course"] --> I["AI<br/>extracts S1, S2…"] --> C["Marker check"] --> R["Answer + real pages"]
```

The AI only receives markers and never writes a reference itself. An unknown marker is removed and reported (`AssistantFormation.controler`).

## Business rules

| Rule | Where |
|---|---|
| Nothing is completed without an explicit action | `Magasin.enregistrer(_ e: Element…)` |
| Progress weighted by estimated duration, equal parts if a duration is missing | `Bibliotheque.moyenne` |
| End dates after start dates, positive duration, no duplicate session | `Magasin` |
| An untracked course does not count in the dashboard or statistics | `Bibliotheque.enSuivi` |
| A backup is read back and checked before it is accepted | `Sauvegarde.verifier` |

## Languages

```mermaid
flowchart LR
  C["Code<br/>L(variable, French)"] -->|Outils/langues.py| F["fr.txt"]
  F & T["en, es, ar.txt"] --> A["App"] -->|copy, then merge| U["User's<br/>Langues folder"] --> E["Screen"]
```

- The language is set at launch (`Langues.demarrer`), before the first window: menus, AppKit dialogs and window direction do not change in a running app. So the choice relaunches the app.
- `.origine/` keeps the last supplied file. The three-way merge tells a line changed by the user from a line changed by an update.
- A line whose `{0}` markers differ is ignored and reported, never displayed.
- SwiftUI mirrors the screens. The Gantt chart computes its own positions; the PDF report and the Excel workbook have their own direction setting.

## Restarting a course

`Magasin.recommencer` works in one transaction. Beforehand, `AppModel` makes a checked backup and a JSON export of the course; if either fails, nothing is modified.

## Extending

- **A new import format**: a function that returns `LigneSource` values, then a case in `Extracteur.lire`.
- **Another AI provider**: one line in `FournisseurIA.tous`. A new `AdaptateurIA` only if its protocol is new.
- **A new field**: one more migration step in `Magasin.migrer`.

## Where to find what

| Folder or file | Role |
|---|---|
| `Sources/Coeur/Modeles.swift`, `Magasin.swift`, `Bibliotheque.swift`, `BaseSQLite.swift` | Data types, writes, totals, SQLite access |
| `Sources/Coeur/ImportCoordinateur.swift`, `AnalyseurStructure.swift`, `Normalisation.swift`, `SuiviModifications.swift`, `Comparaison.swift` | PDF import, detection, suggestions, change tracking, comparison |
| `Sources/Coeur/FournisseursIA.swift`, `AssistantIA.swift` | AI providers, limits, analysis, chat |
| `Sources/Coeur/Langue.swift` | Translated texts and language files |
| `Sources/Coeur/Sauvegarde.swift`, `ClasseurExcel.swift`, `Recherche.swift` | Backup, Excel, search |
| `App/Lanceur.swift` | Start-up, windows, menus, command line options |
| `App/AppModel.swift` | Main view model |
| `App/MoteursIA.swift`, `ServicesPDF.swift`, `Services.swift` | Network, Keychain, Apple's AI, PDF, notifications |
| `App/*View.swift` | Screens |
| `App/Verifications.swift` | Full checks without an interface (`--verifier`) |
| `Tests/CoeurTests` | Core tests |

The full list of files is in the French version.
