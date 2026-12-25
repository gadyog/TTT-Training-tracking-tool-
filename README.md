<p align="center"><img src="Ressources/icone.png" width="110" alt="App icon"></p>

<h1 align="center">TTT · Training Tracking Tool</h1>

<p align="center"><b>LearningTrack AI</b>, a native macOS app to organise your training courses and track the time spent on every chapter.<br>
Offline · No account · No telemetry · AI optional</p>

<p align="center"><a href="../../releases"><img src="https://img.shields.io/github/v/release/gadyog/TTT-Training-tracking-tool-?label=version" alt="Latest version"></a> <a href="../../actions/workflows/version.yml"><img src="https://github.com/gadyog/TTT-Training-tracking-tool-/actions/workflows/version.yml/badge.svg?branch=main" alt="Build status"></a> <img src="https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-0e7f82" alt="macOS 14 or later, Apple Silicon"> <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-0e7f82" alt="MIT licence"></a></p>

<p align="center"><a href="#english">English</a> · <a href="#français">Français</a></p>

![Dashboard, sample data](captures/en/tableau-clair.png)

---

# English

**TTT** is the project. **LearningTrack AI** is the app it builds.

## Why

Course PDFs pile up, and it is hard to know what is done, what is late and how much time each chapter really took. LearningTrack AI turns your documents into a structured course, then tracks your work on it.

```mermaid
flowchart LR
  A["<b>Import</b><br/>one or more PDFs"] --> B["<b>Review</b><br/>every change"] --> C["<b>Plan</b><br/>dates and pace"] --> D["<b>Work</b><br/>timer or manual entry"] --> E["<b>Complete</b><br/>when you decide"]
```

## Features

| Feature | In short |
|---|---|
| Course structure | Modules, chapters, sub-chapters, lessons, exercises, projects, at any depth |
| Time tracking | Timer or manual entry, several sessions a day, totals from exercise to course |
| Course reader | Pages of your PDFs next to the outline, notes and timer, reopened where you stopped |
| Planning | Calendar and Gantt chart with drag and drop, planned against actual, reminders |
| PDF import | 8-step assistant for one or more PDFs, optional merge, change report to approve |
| Other imports | Word, Excel, Markdown, pasted text, JSON |
| Library | Original documents, source pages, import history |
| Search and statistics | By period, day, course, tag and type |
| Export | Excel, PDF, CSV, JSON |
| Backups | Automatic every day, read back and checked |
| Restart a course | Tracking back to zero, structure and documents kept, backup made first |
| Languages | English, French, Spanish, Arabic with a full right-to-left interface. Add your own with a text file |
| Optional AI | Apple's on-device model, Ollama, LM Studio, OpenAI, Claude, Gemini, Mistral, DeepSeek, OpenRouter, or a compatible API |

| Gantt | Course and item details |
|---|---|
| ![Gantt](captures/en/gantt-clair.png) | ![Course](captures/en/formation-clair.png) |
| **Statistics** | **Arabic, right to left** |
| ![Statistics](captures/en/statistiques-clair.png) | ![Arabic Gantt](captures/arabe-gantt.png) |

All screenshots use sample data.

## Principles

- **You decide.** Nothing is marked complete, imported or changed by AI without your approval.
- **Nothing is lost.** Adding documents to a course never erases sessions, dates or notes. The app compares tracking before and after, and cancels everything at the slightest difference.
- **Private.** Your data stays on your Mac. A document leaves it only if you connect an online AI and approve the request.
- **Keys are safe.** API keys are stored in the macOS Keychain and never displayed again.

## Install

**Requirements:** macOS 14 or later, Apple Silicon Mac (M1 or later).

1. Download the `.dmg` from [Releases](../../releases).
2. Open it and drag **LearningTrack AI** onto **Applications**.
3. The app is not notarised by Apple, so macOS blocks it the first time. Go to **System Settings > Privacy & Security** and click **Open Anyway**.

On first launch, start from scratch, import a PDF, or load the sample course (in French).

To change the language: **Settings > General > Language**. The first launch follows the language of your Mac when it is supported.

## Known limits

- Scanned PDFs made of images cannot be read (no OCR).
- The user guide built into the app is in French. The English version is [here](Docs/en/USER-GUIDE.md).
- The English, Spanish and Arabic texts have not been reviewed by native speakers. Corrections are welcome.
- Online AI providers were tested with a simulated server, not with real paid keys.

