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
