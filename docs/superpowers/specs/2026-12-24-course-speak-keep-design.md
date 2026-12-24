# Course · Speak · Keep: patika, Gatto ile konuşma ve mahalle sahneleri

Tarih: 2026-12-24 · Durum: ürün sahibi onayladı (2026-12-24). Kredi harcayan işler ve içerik yayını ayrıca onay ister.
İlgili: `2026-12-24-gatto-learning-plan.md` (§3'ü değiştirir), `docs/design.md` (§2 ve §6'yı değiştirir), `docs/architecture/gatto-ai-tutor.md`

"Önerim" işaretli kararlar belgeyle birlikte onaylandı. Gerisi onun isteği, mevcut kural ya da kodun bugünkü hâlidir.

## 1. Neden

Ürün sahibi uygulamayı telefonda denedi:
- Birebir konuşma pratiği yapacak bir yer yok; rol yapma eksik.
- Uygulama bir plana göre tasarlanmalı. Course, ne öğrenileceğini ve o günü gösteren bir patika olmalı.
- Rol yapma sahneleri yerel hayatın içinden gelmeli.

Bugün günün sahnesi dördüncü adımda kilitli. Serbest sohbet Me ekranında ve kelime kartında saklı kalıyor. Konuşmayı hep Gatto aynı cümleyle açıyor. Course numaralı dairelerden oluşuyor ve hiçbir durak ne öğreteceğini söylemiyor.

## 2. Amaç ve sınırlar

**Amaçlar**
1. Öğrenci uygulamayı açınca patikada nerede olduğunu, bugün ne öğreneceğini görür.
2. İlk günden itibaren, hiçbir dersi bitirmeden Gatto ile sesli konuşabilir.
3. Derste öğrendiği kalıbı aynı gün mahalleden biriyle konuşurken kullanır.

**Bu sürümde yok:** öğrencinin kendi sahnesini yazması, Roma dışındaki ünitelerin sahneleri, telaffuz puanı göstermek.

**Olmaması gerekenler**
- Turist görevi: bilet, yol sorma, pazarlık, otel.
- Karakterin rolden çıkıp ders anlatması ya da Gatto gibi konuşması.
- Onaysız içeriğin öğrenciye görünmesi.
- Konuşmadaki teknik bir sorunun derste ilerlemeyi durdurması.

## 3. Ürün sahibinin kararları (2026-12-24)

- **Ders sahneyi açar.** Durağın dersi bitince o kalıpları kullandıran sahne açılır. Diğer seçenek bütün sahnelerin baştan açık olmasıydı; A0 öğrencisi bilmediği kalıplarla karşılaşacağı için seçilmedi.
- **Üç ana sekme:** Course (açılış sekmesi), Speak, Keep. "Today" adı kullanılmaz.
- **Speak'in en üstünde** her zaman açık "Talk with Gatto" durur. Altında, duraklar bittikçe açılan mahalle sahneleri vardır.
- **Karakterler:** Signor Paolo, Giulia, Enzo ve Matteo; her biri kendi kişiliği ve sesiyle. Sahneyi Gatto açmaz.
- Metin ve seslerde kaliteden kısılmaz.

## 4. Sekmeler

| Sekme | Tek işi | İçinde |
|---|---|---|
| **Course** | Bugünkü dersi başlatmak | Patika, dersin adımları, sınavlar, haftalık yazma |
| **Speak** | Konuşmaya başlamak | Talk with Gatto, mahalle sahneleri |
| **Keep** | Zamanı gelen tekrarları yapmak | FSRS-5 kartları, bugünkü Cards ekranındaki kelime listesi |

- Bugünkü **Me** ekranı sekme olmaktan çıkar; Course'un sağ üstündeki profil düğmesinden açılır *(önerim)*. Beceriler, damgalar, hafıza ve ayarlar orada kalır. Me'deki "Chat with Gatto" düğmesi kalkar.
- Seri (streak) Course'un üstünde görünür.
- Bugün `/today`'e giden her yol ilgili sekmeye gider: ders ve onboarding sonu Course'a, konuşma ve özet sonu Speak'e.

## 5. Course: patika

