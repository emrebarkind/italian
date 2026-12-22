# Rakip Analizi: Learna AI, Unedo ve Langua (dil eğitimi yaklaşımı)

Yöntem: `/Applications` altındaki iOS paketlerinin statik, salt okunur incelemesi (Info.plist, Flutter asset'leri, dil JSON'ları, Dart AOT `App` binary'sindeki string'ler). Uygulamalar çalıştırılmadı ya da değiştirilmedi. Learna ve Unedo Flutter ile yazılmış; `App.framework` şifresiz (cryptid 0), yerel `Runner` FairPlay ile şifreli. Langua React Native/Expo ile yazılmış; mantığı şifresiz Hermes bytecode'u (`main.jsbundle`, v98) içinde.

Etiketler: **[G]** gözlem (dosyada doğrudan görülen), **[Ç]** çıkarım (gözlemlerden yorum).

## Özet

| | Learna AI (com.codeway.aitutor 4.4.1) | Unedo (com.unedo.app 2.5.3) | Langua (com.strukturedkaos.languatalkapp 3.0.0) |
|---|---|---|---|
| Hedef dil | Çok dilli, İtalyanca dahil [G] | Yalnızca İspanyolca [G] | Çok dilli, İtalyanca dahil; lehçe seçimi [G] |
| Seviye | Beginner'dan proficient'a 6 seviye [G] | Yalnızca orta ve üstü [G] | A1-C2 seviye seçimi [G] |
| Ana yöntem | AI eğitmenle sesli ders, yapılandırılmış [G] | Günlük kelime oyunları + kültür okuma/dinleme [G] | "Comprehensible input": serbest AI sohbet/arama + gerçek içerik (podcast, video, makale) [G] |
| Müfredat | Gramer odaklı, sıralı 380 ders (EN) [G] | Seviyesiz, editoryal günlük içerik [G] | Esnek: kullanıcı seçer; ayrıca "guided courses" [G] |
| İçerik kaynağı | LLM'in anlık ürettiği diyalog [G] | İnsan yazar ve seslendirmenler (Sanity CMS) [G] | LLM + kullanıcının içe aktardığı içerik + podcast'ler [G] |
| Ses | OpenAI realtime, ElevenLabs [G] | İnsan sesi [G] | Anadili konuşanlardan klonlanmış sesler, LiveKit [G] |
| Tekrar | "Booster": 7 alıştırma tipi [G] | Highlight'tan bağlamlı flashcard [G] | Aralıklı tekrar (SRS), sesli cevapla kaydırmalı flashcard, AI hikâye [G] |
| Oyunlaştırma | Streak, combo, avatarlar [G] | Streak + repair, günlük 2 bulmaca [G] | Streak + freeze, puan, ritim oyunu "Tempo" [G] |
| Para kazanma | Deneme, haftalık, yıllık, ömür boyu; günlük kotalar [G] | "Passport"; %75 okumada paywall [G] | Unlimited (aylık/yıllık) ve günde 75 mesaj sınırlı bir plan; web ödemesi [G] |

## 1. Learna AI: "cebindeki yapay zekâ eğitmen"

### Öğretim modeli
- **Konuşma öncelikli** [G]: Ana ekran bir "Call". OpenAI Realtime API (`gpt-4o-realtime-preview`, `api.openai.com/v1/realtime`) ve WebRTC ile gerçek zamanlı sesli ders. "Classic" ve "Native Language" olmak üzere iki arama modu var. Kamera izni "Facetime deneyimi" için isteniyor.
- Diğer modeller [G]: `gpt-4o`, `gpt-4o-mini`, `gemini-2.5-flash`; ses tarafında ElevenLabs, Deepgram, Whisper.
- **Ders yapısı** [G] (`assets/fallback/en_lessons.json`): 380 ders; seviyelere dağılım beginner 40, pre-int 66, int 69, upper-int 75, advanced 65, proficient 65. Her dersin bir adı (ör. "Ordering at a Restaurant"), **tek bir gramer hedefi** (ör. "Can I…? / I'd like…"), ortalama **6 kelimelik** listesi ve iki bölümlük LLM system prompt'u (`first_section_system_prompt`, `second_section_system_prompt`) var. Dersler `unlocks_lessons` ile doğrusal bir zincir oluşturuyor.
- Pakette yalnızca EN/ES/FR/DE/JA/KO için yedek ders dosyası var. **İtalyanca müfredat sunucudan geliyor** [G]. [Ç] İtalyanca muhtemelen aynı İngilizce iskeletin uyarlaması.
- **Geri bildirim** [G]: Her cümle için "Corrected Form / Grammar / Pronunciation / Better to Say" kartları ve bir "Feedback Center". Feedback ve telaffuz pratiğine **günlük kota** konmuş.
- **Telaffuz** [G]: "My Pronunciation Mistakes" (derste yanlış söylenen kelimeler) ve "Vocabulary Pronunciation" ekranları.
- **Booster tekrarı** [G]: Son derslerin kelime ve gramerinden oluşan bir review. Alıştırma tipleri: dinle-boşluk doldur, duyduğuna dokun, çoktan seçmeli, diyaloğu tamamla, hatalı kelimeyi bul, diyaloğu sırala, eşleştir. Ek olarak "RECENT MISTAKE" rozeti, combo sesleri ve doğruluk istatistikleri var.
- **Role-play / Scenarios** [G]: Hazır sahne koleksiyonları ve kullanıcının kendi senaryosunu yazabildiği alan (ortam, ton, konu, özel koşul).
- **Eğitmen karakterleri** [G]: Spine ile animasyonlu, ~18 karakter (Mateo, Hazel, Aiko…; Santa ve uzaylı Vox gibi sezonluk/eğlence karakterleri dahil). Her birinin milliyeti, uzmanlığı ve kişilik özellikleri (ör. patient, witty, hatta "flirty") tanımlı. Listede "Italian" milliyeti de var.

