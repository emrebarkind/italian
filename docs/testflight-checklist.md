# TestFlight checklist

Everything the code cannot do by itself before the first TestFlight build.
Tick each item; none of it is automated.

## Firebase

- [ ] Create the Firebase project (Blaze plan for Cloud Functions).
- [ ] `cd app && flutterfire configure --project=<id> --platforms=ios`. This
      replaces the committed stub `app/lib/firebase_options.dart` and adds
      `GoogleService-Info.plist`. Without it the app shows "Setup incomplete".
- [ ] Authentication > Sign-in method: enable **Anonymous**.
- [ ] Deploy rules and functions:
      `firebase deploy --only firestore:rules,firestore:indexes,functions`.
- [ ] Set function params and secrets: `AWS_ACCESS_KEY_ID`,
      `AWS_SECRET_ACCESS_KEY` (Bedrock, the default; or `ANTHROPIC_API_KEY`
      with `LLM_PROVIDER=anthropic`), `ELEVENLABS_API_KEY`,
      `ELEVENLABS_WEBHOOK_SECRET` (secrets); `ELEVENLABS_AGENT_ID`,
      `SANITY_PROJECT_ID`, `SANITY_DATASET`, `VOICE_USD_PER_MIN`,
      `MAX_CALL_SECONDS`, optional `LLM_PROVIDER` / `AWS_REGION` (params).

## Amazon Bedrock (Claude on AWS credits)

Steps in `docs/aws-bedrock-setup.md`.

- [ ] Bedrock model access granted in us-east-1 for Claude Sonnet 4.6 (every
      Claude role runs on it for now; ids `us.anthropic.claude-sonnet-4-6`).
- [ ] Quota increase for Claude Sonnet 5.6 / Opus 5.6 requested (Bedrock →
      Labs → Quotas, Geo cross-region row). Until it is approved, leave the
      `CLAUDE_MODEL_*` variables empty.
- [ ] Before switching drafting to Opus 5.6: confirm zero retention approval
      or owner consent and the AWS `aws_review` configuration.
- [ ] IAM user `viaggio-claude` with the `viaggio-claude` policy and an access
      key; key stored with `firebase functions:secrets:set` and in
      `tools/content/.env`, nowhere else.
- [ ] `functions/.env` copied from `functions/.env.example`
      (`LLM_PROVIDER=bedrock`, `AWS_REGION=us-east-1`, empty
      `CLAUDE_MODEL_SUMMARY` / `CLAUDE_MODEL_TRANSLATE`); redeploy after any
      change to it.
- [ ] First real call smoke test (owner approves first; one cheap call):
      tap "translate" on one Giulia line, or finish one short chat, with
      `LLM_PROVIDER=bedrock`. Confirm Bedrock Runtime accepts the request
      for Sonnet 4.6 (`anthropic_version: bedrock-2023-05-31`) with
      `output_config.format` and `effort`. If the function log shows
      "Bedrock rejected output_config.format", the call still works (one
      retry without it, replies validated locally) but tell the developer.
- [ ] Giulia smoke call: replies are at most two short sentences, with no
      emojis and no "*smiles*"-style stage directions; in an ordering scene
      "Io volere un caffè" is corrected to "Vorrei un caffè, per favore".
- [ ] Then one `generate` run succeeds (ask the owner first: it spends
      credits).
- [ ] Billing → Credits shows the Bedrock usage drawn from the AWS credits.

## Sanity

- [ ] Create the Sanity project and dataset (`production`).
- [ ] Deploy the Studio from `cms/` (`npx sanity deploy`).
- [ ] Create the Rome region with `isOpen: true` and approve its seven days.
- [ ] Build with `--dart-define=SANITY_PROJECT_ID=<id>
      --dart-define=SANITY_DATASET=production` (see `app/README.md`).

## iOS project

- [x] The iOS app builds for the simulator (2026-12-23, Xcode 27.3). Flutter
      resolves iOS plugins with Swift Package Manager, so there is no Podfile;
      `Package.resolved` is committed.
- [ ] On a device, confirm the microphone permission prompt appears
      (permission_handler). If it never appears, enable the permission_handler
      microphone flag for the Swift Package Manager build (check the package's
      current README) — the CocoaPods `PERMISSION_MICROPHONE=1` recipe does not
      apply without a Podfile.
- [ ] iOS deployment target is 15.0 (the Firebase plugins require it).
- [ ] Display name shows "Viaggio" on the home screen.

## ElevenLabs (Giulia)

- [ ] Create the agent from `giuliaAgentConfig()` in
      `functions/src/chat/agentConfig.ts`, with
      `conversation.max_duration_seconds = MAX_CALL_SECONDS` (default 300).
- [ ] Client overrides: only `conversation.text_only` is allowed (prompt,
      first message, language, voice and max duration are not overridable).
- [ ] Enable the `end_call` system tool.
- [ ] Post-call transcription webhook URL = the deployed `postCallWebhook`
      function; copy its signing secret into `ELEVENLABS_WEBHOOK_SECRET`.
- [ ] One real token call (start a chat from the app) and confirm: the token
      response carries a `conversation_id` (without it `createChatSession`
      fails closed and the app shows "Giulia can't take calls right now");
      the session document gets `conversationId`; the webhook then marks it
      `ended`/`empty` with `userSpoke`, a summary and the voice cost.
- [ ] Check what disconnect reason the SDK reports when Giulia hangs up via
      `end_call`, and that the app treats it as a normal end, not a drop.

## Device tests

- [ ] Mic denied: the chat starts as a text session and can be finished.
- [ ] Mic granted: a full voice chat, then the summary screen.
- [ ] Giulia unavailable (e.g. wrong agent id): error screen offers Try again
      and Continue by typing.
- [ ] Reminder: pick a time a few minutes ahead in onboarding, background the
      app, and confirm the notification arrives; then change the time in
      Settings.
- [ ] Leave the app open (or backgrounded) across midnight: the next day
      unlocks without a restart.
- [ ] Airplane mode after one online launch: content loads from the cache.

## Before external testers (security)

- [ ] Per-user daily cap on `translateLine` (today it is only cached per
      line, so a client can spend Claude tokens freely).
- [ ] Firebase App Check on every callable and on Firestore.
- [ ] Conversation-initiation webhook: resolve Giulia's dynamic variables
      server-side by conversation id, so a modified client cannot alter what
      Giulia is told (see the TODO in `functions/src/chat/agentConfig.ts`).
- [ ] The scene limits rely on the client-written `doneSteps`. A scene not
      marked as played is capped too, at three spoken attempts a day, but per
      scene: a modified client that never marks one played avoids the free
      account's limit of three replays a day across all scenes. Move step
      completion server-side if this is abused.
