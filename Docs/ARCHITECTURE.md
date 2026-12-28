# Architecture

[English version](en/ARCHITECTURE.md)

## Vue d'ensemble

```mermaid
flowchart LR
  subgraph APP["App (SwiftUI, macOS)"]
    V["Vues"] --> M["AppModel, AssistantModel,<br/>ConversationModel, ImportModel"]
    M --> S["ServicePDF, ServiceIA,<br/>Reseau, Trousseau, Notifications"]
  end
  subgraph COEUR["Coeur (Swift pur, testé)"]
    G["Magasin<br/>seule porte d'écriture"] --> B["Bibliotheque<br/>lecture et calculs"]
    G --> Q["BaseSQLite"]
    I["Import<br/>analyse, normalisation, rapport"]
    F["IA<br/>fournisseurs, adaptateurs"]
    X["Excel, sauvegarde,<br/>recherche"]
  end
  M --> G
  M --> I
  M --> F
  S --> F
  M --> X
  Q --> D[("donnees.sqlite")]
```

Le module **Coeur** ne connaît pas l'interface : c'est ce qui permet de le tester seul.

## Une écriture, de bout en bout

```mermaid
sequenceDiagram
  participant V as Vue
  participant A as AppModel
  participant G as Magasin
  participant D as SQLite
  V->>A: modifier(...)
  A->>G: enregistrer(...)
  G->>D: transaction
  alt succès
    D-->>G: validée
    G->>G: recalcule les totaux
    A-->>V: toute l'interface se met à jour
  else erreur
    D-->>G: annulée, rien ne change
    A-->>V: message d'erreur
  end
```

## Pourquoi aucun temps n'est compté deux fois

```mermaid
flowchart TB
  C["Chapitre<br/>direct 10 min<br/><b>total 60 min</b>"] --> A["Sous-chapitre<br/><b>30 min</b>"]
  C --> E["Exercice<br/><b>20 min</b>"]
```

Une session appartient à un seul élément. Les totaux ne sont jamais enregistrés : ils sont recalculés en un passage, des feuilles vers la racine.

## Import de PDF

```mermaid
flowchart LR
  P["PDF"] --> S["ServicePDF<br/>contrôle, copie, texte par page"]
  S --> L["Lots de pages"]
  L --> R["Règles locales"]
  L --> A["AnalyseurIA"]
  R & A --> N["Assemblage<br/>puis Normalisation"]
  N --> B["Base + modifications<br/>en attente"] --> V["Rapport validé"] --> C["ValidateurSchema"] --> G["Magasin"]
```

- Tout l'état tient dans `BrouillonImport`, enregistré à chaque étape : un import interrompu se reprend. Un lot réussi n'est jamais refait.
- La **base** détectée n'est jamais modifiée. Le résultat est la base, plus les modifications non refusées, rejouées dans l'ordre (`rejouer`). Refuser une modification rend sans objet celles qui en dépendent.
- Chaque élément garde ses `Origine` (document et page). Un document fusionné garde sa composition, ce qui relie ses pages à celles des originaux.
- Tout titre proposé par une IA est recherché dans le document. Absent, il devient un élément incertain à confirmer.
- Le format interne est `SchemaFormation`, version 1.0. Il fait foi ; le PDF reste un document source.

Les autres formats (Word, Excel, Markdown, texte) passent par `Extracteur` et `ImportView`, comme en 1.1.

## Mise à jour d'une formation

```mermaid
flowchart LR
  E["Formation existante<br/>mêmes identifiants"] --> C["Comparaison"]
  N["Nouveaux PDF analysés"] --> C
  C --> A["Ajouts, durées manquantes,<br/>doublons probables"] --> V["Validation"] --> S["Sauvegarde"] --> M["Magasin.mettreAJour"]
```

`mettreAJour` refuse toute structure où un élément existant manquerait, puis compare le suivi avant et après, dans la même transaction. Au moindre écart, tout est annulé.

## IA

```mermaid
flowchart LR
  M{"MoteurIA"} --> A["MoteurApple<br/>FoundationModels"]
  M --> C["ClientIA"]
  C --> D{"AdaptateurIA"}
  D --> D1["OpenAI et compatibles"]
  D --> D2["Anthropic"]
  D --> D3["Gemini"]
  D --> D4["Ollama"]
  C --> T["TransportHTTP"]
  C --> R["RegistreUsage<br/>limites et coûts"]
```

| Sujet | Règle | Où |
|---|---|---|
| Clé | Dans le trousseau seulement ; masquée dans les messages d'erreur | `Trousseau`, `ClientIA.masquer` |
| Adresse | https exigé hors de ce Mac ; aucune redirection suivie | `AdresseIA`, `Reseau` |
| Accord | Demandé avant tout envoi hors du Mac | `ServiceIA.accord` |
| Limites | Demandes par jour, jetons et budget par mois | `LimitesIA` |
| Erreurs | Deux nouveaux essais au plus, si le service est saturé ou en panne | `ClientIA.envoyer` |
| Modèles | Toujours lus chez le fournisseur, aucune liste dans le code | `ClientIA.modeles` |

## Conversation

```mermaid
flowchart LR
  Q["Question"] --> P["Pages les plus utiles<br/>du chapitre ou de la formation"] --> I["IA<br/>extraits S1, S2…"] --> C["Contrôle des repères"] --> R["Réponse + pages réelles"]
```

L'IA ne reçoit que des repères et n'écrit jamais de référence elle-même. Un repère inconnu est retiré et signalé (`AssistantFormation.controler`).

## Règles métier

