# Modèle de données

[English version](en/DATA-MODEL.md)

```mermaid
erDiagram
  FORMATIONS ||--o{ ELEMENTS : contient
  ELEMENTS |o--o{ ELEMENTS : "parentId"
  FORMATIONS ||--o{ SESSIONS : "reçoit"
  ELEMENTS |o--o{ SESSIONS : "reçoit"
  TAGS ||--o{ LIENS : "posé par"
  FORMATIONS ||--o{ RATTACHEMENTS : "s'appuie sur"
  DOCUMENTS ||--o{ RATTACHEMENTS : ""
  DOCUMENTS ||--o{ PAGES : "texte extrait"
  ELEMENTS ||--o{ SOURCES : "vient de"
  DOCUMENTS ||--o{ SOURCES : ""
  FORMATIONS ||--o{ HISTORIQUE : "imports"
  FORMATIONS ||--o{ CONVERSATIONS : ""
  FORMATIONS {
    text id PK
    text titre
    text domaine
    text niveau
    text objectif
    real debutPrevu
    real finPrevue
    real debutReel
    real finReelle
    real dureeEstimee
    text statut
    int archivee
    int suivie
  }
  ELEMENTS {
    text id PK
    text formationId FK
    text parentId FK
    text type
    text titre
    text numero
    int ordre
    real dureeEstimee
    real progression
    text statut
    text commentaire
    text fiche
  }
  SESSIONS {
    text id PK
    text formationId FK
    text elementId FK
    real debut
    real duree
    text note
    int planifiee
  }
  TAGS {
    text id PK
    text nom
    text couleur
  }
  LIENS {
    text cible
    text tag FK
  }
  DOCUMENTS {
    text id PK
    text nom
    int taille
    int controle
    int pages
    real ajouteLe
    text composition
  }
  RATTACHEMENTS {
    text formationId FK
    text document FK
    int ordre
  }
  PAGES {
    text document FK
    int page
    text lignes
  }
  SOURCES {
    text elementId FK
    text document FK
    int page
    text texte
  }
  HISTORIQUE {
    text id PK
    text formationId FK
    real date
    text action
    text resume
    text contenu
  }
  CONVERSATIONS {
    text id PK
    text formationId FK
    text elementId FK
    real majLe
    text messages
  }
```

- Les quatre dates existent aussi sur chaque élément. Dates en secondes depuis 1970, durées en secondes, progression de 0 à 1.
- `type` : module, chapitre, sousChapitre, lecon, exercice, travauxPratiques, projet, evaluation. Un arbre peut avoir n'importe quelle profondeur.
- `fiche` : notes, résumé, difficultés, points à réviser, références, liens, pièces jointes et tâches, en JSON.
- `liens.cible` désigne une formation ou un élément.
- `suivie` : 1 si la formation compte dans le suivi, 0 si elle est seulement dans la bibliothèque.
- `composition` : présent pour un PDF fusionné ; liste des originaux et de leur nombre de pages.
- La table `etat` garde le chronomètre en cours, la dernière page lue de chaque formation (`lectures`), les connexions d'IA et le moteur par défaut. **Les clés d'API n'y sont jamais** : elles sont dans le trousseau de macOS.
- Temps total, nombre de sessions, première et dernière dates, durée restante et progression d'un parent sont **calculés**, jamais stockés.

## Tables sans lien direct

| Table | Contenu |
|---|---|
| `brouillons` | Imports interrompus et préparations, en JSON |
| `usages_ia` | Une ligne par demande : modèle, jetons, coût estimé, réussite |

## Versions de la base

| Version | Ajout |
|---|---|
| 1 | Formations, éléments, sessions, tags |
| 2 | `fiche` |
| 3 (application 1.2) | `suivie`, `numero`, documents, pages, sources, historique, brouillons, conversations, usages d'IA |

La mise à niveau est automatique et se fait en une transaction. Les formations existantes restent suivies. Une base plus récente que l'application est refusée, sans être modifiée.

## Format d'échange : `SchemaFormation` 1.0

```
schemaVersion
formation
├── title, description, category, level, objectives, durationMinutes, tags
├── modules, chapters, subchapters, lessons, exercises     imbriqués ; order donne le rang
│   └── id, title, number, originalText, kind, durationMinutes, tags
│       └── sources : documentId, document, page, mergedPage
└── unclassified                                           texte laissé de côté
documents : id, name, pages, bytes, crc32, mergedFrom
```

`kind` précise une leçon ou une activité : lecon, exercice, travauxPratiques, projet, evaluation.

## Sur le disque

```
~/Library/Application Support/LearningTrack AI/
├── donnees.sqlite
├── Pieces/<identifiant>/<fichier joint>
├── Documents/<identifiant>/<fichier PDF>
└── Sauvegardes/2027-01-05.learningtrack/
    ├── donnees.sqlite
    ├── Pieces/
    ├── Documents/
    └── manifeste.json     taille et somme de contrôle de chaque fichier
```