## Build

With Apple's command line tools (`xcode-select --install`), Xcode is not needed:

```bash
./construire.sh        # builds the app and the .dmg, then prints where they are
```

Keep the folder out of OneDrive or iCloud, and out of any path containing `:`, which breaks Swift tools.

With Xcode 16 or later, open `LearningTrackAI.xcodeproj`, choose the "LearningTrack AI" scheme and press Cmd+R.

## Test

`swift test` runs the core tests on Linux or on a Mac with Xcode. The app can also check itself, using a temporary folder instead of your data:

```bash
python3 Outils/faux_serveur.py 18765 &      # simulated AI services
LearningTrackAI --verifier Tests/Essais --donnees /tmp/ttt-check --motdepasse secret --serveur http://127.0.0.1:18765
```

| Option | Effect |
|---|---|
| `--donnees folder` | Uses this data folder instead of yours |
| `--langue en` | Forces a language for this launch |
| `--exports folder` | Writes the Excel, PDF, CSV and JSON exports without a dialog |
| `--captures folder` | Takes a screenshot of every screen |
| `--analyser file.pdf` | Prints the structure detected in a document |

## Documentation

| Looking for | English | French |
|---|---|---|
| How to use the app | [User guide](Docs/en/USER-GUIDE.md) | [Guide](Docs/Guide%20utilisateur.md), [PDF](Docs/Guide%20utilisateur.pdf) |
| How the code works | [Architecture](Docs/en/ARCHITECTURE.md) | [Architecture](Docs/ARCHITECTURE.md) |
| How data is stored | [Data model](Docs/en/DATA-MODEL.md) | [Modèle de données](Docs/MODELE-DE-DONNEES.md) |
| What changed | [Changelog](CHANGELOG.md) | [Changelog](CHANGELOG.md) |
| Contributing, translating | [Contributing](CONTRIBUTING.md) | [Contributing](CONTRIBUTING.md) |
| Privacy and security | [Security](SECURITY.md) | [Security](SECURITY.md) |

The code, its comments and its file names are in French.

## Licence

[MIT](LICENSE): free to use, modify and share, as long as the copyright notice is kept. The software comes without warranty.

---

# Français

**TTT** est le projet. **LearningTrack AI** est l'application qu'il produit.

## Pourquoi

Les PDF de formation s'accumulent, et il devient difficile de savoir ce qui est fait, ce qui est en retard et combien de temps chaque chapitre a vraiment pris. LearningTrack AI transforme vos documents en formation structurée, puis suit votre travail.

```mermaid
flowchart LR
  A["<b>Importer</b><br/>un ou plusieurs PDF"] --> B["<b>Valider</b><br/>chaque modification"] --> C["<b>Planifier</b><br/>dates et rythme"] --> D["<b>Travailler</b><br/>chronomètre ou saisie"] --> E["<b>Terminer</b><br/>quand vous le décidez"]
```

## Fonctions

| Fonction | En bref |
|---|---|
| Structure d'une formation | Modules, chapitres, sous-chapitres, leçons, exercices, projets, sans limite de profondeur |
| Suivi du temps | Chronomètre ou saisie, plusieurs sessions par jour, totaux de l'exercice à la formation |
| Lecture du cours | Pages de vos PDF à côté du sommaire, des notes et du chronomètre, rouvertes où vous vous étiez arrêté |
| Planification | Calendrier et Gantt à la souris, prévu et réel, rappels |
| Import de PDF | Assistant en 8 étapes pour un ou plusieurs PDF, fusion facultative, rapport de modifications à valider |
| Autres imports | Word, Excel, Markdown, texte collé, JSON |
| Bibliothèque | Documents originaux, pages d'origine, historique des imports |
| Recherche et statistiques | Par période, jour, formation, tag et type |
| Export | Excel, PDF, CSV, JSON |
| Sauvegardes | Automatiques chaque jour, relues et contrôlées |
| Recommencer une formation | Suivi remis à zéro, structure et documents gardés, sauvegarde faite avant |
| Langues | Français, anglais, espagnol, arabe avec une interface entièrement inversée. Ajoutez la vôtre avec un fichier texte |
| IA facultative | Modèle d'Apple sur le Mac, Ollama, LM Studio, OpenAI, Claude, Gemini, Mistral, DeepSeek, OpenRouter ou une API compatible |

