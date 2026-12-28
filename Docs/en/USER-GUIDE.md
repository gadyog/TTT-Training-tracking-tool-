# LearningTrack AI 1.5: user guide

[Version française](../Guide%20utilisateur.md)

## The essentials in one diagram

```mermaid
flowchart LR
  A["<b>Import</b><br/>one or more PDFs"] --> B["<b>Review</b><br/>every change"] --> C["<b>Plan</b><br/>dates and pace"] --> D["<b>Work</b><br/>timer or manual entry"] --> E["<b>Complete</b><br/>when you decide"]
  D --> D
```

On first launch, **Load my AI Delivery Lead path** installs a sample course in French, already split into chapters.

![Dashboard (sample data)](../../captures/en/tableau-clair.png)

| You want to | Do this |
|---|---|
| Import one or more PDFs | **Cmd+I** |
| Import another format: Word, Excel, Markdown, pasted text, JSON | **Cmd+Shift+I** |
| Complete a course with new PDFs | **Library**, then **Add documents…** |
| Ask a question about your courses | **Chat** |
| Connect an AI | **Settings > Artificial intelligence** |
| Change the language | **Settings > General > Language** |
| Start a course again from zero | Right-click the course, **Restart from the beginning…** |

## Import PDFs in 8 steps

```mermaid
flowchart LR
  A["1. Documents"] --> B["2. Mode"] --> C["3. Analyse with"] --> D["4. Analysis"] --> E["5. Preview"] --> F["6. Changes"] --> G["7. Validation"] --> H["8. Filing"]
```

| Step | What you do |
|---|---|
| 1. Documents | Choose or drop the PDFs. Change their order with the arrows or by dragging. |
| 2. Mode | Create, merge and create, or only prepare. |
| 3. Analyse with | Local rules, Apple's AI or one of your connections. |
| 4. Analysis | Follow the progress bar. Stopping keeps what is already done. |
| 5. Preview | Compare the documents, on the left, with the structure, on the right. Correct it. |
| 6. Changes | Accept, reject or edit each suggestion. |
| 7. Validation | Read the summary. Anything blocking is explained. |
| 8. Filing | Turn on tracking, or file in the library. |

**Close and resume later** keeps everything. The import waits for you in the library, at the same step.

![Step 1: the documents and their order](../../captures/en/import-1.png)

### The three modes

| Mode | Merged PDF | Course created | Originals kept |
|---|---|---|---|
| Create a course | No | Yes | Yes |
| Merge and create a course | Yes | Yes | Yes |
| Prepare the documents only | If you tick it | Later, in one click | Yes |

The original is never modified: the app works on a copy.

### What is recognised

Detection keywords exist in French, English, Spanish and Arabic.

| In the PDF | Becomes |
|---|---|
| `Module II: …`, `Part 3 - …` | Module |
| `Chapter 1: …` | Chapter |
| `1.1 …` | Sub-chapter |
| `Exercise 1: …`, `Project: …`, `Quiz: …` | Activity |
| `(2 h)`, `(30 min)` | Estimated duration |

A scanned PDF, made of images, cannot be read. The app tells you. A protected PDF asks for its password, which is not saved.

### The preview

![Step 5: the document and the structure](../../captures/en/import-5.png)

- Click a row to show its page.
- Click a title to rewrite it. The icon changes the type.
- Drag a row onto another one to put it inside.
- An orange dot marks a change to approve in step 6.
- **Uncertain**: the title was not found word for word, or its level was deduced.
- Ordinary text stays under the lines set aside. Nothing is lost.

### The change report

![Step 6: each suggestion waits for your decision](../../captures/en/import-6.png)

Each row shows the document, the page, the original text, the suggestion, the reason and the confidence.

- **Accept**, **Reject** or **Edit…**, one by one. **Accept all** to finish quickly.
- **Continue** stays greyed out while a decision is missing.
- **Undo** cancels your last decision.
- The report can still be read later: **Library > History**.

## Library and tracking: two different things

```mermaid
flowchart LR
  I["Approved import"] --> B["<b>Library only</b><br/>can be read, does not count"]
  I --> S["<b>Tracking on</b><br/>time, calendar, statistics"]
  B -->|Turn on tracking| S
  S -->|Remove from tracking| B
```

So you can prepare several courses without starting them. Removing a course from tracking erases nothing.

![Library: structure, source page and documents](../../captures/en/bibliotheque-documents.png)

| In a course | Where |
|---|---|
| See the page a chapter comes from | **Structure**, then click the row |
| Open the PDFs, merged one included | **Documents** |
| Read past imports and their changes | **History** |
| Re-import a document, duplicate, archive, export, delete | **More** menu |

## Add documents without losing your tracking

```mermaid
flowchart LR
  A["New PDFs"] --> B["Comparison<br/>with the course"] --> C["Additions and duplicates<br/>suggested"] --> D["Your approval"] --> E["Backup,<br/>then update"]
```

