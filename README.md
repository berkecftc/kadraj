<p align="center">
  <img src="docs/icon.png" width="128" alt="Kadraj icon">
</p>

<h1 align="center">Kadraj</h1>

<p align="center">
  macOS için hızlı, yerel ve açık kaynak ekran görüntüsü, not ekleme ve ekran kaydı aracı.<br>
  <em>A fast, native, open-source screenshot, annotation and screen recording tool for macOS.</em>
</p>

<p align="center">
  <img src="docs/editor.jpg" width="720" alt="Kadraj editor">
</p>

---

## Özellikler

### Yakalama
- **Alan yakalama**: Ekran dondurulur. Artı imleci, piksel büyüteci, koordinatlar ve canlı boyut etiketi gösterilir. `Shift` ile kare seçilir.
- **Pencere yakalama**: Pencerenin üzerine gelip tıklayın. İsterseniz pencere gölgesi de dahil edilir. Alan modunda `Space` tuşu pencere moduna geçirir.
- **Tam ekran** yakalama (seçim sırasında `Return`).
- **Önceki alanı tekrar yakala**: Aynı bölgeyi tek kısayolla yeniden yakalar.
- **Zamanlayıcı**: 5 saniye sonra tam ekran yakalar.
- **Metin yakalama (OCR)**: Bir alan seçin, içindeki metin panoya kopyalanır. Apple Vision kullanılır ve Türkçe ile İngilizce desteklenir.
- **Masaüstü simgelerini gizleme**: Simgeler duvar kağıdıyla örtülür, Finder ayarlarına dokunulmaz.

### Hızlı Erişim Kartı
Her yakalamadan sonra sol altta küçük bir önizleme kartı çıkar:
- **Kopyala**, **Kaydet**, **Not ekle**, **Ekrana sabitle**, **Finder'da göster**
- Kartı sürükleyip doğrudan Finder'a, Slack'e, Mail'e veya istediğiniz uygulamaya bırakabilirsiniz.
- Çift tıklamak editörü açar. Kart otomatik kapanabilir ve kapatılan son kart geri getirilebilir.

### Not Ekleme Editörü
- **Ok**, **çizgi**, **dikdörtgen**, **elips** (içi dolu ya da boş), **kalem**, **fosforlu kalem**
- **Metin**, **numaralı adım işaretleri** (1, 2, 3…)
- **Pikselleştirme** ve **bulanıklaştırma** ile hassas bilgileri gizleme
- **Kırpma**
- **Arka plan**: Degrade arka plan, kenar boşluğu, yuvarlak köşe ve gölge eklenerek paylaşıma hazır görseller oluşturulur.
- Seçme ve taşıma, ok tuşlarıyla kaydırma, renk ve kalınlık değiştirme, sınırsız geri al ve yinele
- Kopyala, Kaydet, Farklı Kaydet, Paylaş, Sabitle
- Finder'dan herhangi bir görseli "Birlikte Aç → Kadraj" ile düzenleyebilirsiniz.

### Ekrana Sabitleme
Görüntü her pencerenin üstünde durur. Kaydırarak boyutu, `⌥` ile kaydırarak opaklığı değiştirebilirsiniz. Çift tıklamak ya da `Esc` kartı kapatır.

### Ekran Kaydı
- Seçili alanı veya tüm ekranı **MP4** olarak kaydeder (H.264 ya da çok yüksek çözünürlükte HEVC).
- **GIF kaydı** yapılabilir, kaydedilmiş bir video da sonradan tek tıkla GIF'e çevrilebilir.
- İsteğe bağlı sistem sesi ve imleç gösterimi vardır, kare hızı 24/30/60 fps seçilebilir.
- Kayıt sürerken menü çubuğunda süre görünür. Durdurmak için simgeye tıklamanız yeterlidir.

## Dil ve Özelleştirme

Kadraj **Türkçe** ve **İngilizce** kullanılabilir. **Ayarlar → Genel → Dil** bölümünden *Sistem*, *English* veya *Türkçe* seçin; uygulama yeniden başlatmadan dil değişir.

Ayarlar penceresinde özelleştirebileceğiniz başlıca seçenekler:

| Sekme | Seçenekler |
|---|---|
| **Genel** | Dil, menü çubuğu simgesini gösterme/gizleme ve simge seçimi, yakalamadan sonra ne olacağı (hızlı erişim kartı, editörü hemen aç, panoya kopyala, otomatik kaydet, ses), hızlı erişim kartının konumu (4 köşe), boyutu ve otomatik kapanma süresi, kayıt klasörü, dosya adı öneki, PNG/JPEG ve JPEG kalitesi, oturum açılınca başlatma, tüm ayarları sıfırlama |
| **Yakalama** | Ekranı dondurma, büyüteç, artı çizgileri, klavye ipuçları, arka plan karartma oranı, pencere gölgesi, zamanlayıcı süresi (3/5/10 sn), yakalarken masaüstü simgelerini gizleme |
| **Editör** | Varsayılan renk, çizgi kalınlığı ve yazı boyutu, varsayılan arka plan ve stili, pencere görünümü (sistem, açık, koyu) |
| **Kayıt** | Kare hızı, imleç, sistem sesi, kayıt öncesi geri sayım, GIF kare hızı ve genişliği |
| **Kısayollar** | Bütün genel kısayollar değiştirilebilir veya kapatılabilir |

