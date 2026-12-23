# Viaggio: İtalya'yı keşfeden İtalyanca öğrenme uygulaması · Tasarım belgesi

Tarih: 2026-12-22 · Durum: onay bekliyor · Çalışma adı: **Viaggio** (değişebilir)

> **Güncelleme 2026-12-24 (ürün sahibi kararı):** Uygulamanın adı artık **Gatto**, rehber sarı bir kedi (Giulia yok). Gatto **yalnızca eğitim** uygulamasıdır: kullanıcıya seyahat, seyahat tarihi ya da şehir sorulmaz; Trip Pass, In Italy Now ve turist görevleri yoktur. Bu belgeyle çelişen her konuda `docs/superpowers/specs/2026-12-24-gatto-learning-plan.md` geçerlidir. O belge şu bölümlerin yerini alır: §4.1 omurga, §4.2 onboarding, §4.4 günlük akış, §4.12 para kazanma. Aşağıda çelişen yerler ayrıca işaretlendi.

Bu belge, kodu yazacak kişinin (ya da yapay zekâ asistanının) ürün sahibine geri dönmeden plan yapabilmesi için yazıldı. "Ürün sahibi kararı" olarak işaretlenenleri ürün sahibi verdi. "Önerimiz" olarak işaretlenenler tasarım sırasında verilen kararlar; ürün sahibi değiştirebilir.

Not: Taslak ekranlardaki Türkçe metinler yalnızca örnek; uygulama İngilizce olacak.

Ekler (aynı klasörde):
- `rakip-analizi.md`: Learna AI, Unedo ve Langua'nın statik analizi.
- `artifacts/italya-taslak/index.html`: rakip ekran analizi, rehber karakter ve altı tıklanabilir taslak ekran.

## 1. Ne yapıyoruz ve neden

App Store için bir İtalyanca öğrenme uygulaması. Ürünün konusu yalnızca dil değil, **İtalya'nın kendisi**: bütün bölgeleri, kültür mirası, sanatı (ressamlar ve tablolar), toplumsal alışkanlıkları ve sosyal hayatı. Kullanıcı İtalyancayı bu dünyayı keşfederek öğrenir. *(Ürün sahibi kararı)*

Ürün sahibinin en beğendiği deneyim **Unedo**: her gün kısa bir oyun, ardından okunup dinlenen, dergi hissi veren kısa kültür yazıları ve yazılardan çıkan kelime kartları. Unedo'da eksik olan iki şeyi biz yapacağız:
1. **A0'dan başlayanlar** da hedefte; Unedo yalnızca orta seviyeye hitap ediyor. *(Ürün sahibi kararı)*
2. Deneyim bir **macera ve yolculuk** olarak kurgulanıyor; Unedo'da ilerleme hissi yok. *(Ürün sahibi kararı)* *(2026-12-24: "yolculuk" bir metafor; ilerleme seyahat hazırlığıyla değil, CEFR seviyesi ve dört beceriyle ölçülür. Bkz. yeni plan §0, §4.)*

Uygulama önce **kullanıcıyı tanır** (neden öğreniyor, neyi seviyor, seviyesi ne), eğitimi buna göre verir. Kullanıcı yapay zekâyla **konuşabilir**, kelime seçme gibi **oyunlar** oynar, yolculuk boyunca **İtalyan ressamlarını ve tablolarını** tanır. *(Ürün sahibi kararı)*

## 2. Hedefler, hedef dışı olanlar, anti-hedefler

