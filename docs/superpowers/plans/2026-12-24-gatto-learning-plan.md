# Gatto Eğitim Planı Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Gatto'yu seyahat uygulamasından tamamen çıkarıp CEFR'e bağlı, ölçülebilir bir İtalyanca eğitim uygulamasına dönüştürmek: seyahat parçalarını silmek, seyahatsiz onboarding ve "Your plan" ekranı, müfredat ve içerik yapısı, beş adımlı günlük ders, ölçme.

**Architecture:** Beş bölüm, her bölüm ayrı bir PR ve kendi başına çalışan bir sürüm. Bölüm 1 yalnızca siler ve sadeleştirir (yeni özellik yok). Bölüm 2 onboarding'i spec §6'ya göre kurar. Bölüm 3 müfredatı (`tools/content/curriculum.yaml`) ve ünite/gün içerik alanlarını (CMS + uygulama modeli + üretici) ekler; içerik üretmez. Bölüm 4 günlük akışı beş adıma çevirir. Bölüm 5 beceri kanıtı, sınavlar ve etki ölçümünü ekler. Saf mantık `app/lib/domain/` altında, önce test edilir.

**Tech Stack:** Flutter (Dart ≥3.9), Riverpod, go_router, Firebase (Auth, Firestore, Functions), Sanity, Node + TypeScript (functions, tools/content), vitest, zod.

**Spec:** `docs/superpowers/specs/2026-12-24-gatto-learning-plan.md` (bundan sonra "spec"). Eski tasarım `docs/superpowers/specs/2026-12-22-viaggio-design.md` yalnızca spec'le çelişmeyen yerlerde geçerli.

## Global Constraints

- Gatto yalnızca eğitim uygulamasıdır. Kullanıcıya asla seyahat, seyahat tarihi ya da gideceği şehir sorulmaz; Trip Pass, In Italy Now, geri sayım ve turist görevleri (bilet almak, yol sormak, pazarlık) yoktur (spec §0).
- İlerleme seviye (A0 → A1 → A2 → B1) ve dört beceriyle (dinleme, okuma, konuşma, yazma) ölçülür (spec §0, §4).
- Bütün arayüz metinleri ve kod tanımlayıcıları İngilizcedir (CLAUDE.md).
- AI anahtarları uygulamada durmaz; LLM çağrıları yalnız `functions/src/llm/client.ts` ve `tools/content/llmClient.ts` üzerinden, mantıksal model kimlikleriyle yapılır (CLAUDE.md).
- Öğrenciye yalnızca editör onaylı içerik gösterilir (CLAUDE.md).
- Kredi harcayan üretimden (görsel, ses, LLM toplu üretimi) ve her yazılım kurulumundan önce ürün sahibine sorulur. Bu planda bu noktalar **[ONAY]** ile işaretli; o adımda durulur.
- Her commit'ten önce `scripts/check.sh` geçmelidir. Commit mesajları Conventional Commits.
- Önce başarısız test yazılır (TDD). `google_fonts` eklenmez.
- Firestore alan adları ve CMS alanı `giuliaRole` veri sözleşmesidir; adı değiştirilmez.

## Review Focus

1. **Eski seyahat profili olan kullanıcı** (`path: trip`, `tripDate`, `tripCities`, `biggestFear`, `reason: travel`) uygulamayı açar → profil yüklenir, onboarding yeniden başlamaz, amaç `personal_growth` olarak okunur. Test: Görev 3 ve Görev 6.
2. **Eski adlarla kaydedilmiş günlük adımlar** (`doneSteps: [game, story, chat, review]`) → yeniden adlandırmadan sonra Bugün ekranı aynı adımları bitmiş gösterir, çökmez. Test: Görev 14.
3. **Eski kartlar** (`source: game|story|chat`, `kind` alanı yok) → kalıp kartları eklendikten sonra da yüklenir ve kelime kartı sayılır. Test: Görev 18.
4. **Geç gelen `gatto_trip_pass` olayı** (sandbox satın alma) → webhook 200 döner, hiçbir şey yazmaz. Test: Görev 2.
5. **Seviyesi A0'dan yüksek çıkan kullanıcı**, yalnızca Roma (A0) içeriği varken → "Your plan" ilk ünite olarak Roma'yı ve "Further units are coming soon" notunu gösterir, boş ya da hatalı ekran yok. Test: Görev 5 ve Görev 9.

---

## Bölüm 1 · Seyahat parçalarını kaldırmak

Dal: `refactor/remove-travel`. Sonunda kodda seyahat seçeneği, alanı ya da metni kalmaz; uygulama eskisi gibi çalışır (genel yol). Spec §8.1-8.3.

### Görev 1: In Italy Now'u kaldır

**Files:**
- Delete: `app/lib/features/italy_now/` (ikisi), `app/lib/domain/italy_now/phrasebook.dart`, `app/lib/data/phrasebook_repository.dart`, `app/assets/italy_now/phrasebook.json`, `app/test/features/italy_now/` (ikisi), `app/test/domain/italy_now/phrasebook_test.dart`, `app/test/data/phrasebook_asset_test.dart`
- Modify: `app/lib/app/router.dart` (`/italy-now` yolu), `app/lib/app/providers.dart` (phrasebook sağlayıcısı, import), `app/lib/features/today/today_screen.dart` (`_ItalyNowEntry`), `app/pubspec.yaml` (`assets/italy_now/` satırı)
- Test: `app/test/app/router_test.dart`, `app/test/features/today/today_screen_test.dart`

**Interfaces:** Produces: yok (yalnız silme).

- [ ] **Step 1: Failing tests.** `router_test.dart` içindeki `'/italy-now opens from Today and reads ?city='` testini şu testle değiştir: `testWidgets('/italy-now is not a route', ...)`: `/today`'den `go('/italy-now')` sonrası `find.byKey(ValueKey('screen-italy-now'))` → `findsNothing`. `today_screen_test.dart`: `openItalyNow` yardımcısını ve onu kullanan testleri sil; yeni test `'Today has no In Italy Now entry'`: `find.byKey(ValueKey('italy-now-entry'))` → `findsNothing`, `find.text('In Italy Now')` → `findsNothing`.
- [ ] **Step 2:** `cd app && flutter test test/app/router_test.dart test/features/today/today_screen_test.dart` → FAIL (giriş kartı hâlâ var).
- [ ] **Step 3:** Dosyaları sil, yolu, sağlayıcıyı, Bugün girişini ve asset satırını kaldır. `TodayScreen.build` artık `Column` yerine doğrudan `body` döndürür.
- [ ] **Step 4:** Aynı komut → PASS; `cd app && flutter analyze` → "No issues found".
- [ ] **Step 5:** `scripts/check.sh` geçer; commit: `refactor(app): remove In Italy Now phrasebook`.

### Görev 2: Trip Pass'i kaldır (uygulama + sunucu)

**Files:**
- Delete: `app/lib/domain/billing/trip_pass_window.dart`, `app/test/domain/billing/trip_pass_window_test.dart`
- Modify: `app/lib/data/purchases.dart`, `app/lib/data/revenuecat_purchases.dart`, `app/lib/features/paywall/superwall_paywall_service.dart`, `app/lib/app/bootstrap.dart:148`, `functions/src/billing/revenuecatWebhook.ts`, `functions/src/billing/entitlement.ts`
- Test: `functions/test/billing/revenuecatWebhook.test.ts`, `functions/test/billing/entitlement.test.ts`, `app/test/app/bootstrap_test.dart`

**Interfaces:**
- Produces: `enum Entitlement { premium }`; `abstract class Purchases { identify, active, restore, buy }` (`setTripDate` yok). Sunucuda tek ürün `gatto_annual`, tek alan `premiumUntil` / `premiumEventMs`.