| Règle | Où |
|---|---|
| Rien ne se termine sans geste explicite | `Magasin.enregistrer(_ e: Element…)` |
| Progression pondérée par la durée estimée, à parts égales si une durée manque | `Bibliotheque.moyenne` |
| Dates de fin après les dates de début, durée positive, pas de session en double | `Magasin` |
| Une formation hors suivi ne compte pas dans le tableau de bord ni les statistiques | `Bibliotheque.enSuivi` |
| Sauvegarde relue et contrôlée avant d'être acceptée | `Sauvegarde.verifier` |

## Fichiers

| Fichier | Rôle |
|---|---|
| `Coeur/Modeles.swift` | Formation, élément, session, tag, fiche, chronomètre |
| `Coeur/Magasin.swift` | Écritures, transactions, migrations, planification |
| `Coeur/Bibliotheque.swift` | Totaux, progression, retards, statistiques |
| `Coeur/BaseSQLite.swift` | Accès à SQLite |
| `Coeur/LecteursDocuments.swift`, `Archive.swift` | Lecture Word, Excel, Markdown, texte |
| `Coeur/AnalyseurStructure.swift` | Détection de la structure, JSON, contrôle de l'IA |
| `Coeur/ProgrammeImporte.swift` | Structure détectée et ses corrections |
| `Coeur/Documents.swift` | Documents, pages, sources, historique |
| `Coeur/ImportCoordinateur.swift` | Brouillon d'import, étapes, validation finale |
| `Coeur/Normalisation.swift` | Assemblage de plusieurs documents, propositions de forme |
| `Coeur/SuiviModifications.swift` | Modifications acceptées, refusées, rejouées |
| `Coeur/Comparaison.swift` | Nouveaux documents contre formation existante |
| `Coeur/Langue.swift` | Textes traduits, fichiers de langue de l'utilisateur, modèle et ajout |
| `App/Langues.swift` | Langue et sens de lecture au lancement, réglages |
| `Coeur/SchemaFormation.swift` | Format JSON versionné et son contrôle |
| `Coeur/FournisseursIA.swift` | Fournisseurs, profils, adaptateurs, client, limites |
| `Coeur/AssistantIA.swift` | Analyse par IA, conversation, organisation |
| `Coeur/Suggestions.swift` | Tags proposés, doublons, rangements incohérents |
| `Coeur/Recherche.swift` | Recherche, filtres, bilan par période |
| `Coeur/ClasseurExcel.swift` | Écriture .xlsx |
| `Coeur/Sauvegarde.swift` | Sauvegarde, contrôle, restauration |
| `App/Lanceur.swift` | Démarrage, fenêtres, menus, modes de vérification |
| `App/AppModel.swift` | Modèle de vue principal |
| `App/Services.swift` | Lecture des fichiers importés, notifications |
| `App/ServicesPDF.swift` | Lecture, contrôle et fusion des PDF, visionneuse |
| `App/MoteursIA.swift` | Réseau, trousseau, IA d'Apple, profils, accord avant envoi |
| `App/ReglagesIA.swift` | Paramètres > Intelligence artificielle |
| `App/AssistantImport.swift`, `ApercuImport.swift` | Assistant en 8 étapes, aperçu, rapport |
| `App/LectureView.swift` | « Suivre la formation » : sommaire, page du PDF, notes, avancement |
| `App/MarquesView.swift` | Marques des parties : les poser, les configurer |
| `App/BibliothequeView.swift` | Bibliothèque et fiche d'une formation |
| `App/ConversationView.swift` | Conversation et sources |
| `App/Verifications.swift` | Parcours complets sans interface (`--verifier`) |
| `App/RacineView.swift` | Barre latérale et chronomètre |
| `App/TableauView.swift` | Tableau de bord |
| `App/FormationsView.swift`, `FormationView.swift` | Liste, cartes, arborescence |
| `App/FicheElement.swift` | Fiche détaillée, notes, ressources |
| `App/ImportView.swift` | Import des autres formats |
| `App/PlanificationView.swift` | Calendrier et Gantt |
| `App/SessionsTagsView.swift` | Sessions et tags |
| `App/RechercheStatistiques.swift` | Recherche globale, statistiques, propositions |
| `App/RapportPDF.swift` | Export PDF |
| `App/ReglagesView.swift`, `Composants.swift` | Paramètres, éléments d'interface communs |

## Étendre

- **Un nouveau format d'import** : une fonction qui renvoie des `LigneSource`, puis un cas dans `Extracteur.lire`.
- **Un autre fournisseur d'IA** : une ligne dans `FournisseurIA.tous`. Un nouvel `AdaptateurIA` seulement si son protocole est inédit.
- **Un nouveau champ** : une étape de migration de plus dans `Magasin.migrer`.

## Langues

```mermaid
flowchart LR
  C["Code<br/>L(variable, français)"] -->|Outils/langues.py| F["fr.txt"]
  F & T["en, es, ar.txt"] --> A["Application"] -->|copie, puis fusion| U["Dossier Langues<br/>de l'utilisateur"] --> E["Écran"]
```

- La langue est fixée au lancement (`Langues.demarrer`), avant la première fenêtre : les menus, les dialogues d'AppKit et le sens des fenêtres ne changent pas dans une application ouverte. Le choix relance donc l'application.
- `.origine/` garde le dernier fichier livré. La fusion à trois distingue une ligne changée par l'utilisateur d'une ligne changée par une mise à jour.
- Une ligne dont les repères `{0}` diffèrent est ignorée et signalée, jamais affichée.
- SwiftUI inverse les écrans. Le Gantt calcule lui-même ses positions, le rapport PDF et le classeur Excel ont leur propre réglage de sens.

## Recommencer une formation

`Magasin.recommencer` travaille dans une transaction. `AppModel` crée avant une sauvegarde contrôlée et un export JSON de la formation ; si l'un échoue, rien n'est modifié.