**Hedefler**
- A0 seviyesindeki biri ilk gün bir İtalya hikâyesini okuyup anlayabilmeli ve 10-15 dakikalık günlük akışı bitirebilmeli.
- Kullanıcı nerede olduğunu (hangi bölge, hangi seviye) ve sırada ne olduğunu her an görmeli.
- Uygulama kuru bir dil kursu gibi değil, bir **İtalya kültür dergisi** gibi hissettirmeli; ama ilerlemesi ölçülebilir olmalı. *(2026-12-24'te güncellendi: "seyahat" çıkarıldı.)*
- Rehber karakter Giulia, kullanıcının adını, ilgi alanlarını ve zorlandığı kelimeleri hatırlamalı.

**Hedef dışı (ilk sürümde yok)**
- İtalyanca dışında hedef dil.
- Gerçek zamanlı, konuşan video avatar (2. sürüm; bkz. §4.3).
- Sosyal özellikler (koleksiyon paylaşma, arkadaş, liderlik tablosu).
- Okul ve öğretmen kanalı (rakiplerde var, sonraya kalıyor).
- Android (Flutter sayesinde aynı koddan sonra çıkabilir).

**Anti-hedefler (teknik olarak çalışsa bile başarısızlık sayılır)**
- Unedo'nun isimlerini (Spark, Passport, Completo, Solito, Boca), çizimlerini ya da marka dilini kopyalamak. Yalnızca ilkeleri alıyoruz.
- Meta'nın Muse karakterinin (Jolly vb.) birebir kopyası bir karakter. Tarz ilham veriyor; karakter bize ait.
- Stok fotoğraf gibi, kişiliği olmayan bir eğitmen (Learna'nın zayıf yanı).
- A0 kullanıcıyı tamamen İtalyanca bir metinle ya da çok fazla seçenekle bunaltmak (Langua'nın zayıf yanı).
- Günlük AI kotalarıyla öğrenmeyi yarıda kesen bir deneyim (Learna'nın zayıf yanı).

## 3. Kısıtlar

- Platform: önce iPhone (App Store). *(Ürün sahibi kararı)*
- İçerik **karma modelle** üretilir: yapay zekâ taslak yazar ve seslendirir, bir insan editör kontrol edip onaylar. *(Ürün sahibi kararı)* Yayına çıkan her hikâye ve kelime kartı editör onayından geçmiş olmalı.
- AI maliyeti kullanıcı başına kontrol altında tutulmalı. Sesli sohbet en pahalı kısım; süresi günlük akış içinde kısa tutulur (bkz. §4.6).
- **Hedef kitle: İngilizce konuşanlar.** Arayüz dili ve A0 açıklama dili **yalnızca İngilizce**; App Store'da İngilizce konuşulan pazarlar. *(Ürün sahibi kararı)* İçerik yapısı ileride başka açıklama dilleri eklenebilecek şekilde tasarlanır, ama ilk sürümde başka dil yok.
- **Ekip:** Projeyi ürün sahibi finanse ediyor ve yönetiyor; kod, tasarım ve içerik yapay zekâ ajanlarıyla üretiliyor. Tasarımcı yapay zekâ; her çıktıyı ürün sahibi kontrol edip onaylıyor. *(Ürün sahibi kararı)* Belirlenmiş bir çıkış tarihi yok. Bütçe var ama kullanıcı başına AI maliyeti için bir hedef konmadı; uygulayıcı maliyeti ölçüp raporlamalı (bkz. §6).

## 4. Ürün tasarımı

### 4.1 Omurga: bölge bölge yolculuk *(Ürün sahibi kararı)*

> **Yerini aldı (2026-12-24):** Bölgeler gidilecek yerler değil, CEFR'e bağlı **ders üniteleridir** (A0 → B1). Her ünitenin dil hedefi, kalıpları, kültür içeriği ve ünite sonu sınavı vardır. Bkz. `docs/superpowers/specs/2026-12-24-gatto-learning-plan.md` §2.

Değerlendirilen yaklaşımlar:

| Yaklaşım | Artısı | Eksisi | Karar |
|---|---|---|---|
| **A. Bölge bölge yolculuk**: İtalya haritasında sırayla ilerleme; her bölge bir seviye dilimi | Güçlü ilerleme ve macera hissi; A0 için doğal bir sıra | İçerik sırayla, bölge bölge üretilmeli | **Seçildi** |
| B. Günlük dergi + koleksiyon (Unedo'ya yakın): her gün farklı bölgeden içerik, bölge damgası toplama | Taze ve sürprizli | A0 için yön duygusu zayıf; "macera" hissi yok | Seçilmedi |

Bölgeler ve seviyeler *(önerimiz; sıra ve eşleştirme içerik ekibine göre değişebilir)*:

| Sıra | Bölge | Seviye | Tema örnekleri |
|---|---|---|---|
| 1 | Roma (Lazio) | A0 | Selamlaşma, kahve barı, sayılar, Kolezyum |
| 2 | Toscana | A1 | Rönesans, Botticelli, Uffizi, ribollita, şarap bağları |
| 3 | Milano (Lombardia) | A1-A2 | Moda, aperitivo, tren yolculuğu, Leonardo'nun Son Akşam Yemeği |
| 4 | Venezia (Veneto) | A2 | Laguna, karnaval, Tiziano |
| 5 | Napoli (Campania) | A2-B1 | Pizza, el hareketleri, Caravaggio, aile hayatı |
| 6 | Puglia | B1 | Köy hayatı, zeytin, yaz tatili alışkanlıkları |
| 7 | Sicilia | B1-B2 | Pazar yerleri, tatlılar, ada kültürü |
| 8 | Sardegna | B2 | Gelenekler, uzun yaşam, doğa |

- Her bölgenin kendi **renk paleti** ve afiş tarzı kapak çizimi vardır. Kullanıcı bir bölgeye geçince uygulamanın vurgu rengi de değişir.
- Bir bölge **birkaç "gün"den** oluşur (önerimiz: ~7 gün). Bölgedeki günler bitince sonraki bölge açılır.
- **Tempo** *(önerimiz)*: Takvimde her gün yalnızca **bir yeni gün** açılır (Unedo'nun günlük ritüeli gibi). Günü bitiren kullanıcı ek olarak kart tekrarı yapabilir ve serbest sohbet edebilir. Böylece MVP içeriği ~1 hafta sürer ve "ilk 3 gün" ölçütü anlamlı olur. Bölge sonunda içeriği biten kullanıcı tekrar, serbest sohbet ve "Toskana yakında" ekranını görür.
- Seviyeyi zaten bilen kullanıcı, tanışmadaki seviye ölçümüne göre ileri bir bölgeden başlayabilir. Önceki bölgeler "atlandı" olarak açık kalır.
- **Taslak ekran:** artifact'teki ekran 2 (Yolculuk haritası).

### 4.2 Kullanıcıyı tanıma (onboarding) ve hafıza

> **Yerini aldı (2026-12-24):** Onboarding tek yoldur ve seyahat sormaz. Öğrenme amacı seçeneklerinde seyahat yoktur. Sonunda "Senin planın" ekranı gösterilir. Bkz. `docs/superpowers/specs/2026-12-24-gatto-learning-plan.md` §5, §6.

- Onboarding bir form değil, **Giulia ile sohbet** biçiminde. *(Önerimiz; taslak ekran 1)*
- Öğrenilenler: ad, İtalyanca öğrenme nedeni (~~seyahat~~, yemek, sanat, iş, biri için, ~~taşınma~~…; 2026-12-24'te değişti, bkz. yeni plan §6), ilgi alanları, mevcut seviye (kısa bir kelime tanıma testi), günlük süre hedefi ve hatırlatma saati.
- Sonuç: başlangıç bölgesi ve kullanıcıya göre öne çıkarılan temalar.
- **Kişiselleştirmenin kapsamı** *(önerimiz)*: Günlük hikâye ve oyun içeriği herkes için aynıdır, ilgi alanına göre birden fazla sürüm yazılmaz. Kişiselleştirme şunları değiştirir: Giulia'nın sohbetteki örnekleri ve soruları, sohbet senaryosunun ayrıntıları, "ekstra" içeriklerin sırası ve bildirim metinleri. Bu, editör yükünü artırmaz.
- **MVP'de seviye testi** *(önerimiz)*: Test seviyeyi ölçer ve kaydeder, ama MVP'de herkes Roma'dan başlar. Seviyesi yüksek kullanıcıya "İleri bölgeler yakında; Roma'yı hızlı geçebilirsin" denir. Bölge atlama mantığı sonraki sürümde kurulur.
- **Hafıza:** Giulia, sohbetlerden kullanıcı hakkında bilgiler çıkarır ve saklar (ör. "carbonara'yı seviyor", "essere/avere'yi karıştırıyor"). Sonraki sohbetlerde bunları kullanır. Kullanıcı bu bilgileri görebilir ve silebilir. (Langua'nın "memories" özelliğinden esinlenildi.)

### 4.3 Rehber karakter: Giulia

- **Tarz:** Meta'nın Muse karakterleri gibi sevimli, stilize, oyuncak bebek görünümlü, insan gibi bir karakter, ama **İtalyan esintili**. Fotogerçekçi değil. *(Ürün sahibi kararı)*
- **Kimlik** *(önerimiz)*: Giulia, 29, Floransalı; sanat tarihi okumuş, Uffizi'de rehberlik yapmış. Annesi Napolili, büyükannesi Sicilya'da. Sıcak, meraklı ve hafif esprili. İtalyan dokunuşları kıyafetinde (çizgili tişört, eşarp, Vespa anahtarlığı vb.) ve konuşmasında (el hareketleri, "Allora!", "Dai!") görünür.
- **Bölgeye göre görünüm** *(önerimiz)*: Giulia her bölgede o bölgeye uygun bir aksesuar ya da kıyafetle karşılar (Venedik'te karnaval maskesi, Toskana'da hasır şapka). Bu, Muse'daki kişiselleştirme fikrinin bizdeki karşılığı.
- **Konuşma dili:** A0'da İngilizce konuşup İtalyanca kelimeler serpiştirir. Seviye arttıkça İtalyanca oranı artar; B1'den itibaren ağırlıklı olarak İtalyanca konuşur.
- **Nerede görünür:** onboarding, günlük karşılama, hikâyelerin seslendirmesi, sesli sohbet, ipuçları ve düzeltmeler.
- **Teknik yaklaşım:**

| Seçenek | Artısı | Eksisi | Karar |
|---|---|---|---|
| **1. sürüm: stilize karakter + duygu durumlu animasyonlar + yapay zekâ sesi** (konuşuyor, dinliyor, seviniyor, düşünüyor vb.; konuşurken basit ağız hareketi) | Ucuz, hızlı, her cihazda akıcı; Learna da benzerini kullanıyor (Spine) | Gerçek bir görüntülü arama kadar canlı değil | **Seçildi** *(önerimiz)* |
| 2. sürüm: gerçek zamanlı konuşan video avatar (Meta'nın "Muse Realtime Avatar"ı gibi) | Çok etkileyici | Pahalı (dakika başı maliyet), karmaşık, gecikme riski | Sonraya |

  Animasyon aracı ve çizim tarzının ayrıntıları uygulayıcıya ve tasarımcıya kalır (Rive önerilir). Giulia'nın sesi tutarlı tek bir yapay zekâ sesi olmalı ve İtalyanca telaffuzu doğal olmalı.

### 4.4 Günlük akış ("Bugün") *(önerimiz; taslak ekran 3)*

> **Yerini aldı (2026-12-24):** Günlük ders beş adımdır: duy → fark et → söyle → kullan → sakla. Bkz. `docs/superpowers/specs/2026-12-24-gatto-learning-plan.md` §3.

Her gün 10-15 dakikada bitirilebilen dört adım. Her adım bir öncekinin kelimelerini kullanır:
1. **Günün oyunu** (2-3 dk): o günün temasındaki 4-6 yeni kelimeyi tanıtır.
2. **Hikâye** (3-5 dk): dergi sayfası; aynı kelimeler bağlam içinde geçer.
3. **Giulia ile sohbet** (2-3 dk, sesli): bir sahnenin içinde (ör. kahve barında sipariş vermek) aynı kelimeleri kullandırır.
4. **Kart tekrarı** (2-3 dk): aralıklı tekrar sırasına göre bugünkü ve önceki kelimeler.

Adımlar sırayla açılır. Gün tamamlanınca seri (streak) artar ve haritada ilerleme görünür.

### 4.5 Hikâyeler: dergi sayfası *(taslak ekran 4)*

- Afiş tarzı kapak çizimi, kategori etiketi (Sosyal hayat, Sanat, Yemek, Tarih, Gelenekler…), başlık, 150-400 kelimelik metin.
- **Seviyeye göre katmanlı dil** (A0'ın en önemli kararı):
  - A0: İngilizce metin + serpiştirilmiş İtalyanca kelimeler ve kalıplar.
  - A1-A2: Kısa, basit İtalyanca cümleler; İngilizce çeviri tek dokunuşla açılır.
  - B1+: Tamamen İtalyanca.
- Metindeki işaretli kelimeye dokununca alt panel açılır: anlamı, kelime türü, artikelli hâli, telaffuz, "Karta ekle" ve "Giulia'ya sor".
- Sesli okuma: Giulia okur; hız ayarlanabilir (0.75× / 1×), okunan cümle vurgulanır.
- Sanat hikâyeleri: her bölgede en az bir tablo ya da eser (Botticelli, Leonardo, Tiziano, Caravaggio…). Kamu malı (public domain) eser görselleri kullanılabilir; kullanım hakları içerik sürecinde kontrol edilir.

### 4.6 Giulia ile sohbet *(taslak ekran 6)*

- Bir sahnenin içinde, tarifli bir sohbet: o günün hedef kelimeleri ve kalıpları, Giulia'nın rolü (barmen, satıcı, arkadaş) ve kullanıcının görevi (ör. "bir espresso sipariş et ve hesabı iste").
- Sesli (konuşma tanıma + yapay zekâ cevabı + Giulia'nın sesi). Kullanıcı isterse yazarak da cevap verebilir.
- Düzeltmeler nazik ve kısadır; bir kültür notuyla gelebilir. Her balonun İngilizce çevirisi tek dokunuşla açılır; ipucu butonu vardır.
- Sohbet sonunda kısa bir özet gösterilir: kullanılan kelimeler ve düzeltilen hatalar. Hatalı kelimeler tekrar kartlarına eklenir.
- **Anlık cevapların kontrolü** *(önerimiz)*: Giulia'nın canlı cevapları editörden geçmez. Bunun yerine güvenlik önlemleri kullanılır: sohbet, o günün onaylı içeriğine (kelimeler, kalıplar, kültür notları) dayanan bir senaryoyla yönlendirilir; kültür notları yalnızca onaylı metinden gelir; kullanıcı bir cevabı "hatalı" diye işaretleyebilir ve işaretli sohbetler editörün incelemesi için kaydedilir.
- **Maliyet kontrolü** *(önerimiz)*: günlük akıştaki sohbet kısa (2-3 dk). Akış dışındaki serbest sohbet ücretli planda sınırsızdır, ücretsiz planda sınırlıdır.

### 4.7 Oyunlar *(taslak ekran 5)*

İlk sürüm için iki oyun tipi *(önerimiz)*:
1. **Tablodaki kelime:** bir tablonun (ya da bölge afişinin) işaretli kısmının İtalyancasını seçme. Doğru cevaptan sonra eserin kısa hikâyesi açılır.
2. **Kelime seçme / eşleştirme:** resimli kartla İtalyanca kelimeyi eşleştirme ve dinleyip doğru kelimeyi seçme.

Sonraki oyun fikirleri (hedef dışı, liste için): harf harf kalıp tamamlama, gruplama (kelimeleri temalara ayırma), İtalyan müziği eşliğinde fiil çekimi ritim oyunu. Oyunlar Unedo'nunkilerin kopyası olmamalı; isimleri ve görselleri bize ait olmalı.

### 4.8 Kelime kartları ve tekrar

- Kart: illüstrasyon (varsa), İtalyanca kelime (artikelle), İngilizce anlam, geçtiği hikâyeden bir örnek cümle, ses.
- Kart kaynakları: oyunda tanıtılan kelimeler, hikâyede "Karta ekle" denenler, sohbette hata yapılanlar.
- Aralıklı tekrar: doğru bilinen kart giderek daha seyrek, yanlış bilinen daha sık gelir. Algoritma uygulayıcıya kalır (SM-2 ya da FSRS uygundur).

### 4.9 Motivasyon

- Günlük seri (streak) ve kaçırılan gün için "seri koruma" hakkı.
- Bölge tamamlayınca o bölgenin **pasaport damgası** ve Giulia'dan kısa bir kutlama. *(2026-12-24: damga, ünite sonu sınavı geçilince verilen **ünite damgası**dır; pasaport ve seyahat günlüğü dili kullanılmaz. Bkz. yeni plan §4.)*
- Kullanıcının seçtiği saatte hatırlatma bildirimi; bildirim metinleri Giulia'nın ağzından.

### 4.10 Gezinme

Alt menüde dört sekme *(önerimiz)*: **Yolculuk** (harita; 2026-12-24'ten sonra "Course": harita müfredatın görsel hâli), **Bugün** (günlük akış), **Kartlar** (tekrar ve kelime listesi), **Ben** (profil, ilerleme, Giulia'nın hafızası, ayarlar).

### 4.11 Görsel dil *(önerimiz; taslak artifact'te gösterildi)*

- "**Afiş gibi dünya, sevimli bir rehber**": bölge, hikâye ve oyun görselleri retro seyahat afişi tarzında (yalnızca görsel üslup; ürün seyahat amaçlı değildir), dokulu illüstrasyonlar; Giulia ise sevimli, stilize bir karakter.
- Renkler: krem kâğıt zemin, mürekkep kahvesi yazı; bölge vurguları terrakota (Roma), zeytin yeşili (Toskana), laguna mavisi (Venedik), limon sarısı (Amalfi/Napoli) vb.
- Yazı tipleri: başlıklarda serif (ör. Fraunces), metinde sans (ör. Inter).
- Kelimeler oyun kartı metaforuyla gösterilir.

### 4.12 Para kazanma *(önerimiz; ürün sahibi henüz karar vermedi)*

> **Yerini aldı (2026-12-24):** Seyahate bağlı "Trip Pass" yoktur; abonelik planları eğitim odaklıdır. Bkz. `docs/superpowers/specs/2026-12-24-gatto-learning-plan.md` §8.

- Ücretsiz: her gün günlük akış (oyun + hikâye + kısa sohbet + tekrar), ilk bölge tamamen açık.
- Ücretli abonelik: sonraki bölgeler, sınırsız serbest sohbet, tüm hikâye arşivi, ayrıntılı geri bildirim.
- Ödeme ekranı değer anında gösterilir (ör. ilk bölgeyi bitirince), Unedo'daki gibi. Learna'daki gibi günlük kotalarla öğrenme yarıda kesilmez.
- Abonelik altyapısı ilk TestFlight sürümünde zorunlu değil; App Store'a çıkmadan önce eklenir.

## 5. İçerik üretim süreci (karma model) *(Ürün sahibi kararı; ayrıntılar önerimiz)*

1. **Planlama:** Editör, bölge ve gün başına tema ile hedef kelime ve kalıpları belirler.
2. **Taslak (yapay zekâ):** Hikâye metni (seviyeye uygun dil katmanıyla), kelime kartları, oyun soruları, sohbet senaryosu ve kültür notları.
3. **Kontrol (ürün sahibi):** Dil doğruluğu, kültürel doğruluk, seviye uygunluğu; gerekirse düzeltme. *(Ürün sahibi kararı: kontrolü kendisi yapacak.)* Öneri: kontrolü kolaylaştırmak için her taslakla birlikte ikinci bir yapay zekâ modelinin bağımsız dil denetimi raporu üretilir (dilbilgisi, doğallık, seviye, kültürel doğruluk). Yayından önce Roma içeriğinden bir örneğin, anadili İtalyanca olan ücretli bir serbest çalışana tek seferlik okutulması tavsiye edilir.
4. **Ses (yapay zekâ):** Giulia'nın sesiyle seslendirme; editör dinleyip onaylar.
5. **Görsel:** Bölge ve hikâye kapakları için afiş tarzı illüstrasyonlar (yapay zekâ ile üretim + tasarımcı rötuşu ya da illüstratör); tablolar için kamu malı görseller.
6. **Yayın:** Onaylanan içerik bir içerik yönetim sistemine (CMS) girer; uygulama içeriği oradan çeker. Uygulama güncellemesi gerekmeden yeni gün ve bölge eklenebilir.

İlk sürüm için içerik hedefi: **Roma bölgesinin tamamı (A0, ~7 gün)**.

**Taslak üretim aracı** *(önerimiz)*: MVP'de tam bir yönetim paneli yapılmaz. Bir gün için hikâye, kartlar, oyun soruları ve sohbet senaryosunu yapay zekâyla taslak olarak üreten bir komut satırı betiği yazılır; çıktı doğrudan CMS'e taslak olarak girer. Editör CMS'de düzenler ve onaylar; onaylanan metin seslendirilir. Panel içinde "üret / düzenle / onayla" akışı sonraki sürüme kalır.

## 6. Teknik yaklaşım *(önerimiz; uygulayıcı gerekçeyle değiştirebilir)*

- **Uygulama:** Flutter (iOS önce, Android sonra). Learna ve Unedo da Flutter kullanıyor.
- **Sunucu:** Firebase (giriş, veritabanı, depolama, bulut fonksiyonları) ya da Supabase. Yapay zekâ anahtarları asla uygulamanın içinde durmaz; tüm AI çağrıları sunucu üzerinden geçer.
- **Yapay zekâ:**
  - Sohbet ve içerik taslağı için bir LLM.
  - Gerçek zamanlı sesli sohbet için düşük gecikmeli bir ses-konuşma çözümü.
  - Giulia'nın sesi için kaliteli bir TTS (ses sentezi).
  - Konuşma tanıma.
  - Sağlayıcı seçimi uygulayıcıya kalır; maliyet ve İtalyanca kalitesi karşılaştırılarak seçilmelidir.
- **İçerik yönetimi:** Editörlerin hikâye, kart ve senaryo girip onaylayabildiği bir headless CMS (ör. Sanity) ya da basit bir yönetim paneli.
- **Abonelik:** RevenueCat (App Store abonelikleri).
- **Analitik:** Günlük akışın hangi adımda bırakıldığını ölçen olay takibi.
- **AI maliyet takibi:** Kullanıcı başına günlük AI maliyeti (sohbet dakikası, LLM, TTS, konuşma tanıma) ölçülür ve bir panelde gösterilir. Ürün sahibi sınırları bu veriye göre koyacak.

## 7. İlk sürüm (MVP) kapsamı *(önerimiz)*

Dahil:
- Giulia ile onboarding sohbeti (seviye testi dahil)
- Harita: Roma açık, diğer bölgeler kilitli ama görünür
- Roma'nın ~7 günlük içeriği
- Günlük akışın dört adımı
- İki oyun tipi
- Dergi tarzı hikâye ekranı (kelimeye dokunma, sesli okuma)
- Giulia ile sesli sohbet (stilize karakter + animasyon + ses)
- Kelime kartları ve aralıklı tekrar
- Seri ve hatırlatma bildirimi
- Hafıza (temel düzeyde)

Hariç: ödeme (App Store'a çıkmadan önce eklenecek), video avatar, diğer bölgeler, sosyal özellikler, Android.

Başarı ölçütü *(önerimiz; 2026-12-24'ten sonra etki ölçütleri için bkz. `docs/superpowers/specs/2026-12-24-gatto-learning-plan.md` §7)*: TestFlight'taki A0 kullanıcıların Roma'nın ilk 3 gününü tamamlama oranı ve günlük akışı bitirme süresi (hedef ≤15 dk).

## 8. Açık sorular (kodlamayı engellemiyor)

1. **Uygulama adı** ve marka (Viaggio bir çalışma adı). App Store'a çıkmadan önce gerekli.
2. **Para kazanma** modeli (§4.12'deki öneri onaylanmadı). Ödeme ekranı eklenmeden önce gerekli.
3. **Kullanıcı başına AI maliyet sınırı:** ilk TestFlight verisiyle belirlenecek.

## 9. Uygulayıcıya bırakılanlar

Klasör ve kod yapısı; durum yönetimi; animasyon aracı (Rive önerilir); aralıklı tekrar algoritması; AI sağlayıcı seçimi (gerekçesiyle); CMS seçimi; ekranların piksel düzeyindeki tasarımı (taslak ekranlar yön verir, birebir hedef değildir); test stratejisi.
