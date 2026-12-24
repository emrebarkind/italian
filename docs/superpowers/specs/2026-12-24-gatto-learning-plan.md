# Gatto · Eğitim odaklı öğrenme planı

Tarih: 2026-12-24 · Durum: ürün sahibinin yönlendirmesiyle yazıldı (yön kesin); uygulama planı `docs/superpowers/plans/2026-12-24-gatto-learning-plan.md`, onay bekliyor
İlgili: `docs/superpowers/specs/2026-12-22-viaggio-design.md` (yerini alıyor: §4.1 omurga, §4.2 onboarding, §4.4 günlük akış, §4.12 para kazanma; ayrıca §1, §2, §4.9, §4.10 ve §7'deki seyahat ve yolculuk ifadeleri), `docs/research/rakip-analizi.md`

## 0. Değişmez kural *(ürün sahibi kararı, 2026-12-24)*

Gatto **yalnızca eğitim** uygulamasıdır. Kullanıcıyı İtalya'ya seyahat ettirmek bir amaç değildir.
- Kullanıcıya **asla** seyahat, seyahat tarihi ya da gideceği şehir sorulmaz.
- Seyahat hazırlığı, geri sayım, "Trip Pass", "In Italy Now" ve turist görevleri (bilet almak, yol sormak, pazarlık) yoktur.
- Bölgeler gidilecek yerler değil, **ders üniteleri ve kültür içeriği**dir. İlerleme "seyahate hazırlık" ile değil, **seviye ve beceri** ile ölçülür.

## 1. Amaç

İngilizce konuşan yetişkinlere İtalyancayı A0'dan başlayarak, **İtalya'nın kültürü, sanatı, tarihi ve toplumsal hayatı içinden**, ölçülebilir bir ilerlemeyle öğretmek.

Rakiplerin boşluğu (bkz. rakip analizi):
- **Unedo** kültürü veriyor ama yapılandırılmış bir ilerleme sunmuyor ve A0'ı almıyor.
- **Learna** yapılandırılmış ilerleme sunuyor ama kültür yok; müfredat her dil için aynı şablon.
- **Langua** güçlü bir araç kutusu ama yön göstermiyor.

Gatto üçünün boşluğunu dolduruyor: **yapılandırılmış ve ölçülebilir ilerleme + İtalyancaya özgü müfredat + kültür**.

## 2. Müfredat: CEFR'e bağlı seviyeler, bölge = ünite

- **Seviyeler:** A0 → A1 → A2 → B1 (B2 sonraya).
- Her seviyenin **can-do hedefleri** açıkça yazılır ve kullanıcıya gösterilir. Örnek A1: "Kendini ve aileni tanıtabilirsin; günlük alışkanlıklarını anlatabilirsin; basit sorular sorup cevaplayabilirsin."
- İleride CILS/CELI sınav hazırlık modülü eklenebilir (hedef dışı).
- **Bölge = ünite.** Harita, müfredatın görsel hâlidir. Her ünitenin dört bileşeni var:
  1. **Dil hedefi:** bir gramer konusu + bir iletişim becerisi.
  2. **Kelime ve kalıplar:** temaya bağlı 30-40 öğe. Kelimeden çok kalıp öğretilir.
  3. **Kültür:** sanat, tarih, toplumsal alışkanlıklar, yemek, festivaller; bölgesel lehçeden bir not.
  4. **Ünite sonu sınavı** (bkz. §4).
- **Gramer sırası İtalyancaya özgüdür** (örnek iskelet, içerik ekibi kesinleştirir):
  - A0: artikeller ve cinsiyet, essere / avere, sayılar, temel sorular.
  - A1: düzenli -are / -ere / -ire fiilleri, düzensiz sık fiiller, iyelik, edatlar.
  - A2: passato prossimo (essere/avere seçimi), dönüşlü fiiller, imperfetto, nesne zamirleri.
  - B1: futuro, condizionale, congiuntivo presente, bağlaçlar.
- **Sarmal ilerleme:** Aynı iletişim becerileri (kendini anlatmak, fikir belirtmek, anlatı kurmak) sonraki ünitelerde daha zor biçimleriyle geri gelir.
- **Bağlam örnekleri** (turist görevi değil, gündelik ve kültürel hayat): bir arkadaşla tanışmak, aileyi anlatmak, bir tabloyu betimlemek, bir yemeğin hikâyesini anlatmak, bir festivali anlatmak, bir gün nasıl geçti.

## 3. Günlük ders: duy → fark et → söyle → sakla (10-15 dk). Kullan adımı Speak'te

1. **Duy / oku:** Dergi tarzı kültür hikâyesi, Gatto seslendirir.
   - Seviyeye göre katmanlı dil: A0'da İngilizce metin + serpiştirilmiş İtalyanca; A1-A2'de basit İtalyanca + tek dokunuşla İngilizce çeviri; B1'de tamamen İtalyanca.
   - Hız ayarlanabilir.
2. **Fark et:** Günün gramer konusu hikâyedeki örneklerden gösterilir ("Bu fiiller nasıl değişiyor?"). Kısa bir keşif sorusundan sonra kural 2-3 cümleyle verilir.
3. **Söyle:** Kalıp çalışması.
   - Dinle → tekrar et → kendin kur.
   - Telaffuz kontrolü.
   - Oyunlar yalnızca tanıma (eşleştirme) değil, üretim de içerir: boşluk doldurma, cümle kurma, sesli cevap.
4. **Sakla:**
   - Aralıklı tekrar kartları kalıp düzeyindedir ve sesli cevaplanabilir.
   - Sohbette ve yazmada yapılan hatalar otomatik karta dönüşür.

**Kullan** adımı dersin içinde değil, **Speak** sekmesinde yapılır (bkz. `docs/superpowers/specs/2026-12-24-course-speak-keep-design.md`):
- Ders bitince o günün sahnesi açılır: Gatto ile günün gramerini ve kalıplarını kullandıran bir sohbet.
- **Talk with Gatto** ders şartı olmadan her zaman açıktır.
- Haftada bir **kısa yazma görevi** (3-5 cümle) ve AI geri bildirimi, zamanı gelince Course'ta görünür.

## 4. Ölçme

- **Seviye belirleme testi** (onboarding'de): kelime tanıma + birkaç dinleme ve gramer sorusu. Kullanıcıyı uygun üniteye yerleştirir.
- **Ünite sonu sınavı:** Yeni konu yok. Ünitedeki her şeyi karıştıran bir görev seti: dinleme, okuma, Gatto ile konuşma ve kısa bir yazma. Geçince bölge damgası; geçemeyene zayıf kalan konular için kısa bir tekrar paketi.
- **Dört beceri paneli:** Dinleme, okuma, konuşma ve yazma ayrı ayrı izlenir; kullanıcı zayıf yanını görür.
- **Uyarlanabilir tekrar:** Zayıf beceri ve sık hatalar sonraki günlere daha çok yerleştirilir.
- **Seviye sonu sınavı** ve paylaşılabilir bir "A1 tamamlandı" belgesi.

## 5. Gatto: öğretmen ve arkadaş

- Kullanıcının adını, öğrenme amacını (seyahat dışı; bkz. §6), ilgi alanlarını, zorlandığı konuları ve sık hatalarını hatırlar.
- Günü bunlarla açar: "Dün essere/avere'yi karıştırdın, bugün bir kez daha bakalım mı?"
- İlgi alanları ek hikâyeleri ve sohbet konularını belirler; ana müfredat herkese aynıdır.

## 6. Onboarding

- **Sorulanlar:**
  - Ad.
  - Öğrenme amacı: kültür ve sanat, aile ve kökler, partner ya da arkadaşlar, okul ve sınav, iş, kişisel gelişim. **Seyahat seçeneği yok.**
  - İlgi alanları.
  - Seviye belirleme testi.
  - Günlük süre.
  - Hatırlatma saati.
- Sonuçta "Senin planın" ekranı: başlangıç seviyesi, ilk ünite ve o seviyenin can-do hedefleri.

## 7. Etkiyi ölçme

- İlk gün ilk sesli İtalyanca cümle.
- Ünite sınavı geçme oranı ve seviye atlama süresi.
- Kalıpların 7 ve 30 gün sonra hatırlanma oranı.
- Günlük konuşma ve yazma süresi.
- Dört becerinin dengeli gelişimi.
- 7 ve 30 günlük kullanıcı tutma.

## 8. Kaldırılacak ya da dönüştürülecek seyahat parçaları

2026-12-24'te kodun tamamı tarandı (`trip`, `travel`, `fear`, `countdown`, `ticket`, `metro`, `journey`, `stamp`, `Italy Now` vb.). Liste aşağıda; uygulama planındaki 1. bölüm bunları sırayla kaldırır.

### 8.1 Uygulama: veri ve iş mantığı
- `domain/user/user_profile.dart`: `LearningPath` (`trip` / `general`), `path`, `tripCities`, `tripDate`, `clearTripDate`, `biggestFear` → kaldırılır. `reason` (seyahat, taşınma dahil) → §6'daki öğrenme amacı (`goal`).
- `domain/user/trip_countdown.dart` (`tripCityNames`, `daysUntilTrip`, `tripCitiesLabel`, `planHeadline`) → kaldırılır.
- `domain/user/readiness_plan.dart` (`ReadinessPlan`, `_fearFocus`, `highlightedPlanFor` → `trip_pass`) → "Senin planın" (seviye + ilk ünite + can-do hedefleri).
- `domain/billing/trip_pass_window.dart` → kaldırılır.
- `domain/italy_now/phrasebook.dart`, `data/phrasebook_repository.dart`, `assets/italy_now/phrasebook.json`, `pubspec.yaml` asset satırı, `app/providers.dart` içindeki phrasebook sağlayıcısı → kaldırılır.
- `app/providers.dart`: `tripDatePickerProvider` ("When does your trip start?") → kaldırılır.
- `data/user_repository.dart`: `path`, `tripCities`, `tripDate`, `biggestFear` yazma ve okuma → kaldırılır; eski kayıtlarda bu alanlar yok sayılır.
- `data/purchases.dart`, `data/revenuecat_purchases.dart`: `Entitlement.tripPass`, `setTripDate`, `trip_pass` hakkı, `gatto_trip_pass` ürünü, `trip_date` özniteliği → kaldırılır.
- `app/bootstrap.dart`: `tripPassUntil` okuması → kaldırılır (yalnız `premiumUntil`).
- `features/paywall/paywall_attributes.dart`: `learning_path`, `trip_cities`, `days_until_trip`, `biggest_fear`, `primary_fear`, `trip_city_primary` → kaldırılır; `highlighted_plan` hep `annual`. `superwall_paywall_service.dart`: `trip_pass` ürün kimliği → kaldırılır.
- Analitik: onboarding olaylarındaki `path` parametresi ve `learning_path`, `primary_fear`, `trip_city_primary` kullanıcı özellikleri → kaldırılır; yerine `goal` ve `level`.

### 8.2 Uygulama: ekranlar ve metinler
- `features/onboarding/onboarding_screen.dart`: `path`, `cities`, `tripDate`, `fear`, `plan` adımları, tarih seçici, `_formatDate` → kaldırılır; akış §6'ya göre tek yol.
- `features/onboarding/onboarding_script.dart`: `greeting` ("starting with your trip"), `askPath`, `pathChoices` ("I'm going to Italy"), `askCities`, `cityChoices`, `askTripDate`, `askFear`, `fearChoices`, `reasonChoices` içindeki `Travel` ve `Moving to Italy`, `askInterests` ("build your trip around them"), `micPriming` ve `cafeIntro` ("order at a bar in Rome"), `winLine` ("You just ordered") → yeniden yazılır.
- `features/onboarding/cafe_roleplay.dart`, `instant_win.dart`: barda sipariş sahnesi (turist görevi) → "Gatto ile tanış" sahnesi (Mi chiamo…, Piacere, Come stai?). İlk gün ilk sesli cümle (§7) korunur.
- `features/onboarding/readiness_plan_card.dart` → "Senin planın" ekranı.
- `features/italy_now/` (ekran + "show to a local" kartı) ve `/italy-now` yolu → kaldırılır.
- `features/today/today_screen.dart`: `_ItalyNowEntry` ("Your trip is close: survival phrases, offline") → kaldırılır.
- `features/me/region_stamp.dart` ("travel-journal stamp") ve `features/cards/review_session.dart` ("Rome's stamp is in your travel journal!") → ünite damgası dili.
- Yolculuk dili: alt sekme "Journey", "Your journey", "Words you learn on your journey" (`cards_screen.dart`) → "Course" / "Your course" (harita = müfredat).
- `pubspec.yaml` açıklaması ("starting with your trip") → eğitim cümlesi.
- `integration_test/day1_walkthrough_test.dart`: "Travel" seçeneğine dokunuyor → yeni onboarding'e göre güncellenir.
- Testler: `trip_countdown_test`, `trip_pass_window_test`, `readiness_plan_test`, `phrasebook_test`, `phrasebook_asset_test`, `italy_now_screen_test`, `italy_now_fakes`, onboarding / today / paywall / analytics / user repository testlerindeki seyahat senaryoları → kaldırılır ya da yeni davranışa göre yazılır.

### 8.3 Sunucu (`functions/`)
- `billing/revenuecatWebhook.ts`: `gatto_trip_pass`, `passExpiry` (seyahat tarihi + 30 gün), `trip_date` özniteliği, `tripPassUntil` / `tripPassEventMs` → kaldırılır; yalnız abonelik (`gatto_annual`).
- `billing/entitlement.ts`: `tripPassUntil` → kaldırılır.
- `chat/prompt.ts`: "on a journey across Italy" → İtalyan dili ve kültürü üzerinden öğretme; `PROMPT_VERSION` artırılır, snapshot güncellenir.

### 8.4 İçerik (`tools/content`, CMS)
- Şehir planları (`tools/content/plans/*.yaml`), turist görevleri:
  - Roma: 3. gün pazarda alışveriş, 4. gün Kolezyum'a yol sorma ve bilet alma.
  - Floransa: 3. gün pazarda alışveriş, 4. gün Uffizi/Duomo girişi, 5. gün deri pazarında pazarlık, 7. gün Pisa'ya tren bileti.
  - Milano: 3. gün Duomo çatısı bileti, 5. gün mağazada deneme, 6. gün metro aktarması.
  - Napoli: 5. gün Circumvesuviana treni, 6. gün pazarda meyve alma.
  - `category: Travel`, `category: Sightseeing` etiketleri.
  - Dört şehir de A0 olarak yazılmış ("şehir paketi"); müfredatta her ünite farklı seviyeye yerleşir (§2).
- `prompts/draft-day.md`: "region-by-region journey across Italy", "where a visitor would naturally hear", "from the point of view of a traveller" → kültür dergisi bakışı.
- Sanity'de yayında olan Roma içeriğindeki sohbet rolleri ve görevler (barista, bilet görevlisi, "Ask the way to the Colosseum and buy one ticket") → editör düzeltir. Yeniden üretim kredi harcar; önce ürün sahibine sorulur.

### 8.5 Kod dışı (ürün sahibi panellerde yapar)
- App Store Connect ve RevenueCat'te `gatto_trip_pass` ürünü ve `trip_pass` hakkı.
- Superwall'daki `onboarding_win` ödeme ekranı tasarımı (Trip Pass seçeneği) ve seyahat öznitelikleri.
- App Store sayfa metinleri (henüz repoda yok): "trip", "travel", "before you go" kullanılmaz.

## 9. Uygulayıcıya bırakılanlar

Gramer sırasının kesin listesi (içerik ekibiyle); seviye belirleme testinin soru sayısı ve puanlama; sınav geçme eşiği; beceri panelinin görsel tasarımı; yazma geri bildiriminin rubriği.