Menü çubuğu simgesini **Ayarlar → Genel → Menü çubuğunda simgeyi göster** seçeneğiyle gizleyebilir ya da ⌘ tuşuna basılı tutup simgeyi menü çubuğundan dışarı sürükleyebilirsiniz. Simge gizliyken kısayollar çalışmaya devam eder; ayarlara ulaşmak için Kadraj'ı Uygulamalar klasöründen yeniden açın. Kayıt sırasında simge, kaydı durdurabilmeniz için her zaman görünür.

## Kısayollar

| İşlem | Varsayılan |
|---|---|
| Metin yakala (OCR) | `⌥⇧2` |
| Tam ekran | `⌥⇧3` |
| Alan yakala | `⇧⌘S` |
| Pencere yakala | `⌥⇧5` |
| Ekran kaydı (başlat/durdur) | `⌥⇧6` |
| GIF kaydı (başlat/durdur) | `⌥⇧7` |
| Önceki alanı yakala | `⌥⇧8` |

Bu kısayollar **Ayarlar → Kısayollar** bölümünden değiştirilebilir.

> `⇧⌘S` sistem genelinde kayıtlı olduğundan diğer uygulamalardaki "Farklı Kaydet" kısayolunun yerine geçer. İstemiyorsanız Kısayollar sekmesinden değiştirebilirsiniz.

**Editör kısayolları:** `V` seç · `A` ok · `L` çizgi · `R` dikdörtgen · `O` elips · `P` kalem · `H` fosforlu kalem · `T` metin · `N` numara · `X` pikselleştir · `B` bulanıklaştır · `C` kırp · `⌘Z` / `⇧⌘Z` geri al / yinele · `⌘C` kopyala · `⌘S` kaydet · `⌥⌘S` farklı kaydet · `⇧⌘P` sabitle · `⌫` sil

## Kurulum

Gereksinimler: **macOS 14 Sonoma veya üstü** ve **Xcode 16+** (ya da Swift 5.10+ komut satırı araçları).

```bash
git clone https://github.com/berkecftc/kadraj.git
cd kadraj
./scripts/build.sh --install   # build/Kadraj.app oluşturur ve /Applications'a kopyalar
open /Applications/Kadraj.app
```

Yalnızca derlemek için `./scripts/build.sh` yeterlidir. Hem Apple Silicon hem Intel'de çalışan evrensel bir derleme için `UNIVERSAL=1 ./scripts/build.sh` kullanın.

### İzinler
İlk yakalamada macOS **Ekran ve Sistem Sesi Kaydı** izni ister:
**Sistem Ayarları → Gizlilik ve Güvenlik → Ekran ve Sistem Sesi Kaydı → Kadraj**'ı açın, ardından uygulamayı kapatıp yeniden başlatın.

### Kalıcı izin için yerel imzalama (önerilir)
Ad-hoc imzalanan her yeni derleme macOS'a farklı bir uygulama gibi görünür ve izni yeniden ister. Bunu önlemek için kurulumdan önce bir kez çalıştırın:

```bash
./scripts/create-signing-cert.sh
```

Bu komut anahtar zincirinize yalnızca bu Mac'te kullanılan **Kadraj Local Signing** adlı bir sertifika ekler. `build.sh` bu sertifikayı bulursa her derlemeyi onunla imzalar, böylece verdiğiniz izin sonraki derlemelerde de geçerli kalır. Sertifikayı istediğiniz zaman Anahtar Zinciri Erişimi'nden silebilirsiniz; silerseniz betik yeniden ad-hoc imzalamaya döner.

## Geliştirme

```bash
swift build        # hata ayıklama derlemesi
swift test         # birim testleri (çizim, kırpma, geri alma, OCR…)
./scripts/make_icon.sh   # uygulama simgesini yeniden üretir
```

### Proje yapısı

```
Sources/Kadraj/
├── App/            # Uygulama yaşam döngüsü, menü çubuğu
├── Capture/        # ScreenCaptureKit, seçim ekranı, OCR, masaüstü gizleme
├── QuickAccess/    # Yakalama sonrası kartlar, sabitlenen pencereler
├── Editor/         # Not ekleme modeli, çizim motoru, tuval, editör penceresi
├── Recording/      # Ekran kaydı (AVAssetWriter) ve GIF dönüştürücü
├── SettingsUI/     # Ayarlar penceresi ve kısayol kaydedici
└── Support/        # Ayarlar, kısayollar, dosya ve pano yardımcıları
```

Kullanılan teknolojiler: Swift, AppKit, SwiftUI, ScreenCaptureKit, Vision, AVFoundation, Core Image ve Carbon global kısayolları. Harici bağımlılık yoktur.

## Yol Haritası
- [ ] Kaydırmalı (scrolling) yakalama
- [ ] Yakalama geçmişi
- [ ] Mikrofon ve kamera ile kayıt
- [ ] Bulut yükleme ve paylaşım bağlantısı

## Lisans
[MIT](LICENSE)