```
  Rome · A0        2 / 7      🔥 4  (◯)
  ✓  1  Ciao, Roma!
  │     Say hello and give your name
 (🐱) 2  Al bar                      TODAY
  │     Ask for something politely
  │     You'll say: "Vorrei un caffè, per favore."
  │     ● Listen ─ ○ Notice ─ ○ Say ─ ○ Keep
  │     [ Start lesson → ]
  ○  3  Al mercato con un'amica
  │     Say what you bought and what it cost
  ⋮
  ◆  Rome exam            After all seven lessons
  Next: Tuscany           Coming soon
```

- Her durakta numara, tema ve tek satırlık **öğrenme hedefi** vardır. Kilitli duraklar da hedefini gösterir.
- Bugünkü durak açık gelir: örnek kalıp, ders adımları ve tek Cobalt düğme. Ekran bu durağa kaydırılmış açılır.
- **Ders** Dinle, Fark et, Söyle ve Sakla'dır (Fark et içeriği olmayan günde üç adım). **Kullan** dersten ayrılır; Speak'teki sahne olur. Ders bugünkü gibi Sakla'nın sonunda biter.
- Dersin sonunda "Paolo is waiting for you" ekranı sahneye götürür; öğrenci sonraya da bırakabilir.
- Bugünün dersi bittiyse düğme "Go to Speak" olur ve sıradaki durak "Tomorrow" yazar. Günde bir yeni durak kuralı değişmez.
- Biten durağa dokununca açılır; adımları tekrar edilebilir, yeni tamamlama sayılmaz. Kilitli durağa dokununca Gatto ne zaman açılacağını söyler.
- Haftalık yazma girişi bugünkü durağın altına gelir *(önerim)*. Seviye sınavı Roma sınavının altında kalır.
- Diğer yedi bölge kartı yerine tek "Next" satırı olur *(önerim)*.

**Kilitler** *(önerim)*
- Oynanmamış sahne sonraki durağı ve Roma sınavını kilitlemez. Mikrofonu ya da bağlantısı olmayan öğrenci takılmaz.
- Seri dersle ilerler. Yapılacak yeni ders olmayan günde, en az üç öğrenci sözü olan bir konuşma da seriyi korur.

## 6. Speak

```
 ┌────────────────────────────────┐
 │ Speak                          │
 │            (Gatto)             │
 │  "Ciao Sam! Shall we talk?"    │
 └────────────────────────────────┘
  [ 🎙 Talk with Gatto ]
  About things you already know

  In the neighbourhood
  Paolo    At the bar             ● New
  Matteo   On the stairs          Play again
  Enzo     The market bag         After lesson 3
```

- Ekranın Cobalt düğmesi hep "Talk with Gatto"dur. Sahneler satır olarak durur; yeni açılan en üsttedir ve Giallo "New" işareti taşır.
- Kilitli sahne kim, nerede ve hangi dersten sonra olduğunu gösterir. Dokununca Gatto o dersi önerir.
- Açık sahneye dokununca **sahne kartı** açılır: karakter, durum, iki ya da üç hedef ve "Start talking" düğmesi.

### 6.1 Talk with Gatto

- **Hiçbir ders şartı yoktur.** Yeni öğrencide Gatto selamlaşma ve isimle başlar.
- **Seviyeye uyar:** İtalyanca oranı ölçülen seviyeyi izler (bugünkü kural). Seviye bugün yalnızca onboarding'de belirleniyor. Bundan sonra seviye sınavını geçmek de seviyeyi yükseltir: A0 sınavını geçen A1 olur *(önerim)*. Seviye kendiliğinden düşmez.
- **Bildiği kelimelere uyar:** Sunucu, öğrencinin en az bir kez çalıştığı kartları ve bitirdiği duraklardaki kalıpları okur. Gatto'nun İtalyancası öncelikle bunlardan kurulur.
  - İsteme en fazla 40 bilinen öğe ve tekrar zamanı gelmiş en fazla 5 öğe girer *(önerim)*. Gatto bu 5 öğeyi kullandıracak sorular sorar.
  - Bir sözde en fazla bir yeni kelime olur ve İngilizcesiyle birlikte gelir *(önerim)*.
  - Bu konuşma kartların tekrar tarihini değiştirmez; hatalar bugünkü gibi karta dönüşür.