### Kişiselleştirme / onboarding [G]
Ad, ana dil, hedef dil, seviye, **açıklama dili** (ana dilde mi hedef dilde mi), amaç (iş/seyahat/taşınma/sınav… ve her biri için alt odak), 4'e kadar ilgi alanı, 3 gruptan oluşan bir **kelime tanıma testiyle seviye tahmini** ("≈ N kelime"), "bu cümle sana uyuyor mu" tipi ağrı noktası soruları, günlük süre hedefi (5-60 dk) ve "basılı tut, söz ver" commitment ekranı.

### [Ç] Değerlendirme
- Güçlü yanları: Konuşma pratiği, anında düzeltme ve kişiselleştirilmiş senaryolar. Gramer müfredatı klasik bir ders kitabı sırasını izliyor.
- Zayıf yanları: İçerik dile özgü değil (İngilizce şablon); kültür katmanı zayıf. Kotalar ve LLM maliyeti öğrenme deneyimini sınırlıyor. Pazarlama dili ağır ("#1", "80M+").

## 2. Unedo: "oyna, kilidi aç, keşfet, tekrar et"

### Öğretim modeli
- Kendi tanımı [G]: *"Play, unlock, discover, review. That's the Unedo loop."*
- **Hedef kitle** [G]: *"Unedo is built for learners with an intermediate foundation of Spanish (about 18 to 24 months of steady practice)."* Seviyelere ayrılmamış, *"full immersion"*. Daha kolay bir sürüm üzerinde çalıştıklarını yazıyorlar.
- **Günlük döngü** [G]: *"2 puzzles, 3 Sparks"*. Her bulmaca bir Spark'ın kilidini açıyor.
  - **Completo**: *"Guess the phrase, 1 letter at a time."* Harf harf ifade tahmini (Wheel of Fortune / Wordle benzeri); ünlü/ünsüz sesleri ayrı.
  - **Solito**: *"Create groups of 3 words… one of the words doesn't belong to any of the groups."* Connections benzeri bir gruplama oyunu, içinde bir çeldirici kelime var.
  - İpuçlarını maskot **Boca** veriyor. İpucu kullanmanın puan cezası var (`HINTS PENALTY`), hatasız bitirmek `X2` kazandırıyor.
