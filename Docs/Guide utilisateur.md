# LearningTrack AI 1.5 : guide utilisateur

## L'essentiel en un schéma

```mermaid
flowchart LR
  A["<b>Importer</b><br/>un ou plusieurs PDF"] --> B["<b>Valider</b><br/>chaque modification"] --> C["<b>Planifier</b><br/>dates et rythme"] --> D["<b>Travailler</b><br/>chronomètre ou saisie"] --> E["<b>Terminer</b><br/>quand vous le décidez"]
  D --> D
```

Au premier lancement, **Charger mon parcours AI Delivery Lead** installe votre formation, déjà découpée en chapitres.

![Tableau de bord (données fictives)](../captures/tableau-clair.png)

| Vous voulez | Faites |
|---|---|
| Importer un ou plusieurs PDF | **Cmd+I** |
| Importer un autre format : Word, Excel, Markdown, texte collé, JSON | **Cmd+Maj+I** |
| Compléter une formation avec de nouveaux PDF | **Bibliothèque**, puis **Ajouter des documents…** |
| Poser une question sur vos cours | **Conversation** |
| Connecter une IA | **Paramètres > Intelligence artificielle** |
| Changer de langue | **Paramètres > Général > Langue** |
| Refaire une formation depuis zéro | Clic droit sur la formation, **Recommencer depuis le début…** |

## Importer des PDF en 8 étapes

```mermaid
flowchart LR
  A["1. Documents"] --> B["2. Mode"] --> C["3. Analyse par"] --> D["4. Analyse"] --> E["5. Aperçu"] --> F["6. Modifications"] --> G["7. Validation"] --> H["8. Rangement"]
```

| Étape | Ce que vous faites |
|---|---|
| 1. Documents | Choisissez ou déposez les PDF. Changez l'ordre avec les flèches ou en glissant. |
| 2. Mode | Créer, fusionner et créer, ou préparer seulement. |
| 3. Analyse par | Règles locales, IA d'Apple ou une de vos connexions. |
| 4. Analyse | Suivez la barre de progression. **Arrêter** garde ce qui est déjà fait. |
| 5. Aperçu | Comparez les documents, à gauche, et la structure, à droite. Corrigez. |
| 6. Modifications | Acceptez, refusez ou modifiez chaque proposition. |
| 7. Validation | Relisez le bilan. Un blocage est expliqué. |
| 8. Rangement | Activez le suivi, ou rangez dans la bibliothèque. |

**Fermer et reprendre plus tard** garde tout. L'import vous attend dans la bibliothèque, à la même étape.

![Étape 1 : les documents et leur ordre](../captures/import-1.png)

### Les trois modes

| Mode | PDF fusionné | Formation créée | Originaux gardés |
|---|---|---|---|
| Créer une formation | Non | Oui | Oui |
| Fusionner et créer une formation | Oui | Oui | Oui |
| Préparer les documents uniquement | Si vous le cochez | Plus tard, en un clic | Oui |

L'original n'est jamais modifié : l'application travaille sur une copie.

### Ce qui est reconnu

| Dans le PDF | Devient |
|---|---|
| `Module II : …`, `Partie 3 - …` | Module |
| `Chapitre 1 : …` | Chapitre |
| `1.1 …` | Sous-chapitre |
| `Exercice 1 : …`, `TP : …`, `Projet : …`, `Quiz : …` | Activité |
| `(2 h)`, `(30 min)` | Durée estimée |

Un PDF scanné, fait d'images, ne peut pas être lu. L'application le signale. Un PDF protégé demande son mot de passe, qui n'est pas enregistré.

### L'aperçu

![Étape 5 : le document à gauche, la structure à droite](../captures/import-5.png)

- Cliquez sur une ligne : sa page s'affiche à gauche.
- Cliquez sur un titre pour le réécrire. L'icône change le type.
- Glissez une ligne sur une autre pour la ranger dedans.
- Un point orange signale une modification à valider à l'étape 6.
- **Incertain** : le titre n'a pas été retrouvé tel quel, ou son niveau est déduit.
- Le texte courant reste sous « lignes laissées de côté ». Rien n'est perdu.

### Le rapport des modifications

![Étape 6 : chaque proposition attend votre décision](../captures/import-6.png)

Chaque ligne montre le document, la page, le texte original, la proposition, la raison et la confiance.

- **Accepter**, **Refuser** ou **Modifier…**, une par une. **Tout accepter** pour finir vite.
- **Continuer** reste grisé tant qu'une décision manque.
- **Revenir en arrière** annule votre dernière décision.
- Le rapport reste lisible ensuite : **Bibliothèque > Historique**.