- [ ] **Step 1: Failing tests.** `revenuecatWebhook.test.ts`: `it('ignores gatto_trip_pass events')`: `INITIAL_PURCHASE`, `product_id: 'gatto_trip_pass'` → dönüş `200`, `entitlements/{uid}` belgesi yok. Trip Pass ve `trip_date` üzerine kurulu eski testleri sil. `entitlement.test.ts`: `it('ignores tripPassUntil')`: `{ tripPassUntil: <gelecek> }` → `isEntitled` `false`. `bootstrap_test.dart`: entitlement okuması yalnız `premiumUntil`'e bakar (`tripPassUntil` gelecekte, `premiumUntil` yok → ücretsiz).
- [ ] **Step 2:** `npx -y firebase-tools@16.0.1 emulators:exec --project demo-viaggio --only firestore "npm --prefix functions test -- billing"` → FAIL; `cd app && flutter test test/app/bootstrap_test.dart` → FAIL.
- [ ] **Step 3:** Webhook'tan `passExpiry`, `pass` dalı, `trip_date` okuması ve `tripPass*` alanlarını kaldır; ürün filtresi `product !== 'gatto_annual'`. `isEntitled` yalnız `premiumUntil`. Uygulamada `Entitlement.tripPass`, `setTripDate`, `_tripDate`, `gatto_trip_pass` dalı, Superwall'daki `trip_pass` eşlemesi ve `bootstrap.dart`'taki `tripPassUntil` okuması silinir.
- [ ] **Step 4:** İki komut → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `refactor: drop Trip Pass from app and billing webhook`.

> Kod dışı (ürün sahibi, panelde): App Store Connect ve RevenueCat'ten `gatto_trip_pass` ürününü ve `trip_pass` hakkını, Superwall `onboarding_win` ekranından Trip Pass seçeneğini kaldırmak.

### Görev 3: Tek yollu onboarding ve seyahatsiz profil

**Files:**
- Delete: `app/lib/domain/user/trip_countdown.dart`, `app/test/domain/user/trip_countdown_test.dart`
- Modify: `app/lib/domain/user/user_profile.dart`, `app/lib/data/user_repository.dart`, `app/lib/domain/user/readiness_plan.dart`, `app/lib/features/onboarding/onboarding_screen.dart`, `app/lib/features/onboarding/onboarding_script.dart`, `app/lib/features/paywall/paywall_attributes.dart`, `app/lib/data/analytics.dart`, `app/lib/app/providers.dart` (`tripDatePickerProvider`), `app/lib/features/today/today_screen.dart` (import), `app/integration_test/day1_walkthrough_test.dart`
- Test: `app/test/data/user_repository_test.dart`, `app/test/features/onboarding/onboarding_screen_test.dart`, `app/test/domain/user/readiness_plan_test.dart`, `app/test/features/paywall/paywall_attributes_test.dart`, `app/test/data/analytics_test.dart`