| Never changes | Can be added, with your approval |
|---|---|
| Sessions, dates, time spent | New chapters and exercises |
| Notes, statuses, progress | Estimated duration, if it was missing |
| Identity of existing items | Source pages |

The app compares tracking before and after. At the slightest difference, it saves nothing.

## Import another format

**Cmd+Shift+I**, then choose a file or paste the text. Rows in **orange** are doubts: keep them or remove them. The import waits until everything is decided.

## Follow a course

![Course tree and item details (sample data)](../../captures/en/formation-clair.png)

Click an item to open its details.

| Tab | Content |
|---|---|
| Tracking | Status, progress, time, planned and actual dates, sessions |
| Notes | Notes, summary, difficulties, points to review, in Markdown |
| Resources | Tasks, links, attachments, references |

Right-click a row to add, move, plan or delete.

## Read the course in the app

![The outline, the page of the course and the tracking buttons (sample data)](../../captures/en/lecture.png)

```mermaid
flowchart LR
  A["<b>Follow the course</b>"] --> B["Reopens at the<br/>last page"] --> C["Read<br/>arrow keys"] --> D["<b>Take a note</b><br/>next to the page"] --> E["<b>Mark as completed</b><br/>when you decide"]
```

Open this screen from the sidebar, with **Follow the course** in a course, or with **Read** in the details of an item.

| You want to | Do this |
|---|---|
| Go to a part | Click it in the outline |
| More room to read | Hide the outline, with the button to the left of the title |
| Measure your time | **Start the timer**: it never starts by itself |
| Mark a part | Click **Important**, **Not applicable for now** or one of your own marks. Click again to remove it |
| Find the marked parts | Choose a mark at the top of the outline |
| Create your own marks | The settings button to the right of the marks: a name, a symbol and a color |
| Finish a part | **Mark as completed**: reaching the last page is not enough |

A mark changes neither the status nor the progress: a part marked as not applicable still counts in the percentage. A right click on a line of the outline also sets a mark.

![The "Your marks" window (sample data)](../../captures/en/marques.png)

A part goes from its first page to the one before the next part. If the start is wrong, or if you created the part by hand: go to the right page, then click **Starts on this page**.

## Record your time

```mermaid
flowchart LR
  S["Session"] --> A["Timer<br/><b>Start</b>, Pause, Stop"]
  S --> B["Manual entry<br/><b>Cmd+T</b>, past date possible"]
  A & B --> T["Exercise time"] --> U["Chapter time"] --> V["Course time"]
```

- As many sessions as you want, even several on the same day.
- Accepted durations: `1 h 30`, `1h30`, `45 min`, `90` (minutes).
- The timer pauses if the Mac goes to sleep or if you quit the app. After a crash, it comes back paused, accurate to within 20 seconds.
- A **planned** session does not count until you mark it as done.

## Progress: you decide

A recorded session never completes an exercise. Neither does 100%. Only the **Complete** button, the circle to the left of the title or the Status menu do.

A chapter's progress comes from its content, weighted by estimated durations. If one is missing, all parts are equal.

## Restart a course

Right-click a course, or open its actions menu, then **Restart from the beginning…**

![Restart a course](../../captures/en/recommencer.png)

| Reset | Kept |
|---|---|
| Completed sessions and their time | Structure, documents, source pages |
| Statuses and progress, with their comments | Tags, links, attachments, references |
| Actual dates | Estimated durations, chats |

You choose for the rest:

- **Planned dates and sessions**: shift them so that the plan starts today, keep them or delete them.
- **Tasks**: untick them or not.
- **Notes, summaries, difficulties and points to review**: kept, unless you tick their deletion.

Just before, the app makes a full backup and saves your current tracking to a file, in the backups folder under `Avant de recommencer`. That file can be imported as a separate course (**Import another format**, without the attachments). If the backup fails, nothing changes.

## Plan

In a course, choose **Plan…**. Give a start date and a number of hours per week.

![Gantt (sample data)](../../captures/en/gantt-clair.png)

- **Gantt**: planned is grey, actual is coloured. Drag the grey bar to move it, pull its right edge to change the end (left edge in Arabic).
- **Calendar**: drag a planned session or a due date to another day.
- **Work sessions**: the calendar button shifts all future sessions.
- **Settings > Notifications**: reminders for due dates and sessions, and a daily reminder.

## Search and analyse

- **Search** (Cmd+Shift+F): titles, tags, statuses, notes, dates. Filters can be combined.
- **To review** gathers items tagged #ÀRevoir and those with a filled-in points to review note.
- **Statistics**: by period, day, course, tag and type.

![Statistics (sample data)](../../captures/en/statistiques-clair.png)

## Export and back up