- **Konu:** Gatto son dersten ya da ilgi alanlarından tek soruyla başlar. Açılış, sunucudaki onaylı kalıp cümlelerden seçilir; model üretmez, bu yüzden bekletmez *(önerim)*. Speak ekranındaki balon ise sabit bir selamdır. Bugünkü genel "Ciao! Sono Gatto. Allora, cominciamo?" açılışı kalkar.
- **Düzeltme:** Bitirilen duraklardaki konular değerlendiriciye verilir. Director bugünkü kurallarıyla karar verir.
- **Bitiş:** Tamamlanacak görev yoktur. Konuşmayı öğrenci, süre ya da tur sınırı bitirir.
- **Süre:** Bugünkü sınırlar kalır: ücretsiz günde 5 dakika ve konuşma başına 3 dakika; abonede 30 ve 10. "Her zaman açık", ders kilidi olmaması demektir. Konuşma, günün kalan dakikasını aşamaz; bugün aşabiliyor. Gün dolunca Gatto bunu söyler ve açık sahneleri gösterir; bugünkü ödeme ekranı kuralı değişmez. Ücretsiz günlük süre Remote Config'ten değiştirilebilir, diğerleri kodda sabittir.

### 6.2 Mahalle sahneleri

1. **Açılış:** Karakter sahnededir ve onaylı ilk sözünü o söyler. Gatto konuşmaz.
2. **Konuşma:** Bugünkü bas-konuş ve eller serbest düzeni; yazmak da mümkündür. Hedefler tamamlandıkça Giallo olur.
3. **İpucu:** Gatto küçük portresiyle suflördür; yalnızca "Hint"e basılınca yardım eder.
4. **Özet:** Sahne bitince Gatto gelir: tamamlanan hedefler ve en fazla üç "You said… / Better…".

**Düzeltme** *(önerim)*: Karar Director'dadır, karakter rolde kalır. Sahnede yalnızca `recast` (doğrusunu kendi cümlesinde kullanır) ve `confirm` (anlamadıysa rolünün içinden sorar) olur. `elicit` ve `explain` kararları sahnede `recast`e döner; hata özete kalır.

**Yazıya dökme:** Öğrencinin sözü duyulduğu gibi görünür. Düzeltilmiş hâli onun sözüymüş gibi gösterilmez.

**Dil:** Açılış ve ana sorular İtalyancadır. Geri kalanı seviye oranını izler; A0'da İtalyan aksanlı İngilizce ağırlıklıdır.

**Bitiş:** Hedefler tamam ve en az üç öğrenci sözü varsa, ya da süre veya tur sınırı dolduysa Director bitirir. Süre 5 dakika, abonede 10 (bugünkü değerler).

**Oynandı sayılması** *(önerim)*: Director bitirdiyse ya da öğrenci en az üç kez konuştuktan sonra bitirdiyse. Yarıda kalan sahne "New" kalır.

**Sahne sınırları** *(önerim)*: Sahneler Talk with Gatto dakikalarından düşmez.
- Oynanmamış sahne, öğrencinin konuştuğu üç denemeye kadar aynı gün yeniden başlatılabilir.
- Tekrarlar ücretsiz hesapta bütün sahneler için toplam günde üç, abonede sahne başına üçtür. Bugünkü kural sahne başına üç; yedi sahne açılınca bu ücretsiz hesapta çok yüksek bir maliyet olurdu.

**Sorunlar (iki konuşma türünde de)**

| Ne olursa | Ne olur |
|---|---|
| Mikrofon izni yok | Yazarak konuşulur |
| Bağlantı yok ya da sunucu cevap vermiyor | Gatto söyler ve "Try again" sunar; ders etkilenmez |
| Ses üretilemedi | Söz yazı olarak kalır, konuşma sürer. Başka bir sese geçilmez |
| Sınır doldu | Gatto söyler ve diğer konuşma türünü önerir |

## 7. Karakterler ve yedi sahne

Dördü aynı Roma mahallesinde yaşar *(önerim)*. Memleketleri ve bugünkü tanımları korunur, hepsinin görseli hazırdır.

