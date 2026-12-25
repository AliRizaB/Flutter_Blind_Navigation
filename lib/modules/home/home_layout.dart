/// Ana ekranın denenebilir düzenleri. Hangisinin görme engelli kullanıcıya
/// uygun olduğuna sahada karar verilecek; geliştirici ekranından seçilir ve
/// kaydedilir. Hepsi aynı [HomeController]'ı kullanır; adım ekranı (büyük
/// Önceki/Sonraki düğmeleri) üçünde de aynıdır.
enum HomeLayout {
  /// A: v8'e kadarki kaydırılan ekran (NFC ayrıntıları, rota listesi).
  classic(
    'A · Klasik',
    'Kaydırılan ekran: mikrofon, NFC ayrıntıları ve tüm rota listesi.',
  ),

  /// B: kaydırma yok; ortada büyük mikrofon, altta seçimler için sabit alan.
  bigMic(
    'B · Büyük mikrofon',
    'Tek sayfa, kaydırma yok. Ortada büyük mikrofon; seçim düğmeleri '
        '(evet/hayır, merdiven/asansör) altta sabit bir alanda çıkar.',
  ),

  /// C: kaydırma yok; ekran dört büyük düğmeye bölünür, seçimler açılır
  /// pencerede.
  quadrants(
    'C · Dört düğme',
    'Tek sayfa, ekran dört büyük düğme: Konuş, Tekrar et, Neredeyim, Yer '
        'listesi. Seçimler ekranı kaplayan bir pencerede çıkar.',
  );

  final String label;
  final String description;

  const HomeLayout(this.label, this.description);

  /// Kayıtlı addan düzen; bilinmiyorsa [classic].
  static HomeLayout fromName(String? name) =>
      values.where((l) => l.name == name).firstOrNull ?? classic;
}

/// Ekranların sesli tanıtımı (adım ekranı, hedef ve konum listeleri);
/// geliştirici ekranından seçilir ve kaydedilir. Sahada hangisinin yeterli
/// olduğu denenecek.
enum ScreenDescription {
  /// İlk yolculukta adım ekranı tam, sonrakilerde kısa; listeler tam.
  normal(
    'Normal',
    'Adım ekranı ilk yolculukta tam, sonra "Adım ekranı açıldı."; listeler '
        'nasıl seçileceğini anlatır.',
  ),

  /// Her zaman kısa: "Adım ekranı açıldı.", "Hedef listesi, N yer."
  short(
    'Kısa',
    'Her zaman tek cümle: "Adım ekranı açıldı.", "Hedef listesi, N yer."',
  ),

  /// Hiç tanıtılmaz; yalnızca adım sayısı ve adım okunur.
  off(
    'Tanıtma',
    'Ekranlar tanıtılmaz; yolculukta adım sayısı ve 1. adım okunur.',
  );

  final String label;
  final String description;

  const ScreenDescription(this.label, this.description);

  /// Kayıtlı addan seçenek; bilinmiyorsa [normal].
  static ScreenDescription fromName(String? name) =>
      values.where((d) => d.name == name).firstOrNull ?? normal;
}