## Bibliothèque et suivi : deux choses distinctes

```mermaid
flowchart LR
  I["Import validé"] --> B["<b>Bibliothèque seulement</b><br/>consultable, ne compte pas"]
  I --> S["<b>Suivi activé</b><br/>temps, calendrier, statistiques"]
  B -->|Activer le suivi| S
  S -->|Retirer du suivi| B
```

Vous pouvez donc préparer plusieurs formations sans les commencer. Retirer du suivi n'efface rien.

![Bibliothèque : structure, page d'origine et documents](../captures/bibliotheque-documents.png)

| Dans la fiche d'une formation | Où |
|---|---|
| Voir la page d'où vient un chapitre | **Structure**, puis clic sur la ligne |
| Ouvrir les PDF, fusion comprise | **Documents** |
| Relire les imports et leurs modifications | **Historique** |
| Réimporter un document, dupliquer, archiver, exporter, supprimer | Menu **Plus** |

## Ajouter des documents sans perdre son suivi

```mermaid
flowchart LR
  A["Nouveaux PDF"] --> B["Comparaison<br/>avec la formation"] --> C["Ajouts et doublons<br/>proposés"] --> D["Votre validation"] --> E["Sauvegarde,<br/>puis mise à jour"]
```

| Ne change jamais | Peut s'ajouter, avec votre accord |
|---|---|
| Sessions, dates, temps passé | Chapitres et exercices nouveaux |
| Notes, statuts, progressions | Durée estimée, si elle manquait |
| Identité des éléments existants | Pages sources |

L'application compare le suivi avant et après. Au moindre écart, elle n'enregistre rien.

## Importer un autre format

**Cmd+Maj+I**, puis choisissez un fichier ou collez le texte. Les lignes en **orange** sont des doutes : **Garder** ou **Retirer**. L'import attend que tout soit tranché.

## Suivre une formation

![Arborescence et fiche (données fictives)](../captures/formation-clair.png)

Cliquez sur un élément pour ouvrir sa fiche.

| Onglet | Contenu |
|---|---|
| Suivi | Statut, progression, temps, dates prévues et réelles, sessions |
| Notes | Notes, résumé, difficultés, points à réviser, en Markdown |
| Ressources | Tâches, liens, pièces jointes, références |

Un clic droit sur une ligne permet d'ajouter, déplacer, planifier ou supprimer.

## Lire le cours dans l'application

![Le sommaire, la page du cours et les gestes de suivi (données fictives)](../captures/lecture.png)

```mermaid
flowchart LR
  A["<b>Suivre la formation</b>"] --> B["Reprise à la<br/>dernière page"] --> C["Lire<br/>flèches du clavier"] --> D["<b>Prendre une note</b><br/>à côté de la page"] --> E["<b>Marquer comme terminé</b><br/>quand vous le décidez"]
```

Ouvrez cet écran depuis la barre latérale, avec **Suivre le cours** dans une formation, ou avec **Lire** dans la fiche d'un élément.

| Vous voulez | Faites |
|---|---|
| Aller à une partie | Cliquez dessus dans le sommaire |
| Plus de place pour lire | Masquez le sommaire, avec le bouton à gauche du titre |
| Mesurer votre temps | **Démarrer le chronomètre** : il ne démarre jamais seul |
| Marquer une partie | Cliquez sur **Important**, **Non applicable actuellement** ou une de vos marques. Un autre clic la retire |
| Retrouver les parties marquées | Choisissez une marque en haut du sommaire |
| Créer vos marques | Le bouton de réglage à droite des marques : un nom, un symbole et une couleur |
| Finir une partie | **Marquer comme terminé** : arriver à la dernière page ne suffit pas |

Une marque ne change ni le statut ni l'avancement : une partie marquée non applicable compte toujours dans le pourcentage. Un clic droit sur une ligne du sommaire pose aussi une marque.

![La fenêtre « Vos marques » (données fictives)](../captures/marques.png)

Une partie va de sa première page à celle qui précède la partie suivante. Si le début est faux, ou si vous avez créé la partie à la main : allez à la bonne page, puis cliquez sur **Commence à cette page**.

## Enregistrer son temps

```mermaid
flowchart LR
  S["Session"] --> A["Chronomètre<br/><b>Démarrer</b>, Pause, Arrêter"]
  S --> B["Saisie<br/><b>Cmd+T</b>, date passée possible"]
  A & B --> T["Temps de l'exercice"] --> U["Temps du chapitre"] --> V["Temps de la formation"]
```

- Autant de sessions que vous voulez, même plusieurs le même jour.
- Durées acceptées : `1 h 30`, `1h30`, `45 min`, `90` (minutes).
- Le chronomètre se met en pause si le Mac s'endort ou si vous quittez l'application. Après un arrêt brutal, il est retrouvé en pause, à 20 secondes près.
- Une session **planifiée** ne compte pas tant que vous ne l'avez pas marquée comme réalisée.

## Progression : c'est vous qui validez

Une session enregistrée ne termine jamais un exercice. 100 % non plus. Seul le bouton **Terminer**, le rond à gauche du titre ou le menu Statut le font.

La progression d'un chapitre vient de son contenu, pondérée par les durées estimées. S'il en manque une, toutes les parts sont égales.

## Recommencer une formation

Clic droit sur une formation, ou menu **Actions**, puis **Recommencer depuis le début…**

![Recommencer une formation](../captures/recommencer.png)

| Remis à zéro | Gardé |
|---|---|
| Sessions réalisées et leur temps | Structure, documents, pages sources |
| Statuts et progressions, avec leurs commentaires | Tags, liens, pièces jointes, références |
| Dates réelles | Durées estimées, conversations |

Vous choisissez pour le reste :

- **Dates prévues et sessions planifiées** : les reporter pour que le plan commence aujourd'hui, les garder ou les effacer.
- **Tâches** : les décocher ou non.
- **Notes, résumés, difficultés et points à réviser** : gardés, sauf si vous cochez leur effacement.

Juste avant, l'application crée une sauvegarde complète et enregistre votre suivi actuel dans un fichier, sous **Sauvegardes > Avant de recommencer**. Ce fichier s'importe comme une formation séparée (**Importer un autre format**, sans les pièces jointes). Si la sauvegarde échoue, rien ne change.

## Planifier

Dans une formation : menu **Actions > Planifier**. Indiquez une date de début et un nombre d'heures par semaine.

![Gantt (données fictives)](../captures/gantt-clair.png)

- **Gantt** : le prévu est en gris, le réel en couleur. Glissez la barre grise pour déplacer, tirez son bord droit pour changer la fin.
- **Calendrier** : glissez une session planifiée ou une échéance vers un autre jour.
- **Sessions de travail** : le bouton calendrier décale toutes les sessions futures.
- **Paramètres > Notifications** : rappels d'échéances, de sessions et rappel quotidien.

## Retrouver et analyser

- **Recherche** (Cmd+Maj+F) : titres, tags, statuts, notes, dates. Les filtres se combinent.
- **À réviser** réunit ce qui porte le tag #ÀRevoir et ce dont la note « À réviser » est remplie.
- **Statistiques** : par période, jour, formation, tag et type.

![Statistiques (données fictives)](../captures/statistiques-clair.png)

## Exporter et sauvegarder

| Besoin | Où |
|---|---|
| Analyser dans Excel | Fichier > Exporter tout > Excel, ou clic droit sur une formation |
| Imprimer, partager | Export PDF |
| Transférer une formation, sessions comprises | Export JSON, puis import (sans les pièces jointes) |
| Protéger vos données | Sauvegarde automatique chaque jour ; **Paramètres > Données** pour une copie sur un disque externe |

Chaque sauvegarde est relue et contrôlée. Une sauvegarde abîmée est refusée, et vos données actuelles sont sauvegardées avant toute restauration.

## Langues

**Paramètres > Général > Langue** : français, anglais, espagnol ou arabe. L'application se ferme puis se rouvre dans la langue choisie. En arabe, toute l'interface s'inverse : barre latérale à droite, Gantt de droite à gauche, exports Excel et PDF compris.

![Réglage de la langue (données fictives)](../captures/parametres-clair.png)

### Modifier un texte

```mermaid
flowchart LR
  A["<b>Ouvrir le dossier des langues</b>"] --> B["Modifier <b>fr.txt</b><br/>avec TextEdit"] --> C["Enregistrer"] --> D["<b>Appliquer mes modifications</b>"]
```

Chaque langue est un fichier texte. Chaque ligne porte la variable, le signe =, puis le texte affiché :

`commun.annuler = Annuler`

`commun.supprimer_0 = Supprimer « {0} » ?`

| À savoir | |
|---|---|
| `{0}`, `{1}` | Un nom ou un nombre y sera placé. À garder, dans l'ordre que vous voulez |
| `\n` | Retour à la ligne |
| Ligne mal écrite | Ignorée : le texte d'origine s'affiche, et les réglages indiquent le numéro de la ligne |
| Mise à jour de l'application | Vos lignes modifiées sont gardées |
| Revenir en arrière | **Rétablir les textes d'origine…** range vos versions dans « Anciennes » |

### Ajouter une langue

1. **Exporter un modèle…** crée un fichier rempli avec les textes de la langue en cours.
2. Renommez-le avec le code de la langue : `de.txt` pour l'allemand, `it.txt` pour l'italien.
3. Remplissez les trois premières lignes : nom, région, sens de lecture.
4. Traduisez ce qui suit le signe =.
5. **Ajouter une langue…** contrôle le fichier, compte les textes traduits et l'ajoute au choix.

Une ligne non traduite s'affiche en français. Ne changent pas de langue : ce guide, vos propres textes, les tags fournis et ce qui est déjà écrit dans l'historique.

## Intelligence artificielle, facultative

L'application fonctionne entièrement sans IA.

### Où part votre document ?

| Moteur | Où part le texte ? | Clé |
|---|---|---|
| Règles locales, sans IA | Nulle part | Non |
| IA d'Apple | Nulle part : elle tourne sur ce Mac | Non |
| Ollama, LM Studio | Nulle part, si le modèle est installé sur ce Mac | Non |
| OpenAI, Claude, Gemini, Mistral, DeepSeek, OpenRouter, autre | Chez ce fournisseur, **après votre accord** | Oui |

- **IA d'Apple et Ollama sont deux choses différentes.** La première est fournie par macOS (version 26 ou plus, Mac compatible, Apple Intelligence activée). Ollama et LM Studio sont des logiciels séparés, à installer vous-même.
- Un modèle Ollama « exécuté sur internet » est traité comme un envoi en ligne.
- L'IA d'Apple est un petit modèle : elle peut oublier des chapitres. Pour un programme bien numéroté, les règles locales sont souvent plus complètes.

### Connecter une IA

```mermaid
flowchart LR
  A["Choisir le<br/><b>fournisseur</b>"] --> B["Coller la<br/><b>clé d'API</b>"] --> C["<b>Actualiser</b><br/>les modèles"] --> D["<b>Choisir</b><br/>un modèle"] --> E["<b>Tester</b><br/>la connexion"] --> F["<b>Enregistrer</b>"]
```

**Paramètres > Intelligence artificielle > Ajouter une connexion**. La clé se crée sur le site du fournisseur.

![Une connexion](../captures/ia-profil.png)

- La clé va dans le trousseau de macOS. Elle n'est plus jamais affichée.
- La liste des modèles vient du fournisseur. Si elle manque, saisissez le nom à la main.
- Le test envoie une très courte demande, sans document.
- Gardez plusieurs connexions et choisissez le **Moteur par défaut**.

![Connexions et IA disponibles sur ce Mac](../captures/ia-reglages.png)

### Votre accord avant chaque envoi

Avant un envoi en ligne, une fenêtre indique le destinataire, le modèle, le contenu, le volume, le coût estimé et le début du texte. **Annuler** : rien ne part. Vos sessions, dates et notes ne sont jamais envoyées.

Dans une conversation, l'accord vaut pour les questions suivantes sur les mêmes pages, jusqu'à la fermeture de l'application.

### Limites et coût

| Réglage | Effet |
|---|---|
| Demandes par jour | Bloque au-delà (100 au départ) |
| Jetons par mois | Bloque au-delà |
| Prix par million de jetons | Sert à estimer le coût |
| Budget par mois | Bloque une demande qui pourrait le dépasser ; demande les prix |

**La facture du fournisseur fait foi.** Le coût affiché est une estimation. Sans prix renseigné, il est indiqué comme inconnu.

### Converser avec ses cours

![Une réponse et sa source (exemple)](../captures/conversation-exemple.png)

1. Choisissez la formation, puis un chapitre si vous voulez.
2. Posez votre question, ou utilisez **Résumer**, **Expliquer simplement**, **Proposer des exercices**.
3. Cliquez sur une source, comme `[S1] python.pdf, page 1`, pour voir la page.

| Message orange | Sens |
|---|---|
| Référence inexistante retirée | L'IA a cité une source qu'elle n'avait pas reçue |
| Aucun passage de vos documents n'est cité | Vérifiez cette réponse |
| Réponse sans document | Elle vient des connaissances générales du modèle |

Une source montre la page donnée à l'IA. Elle ne garantit pas que la réponse est juste : relisez la page.

### Améliorer une formation

**Bibliothèque > Plus > Améliorer avec l'IA** propose des tags ou une autre organisation. **Proposer des améliorations…**, dans le menu d'une formation, cherche sans IA les doublons, les rangements incohérents et les tags utiles. Rien n'est appliqué sans votre accord.