| Tableau de bord | Gantt |
|---|---|
| ![Tableau de bord](captures/tableau-clair.png) | ![Gantt](captures/gantt-clair.png) |

Toutes les captures montrent des données fictives.

## Principes

- **Vous décidez.** Rien n'est terminé, importé ou modifié par une IA sans votre accord.
- **Rien n'est perdu.** Ajouter des documents à une formation n'efface jamais les sessions, les dates ni les notes. L'application compare le suivi avant et après, et annule tout au moindre écart.
- **Privé.** Vos données restent sur votre Mac. Un document n'en sort que si vous connectez une IA en ligne et acceptez l'envoi.
- **Clés protégées.** Les clés d'API sont dans le trousseau de macOS et ne sont plus jamais affichées.

## Installer

**Il faut :** macOS 14 ou plus récent, un Mac Apple Silicon (M1 ou plus récent).

1. Téléchargez le `.dmg` depuis [Releases](../../releases).
2. Ouvrez-le et glissez **LearningTrack AI** sur **Applications**.
3. L'application n'est pas notariée par Apple : macOS la bloque la première fois. Ouvrez **Réglages Système > Confidentialité et sécurité**, puis cliquez sur **Ouvrir quand même**.

Au premier lancement, partez de zéro, importez un PDF ou chargez la formation d'exemple.

Pour changer de langue : **Paramètres > Général > Langue**. Le premier lancement suit la langue du Mac si elle est disponible.

## Limites connues

- Les PDF scannés, faits d'images, ne peuvent pas être lus (pas de reconnaissance de texte).
- Le guide intégré à l'application est en français. La version anglaise est [ici](Docs/en/USER-GUIDE.md).
- Les textes anglais, espagnols et arabes n'ont pas été relus par des locuteurs natifs. Les corrections sont bienvenues.
- Les IA en ligne ont été testées avec un serveur simulé, pas avec de vraies clés payantes.

## Compiler

Avec les outils en ligne de commande d'Apple (`xcode-select --install`), sans Xcode :

```bash
./construire.sh        # crée l'application et le .dmg, puis affiche leur emplacement
```

Placez le dossier hors d'OneDrive ou d'iCloud, et hors d'un chemin contenant « : », qui gêne les outils Swift.

Avec Xcode 16 ou plus récent, ouvrez `LearningTrackAI.xcodeproj`, choisissez le schéma « LearningTrack AI », puis Cmd+R.

## Tester

`swift test` lance les tests du cœur sous Linux, ou sur un Mac avec Xcode. L'application sait aussi se contrôler elle-même, dans un dossier temporaire et non dans vos données :

```bash
python3 Outils/faux_serveur.py 18765 &      # faux services d'IA
LearningTrackAI --verifier Tests/Essais --donnees /tmp/essai-verif --motdepasse secret --serveur http://127.0.0.1:18765
```

| Option | Effet |
|---|---|
| `--donnees dossier` | Utilise ce dossier de données au lieu du vôtre |
| `--langue ar` | Impose une langue pour ce lancement |
| `--exports dossier` | Écrit les exports Excel, PDF, CSV et JSON sans dialogue |
| `--captures dossier` | Capture chaque écran |
| `--analyser fichier.pdf` | Affiche la structure détectée dans un document |
| `--reels`, `--apple` | Avec `--verifier` : vrais fournisseurs avec une fausse clé, IA d'Apple de ce Mac |

Les PDF d'essai sont fournis. `Outils/essais.py` les recrée (demande reportlab et pypdf).

## Documentation

Le tableau des documents, en anglais et en français, est [plus haut](#documentation). Le code, ses commentaires et ses noms de fichiers sont en français.

**Refaire le guide PDF :** modifiez `Docs/Guide utilisateur.md`, lancez `python3 Outils/guide.py`, ouvrez `Docs/guide.html` dans un navigateur, imprimez-le sous `Docs/Guide utilisateur.pdf`, puis relancez `./construire.sh`.

## Licence

[MIT](LICENSE) : vous pouvez utiliser, modifier et partager le projet, à condition de garder la mention d'auteur. Le logiciel est fourni sans garantie.