| Need | Where |
|---|---|
| Analyse in Excel | File menu, export everything, Excel; or right-click a course |
| Print, share | PDF export |
| Transfer a course with its sessions | JSON export, then import (without attachments) |
| Protect your data | Automatic backup every day; **Settings > Data** for a copy on an external disk |

Each backup is read back and checked. A damaged backup is refused, and your current data is backed up before any restore.

## Languages

**Settings > General > Language**: French, English, Spanish or Arabic. The app closes and reopens in the chosen language. In Arabic, the whole interface is mirrored: sidebar on the right, Gantt from right to left, Excel and PDF exports included.

### Change a text

```mermaid
flowchart LR
  A["<b>Open the languages folder</b>"] --> B["Edit <b>en.txt</b><br/>with TextEdit"] --> C["Save"] --> D["<b>Apply my changes</b>"]
```

Each language is a text file. Each line holds the variable, the = sign, then the displayed text:

`commun.annuler = Cancel`

`commun.supprimer_0 = Delete “{0}”?`

| Good to know | |
|---|---|
| `{0}`, `{1}` | A name or a number goes there. Keep them, in any order |
| `\n` | Line break |
| Badly written line | Ignored: the original text is shown, and the settings give the line number |
| App update | Your changed lines are kept |
| Going back | **Restore the original texts…** moves your versions to the `Anciennes` folder |

### Add a language

1. **Export a template…** creates a file filled with the texts of the current language.
2. Rename it with the language code: `de.txt` for German, `it.txt` for Italian.
3. Fill in the first three lines: name, region, reading direction (`gauche-droite` for left to right, `droite-gauche` for right to left).
4. Translate what follows the = sign.
5. **Add a language…** checks the file, counts the translated texts and adds it to the list.

An untranslated line is shown in French. These do not change language: the built-in guide, your own texts, the supplied tags and what is already written in the history.

## Artificial intelligence, optional

The app works entirely without AI.

### Where does your document go?

| Engine | Where does the text go? | Key |
|---|---|---|
| Local rules, no AI | Nowhere | No |
| Apple's AI | Nowhere: it runs on this Mac | No |
| Ollama, LM Studio | Nowhere, if the model is installed on this Mac | No |
| OpenAI, Claude, Gemini, Mistral, DeepSeek, OpenRouter, other | To that provider, **after your approval** | Yes |

- **Apple's AI and Ollama are two different things.** The first comes with macOS (version 26 or later, compatible Mac, Apple Intelligence turned on). Ollama and LM Studio are separate programs that you install yourself.
- An Ollama model that runs on the internet is treated as an online request.
- Apple's AI is a small model: it can miss chapters. For a well-numbered programme, the local rules are often more complete.

### Connect an AI

```mermaid
flowchart LR
  A["Choose the<br/><b>provider</b>"] --> B["Paste the<br/><b>API key</b>"] --> C["<b>Refresh</b><br/>the models"] --> D["<b>Choose</b><br/>a model"] --> E["<b>Test</b><br/>the connection"] --> F["<b>Save</b>"]
```

**Settings > Artificial intelligence > Add a connection**. You create the key on the provider's website.

![A connection](../../captures/en/ia-profil.png)

- The key goes into the macOS Keychain. It is never displayed again.
- The list of models comes from the provider. If it is missing, type the name yourself.
- The test sends a very short request, without a document.
- Keep several connections and choose the **Default engine**.

![Connections and AI available on this Mac](../../captures/en/ia-reglages.png)

### Your approval before each request

Before an online request, a window shows the recipient, the model, the content, the volume, the estimated cost and the start of the text. **Cancel**: nothing is sent. Your sessions, dates and notes are never sent.

In a chat, your approval covers the next questions about the same pages, until you close the app.

### Limits and cost

| Setting | Effect |
|---|---|
| Requests per day | Blocks beyond it (100 at first) |
| Tokens per month | Blocks beyond it |
| Price per million tokens | Used to estimate the cost |
| Budget per month | Blocks a request that could exceed it; needs the prices |

**The provider's invoice is what counts.** The displayed cost is an estimate. Without a price, it is shown as unknown.

### Chat with your courses

![An answer and its source (example)](../../captures/en/conversation-exemple.png)

1. Choose the course, then a chapter if you want.
2. Ask your question, or use **Summarise**, **Explain simply**, **Suggest exercises**.
3. Click a source, such as `[S1] python.pdf, page 1`, to see the page.

| Orange message | Meaning |
|---|---|
| A reference that does not exist was removed | The AI cited a source it had not received |
| No passage from your documents is cited | Check this answer |
| Answer without a document | It comes from the model's general knowledge |

A source shows the page given to the AI. It does not guarantee that the answer is right: read the page.

### Improve a course

**Library > More > Improve with AI** suggests tags or another organisation. **Suggest improvements…**, in a course's menu, looks for duplicates, inconsistent filing and useful tags without AI. Nothing is applied without your approval.
