# Kurulum ve çalıştırma kılavuzu

Bu belge, projeyi boş bir bilgisayarda ayağa kaldırmak için gereken adımları anlatır. Adımlar 19.12.2026'da depoyu temiz bir klasöre klonlayıp ayrı bir test veritabanıyla uygulanarak denenmiştir (migration, API, web, duman testi 177/177, `flutter analyze`, `flutter test` 23/23 ve `flutter build apk --debug`). 27.12.2026'da temiz klonda yeniden denendi: derleme (0 uyarı), migration, API, web, duman testi 177/177, `flutter analyze`, `flutter test` 23/23 ve bayraksız `flutter build apk --debug`. "Denenmedi" notu taşıyan yerler ayrıca belirtilmiştir.

Proje: ASP.NET Core API (`api/`), ASP.NET Core MVC web (`web/`), ortak veri katmanı (`data/`), Flutter Android uygulaması (`mobile/`), PostgreSQL. Genel tanıtım için [README](../README.md).

> **Gizli bilgiler repoya girmez.** Bu belgedeki değerler örnektir. Gerçek parola, anahtar ve bağlantı dizesi yalnızca kendi bilgisayarındaki user-secrets'ta durur.

## 1. Gereksinimler

| Yazılım | Sürüm | Not |
|---|---|---|
| Git | herhangi | |
| .NET SDK | **10.0.x** (10.0.401 ile denendi) | Projeler `net10.0` hedefler; SDK ASP.NET Core çalışma zamanını da getirir |
| PostgreSQL | 18.6 ile denendi | Yerel sunucu, varsayılan port 5432. Kullanıcının veritabanı oluşturma yetkisi (`CREATEDB`) olmalı ya da veritabanı elle açılmalı |
| dotnet-ef aracı | **10.x** | Repoda araç manifesti yok, elle kurulur (aşağıda) |
| PowerShell | 5.1 veya üstü | Yalnızca `docs/test/smoke-test.ps1` için (Windows) |
| Flutter | 3.50.2 (Dart 3.14.2) ile denendi | `pubspec.yaml` Dart `^3.13.5` ister. Yalnızca mobil için |
| Android Studio + Android SDK | SDK 36, build-tools 36.0.0, platform 37 ile denendi | Emülatör (Device Manager) ve JDK Android Studio ile gelir |
| JDK | 17 veya üstü | Projenin Java hedefi 17; denemede Android Studio'nun JBR'si (25) kullanıldı. Gradle 9.3.1, Android Gradle Plugin 9.1.1, Kotlin 2.4.0 (wrapper kendisi indirir) |

Araçları kontrol et:

```powershell
dotnet --version
dotnet ef --version
psql --version
flutter --version
```

`dotnet-ef` yoksa ya da 9.x ise:

```powershell
dotnet tool install --global dotnet-ef --version 10.*
```

Kuruluysa güncellemek için `dotnet tool update --global dotnet-ef`. "Araç sürümü çalışma zamanından eski" uyarısı zararsızdır.

