> Owner's technical architecture document, received 2026-12-24 (pasted text; the original grok.bot page did not load). Kept as written. Decisions taken since are in `docs/superpowers/plans/2026-12-24-gatto-learning-plan.md`, section "Teknik mimari ile birleştirme".

# Gatto: Yapay Zekâ Dil Öğretmeni — Teknik Mimari ve Model Tasarım Belgesi
Gerçek bir öğretmenin yerini tutan, sözlü konuşmada gerektiğinde doğal biçimde “bunu mu demek istedin?” diye düzelten bir İtalyanca öğretmeni için hedef mimari, veri şemaları, model ve eval stratejisi; Gatto'nun mevcut altyapısıyla fark analizi ve geçiş yol haritası.
## İçindekiler
Mimari vizyon ve 5 değişmez ilke
Uçtan uca sistem mimarisi
Sözlü “bunu mu demek istedin?” ve gerçek zamanlı ses
Veri mimarisi ve somut şemalar
Model stratejisi, eğitim ve eval'ler
Mevcut Gatto vs hedef mimari: fark analizi
Aşamalı uygulama yol haritası
Kaynaklar ve sınırlar
Mimari vizyon ve 5 değişmez ilke
Hedef, öğrencinin ne söylediğini gerçekten duyan, hatasını dürüstçe ama konuşmayı boğmadan düzelten ve neyi ne zaman tekrar edeceğini hatırlayan bir öğretmen. Bunun için konuşmanın akıcılığı ile öğretimin doğruluğu ayrı katmanlara bölünür ve öğretim kararları olasılıksal bir dil modelinin keyfine bırakılmaz.
1
Ustalığa ve müfredata LLM değil, öğrenci modeli ve Ders Yöneticisi karar verir
Hangi kavramın tekrar edileceği, zorluk seviyesi, görevin bitip bitmediği ve düzeltmenin yapılıp yapılmayacağı deterministik Director ile öğrenci modelinin kararıdır. LLM bu kararı doğal bir derse çevirir.
2
İki zaman ölçekli akış
Hızlı katman canlı konuşmayı yürütür ve tekil hatayı akışı kesmeden yeniden söyler (recast). Yavaş katman geçmişi tarar, tekrar eden hata kalıplarını çıkarır ve öğrenci modeli ile ders özetini günceller. ELLA bu ayrımı “hızlı katman kaymayı, yavaş katman alışkanlığı düzeltir” diye özetliyor.
3
Dürüst ama akışı boğmayan düzeltme
Bir turda en fazla bir öncelikli hata ele alınır; düzeltme cümle bittikten sonra doğal bir “bunu mu demek istedin?” biçiminde gelir ve neyin neden değiştiğini kısaca açıklar. Praktika'nın paylaştığı ilke de düzeltmenin cümle ortasında değil, konuşma bittikten sonra gelmesidir.
4
Ham hatayı koruyan ses hattı ve ayrı telaffuz değerlendirmesi
Hata analizi, öğrencinin hatasını yazıya dökerken koruyan bir ASR'ye ve fonem düzeyinde puan veren ayrı bir telaffuz servisine dayanır; genel sesli modelin kendi transkriptine veya telaffuz yargısına güvenilmez.
5
Kayıp korkusuna değil, görünen öğrenme ilerlemesine dayalı tutundurma
Hatırlatmalar ve ilerleme ekranları öğrenci modelinden beslenir: “geçen hafta karıştırdığın essere yardımcı fiilini bu hafta 4 kez doğru kullandın” gibi somut, kişiye özel sinyaller.
Uçtan uca sistem mimarisi

