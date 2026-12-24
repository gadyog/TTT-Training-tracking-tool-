# Contributing · Contribuer

## English

### Report a problem or suggest an idea

Open an [issue](../../issues) in English or French. For a problem, give your macOS version, the app version, what you did, what you expected and what happened. Never attach an API key or a private document.

### Improve or add a translation

No programming needed. Texts are in `Ressources/Langues/`, one line per text:

```
commun.annuler = Cancel
commun.supprimer_0 = Delete “{0}”?
```

- Change only what follows the `=` sign, and keep the `{0}`, `{1}` and `\n` markers.
- For a new language, use **Settings > General > Export a template…**. Name the file with the language code, such as `de.txt`, and fill in the first three lines: name, region, reading direction. The app can load it straight away with **Add a language…**.
- Then attach the file to an issue, or open a pull request.

```bash
python3 Outils/langues.py            # rebuilds fr.txt from the code and checks the other files
python3 Outils/langues.py manque es  # lists the texts still to translate
```

### Change the code

- `Sources/Coeur` holds the logic and has no interface: add a test in `Tests/CoeurTests`. `App` holds the interface.
- Code and comments are in French. No external dependency.
- A new text is written `L("section.variable", "Texte français {0}", value)`, then run `Outils/langues.py`.
- Test with `--donnees <temporary folder>`, never with your own data.
- Two rules always hold: nothing is changed without the user's approval, and no import may lose tracking data.

Please open an issue before starting a large change. Contributions are published under the project's [MIT licence](LICENSE).

### Publish a version

1. Update `VERSION` in `construire.sh`, the version in the Xcode project, and `CHANGELOG.md` in both languages.
2. Merge into `main`. If this version number is not published yet, GitHub builds the app, tests it, installs it from the `.dmg`, checks it, then publishes the version. If any step fails, nothing is published.

## Français

### Signaler un problème ou proposer une idée

Ouvrez une [issue](../../issues), en français ou en anglais. Pour un problème, donnez la version de macOS, celle de l'application, ce que vous avez fait, ce que vous attendiez et ce qui s'est passé. Ne joignez jamais de clé d'API ni de document privé.

### Améliorer ou ajouter une traduction

Aucune programmation. Les textes sont dans `Ressources/Langues/`, une ligne par texte :

```
commun.annuler = Annuler
commun.supprimer_0 = Supprimer « {0} » ?
```

- Changez seulement ce qui suit le signe `=`, et gardez les repères `{0}`, `{1}` et `\n`.
- Pour une nouvelle langue : **Paramètres > Général > Exporter un modèle…**. Nommez le fichier avec le code de la langue, comme `de.txt`, et remplissez les trois premières lignes : nom, région, sens de lecture. L'application peut le charger aussitôt avec **Ajouter une langue…**.
- Joignez ensuite le fichier à une issue, ou ouvrez une pull request.

```bash
python3 Outils/langues.py            # régénère fr.txt depuis le code et contrôle les autres fichiers
python3 Outils/langues.py manque es  # liste les textes à traduire
```

### Modifier le code

- `Sources/Coeur` contient la logique, sans interface : ajoutez un test dans `Tests/CoeurTests`. `App` contient l'interface.
- Code et commentaires en français. Aucune dépendance externe.
- Un nouveau texte s'écrit `L("section.variable", "Texte français {0}", valeur)`, puis lancez `Outils/langues.py`.
- Essayez avec `--donnees <dossier temporaire>`, jamais avec vos propres données.
- Deux règles ne changent pas : rien n'est modifié sans l'accord de l'utilisateur, et aucun import ne doit perdre de données de suivi.

Ouvrez une issue avant de commencer un gros changement. Les contributions sont publiées sous la [licence MIT](LICENSE) du projet.

### Publier une version

1. Mettez à jour `VERSION` dans `construire.sh`, la version du projet Xcode et `CHANGELOG.md` dans les deux langues.
2. Fusionnez dans `main`. Si ce numéro de version n'est pas encore publié, GitHub compile l'application, la teste, l'installe depuis le `.dmg`, la contrôle, puis publie la version. Si une étape échoue, rien n'est publié.