HTTPS geliştirme sertifikasını bir kez güvenilir yap (web, API'ye `https://localhost:7114` ile bağlanır):

```powershell
dotnet dev-certs https --trust
```

## 2. Depoyu al

```powershell
git clone https://github.com/loopBreakerr/ucus-takip-sistemi
cd ucus-takip-sistemi
dotnet build UcusTakip.sln
```

Derleme uyarısız tamamlanmalıdır. İleride `NU1902` / `NU1903` ("bilinen güvenlik açığı") uyarısı görünürse bu bir bağımlılık bildirimidir ve derlemeyi durdurmaz; ilgili paketin düzeltilmiş yama sürümüne çıkın.

## 3. Veritabanı

Veritabanı şeması migration'larla oluşur (`data/Migrations`, şu an 5 migration). **Veritabanını elle açmak gerekmez:** kullanıcı `CREATEDB` yetkisine sahipse aşağıdaki komut veritabanını da oluşturur. Önce bağlantı dizesi tanımlanmış olmalıdır (bölüm 4).

```powershell
dotnet ef database update --project data --startup-project api
```

Beklenen sonuç: "Done." ve 16 tablo ile `__EFMigrationsHistory` (7 Identity tablosu, `Flights`, `UserFlights`, `PriceAlerts`, `PriceHistory`, `PriceOverrides`, `Notifications`, `SearchCache`, `ApiUsage`, `Aircraft`). Başta bir kez "veritabanına bağlanılamadı" benzeri `fail:` satırı görünebilir; veritabanı henüz yokken olağandır, ardından oluşturulur.

Başkası yeni migration eklediyse `git pull` sonrasında aynı komutu yeniden çalıştır; yoksa web ve API "veritabanına ulaşılamıyor" ya da "relation does not exist" hatası verir.

**Roller ve yönetici hesabı** migration ile değil, **API her açıldığında** oluşur: `Admin` ve `User` rolleri yoksa eklenir; `Admin:Email` ve `Admin:Password` ayarları tanımlıysa ve o e-postayla kullanıcı yoksa yönetici hesabı açılır (günlükte "Yönetici hesabı oluşturuldu"). Hesap zaten varsa parolası değiştirilmez. Bu yüzden migration'dan sonra API'yi en az bir kez çalıştır.

## 4. Gizli ayarlar (user-secrets)

API ve web ayrı user-secrets depolarını kullanır (her projenin `UserSecretsId` değeri `.csproj` içindedir); iki projeye de bağlantı dizesi girilmelidir. Aynı bilgisayardaki deponun her kopyası aynı `UserSecretsId` değerini taşıdığı için **aynı secret deposunu paylaşır**: ikinci bir klonda `user-secrets set` yapmak ilk kopyanın ayarlarını da değiştirir (denemeyi ayrı veritabanıyla yapacaksan klondaki `UserSecretsId` değerini geçici olarak değiştir). Değerler Windows'ta `%APPDATA%\Microsoft\UserSecrets\<id>\secrets.json` içinde, repo dışında durur. User-secrets yalnızca `Development` ortamında okunur; `launchSettings.json` profilleri bunu kendisi ayarlar.

Ayar komutu:

```powershell
dotnet user-secrets set "Anahtar:Adı" "değer" --project api
```

### API (`--project api`)

| Anahtar | Zorunlu mu | Ne işe yarar | Örnek (gerçek değil) |
|---|---|---|---|
| `ConnectionStrings:Default` | Evet | PostgreSQL bağlantısı | `Host=localhost;Port=5432;Database=ucustakip;Username=postgres;Password=ornek-parola` |
| `Jwt:Key` | Evet (giriş için) | JWT imzalama anahtarı, **en az 32 bayt**. Yoksa ya da kısaysa `/api/auth/*` 503 döner, uçuş araması çalışır | `ornek-jwt-anahtari-en-az-32-karakter-olmali` |
| `Jwt:Issuer`, `Jwt:Audience` | Hayır | Varsayılanlar `UcusTakip.Api` ve `UcusTakip` | `UcusTakip.Api` |
| `Admin:Email` | Hayır | Başlangıçta açılacak yönetici e-postası | `admin@ornek.test` |
| `Admin:Password` | Hayır | Yönetici parolası (en az 6 karakter, en az 1 rakam) | `OrnekParola1` |
| `Flights:Provider` | Hayır | `Simulated` (varsayılan, dış istek yok) ya da `SerpApi` (gerçek fiyat). `SerpApi` seçilip anahtar yoksa simüle sağlayıcıya düşer | `Simulated` |
| `SerpApi:Key` | Yalnızca SerpApi için | SerpApi API anahtarı | `ornek-serpapi-anahtari` |
| `Flights:MonthlyLimit` | Hayır | Aylık SerpApi istek üst sınırı (varsayılan 200); dolunca simüle veriye düşülür | `200` |
| `Flights:CacheHours` | Hayır | Arama önbelleği süresi, saat (varsayılan 24) | `24` |
| `Alerts:Provider` | Hayır | Alarm kontrolünün fiyat kaynağı: `Simulated` (varsayılan) ya da `SerpApi` (yalnızca önbellekten okur, SerpApi'ye istek atmaz) | `Simulated` |
| `Alerts:IntervalHours` | Hayır | Arka plan alarm kontrolü aralığı, saat (varsayılan 24; en az 1 dakika, en çok 720 saat). Servis açılıştan 1 dakika sonra bir kez de çalışır | `24` |
| `Adsb:BaseUrl` | Hayır | ADSB.lol adresi (varsayılan `https://api.adsb.lol`) | `https://api.adsb.lol` |

`Flights:*`, `Alerts:*` ve `Adsb:BaseUrl` için varsayılanlar `api/appsettings.json` içindedir; değiştirmek istemiyorsan secret girmen gerekmez.

### Web (`--project web`)

| Anahtar | Zorunlu mu | Ne işe yarar | Örnek (gerçek değil) |
|---|---|---|---|
| `ConnectionStrings:Default` | Evet | API ile **aynı** veritabanı | `Host=localhost;Port=5432;Database=ucustakip;Username=postgres;Password=ornek-parola` |
| `ApiBaseUrl` | Hayır | Web'in API adresi. Varsayılan `https://localhost:7114` (`web/appsettings.json`) | `http://localhost:5199` |
| `Alerts:Provider` | Hayır | Yönetici sayfasındaki "Alarmları şimdi kontrol et" düğmesinin fiyat kaynağı (varsayılan `Simulated`). API'de `SerpApi` seçtiysen burada da aynısını ver | `Simulated` |

Web'de JWT, yönetici ya da SerpApi anahtarı gerekmez; giriş çerezle yapılır ve kullanıcılar API ile aynı veritabanından okunur.

### Örnek: ilk kurulum

```powershell
dotnet user-secrets set "ConnectionStrings:Default" "Host=localhost;Port=5432;Database=ucustakip;Username=postgres;Password=ornek-parola" --project api
dotnet user-secrets set "ConnectionStrings:Default" "Host=localhost;Port=5432;Database=ucustakip;Username=postgres;Password=ornek-parola" --project web
dotnet user-secrets set "Jwt:Key" ([guid]::NewGuid().ToString("N") + [guid]::NewGuid().ToString("N")) --project api
dotnet user-secrets set "Admin:Email" "admin@ornek.test" --project api
dotnet user-secrets set "Admin:Password" "OrnekParola1" --project api
```

Gerçek parolayı bu komutlara kendi terminalinde yaz; komutu ya da çıktısını commit'e, sohbete ya da belgeye yapıştırma. Kayıtlı ayarları görmek için `dotnet user-secrets list --project api`.

Ortam değişkeni de olur (user-secrets'ı ezer): `ConnectionStrings__Default`, `Jwt__Key`, `Admin__Password` biçiminde (`:` yerine `__`).

## 5. Çalıştırma sırası

Önce API, sonra web, en son mobil.

### 5.1 API

```powershell
dotnet run --project api --launch-profile https
```

| Profil | Adres |
|---|---|
| `https` | https://localhost:7114 ve http://localhost:5199 (http isteği 307 ile https'e yönlenir) |
| `http` | yalnızca http://localhost:5199 |

Swagger arayüzü `/swagger` adresinde açılır (örn. https://localhost:7114/swagger). Başlangıç günlüğünde "Yönetici hesabı oluşturuldu" satırını (ilk açılışta) ve `warn:` ya da `fail:` satırı olmadığını kontrol et.

### 5.2 Web

```powershell
dotnet run --project web --launch-profile https
```

Adres: https://localhost:7107 (ayrıca http://localhost:5234). Giriş, "Uçuşlarım", bildirimler ve yönetici sayfaları doğrudan veritabanını kullanır; **Uçuş Ara** ve **Canlı Harita** API'yi HTTP ile çağırır, bu yüzden API çalışıyor olmalıdır. API adresi `ApiBaseUrl` ayarındadır.

Visual Studio kullanıyorsan çözümde "Api ve Web" adlı çoklu başlangıç profili tanımlayabilirsin (bu kullanıcıya özel `.slnLaunch.user` dosyası repoya girmez).

### 5.3 Mobil (Android emülatörü)

1. **API'yi `http` profiliyle başlat.** Emülatör `https://localhost` sertifikasına güvenmez ve `https` profilinin http adresi yönlendirme yaptığı için mobil çağrıları düşer:

   ```powershell
   dotnet run --project api --launch-profile http
   ```

2. Web de aynı anda çalışacaksa web'e API'nin http adresini söyle (`https` profili çalışmayacağı için), sonra web'i yeniden başlat:

   ```powershell
   dotnet user-secrets set "ApiBaseUrl" "http://localhost:5199" --project web
   ```

   Bu yapılandırma denendi: web arama sayfası sonuç gösterdi, `http://localhost:5199` mobil benzeri çağrıya yönlendirmesiz 200 döndü.

3. Android Studio'da **Device Manager**'dan emülatörü başlat (aynı anda tek emülatör yeter; bellek için tekrar tekrar yenisini açma). Sonra:

   ```powershell
   cd mobile
   flutter pub get
   flutter devices
   flutter run -d emulator-5554
   ```

   Cihaz kimliği farklıysa `flutter devices` çıktısındakini kullan. Android manifest değiştiyse uygulamayı durdurup yeniden çalıştır; hot reload yetmez.

Mobil varsayılan API adresi `http://10.0.2.2:5199`'dur (`10.0.2.2`, emülatörden geliştirici bilgisayarına giden adrestir). Başka adres için: `flutter run --dart-define=API_BASE_URL=https://sunucu.example`. Düz HTTP yalnızca debug yapılandırmasında `10.0.2.2`, `localhost` ve `127.0.0.1` için açıktır (`mobile/android/app/src/debug/res/xml/network_security_config.xml`); gerçek telefon için bilgisayarın IP'si bu listede olmadığı için çalışmaz (gerçek cihaz yolu bu çalışmada **denenmedi**).

**Android derlemesi:** Proje Android Gradle Plugin (AGP) **9.1.1** kullanır (`mobile/android/settings.gradle.kts`); Flutter 3.50.2'nin istediği asgari sürüm de budur, bu yüzden `--android-skip-build-dependency-validation` bayrağı **gerekmez**:

```powershell
flutter run -d emulator-5554
flutter build apk --debug
```

Derleme sırasında Flutter, Gradle 9.3.1, AGP 9.1.1 ve Kotlin için "desteği yakında düşecek" türünden uyarılar (daha yeni sürüm önerisi) yazdırabilir; bunlar uyarıdır, derleme başarıyla tamamlanır. Tarihsel not: AGP 9.1.0 sürümünde Flutter 3.50.2 doğrulama hatasıyla duruyordu ve bu bayrak gerekiyordu; AGP 9.1.1'e geçişten sonra bayrak kullanımı kalktı.

Emülatörsüz önizleme (Chrome) için API `http` profiliyle çalışırken:

```powershell
flutter run -d web-server --web-hostname localhost --web-port 7357
```

Sonra http://localhost:7357. API'nin Development CORS ayarı yalnızca bu adrese izin verir. Mobil kodu kontrol etmek için `flutter analyze` ve `flutter test` çalıştır.

Gradle bellek kullanımı `mobile/android/gradle.properties` içinde 2 GB ile sınırlıdır (16 GB RAM'li makineler için).

## 6. Demo hesapları ve senaryo

Repoda hazır hesap yoktur.

- **Yönetici:** e-posta ve parola, API'nin user-secrets'ındaki `Admin:Email` ve `Admin:Password` ayarlarıdır. Parolayı öğrenmek için `dotnet user-secrets list --project api` komutuna bak; belgeye ya da sohbete yazma. Yönetici hesabıyla yanlış parola denemeyin; 5 hatalı denemede hesap kilitlenir.
- **Normal kullanıcı:** web'de **Kayıt ol** ile ya da mobilde **Hesabım** ile açılır (parola en az 6 karakter ve en az 1 rakam).

Kısa demo (ayrıntı: [demo-senaryosu.md](demo-senaryosu.md)):

1. Kullanıcı olarak kayıt ol, **Uçuş Ara** ile bir sefer bul, **Listeme ekle**.
2. **Uçuşlarım** sayfasında seferin hedef fiyatını (görünen fiyatın epey altı) yazıp **Alarm kur**.
3. Yönetici olarak **Yönetim → Alarmlar ve sahte fiyat** sayfasında aynı sefer numarası ve tarih için hedefin altında bir sahte fiyat gir, **Alarmları şimdi kontrol et**'e bas.
4. Kullanıcıda zilde bildirimi gör, **Okundu** de; yönetici sahte fiyatı kaldırsın.

**Duman testi** (API ve web çalışırken, user-secrets'ta `Admin:*` tanımlıyken; dış servise istek atmaz):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File docs\test\smoke-test.ps1
```

Sonuç `docs/test/sonuc.md` dosyasına yazılır. Test, `smoke-...@example.com` adlı test hesapları ve `ZZ 99xx` seferleri bırakır; temizleme SQL'i `sonuc.md` içindedir.

## 7. Sık karşılaşılan hatalar

| Belirti | Neden | Çözüm |
|---|---|---|
| Giriş **423** ("Hesap geçici olarak kilitlendi") | 5 hatalı parola denemesi hesabı kilitler (Identity varsayılanı: birkaç dakika). Kilit API ve web için ortaktır | Birkaç dakika bekle. Acil geliştirme çözümü: `UPDATE "AspNetUsers" SET "LockoutEnd" = NULL, "AccessFailedCount" = 0 WHERE "Email" = '<e-posta>';` |
| Canlı harita / uçak takibinde **429** ("günlük istek sınırı") | ADSB.lol anahtarsız kullanımda IP başına günlük sınır koyar | Daha sonra yeniden dene (`Retry-After` başlığı gelirse o süre). SerpApi kotası dolunca 429 verilmez, simüle veriye düşülür |
| `/api/auth/*` **503** ("Kimlik doğrulama yapılandırılmamış") | `Jwt:Key` yok ya da 32 bayttan kısa | Bölüm 4'teki `Jwt:Key` ayarını yap, API'yi yeniden başlat |
| "Veritabanına ulaşılamıyor", "relation ... does not exist" | Bağlantı dizesi yok/yanlış, PostgreSQL kapalı ya da migration uygulanmadı | `ConnectionStrings:Default` (**api ve web ikisinde de**) ve PostgreSQL servisini kontrol et; `dotnet ef database update --project data --startup-project api` çalıştır |
| Web'de "Servise ulaşılamadı. Lütfen API'nin çalıştığından emin olun..." | API kapalı ya da web yanlış adrese bakıyor | API'yi başlat; `http` profili kullanıyorsan `ApiBaseUrl`'i `http://localhost:5199` yap |
| Mobilde bağlantı hatası / zaman aşımı | API `https` profiliyle açık (http isteği yönlendiriliyor), ya da API kapalı | API'yi `--launch-profile http` ile başlat; adres `10.0.2.2:5199` olmalı |
| Tarayıcıda "bağlantı güvenli değil" ya da web → API SSL hatası | HTTPS geliştirme sertifikası güvenilir değil | `dotnet dev-certs https --trust`, tarayıcıyı yeniden başlat |
| `flutter pub get` / Gradle / `dotnet restore` indirmeleri zaman aşımına uğruyor ya da engelleniyor; ADSB.lol ve SerpApi yanıt vermiyor | Okul/yurt ağındaki (örn. GSBWIFI) filtre bu adresleri engelliyor olabilir (ekibin yaşadığı durum; bu çalışmada yeniden üretilmedi) | Telefon hotspot'una ya da başka bir ağa geç, komutu yeniden çalıştır |
| `CERTIFICATE_VERIFY_FAILED` (Flutter / Dart) | Ağ filtresi SSL'i araya girip yeniden imzalıyor (yukarıdaki satırla aynı kök neden), ya da uygulama dev sertifikalı `https://localhost` adresine bağlanmaya çalışıyor | Ağı değiştir; mobil için API'yi `http` profiliyle çalıştır. Sertifika doğrulamasını kapatma |
| `git pull` "Your local changes to mobile/pubspec.lock would be overwritten" | `flutter pub get`, Flutter sürümüne bağlı paketlerin (örn. `vector_math`) sürümünü değiştirip `mobile/pubspec.lock`'u günceller. Temiz klonda bile 4 bağımlılık değişti | `git checkout -- mobile/pubspec.lock` (ya da `git stash`) ile geri al, `git pull` yap, sonra `flutter pub get`. Bu dosyayı kendi commit'ine katma. Kalıcı çözüm için ekip aynı Flutter sürümünü kullanmalı |
| `dotnet ef`: "araç sürümü çalışma zamanından eski" | Uyarıdır, komut yine çalışır | `dotnet tool update --global dotnet-ef` |
| `NU1902` / `NU1903` uyarıları | NuGet denetimi bir paket sürümünü "bilinen açık" diye işaretliyor | Derlemeyi durdurmaz; `dotnet list package --vulnerable --include-transitive` ile bakıp paketi düzeltilmiş yama sürümüne çıkarın |
| "address already in use" (5199, 7114, 7107, 5234) | Önceki API/web süreci hâlâ çalışıyor | Eski süreci kapat; `Get-NetTCPConnection -LocalPort 5199` ile kimin tuttuğuna bak |
| `flutter run` / `flutter build apk`: "Android Gradle Plugin version (9.1.0) is lower than Flutter's minimum supported version ... 9.1.1" | Yalnızca AGP 9.1.0 içeren eski bir kopyada görülür; güncel depoda AGP 9.1.1'dir (bölüm 5.3) | Depoyu `git pull` ile güncelleyin; bayrak gerekmez (eski kopyada geçici olarak `--android-skip-build-dependency-validation` kullanılabilirdi) |
| Gradle bellek yetersizliği (`OutOfMemoryError`) | Android Studio, emülatör ve Gradle aynı anda belleği tüketiyor | Gereksiz emülatörleri kapat; `gradle.properties` zaten 2 GB ile sınırlı |
