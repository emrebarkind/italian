# Viaggio MVP Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tasarım §7'deki MVP'yi kurmak: Roma'nın (A0) 7 günlük içeriğiyle, Giulia'yla onboarding ve sesli sohbeti olan, TestFlight'a çıkabilen bir iPhone uygulaması.

**Architecture:** Flutter uygulaması (iOS). İçerik Sanity CMS'te durur; uygulama yalnızca editörün onayladığı (`status == "approved"`) belgeleri okur. Kullanıcı verisi (ilerleme, kartlar, hafıza, maliyet) Firebase'de (Anonymous Auth + Firestore) tutulur. Bütün yapay zekâ anahtarları Cloud Functions'ta (TypeScript) kalır; uygulama sesli sohbet için sunucudan kısa ömürlü bir oturum anahtarı alır. Saf iş mantığı (aralıklı tekrar, gün kilidi, seri, metin işaretleme) Flutter'dan bağımsız Dart dosyalarındadır ve önce test edilir.

**Tech Stack:** Flutter (Dart ≥3.9), Riverpod, go_router, `rive`, `just_audio`, `flutter_local_notifications`, `elevenlabs_agents` (karar T2'ye bağlı), Firebase (Auth, Firestore, Functions, Analytics, Remote Config), Sanity (CMS + Studio), Node 24 + TypeScript (Functions ve içerik betiği), Anthropic SDK (`@anthropic-ai/sdk`), ElevenLabs API, vitest.

**Spec:** `docs/superpowers/specs/2026-12-22-viaggio-design.md` (ürün sahibi 2026-12-22'de onayladı). Ek: `docs/research/rakip-analizi.md`, taslak ekranlar `.context/artifacts/italya-taslak/index.html` (Türkçe metinler yalnızca örnek).

## Global Constraints

- Platform: önce iPhone (App Store). Android, sosyal özellikler, video avatar, diğer bölgelerin içeriği ve ödeme MVP'de yok (§7).
- Arayüz dili ve A0 açıklama dili yalnızca İngilizce. İçerik modelinde açıklama dili alanı (`explanationLang: "en"`) bulunur, ileride başka dil eklenebilsin diye (§3).
- Yapay zekâ anahtarları asla uygulamanın içinde durmaz; tüm AI çağrıları sunucu üzerinden geçer (§6).
- Uygulamada yalnızca editör onaylı içerik görünür. Yayına çıkan her hikâye ve kelime kartı editör onayından geçmiş olmalı (§3).
- Takvimde her gün yalnızca bir yeni gün açılır; Roma ~7 gün (§4.1).
- Günlük akış 10-15 dakika; dört adım sırayla açılır: oyun → hikâye → sohbet → kart tekrarı (§4.4).
- Hikâye 150-400 kelime; A0 = İngilizce metin + serpiştirilmiş İtalyanca kelimeler (§4.5).
- Sesli okumada hız 0.75× / 1×; okunan cümle vurgulanır (§4.5).
- Giulia'nın sesi tutarlı tek bir yapay zekâ sesi (anlatım ve sohbette aynı ses) (§4.3).
- Kopya yok: Unedo adları (Spark, Passport, Completo, Solito, Boca), çizimleri ve marka dili kullanılmaz; Giulia, Meta Muse karakterlerinin kopyası olmaz (§2).
- Günlük AI kotasıyla öğrenme yarıda kesilmez: günlük akıştaki sohbet her zaman açıktır; sınır yalnızca akış dışı serbest sohbete uygulanır (§2, §4.6).
- Görsel dil: krem kâğıt zemin, mürekkep kahvesi yazı; Roma vurgu rengi terrakota; başlık Fraunces, metin Inter (§4.11).
- Alt menüde dört sekme: Journey, Today, Cards, Me (§4.10).
- Ürün sahibi kuralı: kredi harcayan her üretimden (görsel, video, ses) ve her yazılım kurulumundan veya ücretli hesaptan önce ürün sahibinin onayı alınır. Planda bu adımlar **🛑 ONAY** ile işaretlidir.

## Review Focus

1. **Mikrofon izni reddedildi ya da internet koptu (sesli sohbet):** sohbet ekranı çökmez, yazılı cevap moduna geçer ve günlük akış yine tamamlanabilir. Test: T13 Step 1 `falls back to text when mic permission denied`.
2. **Gün sınırı ve saat dilimi:** kullanıcı 23:58'de bir günü bitirir; ertesi gün 00:01'de yeni gün açılır, aynı takvim gününde açılmaz. Yaz saati geçişinde de doğru çalışır. Test: T5 `dst transition does not unlock twice`.
3. **Yarıda bırakılan akış:** uygulama hikâye adımındayken kapatılırsa yeniden açıldığında aynı adımdan devam eder; tamamlanmış adım tekrar istenmez. Test: T5 `nextStep resumes after app restart`.
4. **Eksik ya da onaysız içerik:** bir günün sesi ya da görseli yoksa ekran yazıyla devam eder; onaysız belge hiçbir sorguya girmez. Test: T7 `query filters to approved documents only`, T10 `story renders without audio`.
5. **Sohbet aniden biter (arama düşer):** sunucu yine de özet çıkarır, maliyeti kaydeder, hatalı kelimeleri karta ekler; boş dökümde çökmez. Test: T13 Step 5 `post-call handles empty transcript`.

---

## Aşama 0 · Hazırlık (ürün sahibiyle)

### Task 0: Geliştirme ortamı

**Bugünkü durum (2026-12-22'de kontrol edildi):**

| Araç | Durum |
|---|---|
| macOS 26.5.1, Apple Silicon, 385 GB boş disk | ✅ |
| Homebrew | ✅ kurulu |
| Node.js | ✅ v24.18.0 |
| **Xcode** | ❌ yok (yalnızca "Command Line Tools" var; iPhone uygulaması derlemek için tam Xcode şart) |
| **Flutter / Dart** | ❌ yok |
| **CocoaPods** | ❌ yok (iOS kütüphane yöneticisi) |
| Firebase CLI | ❌ yok (gerekince `npx` ile çalışır, kurulum gerekmez) |

- [ ] **Step 1: 🛑 ONAY: kurulumlar.** Ürün sahibine sor: Xcode (App Store'dan, ücretsiz, ~15 GB), Flutter (`brew install --cask flutter`), CocoaPods (`brew install cocoapods`).
- [ ] **Step 2: Kur, sonra Xcode'u etkinleştir.**
  Run: `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -license accept && xcodebuild -runFirstLaunch`
- [ ] **Step 3: Doğrula.**
  Run: `flutter doctor -v`
  Expected: `Flutter`, `Xcode` ve `CocoaPods` satırlarında `[✓]`. Android satırındaki uyarı önemsiz (Android MVP'de yok).
  Run: `dart --version` → 3.9 veya üstü.

### Task 1: MCP sunucuları ve hesaplar

MCP, yapay zekâ ajanının bir aracı (Flutter, Firebase vb.) doğrudan kullanabilmesini sağlayan bağlantıdır.

**Doğrulanmış resmî MCP'ler:**

| Araç | Resmî MCP var mı? | Kurulum | Ne zaman |
|---|---|---|---|
| Dart & Flutter | ✅ Evet (Dart ekibi; deneysel) | `claude mcp add --transport stdio dart -- dart mcp-server` (Dart 3.9+). Alternatif: `claude plugin marketplace add flutter/agent-plugins` + `claude plugin install dart-flutter@dart-flutter` | Task 0'dan hemen sonra |
| Firebase | ✅ Evet (Google; `firebase-tools` içinde) | `claude mcp add firebase -- npx -y firebase-tools@latest mcp` (eski `experimental:mcp` biçimi artık kullanılmıyor) | Task 4'te |
| RevenueCat | ✅ Evet (bulutta, `https://mcp.revenuecat.ai/mcp`, OAuth) | `claude mcp add --transport http revenuecat https://mcp.revenuecat.ai/mcp` | Ödeme eklenirken (MVP sonrası) |
| App Store Connect | ❌ Apple'ın resmî MCP'si yok; yalnızca topluluk projeleri (`asc-mcp` vb.) | Seçilecek proje güvenlik açısından incelenir; API anahtarı (`.p8`) repoya girmez | TestFlight sonrası (Task 18) |

Kaynaklar: [Flutter MCP](https://docs.flutter.dev/ai/mcp-server), [Firebase MCP](https://firebase.google.com/docs/cli/mcp-server), [RevenueCat MCP](https://www.revenuecat.com/docs/tools/mcp).

- [ ] **Step 1: 🛑 ONAY: Dart & Flutter MCP'yi ekle** ve doğrula: `claude mcp list` çıktısında `dart … ✓ Connected`.
- [ ] **Step 2: 🛑 ONAY: hesaplar.** Ürün sahibinin açması/onaylaması gerekenler:
  - Apple Developer Program (yıllık 99 $; TestFlight için zorunlu).
  - Firebase projesi `viaggio-dev`, **Blaze** (kullandıkça öde) planı; Cloud Functions bunu ister. Bütçe uyarısı: aylık 25 $.
  - Sanity projesi (ücretsiz plan yeterli).
  - Anthropic API anahtarı (içerik betiği ve sohbet özeti için).
  - ElevenLabs API anahtarı. Not: bu Mac'teki ElevenLabs bağlantısı şu an hesap ve ajan bilgisini okuyamıyor ("insufficient scope"). claude.ai bağlayıcı ayarlarından yeniden yetki verilmeli.
- [ ] **Step 3: Anahtarlar yalnızca sunucu tarafına girer.**
  Run: `npx -y firebase-tools@latest functions:secrets:set ANTHROPIC_API_KEY` (aynısı `ELEVENLABS_API_KEY`, `ELEVENLABS_WEBHOOK_SECRET` için). Yerel betik için `tools/content/.env` (`.gitignore`'da).

## Aşama 1 · Kararlar (ürün sahibi seçer)

### Task 2: Giulia'nın sesli sohbeti için sağlayıcı kararı

Sohbet uygulamadaki en pahalı parça. Hesap: günlük akışta 3 dakikalık sohbet, kullanıcı ve Giulia yaklaşık yarı yarıya konuşur. Fiyatlar Aralık 2026'da kamuya açık listelerden alındı; başlamadan önce sağlayıcı sayfasından tekrar kontrol edilmeli.

| | A. ElevenLabs Agents | B. OpenAI Realtime (`gpt-realtime`) | C. Zincir: konuşma tanıma + LLM + ses sentezi |
|---|---|---|---|
| Nasıl çalışır | Tanıma, sıra alma (kim ne zaman konuşur), LLM ve ses tek pakette | Tek model sesi dinleyip sesle cevap verir | Deepgram Nova-3 → Claude Haiku 5.5 → ElevenLabs Flash TTS; sırayı biz yönetiriz |
| Dakika maliyeti | ~0,08 $ platform + LLM (Haiku ile ~0,001 $) ≈ **0,08-0,09 $** | Ses girişi ~0,02 $ + çıkışı ~0,08 $; konuşma uzadıkça geçmiş tekrar faturalanır ≈ **0,10-0,25 $** (mini model ~⅓) | 0,009 $ + ~0,001 $ + ~0,02 $ ≈ **0,03 $** |
| Günlük 3 dk sohbet / kullanıcı | ≈ 0,26 $ | ≈ 0,30-0,75 $ | ≈ 0,09 $ |
| Gecikme (konuşma bitti → Giulia başladı) | Düşük, ~1 sn | En düşük, ~0,5 sn | En yüksek, ~1,5-2,5 sn |
| Giulia'nın sesi | ✅ Hikâye anlatımındaki sesle aynı | ❌ OpenAI'nin kendi sesleri; anlatım sesiyle farklı olur (§4.3'ü bozar) | ✅ Aynı ElevenLabs sesi |
| Flutter desteği | ✅ Resmî paket `elevenlabs_agents` | WebRTC'yi kendimiz bağlarız | Ses akışını ve sırayı kendimiz yazarız (en çok kod) |
| Bu Mac'te bağlı mı | ✅ (yetki yenilenmeli) | ❌ | Kısmen |

**Önerimiz: A (ElevenLabs Agents).** En hızlı kurulan seçenek ve Giulia'nın tek sesi kuralını koruyor. Maliyet T15'teki panelle ölçülür. Dakika maliyeti kabul edilemezse yalnızca `functions/src/chat/` değişir, sohbet C'ye taşınır (istemci `ChatTransport` arayüzünün arkasında, bkz. T13). Kaynaklar: [ElevenLabs Agents fiyatı](https://elevenlabs.io/pricing/agents), [OpenAI Realtime maliyetleri](https://developers.openai.com/docs/guides/realtime-costs), [ElevenLabs API fiyatı](https://elevenlabs.io/pricing/api), [Deepgram fiyatı](https://deepgram.com/pricing).

- [x] **Step 1: 🛑 ONAY: ürün sahibi A, B ya da C'yi seçer.** → 2026-12-22: **A (ElevenLabs Agents) seçildi.**
- [ ] **Step 2: 🛑 ONAY (~1 $ kredi): 10 dakikalık deneme.** ElevenLabs'te geçici bir "Giulia barista" ajanı kurulur (`agents_generate`), ürün sahibi `agents_get_link` bağlantısından telefonda konuşur ve gecikmeyle İtalyanca telaffuzu kendi kulağıyla değerlendirir. Sonuç bu Task'a not düşülür.

### Task 3: Yapay zekâ tasarım araçları (sırayla)

| Sıra | Araç | Ne için | MCP durumu | Maliyet |
|---|---|---|---|---|
| 1 | **Mobbin MCP** | Gerçek uygulama ekranlarından UI referansı (onboarding, harita, kart, sohbet) | ✅ Resmî, `claude mcp add mobbin --scope user --transport http https://api.mobbin.com/mcp` | Mobbin Pro/Team aboneliği gerekiyor |
| 2 | **Higgsfield _veya_ SuperCMO** (ürün sahibi birini seçer) | Giulia'nın karakter görselleri, Roma afişi, hikâye kapakları | Higgsfield: ✅ resmî, `https://mcp.higgsfield.ai/mcp`, ücretli abonelik + kredi. SuperCMO: ✅ bu Mac'te kurulu, kullandıkça öde anahtarı tanımlı | İkisi de görsel başına kredi |
| 3 | **Rive** | Giulia'nın duygu durumu animasyonları (konuşuyor, dinliyor, seviniyor, düşünüyor, boşta) | ✅ Resmî MCP Rive masaüstü editörünün içinde; editör açıkken çalışır | Rive editörü (ücretsiz/ücretli plan kontrol edilecek) |
| 4 | **App Store Connect MCP** | TestFlight ve mağaza bilgileri | Resmî yok (bkz. Task 1) | — |

- [ ] **Step 1: 🛑 ONAY: Mobbin aboneliği + MCP kurulumu.** Ardından her ana ekran için 3-5 referans ekran toplanır ve `docs/design/references.md`'ye bağlantılarıyla yazılır. Unedo ekranları referans listesine girmez (kopya riski).
- [ ] **Step 2: 🛑 ONAY: Higgsfield mi SuperCMO mu?** Seçim yapılınca Giulia için önce **4 deneme görseli** (ön, yan, üç çeyrek, Roma aksesuarıyla) üretilir. Her üretimden önce kredi tahmini gösterilip onay alınır. Onaylanan görsel `assets/giulia/reference/` altına girer ve sonraki tüm üretimlerde referans görsel olarak verilir (karakter tutarlılığı).
- [ ] **Step 3: 🛑 ONAY: Rive kurulumu.** Rive'da çizilen dosya `assets/rive/giulia.riv` olur. Bu dosyada `giulia` adlı bir state machine ve `mood` (sayı: 0 boşta, 1 dinliyor, 2 konuşuyor, 3 seviniyor, 4 düşünüyor) ile `talking` (doğru/yanlış) girdileri bulunur. Bu adlar T12'nin arayüzüdür.
- [ ] **Step 4:** App Store Connect MCP'si Task 18'de ele alınır.

## Aşama 2 · İskelet ve veri

### Task 4: Flutter projesi, tema, sekmeler

**Files:**
- Create: `app/` (`flutter create --org app.viaggio --platforms ios app`)
- Create: `app/lib/app/theme.dart`, `app/lib/app/region_palette.dart`, `app/lib/app/router.dart`, `app/lib/main.dart`
- Create: `scripts/check.sh` (analyze + test, ajanların her commit öncesi çalıştırdığı tek komut)
- Create: `CLAUDE.md` (proje kuralları: Global Constraints'in özeti, `scripts/check.sh`, resmî Flutter kuralları)
- Test: `app/test/app/region_palette_test.dart`, `app/test/app/router_test.dart`

**Interfaces:**
- Produces: `RegionPalette.of(String regionId) -> RegionPalette` (`accent`, `accentSoft`, `onAccent` `Color` alanları; bilinmeyen bölge için `rome`); `AppColors.paper = Color(0xFFF6EFE3)`, `AppColors.ink = Color(0xFF3B2A20)`; `buildTheme(RegionPalette) -> ThemeData`; rotalar `/journey`, `/today`, `/cards`, `/me`, `/onboarding`, `/day/:dayId/story`, `/day/:dayId/game`, `/day/:dayId/chat`, `/review`.

- [ ] **Step 1: Failing tests yaz.**

```dart
test('rome accent is terracotta', () {
  expect(RegionPalette.of('rome').accent, const Color(0xFFC0583A));
});
test('unknown region falls back to rome', () {
  expect(RegionPalette.of('atlantis'), RegionPalette.of('rome'));
});
testWidgets('shell shows four tabs in order', (t) async {
  await t.pumpWidget(const ViaggioApp(skipOnboarding: true));
  expect(find.text('Journey'), findsOneWidget);
  expect(find.text('Today'), findsOneWidget);
  expect(find.text('Cards'), findsOneWidget);
  expect(find.text('Me'), findsOneWidget);
});
```

- [ ] **Step 2:** `cd app && flutter test` → FAIL.
- [ ] **Step 3:** Uygula. Paletler: rome `#C0583A`, tuscany `#6B7B3A`, milan `#2F4858`, venice `#2E7D9A`, naples `#E2B33C`, puglia `#B9A06A`, sicily `#D9822B`, sardinia `#3E8E7E`. Fontlar `google_fonts` ile değil, `assets/fonts/` altına gömülü Fraunces ve Inter (OFL lisansı) ile.
- [ ] **Step 4:** `scripts/check.sh` → PASS. iOS simülatörde açılır: `flutter run -d "iPhone 17"`.
- [ ] **Step 5:** Firebase'i bağla: `flutterfire configure --project=viaggio-dev --platforms=ios` (Firebase MCP de bu adımda eklenir). Anonymous Auth açılır.
- [ ] **Step 6: Commit** `feat(app): scaffold Flutter app with theme and tab shell`

### Task 5: Saf iş mantığı: gün kilidi, akış adımları, seri

**Files:**
- Create: `app/lib/domain/progress/day_unlock_policy.dart`, `daily_flow.dart`, `streak.dart`
- Test: `app/test/domain/progress/*_test.dart`

**Interfaces:**
- Produces:
  - `enum DayAvailability { locked, available, inProgress, completed, comingTomorrow }`
  - `DayAvailability dayAvailability({required int dayNumber, required Map<int, DateTime> completedAtLocal, required Set<int> startedDays, required DateTime nowLocal})`
  - `enum FlowStep { game, story, chat, review }` (sıra bu)
  - `FlowStep? nextStep(Set<FlowStep> done)` (hepsi bittiyse `null`); `bool isStepUnlocked(FlowStep step, Set<FlowStep> done)`
  - `class StreakState { int current; int longest; int freezes; DateTime? lastActiveDate; }` (tarih yalnızca gün olarak, yerel saat)
  - `StreakState recordActivity(StreakState s, DateTime localDate)`; `StreakState reconcile(StreakState s, DateTime todayLocal)` (uygulama açılışında; kaçırılan tek günü freeze ile kapatır)
- Kurallar: 1. gün hep açık. N. gün, N-1 tamamlandıysa ve tamamlanma tarihi bugünden önceyse `available` olur, bugünse `comingTomorrow`, değilse `locked`. Freeze: başlangıçta 1; seri her 7'nin katına ulaştığında +1; en fazla 2. "Aktivite" = günlük akışı bitirmek; açılacak yeni gün yoksa (Roma bittiyse) bir tekrar oturumunu bitirmek.

- [ ] **Step 1: Failing tests** (her biri ayrı `test`):

```dart
// day_unlock_policy_test.dart
expect(dayAvailability(dayNumber: 1, completedAtLocal: {}, startedDays: {}, nowLocal: d(2027,1,1,9)), DayAvailability.available);
expect(dayAvailability(dayNumber: 2, completedAtLocal: {1: d(2027,1,1,23,58)}, startedDays: {}, nowLocal: d(2027,1,1,23,59)), DayAvailability.comingTomorrow);
expect(dayAvailability(dayNumber: 2, completedAtLocal: {1: d(2027,1,1,23,58)}, startedDays: {}, nowLocal: d(2027,1,2,0,1)), DayAvailability.available);
expect(dayAvailability(dayNumber: 3, completedAtLocal: {1: d(2027,1,1)}, startedDays: {}, nowLocal: d(2027,1,5)), DayAvailability.locked);
// 'dst transition does not unlock twice': 2027-03-28 (Europe) 1. gün 00:30'da bitti, 2. gün aynı gün 23:30'da hâlâ comingTomorrow
// daily_flow_test.dart
expect(nextStep({}), FlowStep.game);
expect(isStepUnlocked(FlowStep.chat, {FlowStep.game}), isFalse);
// 'nextStep resumes after app restart': done kalıcı depodan {game} okunur -> story
expect(nextStep({FlowStep.game}), FlowStep.story);
expect(nextStep(FlowStep.values.toSet()), isNull);
// streak_test.dart
var s = recordActivity(StreakState.initial(), day(1)); expect(s.current, 1);
s = recordActivity(s, day(1)); expect(s.current, 1);                 // aynı gün iki kez sayılmaz
s = reconcile(s, day(3)); expect(s.current, 1); expect(s.freezes, 0); // 1 gün kaçtı, freeze harcandı
s = reconcile(StreakState(current: 5, longest: 5, freezes: 0, lastActiveDate: day(1)), day(3)); expect(s.current, 0);
// 7. günde freeze +1, en fazla 2
```

- [ ] **Step 2:** `flutter test test/domain/progress` → FAIL.
- [ ] **Step 3:** Uygula. Tarih karşılaştırmaları `DateUtils.dateOnly` ile, `Duration` farkıyla değil (yaz saati güvenli).
- [ ] **Step 4:** PASS. **Step 5: Commit** `feat(domain): day unlock, flow gating and streak rules`

### Task 6: Aralıklı tekrar (SM-2)

**Files:** Create `app/lib/domain/cards/sm2.dart`; Test `app/test/domain/cards/sm2_test.dart`

**Interfaces:**
- Produces: `enum ReviewGrade { again, hard, good, easy }` (SM-2 kalitesi 1, 3, 4, 5); `class CardSchedule { String cardId; double ease; int intervalDays; int repetitions; DateTime due; }`; `CardSchedule CardSchedule.newCard(String cardId, DateTime now)` (ease 2.5, due = now); `CardSchedule review(CardSchedule s, ReviewGrade g, DateTime now)`; `List<CardSchedule> dueToday(List<CardSchedule> all, DateTime now, {int limit = 20})` (en gecikmiş önce).

- [ ] **Step 1: Failing tests:** yeni kart `good` → interval 1; ikinci `good` → 6; üçüncü `good` → `round(6 * ease)`; `again` → repetitions 0, interval 1, ease 0.2 düşer; ease hiçbir zaman 1.3'ün altına inmez; `dueToday` limit ve sıralamaya uyar.
- [ ] **Step 2:** FAIL. **Step 3:** Klasik SM-2 formülüyle uygula. **Step 4:** PASS. **Step 5: Commit** `feat(domain): SM-2 spaced repetition`

### Task 7: İçerik modeli: Sanity şemaları, Dart modelleri, metin işaretleme

**Files:**
- Create: `cms/` (Sanity Studio: `npm create sanity@latest -- --template clean --typescript --output-path cms`)
- Create: `cms/schemaTypes/{region,day,word,story,game,chatScenario,cultureNote}.ts`
- Create: `app/lib/domain/content/models.dart`, `app/lib/domain/content/story_markup.dart`
- Create: `app/lib/data/content_repository.dart`
- Create: `app/test/fixtures/rome_day1.json`
- Test: `app/test/domain/content/story_markup_test.dart`, `app/test/data/content_repository_test.dart`, `cms/schemaTypes/schemas.test.ts`

**Interfaces:**
- Her içerik belgesinde: `status: "draft" | "in_review" | "approved"`, `explanationLang: "en"`, `reviewReport` (betikten gelen denetim raporu, salt okunur).
- Hikâye metni işaretleme biçimi: `[[wordId|görünen metin]]`, ör. `Order [[w_caffe|un caffè]] at the bar.`
- Produces (Dart):
  - `sealed class StorySegment`; `TextSegment(String text)`; `WordSegment(String wordId, String surface)`
  - `List<StorySegment> parseStoryMarkup(String body)`
  - `Region{id, name, order, cefr, isOpen}`, `Word{id, italian, article, english, partOfSpeech, ipa, exampleIt, exampleEn, audioUrl?, imageUrl?}`, `Story{id, title, category, coverUrl?, body, translationEn?, audioUrl?, alignment?}` (`alignment`: ElevenLabs karakter zaman damgaları, `List<({int charStart, double startSec})>`), `sealed Game` → `WordMatchGame{items: List<({String wordId, String imageUrl})>, listenRound: bool}`, `PaintingWordGame{imageUrl, artworkTitle, artist, year, hotspots: List<({Rect box, String correctWordId, List<String> optionWordIds})>, storyAfter}`, `ChatScenario{id, giuliaRole, userTask, targetWordIds, targetPhrases, cultureNoteIds}`, `Day{id, regionId, number, theme, words, story, game, chat}`
  - `abstract class ContentRepository { Future<List<Region>> regions(); Future<Day> day(String regionId, int number); }` + `SanityContentRepository` (GROQ HTTP, CDN, son başarılı cevabı diskte önbelleğe alır, çevrimdışıyken önbellekten okur)
  - `String approvedDayQuery(String regionId, int number)`: GROQ sorgusu; `status == "approved"` filtresi her alt belgeye de uygulanır.

- [ ] **Step 1: Failing tests:**

```dart
expect(parseStoryMarkup('Order [[w_caffe|un caffè]] now.'), [
  const TextSegment('Order '), const WordSegment('w_caffe', 'un caffè'), const TextSegment(' now.'),
]);
expect(parseStoryMarkup('No marks.'), [const TextSegment('No marks.')]);
expect(parseStoryMarkup('Broken [[w_x|oops'), [const TextSegment('Broken [[w_x|oops')]); // bozuk işaret düz metin kalır
// 'query filters to approved documents only'
expect(approvedDayQuery('rome', 1), contains('status == "approved"'));
// fixture'dan Day.fromJson -> 4-6 kelime, story 150-400 kelime
```

  `schemas.test.ts` (vitest): her şemada `status` ve `explanationLang` alanı var; `story.body` doğrulaması 150-400 kelime dışını reddediyor.
- [ ] **Step 2:** FAIL. **Step 3:** Uygula. **Step 4:** PASS (`scripts/check.sh` artık `cms` testlerini de çalıştırır).
- [ ] **Step 5:** 🛑 ONAY yok (ücretsiz): Studio'yu Sanity'ye yükle, `npx sanity deploy`. Ürün sahibine Studio adresini ver. Onay akışı: belgeyi aç → düzelt → `status`'u `approved` yap → Publish.
- [ ] **Step 6: Commit** `feat(content): Sanity schemas, Dart content models and story markup`

### Task 8: Kullanıcı verisi (Firestore)

**Files:** Create `app/lib/data/user_repository.dart`, `firestore.rules`, `firestore.indexes.json`; Test `app/test/data/user_repository_test.dart` (`fake_cloud_firestore`), `functions/test/rules.test.ts` (emulator)

**Interfaces:**
- Firestore yolları: `users/{uid}` (`name`, `reason`, `interests[]`, `measuredLevel`, `dailyMinutes`, `reminderTime "HH:mm"`, `timezone`, `streak{...}`), `users/{uid}/days/{dayId}` (`doneSteps[]`, `startedAt`, `completedAtLocal`), `users/{uid}/cards/{wordId}` (`CardSchedule` alanları + `source: game|story|chat`), `users/{uid}/memories/{id}` (`fact`, `createdAt`, `sourceSessionId`), `users/{uid}/chatSessions/{id}`, `costs/{yyyy-mm-dd}/users/{uid}` (yalnızca sunucu yazar).
- Produces: `UserRepository` metotları: `watchProfile()`, `saveProfile(UserProfile)`, `markStepDone(String dayId, FlowStep)`, `completeDay(String dayId, DateTime localNow)`, `upsertCard(CardSchedule, CardSource)`, `watchCards()`, `watchMemories()`, `deleteMemory(String id)`.
- Kurallar: kullanıcı yalnızca kendi `users/{uid}` ağacını okur/yazar; `costs` ve `memories` oluşturma yalnızca sunucuda (kullanıcı `memories` siler ama oluşturamaz).

- [ ] **Step 1: Failing tests:** `markStepDone` iki kez çağrılınca `doneSteps` tekrar etmez; `deleteMemory` sonrası `watchMemories` onu yaymaz; kurallar testi: başka uid'nin belgesini okuma reddedilir, istemci `costs` yazamaz.
- [ ] **Step 2-4:** FAIL → uygula → PASS (`npx firebase-tools emulators:exec --only firestore "npm --prefix functions test"`).
- [ ] **Step 5: Commit** `feat(data): Firestore user repository and security rules`

## Aşama 3 · Ekranlar

Her ekran taslak artifact'teki ilgili ekrandan ve Mobbin referanslarından (Task 3) yön alır. Birebir kopya hedeflenmez. Tüm ekran metinleri İngilizcedir ve `app/lib/l10n/app_en.arb` dosyasında durur.

### Task 9: Onboarding (Giulia ile sohbet + seviye testi) — taslak ekran 1

**Files:** Create `app/lib/features/onboarding/{onboarding_script.dart, onboarding_screen.dart, level_test.dart}`; Test `app/test/features/onboarding/*_test.dart`

**Interfaces:**
- Consumes: `UserRepository.saveProfile`, `GiuliaAvatar` (T12; T12 bitmeden statik görsel yer tutucu kullanılır).
- Produces: `enum Cefr { a0, a1, a2, b1, b2 }`; `Cefr scoreLevelTest(List<({String wordId, bool known, bool isPseudo})> answers)`. Kelime tanıma testi 3 grup × 10 kelimedir, her grupta 2 uydurma kelime bulunur. Uydurma kelimeye "biliyorum" diyen her cevap, bilinen bir kelimeyi sayıdan düşer. Grup eşikleri ≥7 bilinen. Çıktı: grup1 geçilmediyse a0, grup1 → a1, grup2 → a2, grup3 → b1.
- Sohbet senaryosu sabit (LLM yok, maliyet sıfır): Giulia balonları ve önceden seslendirilmiş cümleler; kullanıcı hazır seçeneklere dokunur, adını yazar. Sırası: ad → öğrenme nedeni (travel, food, art, work, someone special, moving, other) → ilgi alanları (en çok 4) → seviye testi → günlük süre (5/10/15 dk) → hatırlatma saati → "We start in Rome".
- `measuredLevel` A0 değilse şu mesaj gösterilir: "Further regions are coming soon — you can breeze through Rome." Herkes Roma'dan başlar (§4.2).

- [ ] **Step 1: Failing tests:** her uydurma kelime işaretlendiğinde puan düşer; hiç bilinmezse `Cefr.a0`; widget testi: akış sonunda `saveProfile` doğru alanlarla bir kez çağrılır ve `/today`'e gider.
- [ ] **Step 2-4:** FAIL → uygula → PASS. **Step 5: Commit** `feat(onboarding): Giulia onboarding chat and level test`

### Task 10: Harita, Bugün, Hikâye — taslak ekran 2, 3, 4

**Files:** Create `app/lib/features/journey/journey_screen.dart`, `app/lib/features/today/today_screen.dart`, `app/lib/features/story/{story_screen.dart, word_sheet.dart, narration_controller.dart}`; Test aynı adlarla `app/test/features/...`

**Interfaces:**
- Consumes: `ContentRepository`, `UserRepository`, `dayAvailability`, `nextStep`, `isStepUnlocked`, `parseStoryMarkup`, `upsertCard`.
- Produces: `NarrationController` (`just_audio`): `speed` ∈ {0.75, 1.0}; `Stream<int> currentSentenceIndex` (`alignment`'tan, cümle sınırları `. ! ?` ile hesaplanır).
- Harita: 8 bölge §4.1 sırasıyla; yalnızca Roma açık; diğerleri kilitli ama görünür; Roma içinde 7 gün durağı; içerik biterse "Tuscany is coming soon" kartı.
- Bugün: dört adım kartı, kilitli adımlar soluk; gün bitince seri animasyonu ve haritaya dönüş.
- Hikâye: kapak, kategori etiketi, başlık, gövde; `WordSegment` vurgulu ve dokununca `WordSheet` açılır (anlam, tür, artikelli hâl, IPA, sesi çal, "Add to cards", "Ask Giulia"). "Ask Giulia" serbest sohbeti o kelimeyle başlatır; Giulia'ya iletilen bağlam `{"focusWordId": ...}`'dir. A0'da `translationEn` yok; A1-A2'de "Show translation" düğmesi.

- [ ] **Step 1: Failing tests:** harita: Roma dışı 7 bölge `locked` ikonu taşır; Bugün: `{game}` bitmişse yalnızca Story kartı tıklanabilir; Hikâye: `WordSegment`'e dokununca sheet açılır ve "Add to cards" `upsertCard(..., CardSource.story)` çağırır; `story renders without audio` (audioUrl null → oynatıcı gizli, metin görünür); `NarrationController` verilen alignment'la 3. cümleyi doğru zamanda yayar.
- [ ] **Step 2-4:** FAIL → uygula → PASS. **Step 5: Commit** `feat(app): journey map, today flow and magazine story screen`

### Task 11: İki oyun tipi — taslak ekran 5

**Files:** Create `app/lib/features/games/{word_match_game.dart, painting_word_game.dart, game_result.dart}`; Test `app/test/features/games/*_test.dart`

**Interfaces:**
- Consumes: `WordMatchGame`, `PaintingWordGame`, `upsertCard`.
- Produces: `class GameResult { List<String> introducedWordIds; Map<String,int> mistakes; }`; oyun bitince tanıtılan kelimelerin hepsi `CardSource.game` ile karta eklenir ve `markStepDone(dayId, FlowStep.game)` çağrılır.
- Kelime eşleştirme: resimli kart ↔ İtalyanca kelime; `listenRound` açıksa sesi dinleyip 3 seçenekten doğruyu seçme turu eklenir.
- Tablodaki kelime: görselde işaretli bölge (hotspot) vurgulanır, 3 seçenek sunulur; doğru cevaptan sonra `storyAfter` (eserin kısa hikâyesi) açılır.
- Oyun adları bize ait: "Word Match" ve "Word in the Painting".

- [ ] **Step 1: Failing tests:** yanlış seçim `mistakes`'i artırır ve tur ilerlemez; tüm eşleşmeler bitince `GameResult.introducedWordIds` gündeki kelimelerin tamamıdır; doğru hotspot cevabından sonra `storyAfter` metni görünür.
- [ ] **Step 2-4:** FAIL → uygula → PASS. **Step 5: Commit** `feat(games): word match and word-in-the-painting games`

### Task 12: Giulia karakteri (Rive)

**Files:** Create `app/lib/features/giulia/giulia_avatar.dart`; Test `app/test/features/giulia/giulia_avatar_test.dart`

**Interfaces:**
- Consumes: `assets/rive/giulia.riv` (Task 3 Step 3); dosya henüz yoksa `assets/giulia/states/{idle,listening,talking,happy,thinking}.png` statik görselleri.
- Produces: `enum GiuliaMood { idle, listening, talking, happy, thinking }`; `GiuliaAvatar({required GiuliaMood mood, double size = 160})`. Rive girdisi `mood` = enum indeksi, `talking` = `mood == GiuliaMood.talking`.

- [ ] **Step 1: Failing test:** `.riv` yüklenemezse statik görsele düşer ve hata fırlatmaz; mood değişince doğru görsel/girdi seçilir.
- [ ] **Step 2-4:** FAIL → uygula → PASS. **Step 5: Commit** `feat(giulia): Rive avatar with static fallback`

### Task 13: Giulia ile sesli sohbet (istemci + sunucu) — taslak ekran 6

**Files:**
- Create: `functions/` (TypeScript, Node 24, vitest) → `functions/src/chat/{createChatSession.ts, postCallWebhook.ts, flagMessage.ts, prompt.ts, summarize.ts}`, `functions/src/cost/logCost.ts`
- Create: `app/lib/features/chat/{chat_transport.dart, elevenlabs_transport.dart, chat_screen.dart, chat_summary_screen.dart}`
- Test: `functions/test/chat/*.test.ts`, `app/test/features/chat/*_test.dart`

**Interfaces:**
- ElevenLabs ajanı `giulia` bir kez kurulur (ElevenLabs MCP: `agents_create`). Ses: Task 17 Step 5'te onaylanan Giulia sesi. LLM: `agents_list_llms` listesinden en düşük gecikmeli Claude modeli (Haiku 5.5 varsa o). İlk mesaj ve sistem istemi dinamik değişkenlerle doldurulur: `{{user_name}}`, `{{interests}}`, `{{cefr}}`, `{{scenario}}`, `{{target_words}}`, `{{target_phrases}}`, `{{culture_notes}}`, `{{memories}}`, `{{italian_ratio}}` (A0: "mostly English with Italian words"; B1+: "mostly Italian"). Sistem istemi `functions/src/chat/prompt.ts` içinde sürümlenir ve ajana betikle yüklenir. Kural: kültür notları yalnızca `{{culture_notes}}`'tan gelir, düzeltmeler kısa ve naziktir.
- `createChatSession` (callable): girdi `{ mode: "daily" | "free", dayId?: string, focusWordId?: string }` → `{ conversationToken: string, sessionId: string }`. `free` modda Remote Config `free_chat_minutes_per_day` (varsayılan 5) aşılmışsa `resource-exhausted` döner. `daily` modda hiçbir zaman sınır uygulanmaz.
- `postCallWebhook` (HTTPS): ElevenLabs imzasını `ELEVENLABS_WEBHOOK_SECRET` ile doğrular. Dökümü `summarize()`'a verir (`claude-opus-5-5`, effort `low`, structured output) → `{ usedWordIds: string[], corrections: {said: string, better: string, wordId?: string}[], memories: string[] }`. Sonra `chatSessions/{id}`'ye özeti, `cards`'a `corrections[].wordId`'leri (`source: chat`), `memories`'e yeni bilgileri yazar ve `logCost()` çağırır.
- `logCost(uid, {kind: "voice_minutes" | "llm_tokens" | "tts_chars", amount, usd})`: `costs/{date}/users/{uid}` içinde atomik artırım yapar.
- `flagMessage` (callable): `{ sessionId, messageIndex, note? }` → `flags/{id}` (editörün incelemesine).
- İstemci: `abstract class ChatTransport { Stream<ChatEvent> start(ChatSessionInfo); Future<void> sendText(String); Future<void> end(); }`, `sealed ChatEvent` → `GiuliaSpeaking(String text, String? translationEn)`, `UserTranscript(String text)`, `Ended(String sessionId)`, `Failed(String reason)`. `ElevenLabsTransport` bunu `elevenlabs_agents` paketiyle uygular. Ekran yalnızca `ChatTransport`'u bilir; Task 2'de C seçilirse yalnızca transport ve sunucu değişir.
- Ekran: balonlar, her balonda "Translate", ipucu düğmesi, mikrofon/klavye geçişi, uzun basınca "Report this reply" (`flagMessage`). Bitince `ChatSummaryScreen`: kullanılan kelimeler + düzeltmeler.

- [ ] **Step 1: Failing tests (istemci):** `falls back to text when mic permission denied` (izin reddi → klavye modu açık, hata yok); `Failed` olayı "Continue by typing" seçeneğini gösterir; günlük akışta sohbet bitince `markStepDone(dayId, FlowStep.chat)` çağrılır.
- [ ] **Step 2:** FAIL. **Step 3:** İstemciyi uygula. **Step 4:** PASS.
- [ ] **Step 5: Failing tests (sunucu, vitest + emulator, Anthropic ve ElevenLabs sahte):** imzasız webhook 401; `post-call handles empty transcript` (boş dökümde `summarize` çağrılmaz, oturum `empty` olarak kaydedilir, maliyet yine yazılır); düzeltmedeki `wordId` karta eklenir; free modda 5 dk dolunca `resource-exhausted`, daily modda dolu olsa da token döner; istemde `{{culture_notes}}` dışında kültür bilgisi kaynağı yoktur (istem snapshot testi).
- [ ] **Step 6:** FAIL → uygula → PASS (`npm --prefix functions test`).
- [ ] **Step 7: 🛑 ONAY (~0,5 $ kredi): uçtan uca deneme.** Simülatörde Roma 2. gün "bar" senaryosu, 3 dakika. Firestore'da özet, kart ve maliyet kaydı görülür.
- [ ] **Step 8: Commit** `feat(chat): Giulia voice chat with server-side session, summary, memory and cost logging`

### Task 14: Kartlar, Ben sekmesi, bildirimler

**Files:** Create `app/lib/features/cards/{cards_screen.dart, review_session.dart}`, `app/lib/features/me/{me_screen.dart, memories_screen.dart, settings_screen.dart}`, `app/lib/features/reminders/reminder_scheduler.dart`; Test aynı adlarla.

**Interfaces:**
- Consumes: `dueToday`, `review`, `UserRepository.watchCards/watchMemories/deleteMemory`, `recordActivity`.
- Kartlar: tekrar oturumu (kart ön yüzü: görsel + İtalyanca + ses; arka yüzü: İngilizce + örnek cümle; 4 not düğmesi Again/Hard/Good/Easy) ve kelime listesi. Günlük akıştaki "review" adımı da bu oturumu açar ve bitince `markStepDone(dayId, FlowStep.review)` + `completeDay` çağırır.
- Ben: ad, seri, en uzun seri, freeze sayısı, Roma ilerlemesi, pasaport damgaları (Roma bitince damga ve Giulia'nın kutlaması), "What Giulia remembers" (liste + silme), hatırlatma saati.
- `ReminderScheduler.schedule(TimeOfDay time, String giuliaLine)`: `flutter_local_notifications` ile her gün tekrarlanan yerel bildirim kurar. Metinler `app_en.arb` içindeki 7 Giulia cümlesinden güne göre döner.

- [ ] **Step 1: Failing tests:** tekrar oturumu boşsa "All caught up" gösterilir; Roma'da açılacak gün kalmadıysa tekrar oturumu `recordActivity` çağırır; hafıza silinince listeden kalkar; hatırlatma saati değişince eski bildirim iptal edilip yenisi kurulur.
- [ ] **Step 2-4:** FAIL → uygula → PASS. **Step 5: Commit** `feat(app): cards review, me tab with memories, daily reminders`

### Task 15: Analitik ve AI maliyet paneli

**Files:** Create `app/lib/data/analytics.dart`, `tools/cost-report/{report.ts, report.test.ts}`

**Interfaces:**
- Olaylar (Firebase Analytics): `onboarding_step {step}`, `flow_step_start {day, step}`, `flow_step_complete {day, step, seconds}`, `day_complete {day, total_seconds}`, `chat_end {mode, seconds}`, `chat_flag`.
- `npm --prefix tools/cost-report run report -- --from 2027-01-01 --to 2027-01-07` → `reports/cost-YYYY-MM-DD.html`: gün başına toplam, kullanıcı başına ortalama ve medyan, kalem kalem (ses dakikası, LLM, TTS). Ayrıca §7 ölçütleri: ilk 3 günü bitirme oranı, günlük akış süresi medyanı (hedef ≤15 dk).

- [ ] **Step 1: Failing test:** örnek maliyet ve olay verisinden ortalama/medyan ve "ilk 3 günü tamamlama oranı" doğru hesaplanır.
- [ ] **Step 2-4:** FAIL → uygula → PASS. **Step 5: Commit** `feat(metrics): analytics events and AI cost report`

## Aşama 4 · İçerik

### Task 16: İçerik üretim betiği

**Files:** Create `tools/content/{generate-day.ts, review.ts, narrate.ts, sanity.ts, prompts/*.md, schema.ts}`, `tools/content/test/*.test.ts`

**Interfaces:**
- `npm --prefix tools/content run generate -- --region rome --day 2 --plan plans/rome.yaml`: gün planını (tema, hedef kelimeler, kalıplar, oyun tipi) okur. `claude-opus-5-5` (effort `high`, structured output, `schema.ts` ile doğrulanır) şunları üretir: hikâye (`[[wordId|...]]` işaretli, 150-400 kelime, A0 dil katmanı), kelime kartları, oyun soruları, sohbet senaryosu, kültür notları. Ayrı bir model, `claude-sonnet-5-5`, bağımsız dil denetimi raporu yazar (dilbilgisi, doğallık, seviye, kültürel doğruluk; her madde `ok | fix` ve öneri). Hepsi Sanity'ye `status: "in_review"` taslağı olarak girer; rapor `reviewReport` alanına yazılır. Betik hiçbir belgeyi `approved` yapamaz.
- `npm --prefix tools/content run narrate -- --region rome --day 2`: yalnızca `approved` hikâye ve kelimeler için ElevenLabs "with timestamps" TTS'i çağırır. Sesi ve `alignment`'ı Sanity'ye yükler. Çalışmadan önce toplam karakteri ve tahmini krediyi yazdırıp `--yes` bekler.
- Her çalıştırma `tools/content/runs/<tarih>.json` dosyasına token ve karakter maliyetini yazar.

- [ ] **Step 1: Failing tests (API'ler sahte):** şemaya uymayan model çıktısı reddedilir ve bir kez yeniden denenir; hikâyedeki her `[[wordId|…]]` gün kelimeleri içinde vardır, yoksa doğrulama hatası verir; `narrate` onaysız belgeyi atlar; `--yes` olmadan API çağrılmaz.
- [ ] **Step 2-4:** FAIL → uygula → PASS. **Step 5: Commit** `feat(content): AI draft generator with independent review and narration`

### Task 17: Roma'nın 7 günlük içeriği (A0)

**Files:** Create `tools/content/plans/rome.yaml`

Gün planı *(önerimiz; ürün sahibi değiştirebilir)*:

| Gün | Tema | Kategori | Hedef kelimeler (4-6) | Oyun | Sohbet sahnesi (Giulia'nın rolü → kullanıcının görevi) |
|---|---|---|---|---|---|
| 1 | Ciao, Roma! | Social life | ciao, buongiorno, grazie, per favore, mi chiamo, piacere | Word Match | Komşu → kendini tanıt, teşekkür et |
| 2 | Al bar | Food | il caffè, il cornetto, l'acqua, il conto, vorrei | Word Match (+dinleme) | Barista → espresso ve cornetto sipariş et, hesabı iste |
| 3 | Campo de' Fiori | Social life | uno…dieci, quanto costa?, euro, la mela, il pomodoro | Word Match (+dinleme) | Pazar satıcısı → iki ürün sor, fiyat sor |
| 4 | Il Colosseo | History | dov'è?, a destra, a sinistra, dritto, il biglietto | Word in the Painting (Roma afişi) | Turist rehberi → Kolezyum'un yolunu ve bilet sor |
| 5 | Caravaggio a San Luigi | Art | il quadro, la luce, l'uomo, la mano, guarda! | Word in the Painting (*Aziz Matta'nın Çağrılışı*, kamu malı) | Müze arkadaşı → tablodaki üç şeyi adlandır |
| 6 | A cena in trattoria | Food | la cena, la carbonara, il vino, buono, il cameriere | Word Match | Garson → yemek seç, "buono!" de |
| 7 | La passeggiata a Trastevere | Traditions | la sera, la piazza, andiamo, bello, a domani | Word Match (+dinleme) | Arkadaş → akşam yürüyüşü planla, vedalaş. Roma damgası |

- [ ] **Step 1:** `rome.yaml`'ı yaz, ürün sahibine tabloyu göster. **🛑 ONAY: temalar.**
- [ ] **Step 2:** `generate` ile 7 günü üret (yalnızca LLM maliyeti, tahmini <5 $; tahmin gösterilip onay alınır).
- [ ] **Step 3: Ürün sahibi kontrolü:** Sanity Studio'da her gün açılır, denetim raporu okunur, düzeltilir, `approved` yapılır.
- [ ] **Step 4: 🛑 ONAY (ücretli, tavsiye): anadili İtalyanca bir serbest çalışana** 1-2 günlük içerik tek seferlik okutulur (§5).
- [ ] **Step 5: 🛑 ONAY (kredi): Giulia'nın sesi.** ElevenLabs `creative_design_voice` ile 3 aday (açıklama: "warm, curious Florentine woman, 29, natural Italian pronunciation, clear English"). Ürün sahibi birini seçer → `creative_save_designed_voice` → ses kimliği `GIULIA_VOICE_ID` olarak sırlara girer. Hem `narrate` hem `giulia` ajanı bu sesi kullanır.
- [ ] **Step 6: 🛑 ONAY (kredi): seslendirme.** `narrate` 7 gün için çalışır; ürün sahibi dinleyip onaylar.
- [ ] **Step 7: 🛑 ONAY (kredi): görseller.** Task 3'te seçilen araçla Roma afişi + 7 kapak + kelime kartı illüstrasyonları (~40). Önce 2 örnek, onay, sonra toplu üretim. Tablo görselleri Wikimedia Commons'tan kamu malı sürümler; lisans bilgisi `cms` belgesine yazılır.
- [ ] **Step 8:** Uygulamada 7 günü uçtan uca oyna; her gün ≤15 dk mı ölç. **Commit** `content: Rome A0 seven-day plan`

## Aşama 5 · TestFlight

### Task 18: İlk TestFlight sürümü

- [ ] **Step 1:** Uygulama simgesi, açılış ekranı, `Info.plist` izin metinleri (mikrofon: "Giulia listens so you can practise speaking Italian.").
- [ ] **Step 2: 🛑 ONAY: App Store Connect MCP.** Topluluk sunucularından biri seçilip incelenir ya da Xcode/fastlane ile elle devam edilir.
- [ ] **Step 3:** `flutter build ipa --release` → App Store Connect'e yükle → TestFlight iç test grubu.
- [ ] **Step 4:** 1 hafta sonra `cost-report` + §7 ölçütleri ürün sahibine sunulur: ilk 3 günü bitirme oranı, akış süresi medyanı, kullanıcı başına günlük AI maliyeti. Bu veriyle §8'deki maliyet sınırı belirlenir.

## MVP sonrası (bu planın dışında, sıra için not)

Ödeme (RevenueCat + resmî MCP), Sign in with Apple, ileri bölgeden başlama, Toskana içeriği, Android.