| Karakter | Mahallede | Kişiliği |
|---|---|---|
| Signor Paolo | Barın sahibi | Sıcak, meraklı; herkesin kahvesini hatırlar |
| Giulia | Floransalı; kitapçı ve küçük galeri sahibi | Dikkatli, esprili; resimlerden konuşmayı sever |
| Enzo | Napolili aşçı; köşedeki trattoria onun | Coşkulu, cömert; herkesi doyurmak ister |
| Matteo | Milanolu tasarımcı; üst kat komşusu | Rahat, modern, kısa konuşur |

Öğrenci yedi durakta mahallenin tanıdık yüzü olur. Sahneler yayındaki derslerin kalıplarına dayanır; sözler taslaktır.

| # | Ders kalıbı | Sahne | Açılış sözü |
|---|---|---|---|
| 1 | Mi chiamo… / Piacere! | Matteo ile merdivende tanışmak | "Buongiorno! Sono Matteo. E tu?" |
| 2 | Vorrei un… | Paolo'nun barında mahalledeki ilk sabah | "Buongiorno! Cosa prendi?" |
| 3 | Ho comprato due mele / sayılar | Enzo pazar torbanı görür: ne aldın, kaç tane, kaça? | "Ciao! Cosa hai comprato?" |
| 4 | C'è / ci sono | Paolo bardan çıkamıyor; meydandaki şenlikte ne var? | "Allora, cosa c'è in piazza?" |
| 5 | Guarda! / il, la, l' | Giulia dükkânına yeni bir tablo asmış, fikrini soruyor | "Ciao! Guarda il quadro!" |
| 6 | Vorrei la… / È buonissimo! | Dükkân kapalı; Enzo komşularını pazar sofrasına çağırmış | "Ciao, entra! Vuoi la carbonara?" |
| 7 | Andiamo…! / A domani! | Matteo ile akşam yürüyüşü | "Ciao! Dove andiamo?" |

- Hedefler yalnızca o durakta ya da öncekilerde öğretilenlerle tamamlanabilmelidir.
- Kültür dersleri (Kolezyum, Caravaggio) olduğu gibi kalır; yalnızca sahneleri mahalleye taşınır.

## 8. Kalite planı: metinler ve sesler

### 8.1 Sesler

Bugünkü model `microsoft/mai-voice-2.1-flash`. OpenRouter listesine göre (2026-12-24) dört İtalyan sesi var: Luca, Grant, Rosa ve Harper. Gatto Luca'yı kullanıyor. Paolo, Enzo ve Matteo için ayrı üç erkek ses gerekiyor; bu modelde bu kadar ses yok. Bu yüzden sesler kulakla seçilir:

1. **Adaylar:** ElevenLabs'te her karakter için tasarlanmış ya da kütüphaneden seçilmiş İtalyan sesi; MAI'nin kalan sesleri; yönergeyle oynanabilen Gemini TTS.
2. **Aynı deneme metni:** Her adaya bir İtalyanca, bir İtalyan aksanlı İngilizce ve bir karışık söz okutulur.
3. **Kör dinleme:** Ürün sahibi hangi model olduğunu bilmeden dinler. Bakılanlar: doğal mı, karaktere uyuyor mu, İtalyancası temiz mi, İngilizcede aksanı koruyor mu, diğerlerinden ayırt ediliyor mu.
4. **Hız ölçümü:** Sesin başlama süresi ölçülür. Bir turun 4 saniyenin altında kalması kuralı geçerlidir; en iyi ses yavaşsa onun hızlı sürümü ayrıca dinlenir.

Kazanan sesler farklı sağlayıcılardan gelebilir. Her karakterin sesi sabittir. **Önerim ElevenLabs'i ilk aday tutmak**, çünkü karaktere özel ses yapılabiliyor. Sunucuda bugün yalnızca OpenRouter sesi var; ElevenLabs'ten akan ses yeni iştir ve 3. aşamaya dahildir. Kesin karar dinlemeden sonra verilir. Gatto'nun sesi değişmez.

### 8.2 Metinler