- **Spark** [G]: Kısa kültürel hikâyeler; *"Our writers share what they love about their culture"*. Hem okunuyor hem dinleniyor (*"real speed, real accents"*), insan seslendirmenlerin adı içerikte geçiyor (`AudioContributor`). Spotify, Vimeo ve Instagram gömme desteği var. Oynatıcıda yavaşlatma (salyangoz) ve 10/15 sn geri sarma var.
- **Kelime öğrenimi** [G]: Bir kelimeye uzun basınca yardım/çeviri çıkıyor. Kelime "Highlight" yapılınca otomatik olarak **bağlamlı flashcard**'a dönüşüyor (*"Vocabulario en contexto"*, `FlashcardExample(spanish:…)`). Ardından swipe ile tekrar, "fuzzy flashcards" ve "Smart Review" geliyor.
- **Folio** [G]: Kullanıcıların Spark'lardan derlediği, paylaşılan ve takip edilen koleksiyonlar (sosyal katman).
- **Öğretmen kanalı** [G]: Öğretmen başvurusu, referans kodu ve çekiliş bileti. *"Spanish teachers… the word puzzles ignite conversations"*.
- Teknik [G]: Sanity CMS (editoryal içerik), RevenueCat, Mixpanel, Shorebird (store'a gitmeden kod güncellemesi). Binary'de LLM sağlayıcısı izi yok. [Ç] İçerik büyük olasılıkla insan eliyle yazılıyor ve seslendiriliyor.

### [Ç] Değerlendirme
- Güçlü yanları: Günde ~10 dakikalık, sınırlı ve tamamlanabilir bir ritim (Wordle/NYT Games mantığı). Kültür ve otantik dinleme öne çıkıyor; kelimeler bağlam içinde öğreniliyor.
- Zayıf yanları: Konuşma ve yazma pratiği yok; başlangıç seviyesi dışarıda kalıyor. İçerik insan eliyle üretildiği için ölçeklemesi pahalı.

## 3. Langua: "çocukken nasıl öğrendiysen öyle öğren"

### Öğretim modeli
- Kendi felsefesi [G]: *"As a child, you learnt your native language by exploring, primarily through listening, speaking, and reading… it still makes sense to learn your target language in the same fun & exploratory way."* Bu, comprehensible input / doğal edinim yaklaşımı. *"Flexibility is one of the key benefits"*: sabit bir müfredat dayatmıyor.
- **AI sohbet ve sesli arama** [G]: Yazılı chat ve LiveKit + WebRTC üzerinden gerçek zamanlı sesli arama; mikrofon gürültüsü Krisp ile temizleniyor. Ses ve model sağlayıcıları: ElevenLabs, Cartesia, Deepgram, OpenAI realtime (`gpt-realtime-mini`), Gemini, Anthropic.
  - *"Human-like AI voices cloned from native speakers (multiple dialects)"*. Lehçe seçenekleri: Arjantin, Kolombiya, Meksika ve Kastilya İspanyolcası, Brezilya ve Avrupa Portekizcesi, Kanada Fransızcası, Avusturya Almancası vb. Konuşma hızı da ayarlanabiliyor.
  - Sohbet türleri [G]: "Free chat", role-play senaryoları, "Debate a topic", "Custom – choose a topic", kelime ve gramer pratiği, "Chatta usando il tuo vocabolario" (kayıtlı kelimelerinle sohbet). İlgi alanına göre öneriler de var.
- **Düzeltme ayarları** [G]: Yazılı düzeltme, sözlü düzeltme (tekrar ettirerek) ve *"Subtler corrections help the chat flow"* seçeneği. Konuşma sonunda ayrıntılı bir feedback raporu ve "Explain this feedback" butonu var.
- **Memories** [G]: *"Conversations are analysed periodically to identify facts that may help conversations feel more natural."* Yapay zekâ kullanıcı hakkındaki bilgileri hatırlıyor ve sonraki sohbetlerde kullanıyor.
- **Gerçek içerik (input)** [G]: Podcast, video ve makaleler için interaktif transkript ve anında çeviri. Kullanıcı kendi içeriğini (metin, Word, ses) içe aktarıp "Discuss in chat" diyebiliyor; yapay zekâ o içeriği okuyup üzerine sohbet ediyor. Okuma yardımları (sözlük, Çince ve Japonca için romanizasyon) var.
- **Kelime** [G]: Kelimeler sohbetten ya da transkriptten kaydediliyor. *"Spaced repetition algorithm shows vocab at increasing intervals & adjusts based on your responses."* Flashcard'lar kaydırmayla yanıtlanıyor ("Knew it? Swipe right. Correct but guessed? Swipe down."), cevap sesli de verilebiliyor ve yapay zekâ kontrol ediyor. Kayıtlı kelimelerden kısa AI hikâyeleri ve AI ile kelime listeleri üretiliyor.
- **Gramer** [G]: Gramer açıklaması, *"Answer quick multiple-choice questions to test this grammar point"*, *"Complete sentences by filling in the missing grammar"*. "Guided courses" ve sohbet içinde guided-lesson ifade paneli bulunuyor.
- **Oyunlar** [G]: "Tempo and lots of quick games". Tempo, ritim eşliğinde fiil çekimlerini sıralatan bir oyun (*"Ordena formas verbales al ritmo"*); marimba, conga ve güira gibi Latin perküsyon örnekleri kullanıyor.
- **Motivasyon** [G]: Streak ve streak freeze, puan sistemi (*"Earn points by replying (2 pts) and reviewing flashcards (1 pt)"*), pratik zamanına göre akıllı hatırlatmalar.
- **B2B** [G]: Kurum anahtarı ve yöneticisi olan bir "organization" modu (okullar/şirketler).
- **Para kazanma** [G]: "Unlimited conversation practice" planı ve konuşmanın günde 75 mesajla sınırlandığı daha ucuz bir plan (*"takes 45 mins on average"*). Ücretsiz plan podcast, video ve makaleler için transkript üretmeye izin veriyor. Web ödemesi Paddle ve Stripe ile.

### [Ç] Değerlendirme
- Güçlü yanları: En kapsamlı ve esnek araç seti. Lehçe ve ses kalitesi, sohbet hafızası, kendi içeriğini getirme ve SRS üst seviyede. İleri ve kendi kendine çalışan öğrenciler için çok güçlü.
- Zayıf yanları: Yön göstermiyor; ne yapacağını seçmek kullanıcıya kalıyor, bu da yeni başlayanlar için bunaltıcı. Oyunlaştırma ikincil. Arayüz "araç kutusu" gibi.

## 4. İtalyanca uygulamamız için çıkarımlar [Ç]

Üç rakip üç farklı uçta duruyor: **Learna = yapılandırılmış AI ders**, **Unedo = günlük oyun + kültür ritüeli**, **Langua = esnek AI sohbet + gerçek içerik araç kutusu**.

1. **Konumlanma boşluğu**: Hiçbiri İtalyancaya özel değil. Learna ve Langua çok dilli şablon kullanıyor, Unedo yalnızca İspanyolca. **İtalyancaya özgü, kültür ağırlıklı ve A1'den başlayan, yönlendirmeli** bir ürün boşta.
2. **Önerilen döngü**: Unedo'nun günlük ritmi (kısa oyun → İtalyan kültür hikâyesi), Langua'nın sohbeti (hikâyedeki kelimelerle kısa sesli konuşma, hafızalı) ve Langua'nın SRS'i (kaydedilen kelime → aralıklı tekrar) birleştirilebilir. Learna'nın gramer sırası A1-A2 için iskelet olabilir.
3. **Seviye ve yönlendirme**: Langua'nın serbestliği yeni başlayanı yorar, Unedo ise başlangıç seviyesini almıyor. Günlük tek bir "bugünün planı" sunup ileri kullanıcıya serbest modu açmak iki sorunu da çözer.
4. **İtalyan sesi ve kültürü**: Langua'nın lehçe seçimi güçlü bir farklılaştırıcı. Bizde bunun karşılığı bölgesel aksanlar (Roma, Milano, Napoli, Sicilya) ve İtalyan kültür içeriği olabilir. Tempo benzeri bir oyun için İtalyan müziğiyle fiil çekimi oyunu da iyi bir fikir.
5. **Hafıza (memories)**: Langua'nın kullanıcıyı hatırlayan sohbeti, AI eğitmeni "gerçek bir öğretmen" gibi hissettiriyor. Uygulaması ucuz, etkisi yüksek.
6. **Tekrar**: Bağlamlı flashcard (Unedo), hata temelli tekrar (Learna) ve sesli cevaplı SRS (Langua) birlikte kullanılmalı.
7. **Monetizasyon**: Learna günlük kota koyuyor, Unedo değer anında paywall gösteriyor, Langua mesaj sınırlı bir ara plan sunuyor. AI maliyetini kontrol etmek için Langua'nın "günde X mesaj" katmanı ile Unedo'nun değer anı paywall'ı birlikte kullanılabilir.
8. **B2B kanalı**: Unedo (öğretmen referansı) ve Langua (organization modu) okullara yöneliyor. İtalyanca kursları ve dil okulları için bir kanal düşünülebilir.

## Kapsam ve sınırlar
- Ekranlar canlı kullanılmadı; akış sıraları string ve asset adlarından çıkarıldı.
- Learna'nın İtalyanca müfredatı, Unedo'nun Spark içerikleri ve Langua'nın podcast/kurs içerikleri sunucuda duruyor; bunlar incelenmedi.
- Langua'nın Hermes string tablosunda metinler birbirine yapışık; alıntılar okunabilir parçalardan seçildi. İtalyanca lehçe seçenekleri bundle'da görülmedi (sunucudan geliyor olabilir).
- REA CLI çalıştırılamadı: REA Node.js 24.22.1+ (.nvmrc: 24.24.0) istiyor, sistemde 24.18.0 kurulu.
