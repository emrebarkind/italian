# Content generator

Drafts one day of lesson content with AI, attaches an independent language review, and writes everything to Sanity as `in_review` drafts. The editor checks, fixes and approves in Sanity Studio. Only approved content reaches the app. After approval, `narrate` records the approved story and words in Giulia's voice onto drafts; the editor listens in Studio and publishes.

Every command spends credits only when it runs against real APIs; tests use fakes. Ask the owner before running `generate` or `narrate --yes`.

## Setup

```sh
npm --prefix tools/content install
cp tools/content/.env.example tools/content/.env   # fill in the keys; .env is gitignored
```

The region document (e.g. slug `rome`) must already exist in Sanity.

Claude runs on Amazon Bedrock by default (`LLM_PROVIDER=bedrock`, paid from AWS credits; setup in `docs/aws-bedrock-setup.md`). Set `LLM_PROVIDER=anthropic` and `ANTHROPIC_API_KEY` to use the Anthropic API instead. Both roles run on Claude Sonnet 4.6 for now (`models.ts`); the Claude 5.6 targets are Opus 5.6 for drafting and Sonnet 5.6 for review. Switch a role with `CLAUDE_MODEL_DRAFT=claude-opus-5-6` / `CLAUDE_MODEL_REVIEW=claude-sonnet-5-6` in `.env` once the AWS quota opens. A declined request (refusal) stops with a clear message; nothing is written. On the Anthropic API, Claude 5 models also get the server-side refusal fallback. Logged costs use Anthropic list prices; the AWS bill is the real cost.

## Commands

```sh
# Draft a day: the draft model drafts, the review model reviews, drafts land in Sanity.
npm --prefix tools/content run generate -- --region rome --day 2 --plan plans/rome.yaml \
  [--overwrite-drafts] [--revise-approved] [--from-draft runs/draft-rome-2-<time>.json]

# Narrate the day's approved story and words. Without --yes it only prints the cost estimate.
npm --prefix tools/content run narrate -- --region rome --day 2 [--yes] [--force]
```

Paths are relative to `tools/content/`. `--force` re-narrates documents that already have audio.

- `generate` writes drafts with fixed ids (`drafts.day-rome-2`, `drafts.story-rome-2`, `drafts.game-rome-2`, `drafts.chat-rome-2`, `drafts.word-rome-2-caffe`, `drafts.culture-rome-2-1`…), so re-running replaces the drafts instead of duplicating them. If drafts already exist for the day it stops before any model call; `--overwrite-drafts` replaces them (unpublished Studio edits are lost). It refuses to run if any of those documents is already published as `approved`, unless `--revise-approved` is given: then it still writes only the `drafts.*` versions, and learners keep the approved version until the editor publishes the new drafts. It never sets `approved` itself. The review report is in each document's `reviewReport` field (the day document has the full report). If a step after the draft fails (review, Sanity write), the draft is saved to `runs/draft-…json`; `--from-draft <file>` resumes without paying for the draft again.
- `narrate` reads the published day document and its referenced story and words, and narrates only those whose published status is `approved`. It sends their text to ElevenLabs (`POST /v1/text-to-speech/{voice_id}/with-timestamps`, model `eleven_multilingual_v2`) and uploads the mp3 to Sanity. It never changes a published document: it writes `audio` (and, for stories, `alignment`: word-start character offsets in the story's surface text, `[[id|surface]]` markers replaced by their surface text, with start times in seconds) onto `drafts.<id>`, copying the published document when no draft exists. Only those two fields change. Listen in Studio and publish to release the audio. Documents whose draft has different text are skipped. A dry run (no `--yes`) needs no ElevenLabs keys.
- Each run appends its token and character costs to `tools/content/runs/<yyyy-mm-dd>.json` (gitignored).

## Hand-written drafts

`drafts/` holds content written by hand (no LLM), e.g. `drafts/unit-exam-rome.json`, the Rome unit exam. An editor writes it to Sanity as a draft with `npm run editor -- put --file drafts/unit-exam-rome.json`, then sets its region in Studio. The app shows the exam only after the owner approves it and its story is narrated.

## Plan file

One YAML file per unit, e.g. `plans/rome.yaml`. Gatto teaches; days never set tourist tasks (tickets, directions, shopping deals):

```yaml
region: rome            # region slug in Sanity
cefr: A0                # must equal the unit's level in curriculum.yaml
days:
  - number: 2
    theme: Al bar
    category: Food      # Social life | Food | Art | History | Traditions | Family | Daily life | Leisure
    grammarFocus: "vorrei + un / una"   # the day's one grammar point
    notice:             # the Notice step: a question about the story, then the rule (max 3 sentences)
      question: 'What comes right after "vorrei" each time in the story?'
      rule: '"Vorrei" means "I would like". Put "un" before a masculine word and "una" before a feminine one.'
    patterns:           # 2 or more useful sentences; copied into the chat scenario
      - { italian: "Vorrei un caffè, per favore.", english: "I'd like a coffee, please." }
      - { italian: "Il conto, per favore.", english: "The bill, please." }
    targetWords:        # 3 or more; 4-6 recommended
      - { italian: "il caffè", english: "coffee" }      # id derived: w_caffe
      - { italian: "vorrei", english: "I would like" }
      - { italian: "il conto", english: "the bill", id: w_conto }  # optional explicit id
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

Things the editor adds in Studio before approving: optional pictures for word-match items (without one the app shows a text card), the painting image (from `imageSource`) and its hotspot boxes, and story covers.