1. **Karakter dosyası:** Her karakterin geçmişi, konuşma biçimi, sevdiği sözler ve asla yapmayacakları.
2. **Taslak:** Yedi sahne, ders kalıpları ve karakter dosyasıyla birlikte yazılır. Taslağı bu projede kullanılabilen en güçlü Claude modeli yazar.
3. **Otomatik kontrol:** Öğretilmemiş kalıp gerektiren hedef, turist görevi ve eksik alan yakalanır.
4. **Bağımsız inceleme:** Yazardan ayrı bir model İtalyancayı, seviyeyi ve karakteri denetler.
5. **Prova:** Her sahne dört sahte öğrenciyle oynanır: iyi giden, sık hata yapan, konudan sapan, çok az konuşan. Rolden çıkma, uydurma bilgi ve tamamlanamayan hedef aranır.
6. **Ana dili İtalyanca olan bir kişinin okuması** *(önerim)*. Kişiyi ürün sahibi belirler; yoksa bu adımın atlandığı açıkça söylenir.
7. **Onay:** Ürün sahibi okur ve onaylar. Onaysız sahne görünmez.

### 8.3 Tahmini maliyet

Tahmindir; her satır başlamadan önce ayrıca onay ister.

| İş | Hesap | Yaklaşık |
|---|---|---|
| Ses seçimi | 4 karakter × 4 aday × 300 karakter, en pahalı aday fiyatıyla | 0,40 $ (ses tasarımı ücreti hariç) |
| Sahne provaları | 7 sahne × 4 öğrenci × yaklaşık 0,15 $ | 4 $ |
| Telefonda pilot | 10 konuşma × yaklaşık 0,20 $ | 2 $ |

Kullanımda, 10 cevaplı bir sahnenin sesi (yaklaşık 1.200 karakter) bugünkü modelde 0,02 $, ElevenLabs'in hızlı modellerinde 0,05 $ tutar. ElevenLabs'te özel ses için ayrıca aylık plan gerekebilir; seçimden önce kontrol edilir.

## 9. Veri ve sunucu

**İçerik (Sanity)**
- `day.goalEn`: tek satırlık öğrenme hedefi.
- `chatScenario`'ya eklenenler: `titleEn`, `placeEn`, `situationEn`, `character`, `openingIt`, `openingEn`, `goals` (2-3 kısa İngilizce metin). `giuliaRole` adı değişmez; karakterin o sahnedeki rolüdür. `userTask` kalır.
- Yeni `character` türü: kimlik (`paolo`, `giulia`, `enzo`, `matteo`), ad ve karakter dosyası; onay kuralına tabidir. Görseller uygulamada, ses ayarı sunucu kodunda durur.
- Yeni alanlar şemada isteğe bağlıdır, onay kontrolünde zorunludur. Eksik alanı olan sahne açılmaz; ders yine çalışır. Bugün sahnesi onaysız günün tamamı kapanıyor; bu kural değişir.
- **Roma sınavı** konuşma görevini ve kalıplarını 2. sahneden alıyor. Bu yüzden 2. sahnenin `userTask` ve `targetPhrases` alanları korunur ve sahne düzenlenirken yayından kaldırılmaz.
- Course yedi durağın kısa bilgisini tek sorguyla alır ve bugünkü disk önbelleğini kullanır.

**İlerleme (Firestore)**
- `FlowStep.use` artık "sahne oynandı" demektir ve ders adımlarından çıkar.
- Eski kayıtlar taşınmaz: `use` ya da eski adıyla `chat` yazılı günün sahnesi oynanmış sayılır; bitmiş gün bitmiş kalır.

**Oturum**
- Sahne `daily` modunu ve `dayId`'yi, Talk with Gatto `free` modunu kullanmaya devam eder. Durak başına bir sahne vardır. İkisi de `push_to_talk` taşımasıyla çalışır.
- Sunucu sahneyi açmadan önce dersin bittiğini kontrol eder. Eski uygulama sürümleri desteklenmez; bugün yalnızca deneme kurulumları olduğu varsayılır. Dışarıdan deneyen biri varsa sunucu yayınlanmadan önce güncellenmesi gerekir.
- Sahnelerin istem şablonu ayrıdır: model Gatto değil, karakterdir. Güvenlik, kültür notu, hafıza ve Director bölümleri ortaktır. `PROMPT_VERSION` artar.
- Ses, oturumdaki karaktere göre sunucudaki tablodan seçilir. `speakTurn`, `chatTurn`, ses önbelleği ve maliyet kaydı sağlayıcıyı ve sesi tanır. Anahtarlar yalnızca sunucudadır.
- Tur değerlendiricisi tamamlanan hedeflerin sırasını da döndürür (`goalsDone`). Sunucu bunları biriktirir; geç gelen değerlendirme de sayılır. Bütün hedefler dolunca görev tamamdır.
- Öğrenci sesi bugünkü gibi saklanmaz.

