# Content generator

Drafts one day of lesson content with AI, attaches an independent language review, and writes everything to Sanity as `in_review` drafts. The editor checks, fixes and approves in Sanity Studio. Only approved content reaches the app. After approval, `narrate` records the approved story and words in Giulia's voice.

Every command spends credits only when it runs against real APIs; tests use fakes. Ask the owner before running `generate` or `narrate --yes`.

## Setup

```sh
npm --prefix tools/content install
cp tools/content/.env.example tools/content/.env   # fill in the keys; .env is gitignored
```

The region document (e.g. slug `rome`) must already exist in Sanity.

## Commands

```sh
# Draft a day: Claude Opus 5.5 drafts, Claude Sonnet 5.5 reviews, drafts land in Sanity.
npm --prefix tools/content run generate -- --region rome --day 2 --plan plans/rome.yaml

# Narrate the day's approved story and words. Without --yes it only prints the cost estimate.
npm --prefix tools/content run narrate -- --region rome --day 2 [--yes] [--force]
```

`--plan` is relative to `tools/content/`. `--force` re-narrates documents that already have audio.

- `generate` writes drafts with fixed ids (`drafts.day-rome-2`, `drafts.story-rome-2`, `drafts.game-rome-2`, `drafts.chat-rome-2`, `drafts.word-rome-2-caffe`, `drafts.culture-rome-2-1`…), so re-running replaces the drafts instead of duplicating them (unpublished Studio edits to those drafts are overwritten; publish what you want to keep first). It refuses to run if any of those documents is already published as `approved`, and it never sets `approved` itself. The review report is in each document's `reviewReport` field (the day document has the full report).
- `narrate` reads only published documents whose status is `approved`, sends their text to ElevenLabs (`POST /v1/text-to-speech/{voice_id}/with-timestamps`, model `eleven_multilingual_v2`), uploads the mp3 to Sanity and sets `audio` (and, for stories, `alignment`: word-start character offsets in the story's surface text, `[[id|surface]]` markers replaced by their surface text, with start times in seconds).
- Each run appends its token and character costs to `tools/content/runs/<yyyy-mm-dd>.json` (gitignored).

## Plan file

One YAML file per region, e.g. `plans/rome.yaml`:

```yaml
region: rome            # region slug in Sanity
cefr: A0                # A0 | A1 | A2 | B1 | B2 | C1 | C2
days:
  - number: 2
    theme: Al bar
    category: Food      # story category label
    targetWords:        # 3 or more; 4-6 recommended
      - { italian: "il caffè", english: "coffee" }      # id derived: w_caffe
      - { italian: "vorrei", english: "I would like" }
      - { italian: "il conto", english: "the bill", id: w_conto }  # optional explicit id
    phrases: ["Vorrei un caffè, per favore."]   # optional; copied into the chat scenario
    game: wordMatch     # wordMatch | painting
    listenRound: true   # optional, word match only (default false)
    chat:
      giuliaRole: Barista at a busy bar in Rome
      userTask: Order an espresso and a cornetto, then ask for the bill.
  - number: 5
    # ...
    game: painting
    painting:           # required when game is painting; public-domain work only
      title: The Calling of Saint Matthew
      artist: Caravaggio
      year: 1600
      imageSource: https://commons.wikimedia.org/wiki/File:...
```

Word ids are `w_` plus the Italian without its leading article, accents removed, other characters turned into `_` (`l'acqua` → `w_acqua`, `dov'è?` → `w_dov_e`). A word id must be unique across the dataset; `generate` stops if another day already uses it. `test/fixtures/plan.yaml` is a small working example.

Things the editor adds in Studio before approving: pictures for word-match items, the painting image (from `imageSource`) and its hotspot boxes, and story covers.
