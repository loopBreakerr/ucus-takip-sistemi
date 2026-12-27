# Uçuş Takip mobil

Flutter ile geliştirilen Android uygulaması, web ile ortak .NET API ve PostgreSQL veri katmanını kullanır. Uçuş arama, canlı uçak haritası, kişisel uçuş listesi, hedef fiyat alarmları ve uygulama içi bildirimler sunar.

## Kurulum

- Flutter SDK (Dart 3.13.5 veya üzeri, `pubspec.yaml` ile uyumlu), Android Studio, Android SDK ve bir Android emülatörü.
- API için .NET 10 SDK, PostgreSQL ve `dotnet-ef` 10.x.
- Veritabanı, migration, JWT anahtarı, isteğe bağlı yönetici hesabı ve SerpApi yapılandırması için [kurulum kılavuzunu](../docs/kurulum.md) izle.

## Çalıştırma

Repo kökünden API'yi HTTP profiliyle başlat:

```bash
dotnet run --project api/UcusTakip.Api.csproj --launch-profile http
```

Android Studio Device Manager'dan emülatörü başlat. Başka bir terminalde repo kökünden:

```bash
cd mobile
flutter pub get
flutter devices
flutter run -d emulator-5554
```

Emülatör kimliği farklıysa `flutter devices` çıktısındaki kimliği kullan. Android Studio üzerinden de `mobile/` klasörünü açıp Run ile başlatabilirsin.

Projede Android Gradle Plugin (AGP) 9.1.1 kullanılır; `flutter run` ve `flutter build apk --debug` ek bir bayrak gerektirmeden çalışır. Flutter 3.50.2 ve 3.47.6 ile denendi.

Varsayılan API adresi Android emülatöründe `http://10.0.2.2:5199`, tarayıcı önizlemesinde `http://localhost:5199` adresidir. Farklı bir sunucu için:

```bash
flutter run --dart-define=API_BASE_URL=https://api.example.com
```

Yerel HTTP erişimi yalnızca Android debug yapılandırmasında `10.0.2.2`, `localhost` ve `127.0.0.1` için açıktır. Uzak sunucu veya release için geçerli sertifikalı HTTPS kullan. Android manifest değişikliklerinden sonra uygulamayı yeniden başlat.

### Tarayıcı önizlemesi

API HTTP profiliyle çalışırken `mobile/` klasöründe:

```bash
flutter run -d web-server --web-hostname localhost --web-port 7357
```

Tarayıcıda <http://localhost:7357> adresini aç. API'nin Development CORS ayarı bu adrese izin verir.

## Ekranlar

| Ekran | Özellikler |
|---|---|
| Uçuş Ara | Rota ve tarihe göre arama, sonuç kaynağı (SerpApi, önbellek veya simülasyon), canlı mini harita. |
| Sefer Detayı | Uçuş saatleri, fiyat, süre ve Uçuşlarım listesine kaydetme. |
| Canlı Harita | ADSB.lol üzerinden yakındaki uçaklar, irtifa göstergesi, kayıtlı seferden canlı takip; tam ekran haritada çağrı koduyla arama (bulunan uçağın ayrıntısı açılır). |
| Uçuşlarım | Kaydedilen seferler, listeden çıkarma, canlı takip, sefer kartında USD cinsinden hedef fiyatla alarm kurma ve kaldırma, alarmın yanında son kontrol edilen fiyat. |
| Bildirimler | Okunmamış bildirim sayısı rozeti, tek tek veya tümünü okundu işaretleme ve listeyi yenileme. |
| Hesabım | Kayıt, giriş ve çıkış, rol bilgisi, geçici hesap kilidi (HTTP 423) mesajı. |
| Yönetici | Kullanıcı ve rol listesi, alarm kontrolünü elle çalıştırma, sahte fiyat ekleme ve kaldırma. |

Uçuş arama ziyaretçiye açıktır. Kişisel liste, alarmlar ve bildirimler için giriş gerekir. Hedef fiyata ulaşıldığında API uygulama içi bildirim üretir. Alt gezinmedeki okunmamış bildirim rozeti uygulama açıkken 30 saniyede bir yenilenir. Bu yenilemede okunmamış sayı artmışsa "Yeni bildirim var" uyarısı (SnackBar) çıkar; "Aç" eylemi Bildirimler sekmesine götürür. İlk yüklemede, giriş ve çıkışta ve sayı aynı kaldığında ya da azaldığında uyarı çıkmaz. Uygulama arka plandayken veya kapalıyken uyarı yoktur. Telefona sistem düzeyinde anlık bildirim (push, FCM) bulunmaz.

## Kullanılan paketler

- `http`: ortak API'ye HTTP istekleri.
- `flutter_secure_storage`: JWT oturum bilgisini saklama.
- `flutter_map`, `latlong2`: harita ve koordinatlar.
- `url_launcher`: harita veri kaynaklarının bağlantılarını açma.

## Kontrol

```bash
flutter analyze
flutter test
flutter build apk --debug
```

`flutter test`, 5 dosyadaki 32 testi çalıştırır.

Uçuş alarmı ve bildirimlerin uçtan uca örnek kullanımı için [demo senaryosuna](../docs/demo-senaryosu.md) bak.