**Bu işle düzelecek hata:** Sunucu tekrar sınırı için `doneSteps` içinde `chat` arıyor, uygulama ise `use` yazıyor. Günde üç tekrar sınırı bu yüzden bugün devreye girmiyor. Sunucu iki adı da tanımalı.

## 10. Değişecek kurallar

- `docs/design.md` §2: Mahalle sahnelerinde karakter sahnededir; Gatto suflör ve özetin sahibidir. Dört karakter Roma mahallesinde birlikte yaşar; ünite başına tek karakter kuralı kalkar.
- `docs/design.md` §2 ve §6: Today tanımları Course ve Speak'inkilerle değişir.
- Öğrenme planı §3: Kullan adımı Speak'te yapılır.
- `CLAUDE.md`: sekme adları güncellenir.

Yeni ekranlar `docs/design.md`'nin geri kalanına uyar: `GattoColors`, `CupertinoIcons`, ekran başına tek Cobalt düğme, 44 pt hedefler, Gatto'nun ev sahipliği yaptığı boş, yükleme ve hata hâlleri.

## 11. İş sırası

1. **Yapı:** üç sekme, patika, dört adımlı ders, Keep, tekrar sınırı hatası.
2. **Talk with Gatto:** bilinen kelimeler, yeni açılış, bitiş kuralı.
3. **Sahne motoru ve ses seçimi:** Paolo'nun 2. sahnesi §8.2'deki bütün adımlardan geçer, tek başına onaylanır ve telefonda pilot olarak denenir.
4. **Mahallenin tamamı:** kalan altı sahne aynı yoldan geçer ve yayınlanır.

Her aşama ayrı bir PR'dır. Öğrencilere hepsi birlikte çıkar; arada yarım sürüm yayınlanmaz. Kredi harcayan işler ve içerik yayını ayrıca onay ister.

## 12. Bilinen risk: ses tanıma

Uygulamanın yanlış cevabı doğru sayması düzeltildi (PR 36). Ses tanıma modelinin hataları kendiliğinden düzeltip düzeltmediği ölçülmedi. Bir sonraki telefon testinde bilerek hatalı cümleler söylenir ve "I heard: …" satırına bakılır.

Model hataları düzeltiyorsa ses tanıma ayrı bir iş olarak çözülür. Bu, 3. aşamadaki Paolo pilotundan önce bitmelidir; yoksa bilerek yapılan hata özette görünmez.

## 13. Nasıl anlarız

- **Telefonda:** Ürün sahibi hiç ders yapmadan Gatto ile konuşur. Sonra 2. durağı bitirir, Paolo'nun sahnesini oynar ve bilerek yaptığı hatayı özette görür.
- **Otomatik testler:** sekmeler ve eski yollar, ders şartı olmayan Talk with Gatto, sahnenin ders bitince açılması ve sonraki durağı kilitlememesi, eski ilerleme kayıtları, tekrar sınırı, geç gelen hedefler, konuşmanın kalan dakikayı aşmaması, seviye sınavının seviyeyi yükseltmesi, sahnede yalnızca `recast` ve `confirm`, her karakterin kendi sesiyle konuşması.
- **Provalar:** §8.2'deki dört öğrenci tipiyle karakter rolde kalır ve hedefler tamamlanabilir.
- **Kullanımda:** dersi bitirenlerin kaçı aynı gün sahneyi oynuyor, öğrenciler günde kaç dakika konuşuyor.

## 14. Uygulayıcıya bırakılanlar

Patika çizgisi ve düğümlerin ayrıntısı, hareketler, bileşen ve dosya bölünmesi, analitik olay adları, istem metninin sözleri, sağlayıcı kodunun yapısı. Hepsi bu belgenin ve `docs/design.md`'nin sınırları içinde kalır.