| Katman                            | Bileşenler                                                                                                                                                                                 | Sorumluluk                                                                                                                                                                                                                                                                          |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| İstemci                           | Flutter iOS; ders ekranı, sabit kural kartı (pinned_reference), düzeltme kartı, katılık ayarı                                                                                              | Onaylı görev içeriğini ve kural kartını gösterir; sesi yakalar ve gönderir; Director'dan gelen görsel ipuçlarını zamanında ekrana koyar.                                                                                                                                            |
| Ses ve sıra alma hattı            | Canlı ses katmanı (mevcut ElevenLabs Agent veya ses-sese model); VAD + sıra bitişi tespiti (Smart Turn veya semantik VAD); paralel ham-hata ASR (ör. Whisper); ayrı fonem/telaffuz servisi | Konuşmayı akıtır, öğrencinin düşünme duraksamasında söz kesmez, hata analizi için öğrencinin söylediğini olduğu gibi yazar ve telaffuzu ayrı puanlar.                                                                                                                               |
| Ders orkestratörü                 | Director (pedagojik ilerleme, görev durumu, düzeltme politikası) + Observer'lar (transkript, duraksama, hata sinyalleri) + hızlı karar katmanı                                             | Görevi, kazanma koşulunu ve öğrenci modelini okur; canlı modele bağlam ve öğretim yönlendirmesi verir; recast, özet veya kural kartı kararını uygular. Speak'in Live Tutor harness'ı aynı üçlüyü kullanıyor: director, observers, bağlam güncellemeleri ve öğretim yönlendirmeleri. |
| Yapay zekâ modelleri              | Tutor (canlı konuşma) + Evaluator (Claude, yapılandırılmış JSON hata analizi)                                                                                                              | Tutor akıcı ve görevde kalan konuşmayı üretir. Evaluator her turu ham transkript ve telaffuz skoruyla dürüstçe puanlar, en önemli tek hatayı seçer ve ders sonu özetinin hammaddesini üretir.                                                                                       |
| Öğrenci modeli                    | Firestore: concept_mastery, tur kayıtları, tercihler                                                                                                                                       | Kavram başına bellek kararlılığı, sonraki tekrar zamanı, ustalık puanı, duraksama süresi ve tekrar eden hata etiketlerini tutar.                                                                                                                                                    |
| Müfredat ve bilgi grafiği         | Sanity: lessonTask, concept, pinned_reference, uzman onay durumu                                                                                                                           | Görevleri, hedef kavramları, sabit kural kartlarını ve kazanma koşullarını uzman onaylı olarak sağlar; gramer açıklamaları modelin hafızasına bırakılmaz.                                                                                                                           |
| Gözlemlenebilirlik ve bildirimler | PostHog olayları, maliyet kayıtları, bildirimler                                                                                                                                           | Düzeltme isabeti, araya girme, gecikme ve tur başına maliyeti izler; hatırlatmaları öğrenci modelindeki ilerleme ve takılınan kavramlardan üretir.                                                                                                                                  |

Gecikme bütçesi hedefleri

| Yol                      | Ne zaman çalışır                                                  | Hedef                                                                                             |
| ------------------------ | ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Canlı konuşma yanıtı     | Öğrencinin sırası bittiğinde                                      | Doğal sohbet hissi korunacak kadar kısa; hedef değer ilk ölçüm turunda belirlenecek               |
| Hızlı karar katmanı      | Her transkript güncellemesinde (ipucu, aşama geçişi, kural kartı) | Speak'in Decisions API ile ulaştığı 0,12–0,13 sn mertebesi; başlangıç için 1 sn altı              |
| Ham-hata ASR + telaffuz  | Her öğrenci turundan sonra, arka planda                           | Bir sonraki öğrenci turundan önce Evaluator'a ulaşmalı                                            |
| Evaluator (JSON)         | Her öğrenci turundan sonra, asenkron                              | Tutor'un bir sonraki yanıtını bloklamamalı; recast gerekirse bir sonraki uygun boşlukta uygulanır |
| Yavaş katman / ders sonu | Konuşma bitince                                                   | Mevcut postCallWebhook gibi konuşma sonrası çalışır; kullanıcı birkaç saniye bekleyebilir         |

