# Data model

[Version française](../MODELE-DE-DONNEES.md)

Table and column names are in French in the database. This page gives their meaning.

```mermaid
erDiagram
  FORMATIONS ||--o{ ELEMENTS : contains
  ELEMENTS |o--o{ ELEMENTS : "parentId"
  FORMATIONS ||--o{ SESSIONS : receives
  ELEMENTS |o--o{ SESSIONS : receives
  TAGS ||--o{ LIENS : "applied by"
  FORMATIONS ||--o{ RATTACHEMENTS : "relies on"
  DOCUMENTS ||--o{ RATTACHEMENTS : ""
  DOCUMENTS ||--o{ PAGES : "extracted text"
  ELEMENTS ||--o{ SOURCES : "comes from"
  DOCUMENTS ||--o{ SOURCES : ""
  FORMATIONS ||--o{ HISTORIQUE : imports
  FORMATIONS ||--o{ CONVERSATIONS : ""
```

| Table | Meaning | Main columns |
|---|---|---|
| `formations` | Courses | `titre` title, `domaine` field, `niveau` level, `objectif` goal, `debutPrevu` / `finPrevue` planned start / end, `debutReel` / `finReelle` actual start / end, `dureeEstimee` estimated duration, `statut` status, `archivee` archived, `suivie` tracked |
| `elements` | Modules, chapters, exercises | `formationId`, `parentId`, `type`, `titre`, `numero` number, `ordre` rank, `dureeEstimee`, `progression`, `statut`, `commentaire` comment, `fiche` details, and the same four dates |
| `sessions` | Work sessions | `formationId`, `elementId`, `debut` start, `duree` duration, `note`, `planifiee` planned |
| `tags`, `liens` | Tags and where they are applied | `nom` name, `couleur` colour; `cible` target, `tag` |
| `documents` | PDFs | `nom`, `taille` size, `controle` checksum, `pages`, `ajouteLe` added on, `composition` |
| `rattachements` | Documents used by a course | `formationId`, `document`, `ordre` |
| `pages` | Text of each page | `document`, `page`, `lignes` lines |
| `sources` | Where an item comes from | `elementId`, `document`, `page`, `texte` text |
| `historique` | Import history | `formationId`, `date`, `action`, `resume` summary, `contenu` content |
| `conversations` | Chats | `formationId`, `elementId`, `majLe` updated on, `messages` |
| `brouillons` | Interrupted imports and preparations, in JSON | |
| `usages_ia` | One row per AI request: model, tokens, estimated cost, success | |
| `etat` | Running timer, last page read in each course (`lectures`), AI connections, default engine | |

- Dates are in seconds since 1970, durations in seconds, progress from 0 to 1.
- `type`: module, chapitre, sousChapitre, lecon, exercice, travauxPratiques, projet, evaluation (module, chapter, sub-chapter, lesson, exercise, practical work, project, assessment). A tree can have any depth.
- `fiche`: notes, summary, difficulties, points to review, references, links, attachments and tasks, in JSON.
- `suivie`: 1 if the course counts in tracking, 0 if it is only in the library.
- `composition`: present for a merged PDF; list of the originals and their page counts.
- **API keys are never in the database**: they are in the macOS Keychain.
- Total time, number of sessions, first and last dates, remaining time and a parent's progress are **computed**, never stored.

## Database versions

| Version | Addition |
|---|---|
| 1 | Courses, items, sessions, tags |
| 2 | `fiche` |
| 3 (app 1.2) | `suivie`, `numero`, documents, pages, sources, history, drafts, chats, AI usage |

The upgrade is automatic and runs in one transaction. Existing courses stay tracked. A database newer than the app is refused, without being modified.

## Exchange format: `SchemaFormation` 1.0

```
schemaVersion
formation
├── title, description, category, level, objectives, durationMinutes, tags
├── modules, chapters, subchapters, lessons, exercises     nested; order gives the rank
│   └── id, title, number, originalText, kind, durationMinutes, tags
│       └── sources: documentId, document, page, mergedPage
└── unclassified                                           text set aside
documents: id, name, pages, bytes, crc32, mergedFrom
```

`kind` specifies a lesson or an activity: lecon, exercice, travauxPratiques, projet, evaluation.

## On disk

```
~/Library/Application Support/LearningTrack AI/
├── donnees.sqlite
├── Langues/<code>.txt                    language files
├── Pieces/<identifier>/<attached file>
├── Documents/<identifier>/<PDF file>
└── Sauvegardes/2027-01-05.learningtrack/
    ├── donnees.sqlite
    ├── Pieces/
    ├── Documents/
    └── manifeste.json     size and checksum of each file
```