**Interfaces:**
- Produces: `UserProfile` alanları `path`, `tripCities`, `tripDate`, `biggestFear` olmadan; `copyWith` parametrelerinden `tripDate` ve `clearTripDate` çıkar. `LearningPath` silinir. `buildReadinessPlan({required int dailyMinutes})` (Görev 9'da değişecek). `highlightedPlanFor` silinir; `highlightedPlan` her zaman `'annual'`. `Analytics.onboardingStepViewed(String stepName, int stepIndex)`, `onboardingStepCompleted(String stepName, int stepIndex)`, `onboardingCompleted({required int durationSec})`.

- [ ] **Step 1: Failing tests.**
  - `user_repository_test.dart` › `'saveOnboarding writes no travel fields'`: kaydedilen belgede `path`, `tripCities`, `tripDate`, `biggestFear` anahtarları yok.
  - `user_repository_test.dart` › `'legacy trip profile still loads'` (Review Focus 1): belge `{..., path: 'trip', tripCities: ['rome'], tripDate: '2027-05-01', biggestFear: 'emergencies', reason: 'travel'}` → `watchProfile()` bir `UserProfile` yayar, `name` doğru, istisna yok.
  - `onboarding_screen_test.dart`: ad gönderildikten sonra `find.text("I'm going to Italy")` → `findsNothing`, sıradaki soru `askReason.text`. Trip testlerini sil (`trip: Yes asks…`, `trip path: full order…`, `Not booked yet…`, `cancelled date picker…`, `cities need at least one pick`); `'general path: café, win, plan, review, paywall, Today'` testi yolu seçmeden geçecek biçimde güncellenir.
  - `paywall_attributes_test.dart`: anahtarlar tam olarak `{'level', 'daily_minutes', 'self_level', 'highlighted_plan'}`, `highlighted_plan == 'annual'`.
  - `analytics_test.dart`: `onboarding_step_viewed` parametrelerinde `path` yok; `onboarding_completed` yalnız `duration_sec`.
- [ ] **Step 2:** `cd app && flutter test test/data test/features/onboarding test/features/paywall test/domain/user` → FAIL.
- [ ] **Step 3:** Alanları, `_Step.path/cities/tripDate/fear/plan`, `_months`, `_formatDate`, `_pickTripDate`, `pathChoices`, `cityChoices`, `fearChoices`, `askPath`, `askCities`, `askTripDate`, `askFear`, `planLine`, `tripDatePickerProvider` silinir. Ad adımından sonra doğrudan `askReason`. `_logCompleted` kullanıcı özelliklerinden `learning_path`, `primary_fear`, `trip_city_primary` çıkar. Okumada eski anahtarlar yok sayılır (silinmez, göç yok: uygulama mağazada değil). Integration testteki `'Travel'` dokunuşu `'Art'` olur.
- [ ] **Step 4:** Aynı komut → PASS; `flutter analyze` temiz.
- [ ] **Step 5:** `scripts/check.sh`; commit: `refactor(app): single onboarding path without trip fields`.

### Görev 4: Seyahat ve yolculuk dili + koruma testi

**Files:**
- Modify: `app/lib/features/onboarding/onboarding_script.dart` (`greeting`, `askInterests`, `reasonChoices`), `app/lib/features/me/region_stamp.dart`, `app/lib/features/cards/review_session.dart:497`, `app/lib/features/cards/cards_screen.dart:34`, `app/lib/features/shell/app_shell.dart:24`, `app/lib/features/journey/journey_screen.dart:52`, `app/pubspec.yaml:2`, `functions/src/chat/prompt.ts:8,28`, `functions/test/chat/__snapshots__/prompt.test.ts.snap`, `tools/content/prompts/draft-day.md:1,9,16`
- Test: `app/test/app/brand_copy_test.dart`, `app/test/app/router_test.dart` (sekme adları), `functions/test/chat/prompt.test.ts`

**Interfaces:** Produces: alt sekme etiketi `'Course'`, başlık `'Your course'`. Kod içi adlar (`JourneyScreen`, `/journey`) değişmez.

Kesin metinler:
- `greeting`: `"Ciao! I'm Gatto. I'll teach you real Italian, step by step, through Italy's art, food and everyday life. What's your name?"`
- `askInterests`: `'Dai, tell me what you love. Pick up to $maxInterests and I will bring them into your stories and chats.'`
- `reasonChoices` içinden `Travel` ve `Moving to Italy` çıkar (Görev 7 listeyi tümden değiştirir).
- Damga: `"Complimenti! You finished Rome. Rome's stamp is on your course map!"`; `region_stamp.dart` belge yorumu `/// A unit stamp, earned by finishing a unit; greyed out until earned.`
- Kartlar boş durumu: `'No cards yet. Words you learn in your lessons land here.'`
- `pubspec.yaml` açıklaması: `"Gatto: learn real Italian, A0 to B1, through Italy's culture."`
- `prompt.ts`: `You guide English speakers learning Italian, level by level, through Italy's culture and everyday life.`; `PROMPT_VERSION = 'gatto-2026-12-24.1'`.
- `draft-day.md`: "region-by-region journey across Italy" → "level-by-level course set in Italy's regions and culture"; "where a visitor would naturally hear or say them" → "where they naturally occur in everyday Italian life"; "from the point of view of a traveller" → "as a culture magazine piece about everyday life, art and history".

- [ ] **Step 1: Failing test.** `brand_copy_test.dart` › `test('no app copy mentions travel')`: `lib/**/*.dart` ve `pubspec.yaml` satırlarında `RegExp(r'\b(trip|trips|travel\w*|tourist\w*|itinerary|before you go|in italy now|trip pass|passport)\b', caseSensitive: false)` eşleşmesi yok. `router_test.dart` › `'shell shows four tabs in order'`: etiketler `['Course', 'Today', 'Cards', 'Me']`. `prompt.test.ts`: şablon `/journey across Italy/` içermez.
- [ ] **Step 2:** `cd app && flutter test test/app` → FAIL; `npm --prefix functions test -- prompt` → FAIL.
- [ ] **Step 3:** Metinleri yukarıdaki gibi değiştir; snapshot'ı `npm --prefix functions test -- prompt -u` ile güncelle.
- [ ] **Step 4:** Aynı komutlar → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `refactor: remove travel and journey wording from copy and Gatto's prompt`.

> Not: ElevenLabs ajanına yeni prompt'un yüklenmesi ayrı bir adımdır; ajan henüz oluşturulmadıysa (prompt.ts başındaki not) yapılacak bir şey yok.

---

## Bölüm 2 · Seyahatsiz onboarding ve "Your plan" ekranı

Dal: `feat/learning-onboarding`. Spec §5, §6. Akış: ad → öğrenme amacı → ilgi alanları → kendini tanımlama → seviye testi (başlangıç seviyesi seçene atlanır) → günlük süre → hatırlatma → mikrofon → "Meet Gatto" sahnesi → kazanım → **Your plan** → değerlendirme sorusu → ödeme ekranı → kayıt → Bugün.

### Görev 5: Müfredat temel tipleri ve can-do hedefleri

**Files:**
- Create: `app/lib/domain/curriculum/cefr.dart`, `app/lib/domain/curriculum/can_do.dart`, `app/lib/domain/curriculum/units.dart`
- Modify: `app/lib/features/onboarding/level_test.dart` (`Cefr` buradan taşınır, import edilir)
- Test: `app/test/domain/curriculum/can_do_test.dart`, `app/test/domain/curriculum/units_test.dart`

**Interfaces:**
- Produces:
  - `enum Cefr { a0, a1, a2, b1, b2 }` + `String get label` (`'A0'` …) — `cefr.dart`.
  - `List<String> canDoFor(Cefr level)` — `can_do.dart`; B2 için B1 listesi.
  - `class UnitRef { final String id; final String name; final Cefr level; }` ve `const courseUnits = <UnitRef>[UnitRef('rome', 'Rome', Cefr.a0)]` — `units.dart` (Bölüm 3 listeyi büyütür).
  - `({UnitRef unit, bool aheadOfContent}) firstUnitFor(Cefr level, List<UnitRef> units)` — seviyesi eşit ilk ünite; yoksa seviyesi ölçülen seviyeden küçük olan son ünite ve `aheadOfContent: true`; liste boşsa `ArgumentError`.

Can-do metinleri (spec §2; A1 spec'ten aynen):
- A0: `'Greet people and say goodbye.'`, `'Say your name and ask someone theirs.'`, `'Count to twenty and ask how much something is.'`, `'Ask and answer very simple questions.'`
- A1: `'Introduce yourself and your family.'`, `'Describe your daily habits.'`, `'Ask and answer simple questions.'`
- A2: `'Tell what you did yesterday or last summer.'`, `'Describe people, places and things you like.'`, `'Talk about how things used to be.'`
- B1: `'Talk about plans and what you would do.'`, `'Give and explain your opinion.'`, `'Tell a story and describe how you felt.'`

- [ ] **Step 1: Failing tests.** `can_do_test.dart`: `canDoFor(Cefr.a1)` tam olarak üç A1 satırı; her seviyede ≥3 satır; hiçbir satır `/trip|travel|ticket/i` içermez. `units_test.dart`: `firstUnitFor(Cefr.a0, courseUnits)` → `(rome, false)`; `firstUnitFor(Cefr.b1, courseUnits)` → `(rome, true)` (Review Focus 5); boş liste → `throwsArgumentError`.
- [ ] **Step 2:** `cd app && flutter test test/domain/curriculum` → FAIL.
- [ ] **Step 3:** Üç dosyayı yaz; `level_test.dart` ve kullananlar `cefr.dart`'ı import eder.
- [ ] **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(app): CEFR levels, can-do goals and course units`.

### Görev 6: Öğrenme amacı (`goal`)

**Files:**
- Create: `app/lib/domain/user/learning_goal.dart`
- Modify: `app/lib/domain/user/user_profile.dart` (`reason` → `goal`), `app/lib/data/user_repository.dart`, `app/lib/features/onboarding/onboarding_script.dart` (`reasonChoices` → `goalChoices`, `askReason` → `askGoal`), `onboarding_screen.dart`, `paywall_attributes.dart`, analytics kullanıcı özellikleri
- Test: `app/test/domain/user/learning_goal_test.dart`, `app/test/data/user_repository_test.dart`

**Interfaces:**
- Produces: `enum LearningGoal { cultureArt, familyRoots, partnerFriends, schoolExam, work, personalGrowth }` ile `String get id` (`culture_art`, `family_roots`, `partner_friends`, `school_exam`, `work`, `personal_growth`), `String get label` (`'Culture and art'`, `'Family and roots'`, `'Partner or friends'`, `'School or an exam'`, `'Work'`, `'Personal growth'`); `LearningGoal goalFromStored({String? goal, String? legacyReason})`. `UserProfile.goal` (`LearningGoal`). Firestore alanı `goal`; `reason` artık yazılmaz. Paywall ve analitik anahtarı `goal`.
- Eski `reason` eşlemesi: `art` → `cultureArt`, `food` → `cultureArt`, `someone_special` → `partnerFriends`, `work` → `work`, diğer her şey (`travel`, `moving`, `other`, null) → `personalGrowth`.

- [ ] **Step 1: Failing tests.** `learning_goal_test.dart`: yukarıdaki eşlemenin her satırı; `goal: 'work'` varsa `legacyReason` yok sayılır; tanınmayan `goal` → `personalGrowth`. Etiketlerde `/travel|trip/i` yok. `user_repository_test.dart` › `'legacy trip profile still loads'` testine ekle: `goal == LearningGoal.personalGrowth`.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula; `askGoal = ScriptLine('goal', 'Why are you learning Italian?')`. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(app): learning goal replaces reason in onboarding`.

### Görev 7: Onboarding sırası (spec §6)

**Files:**
- Modify: `app/lib/features/onboarding/onboarding_screen.dart`, `onboarding_script.dart`
- Test: `app/test/features/onboarding/onboarding_screen_test.dart`, `app/integration_test/day1_walkthrough_test.dart`

**Interfaces:** Consumes: `LearningGoal`, `goalChoices` (Görev 6). Produces: `_Step` sırası `name, goal, interests, selfLevel, level, minutes, reminder, micPriming, cafe, win, readiness, reviewAsk` (Görev 8 `cafe` adımını `scene`, Görev 9 `readiness` adımını `plan` yapar).

- [ ] **Step 1: Failing test.** `'onboarding asks exactly the spec questions in order'`: sırayla ad yaz → `'Culture and art'` → `'Art'` + Done → `'I know a few words'` → 30 kelime → `'10 min · Regular'` → `'19:00'`; her adımda görünen Gatto sorusu sırasıyla `askGoal`, `askInterests`, `askSelfLevel`, `askLevel`, `askMinutes`, `askReminder`, `micPriming`. Ekranda hiçbir anda `/trip|travel|city|cities/i` metni yok. Kaydedilen belge: `goal: 'culture_art'`, `interests: ['art']`, `measuredLevel`, `dailyMinutes: 10`, `reminderTime: '19:00'`.
- [ ] **Step 2:** → FAIL (şimdi amaçtan sonra ilgi alanları zaten var ama `startRome`/`skipAhead` sırası ve adım adları farklı).
- [ ] **Step 3:** Adımları yeniden sırala; `startRome` ve `skipAhead` satırları "Your plan" ekranına taşınır (Görev 9), sohbetten çıkar.
- [ ] **Step 4:** → PASS. Integration testi yeni sıraya uyarlanır (cihazda çalıştırma gerekmez; `flutter analyze` derlemesini doğrular).
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(app): onboarding follows the learning plan order`.

### Görev 8: "Meet Gatto" konuşma sahnesi (barda sipariş yerine)

**Files:**
- Rename: `app/lib/features/onboarding/cafe_roleplay.dart` → `first_words_scene.dart` (`_Step.cafe` → `_Step.scene`) (`CafeRoleplay` → `FirstWordsScene`, `CafeTurn` → `SceneTurn`, `CafeResult` → `SceneResult`, `cafeTurns` → `firstWordsTurns(String name)`); test dosyası da.
- Modify: `onboarding_script.dart` (`micPriming`, `cafeIntro` → `sceneIntro`, `winLine`), `instant_win.dart`, `onboarding_screen.dart`
- Test: `app/test/features/onboarding/first_words_scene_test.dart`, `instant_win_test.dart`

**Interfaces:** Produces: `List<SceneTurn> firstWordsTurns(String name)`; `FirstWordsScene({required bool voice, required ValueChanged<SceneResult> onFinished, String? intro, List<SceneTurn> turns, Duration timeLimit = const Duration(seconds: 60)})`. `UserProfile.onboardingRoleplayDone` ve analitik olayı `onboarding_aha_completed` adları kalır (veri sözleşmesi).

Kesin sahne (A0: tanışma, essere):
1. Gatto `'Ciao! Come ti chiami?'` (`"Hi! What's your name?"`) → `'Mi chiamo $name.'` (`'My name is $name.'`); yanlışlar `'Il conto, per favore.'`, `'Buonanotte!'`
2. `'Piacere! Come stai?'` (`'Nice to meet you! How are you?'`) → `'Bene, grazie. E tu?'` (`'Fine, thanks. And you?'`); yanlışlar `'Mi chiamo Gatto.'`, `'Buonanotte!'`
3. `'Benissimo! Sei pronto per la prima lezione?'` (`'Great! Ready for your first lesson?'`) → `'Sì, sono pronto!'` (`'Yes, I am ready!'`); yanlışlar `'Il conto, per favore.'`, `'Mi chiamo Gatto.'`

Metinler: `micPriming` = `"Let's say your first Italian sentences right now: a 60-second hello with me. Speaking out loud is what makes Italian stick, so I will ask for your microphone. You will use it in your lessons too."`; `sceneIntro` = `"Gatto waves a paw. Let's meet in Italian!"`; `winLine` = `'You just introduced yourself in Italian!'`.

- [ ] **Step 1: Failing tests.** `first_words_scene_test.dart`: `firstWordsTurns('Sam').first.phrase == 'Mi chiamo Sam.'`; her turda seçeneklerde doğru cevap tam bir kez; hiçbir turda `/caffè|cornetto|conto/` doğru cevap değil. Var olan sahne davranış testleri (zaman aşımı, dokunma modu, sesli mod) yeni adlarla korunur. `instant_win_test.dart`: tamamlanmış ve ifadesiz durumda başlık `winLine.text`.
- [ ] **Step 2:** → FAIL. **Step 3:** Yeniden adlandır ve metinleri değiştir. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(app): first-words scene replaces the café order in onboarding`.

### Görev 9: "Your plan" ekranı

**Files:**
- Delete: `app/lib/domain/user/readiness_plan.dart`, `app/test/domain/user/readiness_plan_test.dart`, `app/lib/features/onboarding/readiness_plan_card.dart`
- Create: `app/lib/domain/user/your_plan.dart`, `app/lib/features/onboarding/your_plan_card.dart`
- Modify: `onboarding_screen.dart` (`_Step.readiness` → `_Step.plan`)
- Test: `app/test/domain/user/your_plan_test.dart`, `app/test/features/onboarding/your_plan_card_test.dart`

**Interfaces:**
- Consumes: `Cefr`, `canDoFor`, `courseUnits`, `firstUnitFor` (Görev 5).
- Produces: `class YourPlan { final Cefr level; final UnitRef firstUnit; final bool aheadOfContent; final List<String> canDo; final int dailyMinutes; }`; `YourPlan buildYourPlan({required Cefr level, required int dailyMinutes, List<UnitRef> units = courseUnits})`. `YourPlanCard({required YourPlan plan, required VoidCallback onContinue, bool busy = false})`, devam düğmesi anahtarı `ValueKey('plan-continue')`.

Ekran metinleri: başlık `'Your plan'`; `'Starting level: A1'`; `'First unit: Rome'`; `aheadOfContent` ise `'Further units are coming soon — you can breeze through Rome.'`; `'By the end of A1 you can:'` + madde listesi; `'10 min a day'`; düğme `'Continue'`.

- [ ] **Step 1: Failing tests.** `your_plan_test.dart`: `buildYourPlan(level: Cefr.a1, dailyMinutes: 10)` → `firstUnit.id == 'rome'`, `aheadOfContent == true`, `canDo == canDoFor(Cefr.a1)`. `your_plan_card_test.dart`: yukarıdaki metinler görünür; A0 için "coming soon" yok; `busy: true` iken düğme devre dışı. `onboarding_screen_test.dart`: kazanım ekranından sonra `find.text('Your plan')` görünür.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(app): Your plan screen with level, first unit and can-do goals`. Bölüm 2 PR'ı açılır.

---

## Bölüm 3 · Müfredat ve içerik yapısı

Dal: `feat/curriculum`. Spec §2. Bu bölüm içerik **üretmez**; yalnız yapı, plan dosyaları ve üretici kuralları. Öncelik Seviye 1'dir (A0 = Roma ünitesi).

### Görev 10: `curriculum.yaml` ve doğrulayıcı

**Files:**
- Create: `tools/content/curriculum.yaml`, `tools/content/curriculum.ts`
- Test: `tools/content/test/curriculum.test.ts`

**Interfaces:**
- Produces: `loadCurriculum(path?: string): Promise<Curriculum>`; `type Curriculum = { levels: { cefr: 'A0'|'A1'|'A2'|'B1'; grammar: string[]; units: { id: string; name: string; grammar: string[]; communication: string; culture: string[]; dialectNote?: string }[] }[] }`; `unitLevel(c: Curriculum, unitId: string): Cefr | undefined`.

İçerik (spec §2 iskeleti; içerik ekibi kesinleştirir):
- A0 `grammar`: articles and gender, essere and avere, numbers 0-20, basic questions. Ünite `rome`: communication "greet, introduce yourself, ask simple questions"; culture: il bar, Caravaggio a San Luigi, la passeggiata.
- A1 `grammar`: regular -are/-ere/-ire verbs, frequent irregular verbs, possessives, prepositions. Üniteler `florence` (Renaissance art, family), `milan` (daily routine, work).
- A2 `grammar`: passato prossimo with essere/avere, reflexive verbs, imperfetto, object pronouns. Ünite `naples` (telling what happened, food stories, festivals).
- B1 `grammar`: futuro, condizionale, congiuntivo presente, connectors. Ünite yok (sonra).

- [ ] **Step 1: Failing tests.** `curriculum.test.ts`: dört seviye A0, A1, A2, B1 sırayla; A0'ın en az bir ünitesi var; ünite kimlikleri tekil; her ünitede ≥1 gramer konusu; `unitLevel(c, 'naples') === 'A2'`; hiçbir metin `/ticket|platform|discount|metro|bargain|tourist|travel/i` içermez.
- [ ] **Step 2:** `npm --prefix tools/content test -- curriculum` → FAIL. **Step 3:** Yaz. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(content): CEFR curriculum map with units`.

### Görev 11: Gün planı alanları ve turist görevlerinin yeniden yazılması

**Files:**
- Modify: `tools/content/plan.ts`, `tools/content/plans/rome.yaml`, `florence.yaml`, `milan.yaml`, `naples.yaml`, `tools/content/README.md`
- Test: `tools/content/test/plan.test.ts`, `tools/content/test/plans.test.ts`

**Interfaces:**
- Produces (gün şeması): `grammarFocus: string` (zorunlu), `notice: { question: string; rule: string }` (zorunlu; `rule` en fazla 3 cümle), `patterns: { italian: string; english: string }[]` (en az 2; eski `phrases` yerine), `category` şu listeden: `Social life | Food | Art | History | Traditions | Family | Daily life | Leisure`. Plan `cefr` alanı `curriculum.yaml`'daki ünite seviyesine eşit olmalı.

Yeniden yazılacak görevler (spec §8.4): Roma 3 (pazar → arkadaşa pazarda ne aldığını anlatmak, sayılar), Roma 4 (Kolezyum bileti → Kolezyum'u bir arkadaşa betimlemek, `c'è / ci sono`), Floransa 3, 4, 5, 7; Milano 3, 5, 6; Napoli 5, 6. Her biri spec §2'deki bağlam örneklerinden birine dönüşür (tanışma, aile, tablo betimleme, yemeğin hikâyesi, festival, günün nasıl geçtiği).

- [ ] **Step 1: Failing tests.** `plan.test.ts`: `notice` ya da `grammarFocus` eksik gün → hata; `category: Travel` → hata; `patterns` 1 öğe → hata. `plans.test.ts` › `'no plan has a tourist task'`: hiçbir `userTask`/`giuliaRole` `/ticket|platform|discount|metro|which exit|the way to|fitting room|seat is free/i` ile eşleşmez; her planın `cefr` değeri `unitLevel` ile aynı.
- [ ] **Step 2:** `npm --prefix tools/content test` → FAIL.
- [ ] **Step 3:** Şemayı güncelle; dört YAML'ı yeniden yaz (Floransa ve Milano A1, Napoli A2). Bu yalnız editör metnidir, kredi harcamaz.
- [ ] **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(content): grammar focus, notice and patterns per day; rewrite tourist tasks`.

### Görev 12: CMS ve uygulama içerik modeli

**Files:**
- Modify: `cms/schemaTypes/day.ts`, `cms/schemaTypes/region.ts`, `app/lib/domain/content/models.dart`, `app/lib/data/content_repository.dart` (GROQ sorgusu), `app/test/fixtures/rome_day1.json`
- Test: `cms/schemaTypes/schemas.test.ts`, `app/test/data/content_repository_test.dart`

**Interfaces:**
- Produces: CMS `day`: `grammarFocus` (string), `noticeQuestion` (text), `noticeRule` (text), `patterns` (array of `{italian, english}`). CMS `region`: `grammarGoal` (string), `communicationGoal` (string), `dialectNote` (text). Dart: `class Pattern { final String italian; final String english; }`, `class Notice { final String question; final String rule; }`, `Day.grammarFocus` (`String?`), `Day.notice` (`Notice?`), `Day.patterns` (`List<Pattern>`, varsayılan boş). Eski içerikte alanlar yoksa null/boş; uygulama çökmez.

- [ ] **Step 1: Failing tests.** `schemas.test.ts`: `day` alanları arasında `grammarFocus`, `noticeQuestion`, `noticeRule`, `patterns` var. `content_repository_test.dart`: fixture'a eklenen `notice` ve `patterns` okunur; alanları olmayan eski fixture (`rome_day1_live.json`) → `notice == null`, `patterns` boş.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat: day grammar notice and patterns in CMS and app models`.

### Görev 13: Üretici kuralları (seviyeye göre katmanlı dil)

**Files:**
- Modify: `tools/content/prompts/draft-day.md`, `tools/content/prompts/review-day.md`, `tools/content/schema.ts`, `tools/content/generate-day.ts`, `tools/content/sanity.ts`
- Test: `tools/content/test/generate.test.ts`, `tools/content/test/schema.test.ts`

**Interfaces:** Consumes: Görev 11 gün şeması. Produces: taslak çıktısı `notice` ve `patterns` içerir; Sanity'ye `noticeQuestion`, `noticeRule`, `patterns` olarak taslak (`status: draft`) yazılır.

Dil katmanı kuralı (spec §3.1), istemde aynen: A0 → English text with Italian words and short phrases sprinkled in; A1-A2 → simple Italian, every sentence translatable with one tap; B1 → Italian only. Hikâye, günün gramer konusundan en az 3 örnek içerir ve `notice.question` bu örneklere atıf yapar.

- [ ] **Step 1: Failing tests.** `schema.test.ts`: `notice` eksik taslak reddedilir. `generate.test.ts` (sahte LLM istemcisiyle): A1 gün için gönderilen istem `'simple Italian'` içerir; Sanity'ye yazılan belgede `noticeQuestion` ve `status: 'draft'` var.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(content): layered language and grammar notice in the day generator`. Bölüm 3 PR'ı açılır.
- [ ] **Step 6 [ONAY]:** Roma'nın 7 gününü yeni yapıyla yeniden üretmek LLM ve ses kredisi harcar. `tools/content/cost.ts` ile tahmini maliyeti hesapla, ürün sahibine sor; onay gelmeden üretme.

---

## Teknik mimari ile birleştirme *(2026-12-24)*

Kaynak: `docs/architecture/gatto-ai-tutor.md` (ürün sahibinin teknik mimari belgesi). Bölüm 1-3 ve Görev 14-16 tamamlandı. Kalan iş, belgenin fazlarına göre yeniden sıralandı: belge "ne öğretilir"i değiştirmez, "öğretmen nasıl duyar, değerlendirir ve karar verir"i tanımlar.

**Ürün sahibi kararları (2026-12-24):**
- Telaffuz: Azure yerine **OpenPronounce** (açık kaynak, kendi sunucumuzda, Python, AGPL-3.0). İtalyanca destekli ama öğrenci kayıtlarıyla doğrulanmamış: kendi puanlanmış kayıtlarımızla `openpronounce-evaluate` ölçülmeden puan öğrenciye gösterilmez (`reliable: false` gibi davranılır). Barındırma (Cloud Run, ~2,4 GB model, CPU) ayrıca onaylanır.
- STT: **OpenRouter** anahtarı, `POST /api/v1/audio/transcriptions` (`openai/whisper-large-v3`); anahtar yalnız Firebase Secret Manager'da (`OPENROUTER_API_KEY`). Gerçek zamanlı ses ileride aynı anahtarla OpenRouter Realtime (alpha, WebSocket, yalnız sunucu tarafı) üzerinden denenebilir.
- LLM kredisi bu iş için harcanabilir (Evaluator, altın eval seti).
- Öğrenciler İngilizce konuşur: belgedeki `rule_tr` / `reason_tr` / `intended_meaning_tr` alanları `_en` olur.

**Yeni sıra:**

| Faz | Görev | İçerik |
|---|---|---|
| 1 | **E1** Evaluator | `postCallWebhook` özetinin yerine belgedeki Evaluator JSON'u (errors: type, tag, severity, confidence; primary_error: corrected, did_you_mean, reason_en; concept_updates). Şemaya uymayan çıktı yeniden istenir ya da düzeltmesiz kaydedilir. Uygulamadaki özet ekranı öncelikli hatayı "Did you mean …?" olarak gösterir. (Görev 17'nin sohbet kısmı: `grammar_focus`, `target_patterns` değişkenleri de burada.) |
| 1 | **E2** Hatadan kart + hatırlayan Gatto | Görev 18 ve 19, Evaluator çıktısından beslenir. |
| 1 | **E3** Kavramlar | Sanity `concept` belgesi (concept_id, name, cefr, prerequisites, common_l1_errors) ve günde `conceptIds`; Notice kuralı = `pinned_reference`. Roma'nın 7 günü için kavramları editör ajanı yazar. |
| 1 | **E4** Altın eval seti | 200-500 öğrenci cevabı (ters sıra, yanlış yardımcı fiil, İngilizceye geçiş, doğru ama farklı ifade…), editör ajanı hazırlar; Evaluator'ı ölçen otomatik test (5 metrik: düzeltme isabeti, gereksiz düzeltmeden kaçınma, aşırı övgü, halüsinasyon; araya girme Faz 3'te). |
| 1 | **E5** Hatayı koruyan transkript | Konuşma sesi ElevenLabs'ten alınır, OpenRouter Whisper ile yazıya dökülür; Evaluator bu metni esas alır, `asr_disagreement` saklanır. ElevenLabs transkriptinin hataları koruyup korumadığı eval setiyle ölçülür. |
| 2 | **D1** Öğrenci modeli | `users/{uid}/concept_mastery/{concept_id}` (FSRS kararlılık, BKT ustalık, tekrar eden hatalar); Bölüm 5'in beceri kanıtı ve uyarlanabilir tekrarı bunun üzerine kurulur. |
| 2 | **D2** Director | Ders açılışında tekrar ve zorluk seçimi, `win_condition`, düzeltme katılığı ayarı (soft / balanced / strict), sohbet ekranında sabit kural kartı. |
| 2 | — | Bölüm 5 (ölçme) D1 üzerine. Görev 17'nin haftalık yazma kısmı burada. |
| 3 | **L1-L3** | Tur bazında ses, paralel ASR, OpenPronounce servisi, sıra alma (VAD + Smart Turn), canlı "Did you mean?" recast (karar matrisi). Ses katmanı alternatifi: OpenRouter Realtime. |
| 4 | — | FSRS/BKT kalibrasyonu, hızlı karar katmanı, TTS önbelleği, ilerlemeye dayalı hatırlatmalar, Evaluator distillation. |

Görev 17-19'un aşağıdaki metni korunur; uygulanırken yukarıdaki E1-E2 tanımı önceliklidir.

---

## Bölüm 4 · Günlük ders: duy → fark et → söyle → kullan → sakla

Dal: `feat/daily-lesson`. Spec §3.

### Görev 14: Beş adımlı akış ve eski kayıtlarla uyum

**Files:**
- Modify: `app/lib/domain/progress/daily_flow.dart`, `app/lib/data/user_repository.dart:102,125-127`, `app/lib/features/today/today_screen.dart`, `app/lib/features/today/step_card.dart`, `app/lib/data/analytics.dart`
- Test: `app/test/domain/progress/daily_flow_test.dart`, `app/test/data/user_repository_test.dart`, `app/test/features/today/today_screen_test.dart`

**Interfaces:**
- Produces: `enum FlowStep { listen, notice, say, use, keep }`; `FlowStep? flowStepFromStored(String name)` (`story` → `listen`, `game` → `say`, `chat` → `use`, `review` → `keep`, yeni adlar kendilerine, bilinmeyen → null). Kart etiketleri: `'Listen'`, `'Notice'`, `'Say'`, `'Use'`, `'Keep'`. Yollar: `listen` → `/day/:id/story`, `notice` → `/day/:id/notice`, `say` → `/day/:id/game`, `use` → `/day/:id/chat`, `keep` → `/review?dayId=`.
- Bir günün `notice` içeriği yoksa (`Day.notice == null`) `notice` adımı atlanmış sayılır.

- [ ] **Step 1: Failing tests.** `daily_flow_test.dart`: `nextStep({})` → `listen`; `flowStepFromStored` eşlemesinin her satırı. `user_repository_test.dart` › `'old step names still count as done'` (Review Focus 2): `doneSteps: ['game','story','chat','review']` → `{say, listen, use, keep}`; `['unknown']` → boş küme, istisna yok. `today_screen_test.dart`: kart sırası Listen, Notice, Say, Use, Keep; notice içeriği olmayan günde Notice kartı yok.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(app): five-step daily lesson flow`.

### Görev 15: "Notice" ekranı

**Files:**
- Create: `app/lib/features/notice/notice_screen.dart`
- Modify: `app/lib/app/router.dart` (`/day/:dayId/notice`)
- Test: `app/test/features/notice/notice_screen_test.dart`

**Interfaces:** Consumes: `Day.notice`, `Day.story.body` (işaretli kelimeler, `story_markup.dart`), `FlowStep.notice`. Produces: `NoticeScreen({required String dayId})`, anahtar `ValueKey('screen-notice')`.

Davranış: soru + hikâyeden en çok 3 işaretli örnek gösterilir; `'Show the rule'` düğmesi kuralı açar; `'Got it'` adımı bitirir (`markStepDone(dayId, FlowStep.notice)`).

- [ ] **Step 1: Failing test.** Kural ilk açılışta görünmez; `'Show the rule'` sonrası görünür; `'Got it'` → `markStepDone` bir kez çağrılır ve ekran kapanır.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(app): notice step shows the day's grammar from the story`.

### Görev 16: "Say" adımı: kalıp çalışması ve üretim oyunları

**Files:**
- Create: `app/lib/features/games/pattern_drill.dart`, `app/lib/features/games/fill_blank_game.dart`, `app/lib/features/games/build_sentence_game.dart`
- Modify: `app/lib/features/games/game_screen.dart`
- Test: her biri için `app/test/features/games/*_test.dart`

**Interfaces:** Consumes: `Day.patterns`. Produces: `PatternDrill({required List<Pattern> patterns, required bool voice, required VoidCallback onDone})` (dinle → tekrar et → kendin kur); `FillBlankGame({required Pattern pattern, required int blankIndex, required ValueChanged<bool> onAnswer})`; `BuildSentenceGame({required Pattern pattern, required ValueChanged<bool> onAnswer})` (kelime kutucukları karışık gelir, doğru sıra = `pattern.italian.split(' ')`). `GameScreen` sırası: mevcut tanıma oyunu → `PatternDrill` → kalıp başına bir `FillBlankGame` ya da `BuildSentenceGame` (sırayla).

- [ ] **Step 1: Failing tests.** `build_sentence_game_test`: `'Mi chiamo Sam.'` kutucukları doğru sırayla → `onAnswer(true)`; yanlış sıra → `false`; noktalama son kutucuğa yapışık kalır. `fill_blank_game_test`: boşluk `blankIndex`'teki kelime; doğru seçim → `true`. `pattern_drill_test`: `voice: false` iken "Say it" yerine yazma/dokunma modu.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(app): pattern drill and production games in the Say step`.
- [ ] **Step 6 [ONAY]:** Telaffuz kontrolü konuşma tanıma gerektirir (iOS cihaz içi tanıma için `speech_to_text` paketi = yazılım kurulumu). Ürün sahibine sor; onaya kadar sesli cevap puanlanmaz (bugünkü onboarding sahnesi gibi).

### Görev 17: "Use" adımı: günün gramerini kullandıran sohbet ve haftalık yazma

**Files:**
- Modify: `functions/src/chat/prompt.ts` (`grammar_focus`, `target_patterns` değişkenleri), `functions/src/chat/createChatSession.ts`, `functions/src/chat/content.ts`
- Create: `functions/src/writing/writingFeedback.ts`, `app/lib/domain/progress/writing_schedule.dart`, `app/lib/features/writing/writing_screen.dart`
- Modify: `functions/src/index.ts`, `functions/src/llm/models.ts` (rol `writingFeedback`), `app/lib/app/router.dart` (`/writing`)
- Test: `functions/test/chat/prompt.test.ts`, `functions/test/writing/writingFeedback.test.ts`, `app/test/domain/progress/writing_schedule_test.dart`, `app/test/features/writing/writing_screen_test.dart`

**Interfaces:**
- Produces: `DYNAMIC_VARIABLE_NAMES` + `'grammar_focus'`, `'target_patterns'`; `PROMPT_VERSION` artar. Callable `writingFeedback({ text: string, prompt: string, cefr: string })` → `{ corrections: { said: string; better: string; note: string }[]; rewrite: string; scores: { task: number; grammar: number; vocabulary: number } }` (her puan 0-4); maliyet `logCost` ile yazılır; metin 3-5 cümle, en çok 600 karakter, aksi halde `invalid-argument`. `bool isWritingDue(DateTime? lastWritingLocal, DateTime todayLocal)` (son yazmadan ≥7 takvim günü ya da hiç yazılmamış). Bugün ekranında "Weekly writing" kartı yalnız `isWritingDue` doğruysa görünür.

- [ ] **Step 1: Failing tests.** `prompt.test.ts`: şablon `{{grammar_focus}}` ve `{{target_patterns}}` içerir. `writingFeedback.test.ts` (sahte LLM): 601 karakter → `invalid-argument`; geçerli metin → şemaya uyan cevap ve bir maliyet kaydı. `writing_schedule_test.dart`: null → true; 6 gün önce → false; 7 gün önce → true; saat dilimi kayması günü değiştirmez.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula (LLM yalnız `llm/client.ts` üzerinden). **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat: grammar-focused chat and weekly writing with AI feedback`.
- [ ] **Step 6 [ONAY]:** Yazma geri bildirimi her gönderimde bir LLM çağrısıdır (Bedrock kredisi). Açmadan önce gönderim başı tahmini maliyeti ürün sahibine göster.

### Görev 18: "Keep" adımı: kalıp kartları ve hatadan kart

**Files:**
- Modify: `app/lib/domain/user/user_profile.dart` (`CardSource` + `writing`), `app/lib/data/user_repository.dart` (`StoredCard`), `functions/src/chat/postCallWebhook.ts`, `functions/src/writing/writingFeedback.ts`, `app/lib/features/cards/review_session.dart`
- Test: `app/test/data/user_repository_test.dart`, `functions/test/chat/postCallWebhook.test.ts`, `functions/test/writing/writingFeedback.test.ts`, `app/test/features/cards/review_session_test.dart`

**Interfaces:**
- Produces: `enum CardKind { word, pattern }`; `StoredCard(schedule, source, {CardKind kind = CardKind.word, String? front, String? back})`. Kalıp kartı belgesi `users/{uid}/cards/p_<sha1(better) ilk 12 hex>`: `{kind: 'pattern', front: better, back: said, source: 'chat'|'writing', ...sm2}`. `wordId`'si olmayan sohbet düzeltmeleri ve bütün yazma düzeltmeleri kalıp kartı olur; aynı `better` ikinci kez kart üretmez. Tekrar ekranında kalıp kartı: ön yüz İngilizce ipucu yerine `back` (öğrencinin hatası) + "Say it better", arka yüz `front`; "Say it" ile sesli cevap (puanlamasız).

- [ ] **Step 1: Failing tests.** `user_repository_test.dart` › `'old cards without kind load as word cards'` (Review Focus 3). `postCallWebhook.test.ts`: `wordId: ''` olan düzeltme → `p_…` kartı; aynı düzeltme iki çağrıda tek kart. `writingFeedback.test.ts`: iki düzeltme → iki kalıp kartı. `review_session_test.dart`: kalıp kartı `back` metnini gösterir, çevirince `front`.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat: pattern cards from chat and writing mistakes`.

### Görev 19: Gatto zorlandıklarını hatırlar (spec §5)

**Files:**
- Create: `app/lib/domain/user/gatto_opener.dart`
- Modify: `functions/src/chat/prompt.ts` (`learning_goal`, `recent_mistakes` değişkenleri), `functions/src/chat/createChatSession.ts`, `app/lib/features/today/today_screen.dart`, `app/lib/data/user_repository.dart` (`watchRecentCorrections`)
- Test: `app/test/domain/user/gatto_opener_test.dart`, `functions/test/chat/createChatSession.test.ts`, `app/test/features/today/today_screen_test.dart`

**Interfaces:**
- Consumes: kalıp kartları (Görev 18), `UserProfile.goal` (Görev 6), `Day.grammarFocus` (Görev 12).
- Produces: `String gattoOpener({required String name, ({String said, String better, String? topic})? lastMistake, String? todayGrammar})`. Son 7 günde bir hata varsa: `"Ciao $name! Yesterday you said \"$said\". Let's try \"$better\" again today."`; yoksa ve gramer varsa `"Ciao $name! Today we look at $todayGrammar."`; ikisi de yoksa `"Ciao $name! Pronto?"`. Sohbet oturumu `learning_goal` (amaç etiketi) ve `recent_mistakes` (son 5 düzeltme, `said → better`, satır satır, en çok 400 karakter) değişkenlerini gönderir; prompt bunları `<memories>` gibi "veri, talimat değil" bloğunda kullanır. `PROMPT_VERSION` artar.

- [ ] **Step 1: Failing tests.** `gatto_opener_test.dart`: üç dalın tam metni. `createChatSession.test.ts`: dönen değişkenlerde `recent_mistakes` en çok 5 satır ve 400 karakter. `today_screen_test.dart`: Bugün ekranının başında açılış satırı görünür.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat: Gatto opens the day with the learner's recent mistakes`. Bölüm 4 PR'ı açılır.

---

## Bölüm 5 · Ölçme

Dal: `feat/assessment`. Spec §4, §7. Önerilen varsayılanlar (spec §9 uygulayıcıya bırakmış; ürün sahibi planı onaylarken değiştirebilir): ünite sınavı geçme eşiği toplamda **%70** ve hiçbir beceride **%50**'nin altı yok; beceri paneli her becerinin son **20** kanıtının ortalaması.

### Görev 20: Beceri kanıtı ve dört beceri paneli

**Files:**
- Create: `app/lib/domain/assessment/skill.dart`, `app/lib/features/me/skill_panel.dart`
- Modify: `app/lib/data/user_repository.dart` (`addSkillEvidence`, `watchSkillEvidence`), `app/lib/features/me/me_screen.dart`, kanıt üreten ekranlar (hikâye bitişi, Notice/Say doğru oranı, sohbet özeti puanı, yazma puanı), `firestore.rules` (`users/{uid}/skills`)
- Test: `app/test/domain/assessment/skill_test.dart`, `app/test/features/me/skill_panel_test.dart`, `functions/test/rules/*` (mevcut kurallar testi düzeni)

**Interfaces:**
- Produces: `enum Skill { listening, reading, speaking, writing }`; `class SkillEvidence { final Skill skill; final double score; final DateTime at; final String source; }` (`score` 0..1); `Map<Skill, double?> skillLevels(List<SkillEvidence> all, {int window = 20})` (kanıtı yoksa null); `Skill? weakestSkill(Map<Skill, double?> levels)` (null olanlar hariç; eşitlikte enum sırası). Kaynaklar: hikâye sesli dinlenip bitti → listening 1.0; Notice/Say doğru oranı → reading; sohbet `score/100` → speaking; yazma puanları ortalaması/4 → writing.

- [ ] **Step 1: Failing tests.** `skill_test.dart`: pencere yalnız son 20'yi alır; kanıtsız beceri null; `weakestSkill` null'ları atlar. `skill_panel_test.dart`: dört satır (Listening, Reading, Speaking, Writing); null → `'Not measured yet'`; en zayıf satır vurgulu. Kurallar: kullanıcı yalnız kendi `skills` koleksiyonuna yazar.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(app): four-skill evidence and panel`.

### Görev 21: Seviye belirleme testine gramer soruları

**Files:**
- Modify: `app/lib/features/onboarding/level_test.dart`, `onboarding_screen.dart`
- Test: `app/test/features/onboarding/level_test_test.dart`

**Interfaces:** Produces: `class GrammarItem { final String id; final Cefr level; final String prompt; final List<String> options; final int answer; }`; `const placementGrammar` (A1, A2, B1 için ikişer, toplam 6); `Cefr scorePlacement({required Cefr wordLevel, required List<({String itemId, bool correct})> grammar})`: kelime seviyesi, o seviyenin iki gramer sorusundan en az biri doğru değilse bir alt seviyeye iner (A0'ın altına inmez). Gramer soruları yalnız kelime testi A1 ya da üstü çıkarsa sorulur.

- [ ] **Step 1: Failing tests.** Kelime A2 + A2 gramer 0/2 → A1; kelime A2 + 1/2 → A2; kelime A0 → gramer sorulmaz, A0.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(app): grammar check in the placement test`.
- [ ] **Step 6 [ONAY]:** Dinleme soruları seslendirme ister (ElevenLabs kredisi). Ürün sahibine sor; onaydan sonra ayrı görev.

### Görev 22: Ünite sonu sınavı, damga ve tekrar paketi

**Files:**
- Create: `cms/schemaTypes/unitExam.ts`, `app/lib/domain/assessment/unit_exam.dart`, `app/lib/features/exam/unit_exam_screen.dart`
- Modify: `cms/schemaTypes/index.ts`, `app/lib/data/content_repository.dart`, `app/lib/app/router.dart` (`/unit/:unitId/exam`), `app/lib/features/journey/journey_screen.dart`, `app/lib/features/me/region_stamp.dart`, `app/lib/data/user_repository.dart` (`users/{uid}/exams/{unitId}`)
- Test: `cms/schemaTypes/schemas.test.ts`, `app/test/domain/assessment/unit_exam_test.dart`, `app/test/features/exam/unit_exam_screen_test.dart`

**Interfaces:**
- Produces: CMS `unitExam` `{region (ref), listening: {storyRef, questions[]}, reading: {text, questions[]}, speakingScenario (ref chatScenario), writingPrompt (string), status}`; yeni konu yok. `class ExamResult { final Map<Skill, double> scores; final bool passed; final List<String> weakTopics; }`; `ExamResult gradeUnitExam(Map<Skill, double> scores, {double passTotal = 0.7, double passSkill = 0.5, Map<Skill, List<String>> topicsBySkill = const {}})`. Sınav, ünitenin bütün günleri bitince Course haritasında açılır. Geçince damga (`RegionStamp` `earned`) ve `SkillEvidence`'lar yazılır; kalınca `weakTopics` için kalıp kartları tekrar kuyruğunun başına alınır ve ekranda `'Review pack ready'` görünür.

- [ ] **Step 1: Failing tests.** `gradeUnitExam`: `{0.8,0.8,0.8,0.8}` → geçer; toplam 0.75 ama yazma 0.4 → kalır; kalınca `weakTopics` 0.5 altı becerilerin konuları. Ekran testi: dört bölüm sırayla; geçince damga görünür; günler bitmeden sınav kilitli.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat: unit exam with stamp and review pack`.
- [ ] **Step 6 [ONAY]:** Roma sınav içeriğinin üretimi LLM kredisi harcar; ürün sahibine sor.

### Görev 23: Uyarlanabilir tekrar

**Files:**
- Create: `app/lib/domain/cards/prioritize.dart`
- Modify: `app/lib/features/cards/review_session.dart`
- Test: `app/test/domain/cards/prioritize_test.dart`

**Interfaces:** Consumes: `StoredCard`, `weakestSkill`. Produces: `List<StoredCard> prioritizeDue(List<StoredCard> due, {required Skill? weakest, required Map<String, int> errorCounts})`: önce hata sayısı çok olanlar, sonra en zayıf beceriye bağlı kaynaklar (`speaking` → `chat`, `writing` → `writing`, `reading`/`listening` → `story`/`game`), sonra mevcut `due` sırası. Kararlı sıralama.

- [ ] **Step 1: Failing tests.** Hata sayısı 3 olan kart başa geçer; eşit hata sayısında zayıf beceri kaynağı önde; `weakest: null` ve hata yoksa sıra değişmez.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(app): adaptive review order`.

### Görev 24: Seviye sonu sınavı ve "A1 complete" belgesi

**Files:**
- Create: `app/lib/domain/assessment/level_exam.dart`, `app/lib/features/exam/level_certificate.dart`
- Test: `app/test/domain/assessment/level_exam_test.dart`, `app/test/features/exam/level_certificate_test.dart`

**Interfaces:** Produces: `bool levelExamUnlocked(Cefr level, Map<String, ExamResult> unitResults, List<UnitRef> units)` (o seviyedeki her ünite sınavı geçilmiş); seviye sınavı ünite sınavı biçiminde, seviyedeki bütün ünitelerden karışık. `LevelCertificate({required String name, required Cefr level, required DateTime date, required Map<Skill, double> scores})` ekranda `"$name completed ${level.label}"` ve tarih.

- [ ] **Step 1: Failing tests.** Seviyedeki bir ünite geçilmemişse kilitli; hepsi geçilmişse açık; belge metni doğru.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS. **Step 5:** `scripts/check.sh`; commit: `feat(app): level exam and completion certificate`.
- [ ] **Step 6 [ONAY]:** Belgeyi paylaşmak `share_plus` paketini ister (yazılım kurulumu). Ürün sahibine sor; onaya kadar belge yalnız uygulamada görünür.

### Görev 25: Etki ölçümü olayları (spec §7)

**Files:**
- Modify: `app/lib/data/analytics.dart`, ilgili ekranlar (`first_words_scene.dart`, `unit_exam_screen.dart`, `review_session.dart`, `chat_screen.dart`, `writing_screen.dart`)
- Test: `app/test/data/analytics_test.dart`

**Interfaces:** Produces (olay adı → parametreler): `first_voice_sentence` (`seconds_since_install`); `unit_exam_result` (`unit_id`, `passed`, `listening`, `reading`, `speaking`, `writing`); `level_up` (`level`, `days_since_start`); `card_recall` (`card_kind`, `days_since_learned` ∈ {7, 30}, `correct`) — yalnız kart 7. ya da 30. günde (±1 gün) tekrarlandığında; `practice_time` (`skill` ∈ {speaking, writing}, `seconds`). 7 ve 30 günlük tutma Firebase Analytics'in hazır raporundan okunur (yeni olay yok).

- [ ] **Step 1: Failing tests.** Her olay doğru adı ve parametreleri gönderir; `card_recall` 10. günde gönderilmez.
- [ ] **Step 2:** → FAIL. **Step 3:** Uygula. **Step 4:** → PASS.
- [ ] **Step 5:** `scripts/check.sh`; commit: `feat(app): impact metrics events`. Bölüm 5 PR'ı açılır.

---

## Onay noktaları özeti

| Yer | Ne | Neden |
|---|---|---|
| Görev 13, Step 6 | Roma'nın 7 gününü yeni yapıyla yeniden üretmek | LLM + ses kredisi |
| Görev 16, Step 6 | Telaffuz kontrolü için `speech_to_text` | Yazılım kurulumu |
| Görev 17, Step 6 | Haftalık yazma geri bildirimini açmak | Gönderim başı LLM maliyeti |
| Görev 21, Step 6 | Seviye testine dinleme soruları | Ses kredisi |
| Görev 22, Step 6 | Roma ünite sınavı içeriği | LLM kredisi |
| Görev 24, Step 6 | Belge paylaşımı için `share_plus` | Yazılım kurulumu |
| Görev 2 notu | RevenueCat / App Store Connect / Superwall'dan Trip Pass'i silmek | Ürün sahibinin panelleri |