Karşılaştırma için: Speak, dersi birkaç saniyede bir LLM ile kontrol eden observer yapısından, her transkript güncellemesini değerlendiren hızlı bir karar katmanına geçti ve transkript güncellemesinden karara kadar geçen süreyi 1,4 saniyeden 0,12 saniyeye indirdi (Speak'in X duyurusunda 0,13 sn olarak geçiyor). Speak ayrıca gerçek zamanlı ses ile asenkron yan kanalların sorumluluklarının net ayrılması gerektiğini vurguluyor; bu belgede hızlı ve yavaş katman ayrımı aynı ilkeyi izliyor.
Sözlü “bunu mu demek istedin?” ve gerçek zamanlı ses
ASR tuzağı ve çözümü
Speak'in kurucu ortağı ve CTO'su Andrew Hsu, SpeakBench sonuçlarını açıklarken modern ASR modellerinin akıcı ana dil konuşmacısının söyleyeceğini tahmin etmeye ayarlı olduğunu ve gramer hatası içeren bir öğrenci cümlesini yazıya dökerken hatayı “normalize edip sessizce düzelttiğini” yazdı. Böyle bir transkriptte düzeltilecek hata görünmez. SpeakBench'in ilk değerlendirmesi, dolgu sesleri ve tekrarları çıkarırken gramer hatalarını koruyan öğrenci konuşması transkripsiyonunu ölçüyor; 6 dilde yapılan bu testte 4 yıllık Whisper hâlâ en iyi sonuç veren model oldu ve sonuçlar akıcı konuşma benchmark'larıyla ilişkisiz çıktı (0,0 sıra korelasyonu).
Canlı akışta konuşma kalitesi için mevcut ses katmanı (ElevenLabs Agent veya bir ses-sese model) kullanılmaya devam edebilir.
Her öğrenci turunun sesi ayrıca kaydedilir ve ham hatayı koruyan bir ASR'den (ilk aday Whisper) geçirilir; Evaluator bu verbatim transkripti esas alır.
Canlı katmanın transkripti ile verbatim transkript arasındaki fark (asr_disagreement) başlı başına bir hata sinyali olarak saklanır.
ASR adayı seçimi genel WER tablolarına göre değil, İtalyanca öğrenenlerin hatalı cümlelerinden oluşan kendi test setimize göre yapılır.
Sıra alma ve düşünme duraksaması
VAD yalnızca ses olup olmadığını söyler; bir duraksamanın sıranın bittiği anlamına gelip gelmediği ayrı bir karardır. Agora'nın ses ajanı rehberi de sıra sonu gecikmesi ile araya girme davranışının ayrı ayarlanmasını öneriyor. Pipecat'in açık kaynak Smart Turn modeli metne değil sese bakarak düşünme duraksaması ile sıra bitişini ayırıyor. Speak ise GPT-Live-1 öncesinde kendi semantik VAD sıra tespit modelini öğrenci duraksamalarına daha sabırlı olacak şekilde fine-tune etmişti.
Katmanlı karar: VAD aday duraksamayı bulur, sıra bitişi modeli (Smart Turn veya semantik VAD) duraksamanın düşünme mi bitiş mi olduğunu değerlendirir, Director politikası beklemeye ya da yanıt vermeye karar verir.
1–2 saniyelik kelime arama duraksamalarında söz kesilmez. Speak, GPT-Live-1 ile düşünme duraksamalarındaki araya girmelerin yaklaşık %80 azaldığını ve 1–2 saniyelik duraksamalarda araya girme oranının %10'un altında kaldığını bildirdi.
Her duraksamanın süresi ve konumu tur kaydına yazılır; kavram başına ortalama düşünme duraksaması (avg_thinking_pause_ms) öğrenci modeline akıcılık sinyali olarak gider.
Sıra bitişi tespitinin güvenilir olmadığı alıştırmalarda (ör. yüksek sesli ortam) bas-konuş alternatifi sunulur.
Telaffuz hattı
Speak'in Pronunciation Feedback benchmark'ında GPT-Live, en iyi prompt ile bile temiz kayıtlara %22,7 oranında yanlış telaffuz düzeltmesi verdi ve gerçek hataların yalnızca %38'ini yakaladı. Speak bu yüzden kendi fonem tanıma modellerini kullanmaya devam ediyor; Matching v2'de ASR'yi kullanıcının ürettiği sesleri anlayan bir fonetik modelle birleştirerek yanlış negatifleri yaklaşık %40 azalttığını bildirdi.
Telaffuz puanı ayrı bir servisten gelir: Azure Speech Pronunciation Assessment gibi hazır bir servis veya özel bir fonem modeli. Servisin İtalyanca desteği seçimden önce doğrulanmalı.
Servis çıktısı (genel skor, işaretlenen fonemler, güvenilirlik) Evaluator'a girdi olur; LLM telaffuz hakkında kendi yargısını üretmez.
Telaffuz servisi güvenilir değilse (reliable: false) telaffuz düzeltmesi yapılmaz, yalnızca kaydedilir.
Düzeltme karar matrisi
Evaluator hatayı ve ciddiyetini önerir; nihai kararı Director, aşağıdaki kurallara göre verir. Recast her zaman öğrencinin cümlesi bittikten sonra ve konuşmanın doğal devamı içinde gelir.

| Durum                                          | Yumuşak                                 | Dengeli                             | Katı                                        |
| ---------------------------------------------- | --------------------------------------- | ----------------------------------- | ------------------------------------------- |
| Düşük ciddiyet, anlam açık, hedef kavram değil | Sadece ders sonu özeti                  | Sadece ders sonu özeti              | Cümle bitiminde kısa recast                 |
| Orta ciddiyet veya görevin hedef kavramı       | Ders sonu özeti; öğrenci sorarsa recast | Cümle bitiminde doğal recast        | Recast + kısa neden + kural kartı           |
| Yüksek ciddiyet, anlam bozuluyor veya belirsiz | “Bunu mu demek istedin?” ile teyit      | “Bunu mu demek istedin?” ile teyit  | Teyit + kural kartı                         |
| Aynı hata bu oturumda tekrar ediyor            | Recast                                  | Recast + kural kartını öne çıkar    | Açık açıklama + kısa tekrar alıştırması     |
| Telaffuz hatası anlamı bozmuyor                | Sadece ders sonu özeti                  | Ders sonu özeti                     | Cümle sonrası telaffuz geri bildirimi       |
| Telaffuz hatası anlamı bozuyor                 | “Bunu mu demek istedin?” ile teyit      | Teyit + telaffuz geri bildirimi     | Teyit + telaffuz geri bildirimi             |
| Öğrenci düşünüyor, cümle bitmedi               | Bekle                                   | Bekle                               | Bekle                                       |
| Aynı oturumda düzeltme sıklığı sınırı aşıldı   | Özete yaz                               | Yalnızca yüksek ciddiyet düzeltilir | Yalnızca orta ve yüksek ciddiyet düzeltilir |

Seviye etkisi: A1–A2'de kural kartı daha sık öne çıkarılır, çünkü yeni başlayan için açık kural referansı öğrenmeyi destekler. B1 ve üzerinde recast tercih edilir, gereksiz açıklama azaltılır ve fazla kolay içerik yerine öğrenci modelinin zorluk sınırındaki görevler seçilir. Oturum başına düzeltme sıklığı sınırı bir başlangıç parametresidir ve eval sonuçlarıyla ayarlanır.
Veri mimarisi ve somut şemalar
Şemalar Gatto'nun mevcut yapısına ek olarak tasarlandı: içerik Sanity'de uzman onayından geçer, öğrenci durumu Firestore'da users/uid altında tutulur. Alan adları ve değerler öneridir.
Sanity: müfredat, görev ve kavram
// Sanity: lessonTask belgesi
{
"_type": "lessonTask",
"task_id": "rome-day03-passato-prossimo-01",
"title": "Geçmişte ne yaptığını anlat",
"cefr_level": "A2",
"concept_ids": ["it.passato_prossimo.essere_aux"],
"target_patterns": ["sono andato/andata", "siamo arrivati"],
"pinned_reference": {
"title": "Passato prossimo: essere ile",
"rule_tr": "Hareket ve durum değişimi fiilleri essere alır; ortaç özneyle uyuşur.",
"examples": ["Ieri sono andata al mercato.", "Siamo arrivati tardi."]
},
"scenario": "Pazarda dünkü gününü anlat",
"approved_vocabulary_ref": "day-03",
"win_condition": {
"type": "target_pattern_used_correctly",
"min_correct_uses": 2,
"must_complete_scenario": true
},
"correction_policy_override": null,
"review": {
"status": "approved",          // draft | language_reviewed | approved
"language_review_model": "claude-review",
"approved_by": "emre",
"approved_at": "2026-12-20T10:00:00Z"
}
}

// Sanity: concept belgesi (bilgi grafiği düğümü)
{
"_type": "concept",
"concept_id": "it.passato_prossimo.essere_aux",
"name_tr": "Passato prossimo'da essere yardımcı fiili",
"cefr_level": "A2",
"prerequisites": ["it.passato_prossimo.avere_aux", "it.essere.presente"],
"common_l1_errors": [
{ "tag": "aux_avere_instead_of_essere", "example": "Ho andato al mercato" }
],
"item_difficulty": 0.0            // Elo/IRT zorluğu, loglarla kalibre edilir
}
Copy
Firestore: öğrenci modeli ve tur kayıtları
// users/{uid}/concept_mastery/{concept_id}
{
"concept_id": "it.passato_prossimo.essere_aux",
"memory": {
"model": "fsrs",               // fsrs | hlr
"stability_days": 4.2,         // bellek yarı ömrü / kararlılık
"difficulty": 5.1,
"last_review_at": "2026-12-22T18:04:00Z",
"next_review_at": "2026-12-26T18:04:00Z",
"reps": 3,
"lapses": 1
},
"mastery": {
"model": "bkt",                // bkt | elo
"mastery_score": 0.62,         // 0..1
"attempts": 11,
"correct": 7
},
"fluency": {
"avg_thinking_pause_ms": 1450,
"pause_samples": 18
},
"recurring_errors": [
{ "tag": "aux_avere_instead_of_essere", "count": 4, "last_seen_at": "2026-12-22T18:03:10Z" }
],
"updated_at": "2026-12-22T18:05:00Z"
}

// users/{uid}/sessions/{session_id}/turns/{turn_id}
{
"turn_index": 7,
"audio_ref": "gs://gatto-audio/{uid}/{session_id}/turn-7.wav",
"live_transcript": "Ieri sono andato al mercato",     // canlı ses katmanının metni
"verbatim_transcript": "Ieri ho andato al mercato",   // hatayı koruyan ASR
"asr_disagreement": true,
"thinking_pauses_ms": [1200, 800],
"pronunciation": { "overall": 81, "flagged_phonemes": [] },
"evaluation_ref": "evaluations/turn-7"
}

// users/{uid} içindeki tercihler
{
"correction_strictness": "balanced",   // soft | balanced | strict
"native_language": "tr",
"target_language": "it"
}
Copy
Mevcut cards koleksiyonu kelime kartları için SM-2 ile kalabilir. concept_mastery ise gramer ve kalıp kavramlarını izler; ders açılırken Director, next_review_at zamanı gelmiş ve mastery_score değeri düşük kavramları tekrar listesine alır.
Evaluator LLM: yapılandırılmış JSON çıktısı
{
"turn_id": "turn-7",
"task_id": "rome-day03-passato-prossimo-01",
"raw_transcript": "Ieri ho andato al mercato",
"live_transcript": "Ieri sono andato al mercato",
"intended_meaning_tr": "Dün pazara gittim",
"pronunciation_summary": {
"source": "phoneme_service",
"overall_score": 81,
"flagged": [],
"reliable": true
},
"errors": [
{
"span": "ho andato",
"type": "grammar",                       // grammar | vocabulary | word_order | pronunciation | l1_switch
"tag": "aux_avere_instead_of_essere",
"concept_id": "it.passato_prossimo.essere_aux",
"severity": "medium",                    // low | medium | high (anlamı bozuyor)
"confidence": 0.91
}
],
"primary_error": {
"span": "ho andato",
"corrected": "sono andato",
"did_you_mean": "Ieri sono andato al mercato?",
"reason_tr": "Andare hareket fiilidir; passato prossimo'da essere alır.",
"reference_concept_id": "it.passato_prossimo.essere_aux"
},
"is_correct": false,
"task_progress": {
"target_pattern_correct_uses": 1,
"win_condition_met": false
},
"recast_in_lesson": true,          // öneri; son kararı Director verir
"recast_text": "Ah, ieri sei andato al mercato! E cosa hai comprato?",
"show_pinned_reference": false,
"summary_only": false,
"concept_updates": [
{ "concept_id": "it.passato_prossimo.essere_aux", "outcome": "incorrect" }
]
}
Copy
Çıktı şemaya karşı doğrulanır; şemaya uymayan yanıt yeniden istenir veya düzeltme yapılmadan yalnızca kaydedilir. reason_tr metni, ilgili kavramın Sanity'deki onaylı kural kartıyla çelişirse gösterilmez.
Model stratejisi, eğitim ve eval'ler
1
Aşama 1 — Müfredat destekli prompting, RAG ve sıkı JSON şemaları
İlk gün fine-tune yapılmaz: müfredat ve kural kartları değiştikçe eğitilmiş model hızla eskir, erken aşamada veri azdır ve prompt ile bağlam değişikliği çok daha hızlı denenir. Mevcut Claude generate/review hattı ve onaylı Sanity içeriği bağlam olarak verilir; Evaluator tool/JSON şemasıyla çalışır. Speak'in gözlemi de bağlam tasarımının etkisini gösteriyor: modele öğrencinin ana dilini ve hedef dilini söylemek, karışık dilli konuşmada yanıt ilgisini %69'dan %78'e çıkardı.
2
Aşama 2 — Altın eval seti ve otomatik testler
200–500 gerçekçi öğrenci yanıtı: ters kelime sırası, bozuk yardımcı fiil, kötü telaffuz, cümle içinde Türkçeye geçiş, üst seviye uzun ve karmaşık yanıtlar, doğru ama farklı ifade edilmiş cümleler. Her prompt, model veya politika değişikliğinde otomatik çalışır.
3
Aşama 3 — Klasik ML kalibrasyonu
Kullanıcıların doğru/yanlış ve tekrar logları biriktikçe FSRS/HLR bellek parametreleri ve Elo/BKT ustalık parametreleri kendi verimizle fit edilir. İlk eğitilecek modeller LLM değil bunlardır.
4
Aşama 4 — Ölçekte distillation, fine-tuning ve maliyet kontrolü
Öğretmenlerin düzelttiği Evaluator çıktıları ve “hata bildir” kayıtları birkaç bin örneğe ulaşınca Evaluator daha küçük ve hızlı bir modele indirilebilir. Sabit TTS metinleri önbelleğe alınır: Duolingo'da üretilmiş sesi saklayıp yeniden kullanmayan Video Call'un TTS maliyeti Roleplay'in 60–100 katıydı ve benzer bir önbellek toplam TTS maliyetini %40 düşürdü.
Eval metrikleri ve referans değerler

| Metrik                        | Nasıl ölçülür                                                                                                    | Referans                                                                                                                   |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| Düzeltme isabeti              | Yapılan düzeltmelerin öğretmen etiketine göre yerinde olan oranı; düzeltilmesi gereken hataların yakalanma oranı | Speak: GPT-Live düzeltmelerinin yaklaşık %85'i yerinde, hedeflenen hataların yaklaşık %80'i yakalandı (101 puanlanmış tur) |
| Gereksiz düzeltmeden kaçınma  | Doğru ya da yalnızca farklı ifade edilmiş cümlelerde düzeltme yapılmama oranı                                    | Kendi hedefimiz; eval setinde “doğru ama farklı” örnekler bulunmalı                                                        |
| Aşırı övgü oranı              | Hatalı yanıt için “doğru/harika” türü onay verilme oranı                                                         | Kendi hedefimiz; TEA-1'de Learna ve Speak incelemelerinde görülen zayıflık                                                 |
| Duraksamada araya girme oranı | 1–2 sn düşünme duraksamalarında öğretmenin söze başlama oranı                                                    | Speak: GPT-Live ile %10'un altında                                                                                         |
| Halüsinasyon oranı            | Onaylı kural kartıyla çelişen veya uydurma gramer açıklaması oranı                                               | Kendi hedefimiz                                                                                                            |

Ek olarak ham-hata ASR için, gramer hatalarını koruyan transkripsiyon doğruluğu ayrı ölçülür. Speak'in GPT-Live notu, ses-sese modellerde transkript ile modelin gerçekten anladığı şeyin ayrışabildiğini ve transkripsiyon ile anlamanın ayrı değerlendirilmesi gerektiğini de gösteriyor.
Mevcut Gatto vs hedef mimari: fark analizi
Analiz, paylaşılan “Gatto: öğrenme deneyiminin arkasındaki mimari” akış şemasına (kaynak italian@234e76b) dayanır. Şemada görünmeyen bir bileşen “şemada yok” olarak işaretlendi; kod incelenmediği için bu, bileşenin kesinlikle olmadığı anlamına gelmez.

| Alan                   | Mevcut Gatto (şemaya göre)                                                                                       | Hedef                                                                                                                       |       Fark |
| ---------------------- | ---------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- | ---------: |
| Sesli sohbet           | Gatto ile sesli sohbet ElevenLabs Agent üzerinden WebRTC ile yürüyor                                             | Canlı ses + paralel ham-hata ASR + sıra alma kontrolü                                                                       |      Büyük |
| Ham hatayı koruyan ASR | Şemada yok; konuşma bitince özet için hangi transkriptin kullanıldığı belirtilmemiş                              | Her tur için verbatim transkript ve asr_disagreement sinyali                                                                |      Büyük |
| Canlı düzeltme         | Gatto'nun canlı cevapları önceden onaylanmıyor; düzeltmeler konuşma bitince Claude özetinde üretiliyor           | Cümle bitiminde doğal “bunu mu demek istedin?” recast, karar matrisiyle                                                     |      Büyük |
| Telaffuz               | Şemada telaffuz değerlendirmesi yok                                                                              | Ayrı fonem/telaffuz servisi, Evaluator'a girdi                                                                              |      Büyük |
| Sıra alma              | Şemada VAD veya sıra bitişi kontrolü belirtilmemiş                                                               | VAD + Smart Turn/semantik VAD; duraksama süresi kaydı                                                                       | Orta–büyük |
| Ders yönetimi          | createChatSession senaryo, hafıza ve süre sınırıyla oturum açıyor                                                | Director + Observer; görev durumu, kazanma koşulu, düzeltme politikası                                                      |      Büyük |
| Aralıklı tekrar        | Kartlar SM-2 ile çalışıyor                                                                                       | Kelime kartlarında SM-2 kalabilir; kavramlar için FSRS/HLR ve ustalık puanı                                                 |       Orta |
| Öğrenci modeli         | Firestore users/uid: days, cards, memories; memories Gatto'nun hafızası için yeni bilgiler                       | concept_mastery: kararlılık, next_review_at, mastery_score, duraksama, tekrar eden hata etiketleri                          |      Büyük |
| Zorluk uyarlaması      | Şemada öğrencinin seviyesine göre zorluk seçimi yok; dört beceri paneli ve seviye sınavı gelecek olarak işaretli | Elo/IRT/BKT ile kavram ve görev zorluğu seçimi                                                                              |       Orta |
| Müfredat               | curriculum.yaml CEFR hedefleri ve gramer sırası; plans/rome.yaml ünite planı (gelecek); Sanity'de onaylı içerik  | concept_id, pinned_reference, win_condition ve kavram önkoşul grafiği                                                       |       Orta |
| İçerik kalitesi        | Claude generate taslak üretiyor, Claude review bağımsız dil denetimi yapıyor, Sanity'de onay                     | Aynı hat korunur; Evaluator açıklamaları onaylı kural kartlarıyla karşılaştırılır                                           |      Küçük |
| Ders sonu özeti        | postCallWebhook: Claude özet ve puan; hatalardan kart, yeni hafıza                                               | Özet, o derste Evaluator'ın kaydettiği gerçek hatalardan ve tekrar eden kalıplardan üretilir; kavram güncellemeleri yazılır |       Orta |
| Eval                   | Şemada öğretmen kalitesi için eval seti yok                                                                      | 200–500 örneklik altın eval seti ve 5 metrik                                                                                |      Büyük |
| Maliyet                | Sohbet dakikaları sınırlı, her yapay zekâ çağrısının maliyeti kaydediliyor                                       | Aynı korumalar korunur; ek ASR, telaffuz ve Evaluator çağrıları da kayda girer; TTS önbelleği                               |      Küçük |
| Güvenlik               | Yapay zekâ anahtarları yalnızca sunucuda                                                                         | Korunur; ek ses servislerinin anahtarları da sunucuda                                                                       |        Yok |

Korunacak güçlü yanlar
İçerik hattı: Claude ile taslak, bağımsız dil denetimi ve Sanity'de insan onayı; öğrenci yalnızca onaylı içeriği görüyor.
Sunucu tarafı kontrol: oturum açma ve konuşma sonrası işleme Firebase fonksiyonlarında, anahtarlar sunucuda.
Maliyet korumaları: dakika sınırı ve çağrı başına maliyet kaydı.
Konuşma sonrası özet kancası (postCallWebhook): yavaş katmanın doğal başlangıç noktası.
SM-2 kartları ve Bugün ekranındaki oyun → hikâye → sohbet → tekrar akışı.
Doğrulanması gerekenler
ElevenLabs Agent'ın konuşma transkriptini postCallWebhook'a aktarıp aktarmadığı ve bu transkriptin öğrenci hatalarını koruyup korumadığı
ElevenLabs Agent'ın sıra bitişi ve duraksama ayarlarının yapılandırılıp yapılandırılamadığı
Tur bazında öğrenci sesinin kaydedilip kaydedilmediği (paralel ASR ve telaffuz için gerekli)
postCallWebhook özetindeki puan ve düzeltmelerin hangi biçimde saklandığı
memories belgelerinin içeriği ve öğrenci hatalarıyla ilişkisi
PostHog'un hangi olayları topladığı
Claude çağrılarının Amazon Bedrock üzerinden yapılıp yapılmadığı (şemada yalnızca Claude yazıyor)
Durum, bu belgenin yazıldığı an itibarıyla: hiçbiri henüz kod üzerinde doğrulanmadı.
Aşamalı uygulama yol haritası
1
Faz 1 — Konuşma sonrası değerlendirmeyi dürüst ve yapılandırılmış hâle getir
Korunur: içerik hattı, Sanity onayı, createChatSession, ElevenLabs Agent, SM-2 kartları, maliyet kayıtları. Değiştirilir: postCallWebhook, Evaluator JSON şemasını üretecek şekilde genişletilir; özet genel puan yerine gerçek hatalardan yazılır. Eklenir: konuşma sesinden ham-hata ASR ile verbatim transkript, ilk altın eval seti (200–500 örnek), Sanity'ye concept_id ve pinned_reference alanları.
2
Faz 2 — Öğrenci modeli ve Director
Eklenir: Firestore concept_mastery (FSRS/HLR + BKT/Elo), Director'ın ders açılışında tekrar ve zorluk seçimi, görev win_condition takibi, ders ekranında sabit kural kartı, düzeltme katılığı ayarı. Değiştirilir: postCallWebhook çıktısı concept_mastery ve kart üretimini birlikte günceller. Korunur: Bugün ekranı akışı.
3
Faz 3 — Canlı “bunu mu demek istedin?” ve ses hattı
Eklenir: tur bazında ses kaydı, paralel ham-hata ASR, fonem/telaffuz servisi, tur bazında asenkron Evaluator, sıra alma katmanı (VAD + Smart Turn veya semantik VAD), duraksama kaydı, düzeltme karar matrisi ve canlı recast. Değiştirilir: ElevenLabs Agent yapılandırması; canlı düzeltme kalitesi yetersizse ses katmanı alternatifi değerlendirilir. Ölçülür: araya girme oranı, düzeltme isabeti, gecikme.
4
Faz 4 — Kalibrasyon, hızlı karar katmanı ve ölçek
Eklenir: kendi loglarıyla FSRS/HLR ve Elo/BKT kalibrasyonu, her transkript güncellemesinde çalışan hızlı karar katmanı, TTS önbelleği, PostHog'da ilerleme temelli hatırlatmalar, yeterli etiketli veri birikince Evaluator için küçük modele distillation. Dört beceri paneli ve ünite/seviye sınavı, plan onaylandığında öğrenci modeline bağlanır.
En yüksek getirili ilk adım Faz 1'dir: konuşma sesinden ham hatayı koruyan bir transkript çıkarmak ve konuşma sonrası değerlendirmeyi yapılandırılmış, eval ile ölçülen bir Evaluator'a dönüştürmek. Canlı recast, bu değerlendirme güvenilir olmadan eklenmemeli.
Kaynaklar ve sınırlar
Gatto'nun mevcut durumu yalnızca paylaşılan akış şemasından okundu; repo kodu incelenmedi.
Speak rakamları şirketin kendi iç değerlendirmelerinden geliyor ve erken sonuç olarak paylaşılmış.
Gecikme bütçesindeki hedefler tasarım hedefleridir, ölçülmüş değer değildir.
Karar matrisindeki eşikler ve oturum başına düzeltme sınırı başlangıç önerisidir; eval sonuçlarıyla ayarlanmalı.