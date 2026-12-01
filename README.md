# MotoBros

Motorcular için radar, rota, garaj, akış ve pazar özellikleri olan Flutter
uygulaması. Uygulama Flutter + Riverpod + GoRouter, backend tarafı Supabase
üzerine kurulu.

## Mevcut durum

- Koyu tema, karşılama ve e-posta ile giriş/kayıt ekranları
- Beş sekmeli ana uygulama kabuğu
- Supabase Auth, sürücü profili, takip, herkese açık gönderi, fotoğraflı story
  (24 saat), beğeni ve yorum akışları
- MapLibre radar haritası; konumu isteğe bağlı bulma, haritadan durak ekleme,
  yakındaki durakları görme ve 1–5 puan/değerlendirme
- Haritadan nokta seçerek rota çizme, herkese açık yayınlama, akışta paylaşma
  ve rotayı kaydetme
- Garaja katalogdan motosiklet ekleme/çıkarma; pazar ilanı yayınlama, filtreleme
  ve satıcıyla Realtime sohbet; motosiklet ilanlarında marka/model, yıl ve
  kilometre bilgileri
- Supabase tabloları için RLS politikaları ve örnek katalog verileri

## Geliştirme planı

### Pazar: motosiklet ve ekipman ilanları

- [x] **Veritabanı:** Kategori, marka/model kataloğu, ilan detayları ve ilan
  medyası için mevcut tabloları kullan. Yıl/km doğrulamaları ve motosiklet
  filtre indeksi `20261128150000_market_motorcycle_listing_validation.sql`
  migration'ında eklendi.
- [x] **Backend:** İlanları kategori/marka/model/başlığa göre getir; motosiklet
  ilanı açarken marka-model eşleşmesini ve yıl/km değerlerini doğrula.
- [x] **Frontend:** Pazar akışında arama ve kategori filtreleri; motosiklet
  ilanı formunda marka, model, yıl ve kilometre alanları; ilan kartında motor
  bilgileri.
- [ ] **Sonraki:** İlan fotoğrafı yükleme ve ilan detay ekranı. Bunun için
  `listing_media`, `media_assets` ve `media` Storage altyapısını bağla; satıcı
  ilanı düzenleme/satıldı durumuna alma akışını ekle.
- [ ] **Daha sonra:** Alıcı-satıcı işlem durumları ve değerlendirme akışı.
  Ödeme/checkout bu kapsamda değildir; pazar şimdilik satıcıyla doğrudan sohbet
  üzerinden işler.

Story ve kayıtlı rota tabloları ile pazar doğrulama migration'ları dahil tüm
migration'ları Supabase projesine uygulamak için proje kökünde:

```powershell
supabase login
supabase link --project-ref <project-ref>
supabase db push
```

Katalogların ilk kurulumunda `supabase/seed.sql` dosyasını Supabase Dashboard'daki
SQL Editor'de bir kez çalıştır. Var olan bir projede bu dosyayı tekrar çalıştırma.

Harita stili OpenFreeMap üzerinden yüklenir. Harita kutuları sağlayıcıya istek
gönderdiğinden görünen harita bölgesi bu isteklerden anlaşılabilir. Canlı sürücü
konumu paylaşımı henüz etkin değildir.

## Çalıştırma

```powershell
flutter pub get
flutter run --dart-define=SUPABASE_URL=<supabase-url> --dart-define=SUPABASE_PUBLISHABLE_KEY=<supabase-publishable-key>
```

Supabase bağlantısı olmadan da karşılama ekranı açılır; gerçek giriş ve
özellikler için kendi Supabase projenin URL'si ve publishable key'i gerekir.
Eski anon JWT anahtarı da `SUPABASE_ANON_KEY` ile kullanılabilir. Tüm
migration'ları, seed verilerini ve Storage `media` bucket'ını
Supabase projesine uygulamadan uygulamadaki backend özellikleri çalışmaz.
Uygulamayı başlatırken URL ve anahtarı `--dart-define` ile ver; örnek değerler
gerçek Supabase projesine bağlanmaz.
