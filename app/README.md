# Viaggio app

The Flutter iPhone app. See the repository `CLAUDE.md` for the stack and rules
and `docs/testflight-checklist.md` for everything needed before a TestFlight
build.

## Running the app

The app starts in `lib/main.dart`, which runs `lib/app/bootstrap.dart`:
initialize Firebase, sign in anonymously, wait for the uid, then build the
user-scoped services (Firestore user repository, Sanity content with an
on-disk cache, chat callables, Firebase Analytics). If configuration is
missing, the app shows a "Setup incomplete" screen listing what to do instead
of crashing.

1. Firebase (once per machine and project):

   ```sh
   dart pub global activate flutterfire_cli
   cd app
   flutterfire configure --project=<firebase-project-id> --platforms=ios
   ```

   This replaces the committed stub `lib/firebase_options.dart` (which throws
   "Run flutterfire configure") and adds `ios/Runner/GoogleService-Info.plist`.
   In the Firebase console, enable **Authentication > Sign-in method >
   Anonymous**.

2. Sanity: pass the project id (and optionally the dataset, default
   `production`) as dart-defines on every run or build:

   ```sh
   flutter run \
     --dart-define=SANITY_PROJECT_ID=<sanity-project-id> \
     --dart-define=SANITY_DATASET=production
   ```

   The same flags go on `flutter build ipa`.

3. Tests need neither: `flutter test` (or `scripts/check.sh` from the repo
   root) uses fakes for Firebase, Sanity and the platform plugins.
