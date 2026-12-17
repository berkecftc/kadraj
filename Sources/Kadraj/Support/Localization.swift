import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, tr

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L("System")
        case .en: return "English"
        case .tr: return "Türkçe"
        }
    }
}

/// Lightweight runtime localization. English text is the key; other languages map from it.
enum L10n {
    static var language: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: SettingsKey.language) ?? AppLanguage.system.rawValue
        let chosen = AppLanguage(rawValue: raw) ?? .system
        guard chosen == .system else { return chosen }
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("tr") ? .tr : .en
    }

    static func string(_ key: String) -> String {
        switch language {
        case .tr: return turkish[key] ?? key
        default: return key
        }
    }

    static let turkish: [String: String] = [
        // Menu bar
        "Capture Area": "Alan Yakala",
        "Capture Previous Area": "Önceki Alanı Yakala",
        "Capture Window": "Pencere Yakala",
        "Capture Fullscreen": "Tam Ekran Yakala",
        "Capture Text (OCR)": "Metin Yakala (OCR)",
        "Record Screen": "Ekranı Kaydet",
        "Record GIF": "GIF Kaydet",
        "Self-Timer (%d s)": "Zamanlayıcı (%d sn)",
        "Open Image to Annotate…": "Düzenlemek İçin Görsel Aç…",
        "Restore Last Closed": "Son Kapatılanı Geri Getir",
        "Hide Desktop Icons": "Masaüstü Simgelerini Gizle",
        "Close All Pinned": "Sabitlenenlerin Hepsini Kapat",
        "Settings…": "Ayarlar…",
        "About Kadraj": "Kadraj Hakkında",
        "Quit Kadraj": "Kadraj'dan Çık",
        "Hide Kadraj": "Kadraj'ı Gizle",
        "Stop recording": "Kaydı durdur",
        "Edit": "Düzen",
        "Undo": "Geri Al",
        "Redo": "Yinele",
        "Cut": "Kes",
        "Copy": "Kopyala",
        "Paste": "Yapıştır",
        "Select All": "Tümünü Seç",
        "Window": "Pencere",
        "Minimize": "Küçült",
        "Close": "Kapat",

        // Capture
        "Capturing in %d…": "%d sn içinde yakalanıyor…",
        "Select text to copy": "Kopyalanacak metni seçin",
        "Click a window": "Bir pencereye tıklayın",
        "Space: area mode": "Space: alan modu",
        "Drag to select": "Seçmek için sürükleyin",
        "Space: window": "Space: pencere",
        "Return: full screen": "Return: tam ekran",
        "Esc to cancel": "Esc: iptal",
        "Drag to select GIF area": "GIF alanını seçmek için sürükleyin",
        "Drag to select recording area": "Kayıt alanını seçmek için sürükleyin",
        "Capture failed": "Yakalama başarısız oldu",
        "No text found": "Metin bulunamadı",
        "Copied %d characters": "%d karakter kopyalandı",
        "Copied to clipboard": "Panoya kopyalandı",
        "Saved to %@": "%@ klasörüne kaydedildi",
        "Saved %@": "%@ kaydedildi",
        "Could not save": "Kaydedilemedi",
        "Could not save: %@": "Kaydedilemedi: %@",
        "Recording failed": "Kayıt başarısız oldu",
        "Could not start recording": "Kayıt başlatılamadı",
        "Creating GIF…": "GIF oluşturuluyor…",
        "GIF export failed": "GIF oluşturulamadı",
        "Recording starts in %d…": "Kayıt %d sn içinde başlıyor…",
        "Recording": "Kayıt",
        "Could not open image": "Görsel açılamadı",

        // Permissions
        "Screen Recording permission required": "Ekran Kaydı izni gerekli",
        "Kadraj needs permission to capture your screen.\n\nOpen System Settings → Privacy & Security → Screen & System Audio Recording, turn on Kadraj, then quit and reopen the app.":
            "Kadraj'ın ekranınızı yakalayabilmesi için izin gerekiyor.\n\nSistem Ayarları → Gizlilik ve Güvenlik → Ekran ve Sistem Sesi Kaydı bölümünden Kadraj'ı açın, ardından uygulamayı kapatıp yeniden başlatın.",
        "Open System Settings": "Sistem Ayarları'nı Aç",
        "Cancel": "Vazgeç",

        // Quick Access & pin
        "Save": "Kaydet",
        "Annotate": "Düzenle",
        "Pin to screen": "Ekrana sabitle",
        "Convert to GIF": "GIF'e dönüştür",
        "Open": "Aç",
        "Show in Finder": "Finder'da göster",
        "Video": "Video",
        "GIF": "GIF",
        "Opacity": "Opaklık",
        "Scroll to resize · ⌥ scroll for opacity · double-click or Esc to close":
            "Boyut için kaydırın · opaklık için ⌥ + kaydırın · kapatmak için çift tıklayın veya Esc",

        // Editor
        "Select": "Seç",
        "Arrow": "Ok",
        "Line": "Çizgi",
        "Rectangle": "Dikdörtgen",
        "Ellipse": "Elips",
        "Pen": "Kalem",
        "Highlighter": "Fosforlu Kalem",
        "Text": "Metin",
        "Counter": "Numara",
        "Pixelate": "Pikselleştir",
        "Blur": "Bulanıklaştır",
        "Crop": "Kırp",
        "Undo (⌘Z)": "Geri Al (⌘Z)",
        "Redo (⇧⌘Z)": "Yinele (⇧⌘Z)",
        "Custom color": "Özel renk",
        "Fill shapes": "Şekilleri doldur",
        "Pin to screen (⇧⌘P)": "Ekrana sabitle (⇧⌘P)",
        "Copy (⌘C)": "Kopyala (⌘C)",
        "Save (⌘S) · Save As… (⌥⌘S)": "Kaydet (⌘S) · Farklı Kaydet… (⌥⌘S)",
        "Save As…": "Farklı Kaydet…",
        "Share": "Paylaş",
        "Background": "Arka Plan",
        "Add a background, padding and shadow": "Arka plan, kenar boşluğu ve gölge ekle",
        "Padding": "Kenar boşluğu",
        "Corner radius": "Köşe yuvarlaklığı",
        "Shadow": "Gölge",
        "Sunset": "Gün Batımı",
        "Candy": "Şeker",
        "Grape": "Üzüm",
        "Ocean": "Okyanus",
        "Sky": "Gökyüzü",
        "Mint": "Nane",
        "Peach": "Şeftali",
        "Dusk": "Alacakaranlık",
        "Graphite": "Grafit",
        "Paper": "Kağıt",

        // Settings
        "Kadraj Settings": "Kadraj Ayarları",
        "General": "Genel",
        "Capture": "Yakalama",
        "Editor": "Editör",
        "Shortcuts": "Kısayollar",
        "System": "Sistem",
        "Language & appearance": "Dil ve görünüm",
        "Language": "Dil",
        "Menu bar icon": "Menü çubuğu simgesi",
        "Show icon in menu bar": "Menü çubuğunda simgeyi göster",
        "When hidden, shortcuts keep working. Open Kadraj again from Applications to reach settings. You can also hold ⌘ and drag the icon out of the menu bar.": "Gizliyken kısayollar çalışmaya devam eder. Ayarlara ulaşmak için Kadraj'ı Uygulamalar klasöründen yeniden açın. Simgeyi ⌘ tuşuna basılı tutup menü çubuğundan dışarı sürükleyerek de kaldırabilirsiniz.",
        "Menu bar icon hidden. Open Kadraj again to show settings.": "Menü çubuğu simgesi gizlendi. Ayarlar için Kadraj'ı yeniden açın.",
        "After capture": "Yakaladıktan sonra",
        "Show Quick Access overlay": "Hızlı Erişim kartını göster",
        "Open editor right away": "Editörü hemen aç",
        "Copy to clipboard": "Panoya kopyala",
        "Save to folder automatically": "Klasöre otomatik kaydet",
        "Play capture sound": "Yakalama sesini çal",
        "Quick Access overlay": "Hızlı Erişim kartı",
        "Position": "Konum",
        "Bottom left": "Sol alt",
        "Bottom right": "Sağ alt",
        "Top left": "Sol üst",
        "Top right": "Sağ üst",
        "Size": "Boyut",
        "Small": "Küçük",
        "Medium": "Orta",
        "Large": "Büyük",
        "Close automatically": "Otomatik kapat",
        "Never": "Asla",
        "After %d seconds": "%d saniye sonra",
        "Saving": "Kaydetme",
        "Save location": "Kayıt konumu",
        "Choose…": "Seç…",
        "File name prefix": "Dosya adı öneki",
        "Example: %@": "Örnek: %@",
        "Image format": "Görsel biçimi",
        "JPEG quality": "JPEG kalitesi",
        "Startup": "Başlangıç",
        "Launch at login": "Oturum açılınca başlat",
        "Area selection": "Alan seçimi",
        "Freeze screen while selecting": "Seçim sırasında ekranı dondur",
        "Show magnifier": "Büyüteci göster",
        "Show crosshair lines": "Artı çizgilerini göster",
        "Show keyboard hints": "Klavye ipuçlarını göster",
        "Dim background": "Arka planı karart",
        "Window capture": "Pencere yakalama",
        "Include window shadow": "Pencere gölgesini dahil et",
        "Desktop": "Masaüstü",
        "Hide desktop icons while capturing": "Yakalarken masaüstü simgelerini gizle",
        "Self-timer": "Zamanlayıcı",
        "Delay": "Gecikme",
        "%d seconds": "%d saniye",
        "Tip: while selecting an area press Space to switch to window capture, Return to capture the whole screen and hold Shift for a square selection.":
            "İpucu: Alan seçerken Space ile pencere yakalamaya geçin, Return ile tüm ekranı yakalayın, kare seçim için Shift'e basılı tutun.",
        "New annotations": "Yeni çizimler",
        "Default color": "Varsayılan renk",
        "Line width": "Çizgi kalınlığı",
        "Text size": "Yazı boyutu",
        "Background by default": "Varsayılan olarak arka plan ekle",
        "Background style": "Arka plan stili",
        "Window appearance": "Pencere görünümü",
        "Light": "Açık",
        "Dark": "Koyu",
        "Frame rate": "Kare hızı",
        "Show mouse cursor": "Fare imlecini göster",
        "Record system audio": "Sistem sesini kaydet",
        "Countdown before recording": "Kayıttan önce geri sayım",
        "Off": "Kapalı",
        "Maximum width": "Maksimum genişlik",
        "Click the menu bar icon or press the recording shortcut again to stop.":
            "Durdurmak için menü çubuğu simgesine tıklayın veya kayıt kısayoluna tekrar basın.",
        "Global shortcuts": "Genel kısayollar",
        "Click a shortcut and press a new key combination. It must include ⌘, ⌥ or ⌃. Press Esc to cancel.":
            "Bir kısayola tıklayıp yeni tuş birleşimine basın. ⌘, ⌥ veya ⌃ içermelidir. İptal için Esc.",
        "Press keys…": "Tuşlara basın…",
        "None": "Yok",
        "Restore default": "Varsayılana dön",
        "Remove shortcut": "Kısayolu kaldır",
        "Reset all settings": "Tüm ayarları sıfırla",
        "Reset all settings to their defaults?": "Tüm ayarlar varsayılan değerlere dönsün mü?",
        "Shortcuts and the save location are reset too.": "Kısayollar ve kayıt konumu da sıfırlanır.",
        "Reset": "Sıfırla",
    ]
}

/// Localized string for `key` (English text).
func L(_ key: String) -> String { L10n.string(key) }

/// Localized format string with arguments, e.g. `L("Copied %d characters", 12)`.
func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L10n.string(key), arguments: args)
}
