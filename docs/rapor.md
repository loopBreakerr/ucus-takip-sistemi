# Web ve Mobil Uçuş Takip Sistemi — Proje Raporu

**Ders:** BLM4581 Ağ Tabanlı Teknolojiler ve Uygulamaları  
**Dönem:** 2026–2027 Güz  
**Grup:** TRackers — Hakkı Erdem Çelik (23291225), Furkan Günel (23290977)  
**Üniversite:** ____________________  
**Bölüm:** ____________________  
**Ders sorumlusu:** ____________________  
**Rapor tarihi / depo durumu:** 27.12.2026, `main` dalı, son kod commit'i `319c7ed`

> **Terimler.** Bu belgedeki bilgiler depodaki kod, migration ve belgelerden çıkarılmıştır. **Plan belgesi**, dersin "Web Uçuş Takip Sistemi" adlı, web odaklı proje planıdır (depoda yoktur; içeriği ekip tarafından aktarılmıştır). **Kapsam belgesi**, depodaki [kapsam.md](kapsam.md) dosyasıdır.

---

## 1. Giriş ve amaç

Proje, kullanıcıların uçuş arayıp ilgilendikleri seferleri hesaplarına kaydedebildiği, bu uçuşları harita üzerinde canlı takip edebildiği ve seçtikleri seferler için fiyat alarmı kurup fiyat hedefe inince bildirim alabildiği bir **web (ASP.NET Core MVC)** ve **mobil (Flutter)** uygulamadır. İki istemci ortak bir .NET API ve PostgreSQL veritabanı kullanır (`docs/kapsam.md`, bölüm 1).

Plan belgesi web odaklıdır; mobil uygulama ve fiyat alarmı proje kapsam belgesinde (docs/kapsam.md) tanımlanan ek kapsamdır. Bu bölümdeki roller ve kapsam maddeleri kapsam belgesinden alınmıştır.

**Hedef kullanıcılar:** yolculuğunu planlayanlar, uygun fiyatlı bilet arayanlar, belirli bir seferi takip etmek isteyenler (örneğin havalimanında birini karşılayacak kişi) ve havacılığa ilgi duyanlar.

**Roller (kapsam belgesine göre):**

- *Ziyaretçi:* uçuş arama, canlı harita, çağrı koduyla uçak arama.
- *Kullanıcı:* ziyaretçi yetkilerine ek olarak kayıt/giriş, kişisel uçuş listesi, kaydedilen seferin canlı takibi, fiyat alarmı ve bildirimler.
- *Yönetici:* kullanıcı yönetimi.

**İlk sürümün kapsamı ve depodaki gerçekleşme durumu (19.12.2026):**

| Kapsam belgesindeki madde | Durum | Not |
|---|---|---|
| Uçuş arama (SerpApi) | Uygulandı | Varsayılan sağlayıcı simüledir; SerpApi ayarla açılır (bölüm 7) |
| Hesap, giriş ve roller | Uygulandı | Web (çerez) ve API (JWT) |
| Kişisel uçuş listesi | Uygulandı | Web, API ve mobil |
| Canlı harita ve çağrı koduyla arama (ADSB.lol) | Kısmen | Canlı harita ve elle çağrı kodu araması web ve mobilde; mobilde arama tek seferliktir (bulunan uçağa gidilip ayrıntısı açılır), web'deki gibi sürekli takip modu yoktur; mobilde sürekli takip kayıtlı seferden yapılır |
| Kaydedilen seferin hava aracıyla eşleştirilip canlı takibi | Kısmen | Eşleştirme yalnızca sefer numarasından türetilen çağrı koduyla yapılır (bölüm 12) |
| Fiyat alarmı: kullanıcı rota, tarih ve hedef fiyat belirler; sistem günde bir kez fiyatı kontrol eder | Kısmen | Rota ve tarih, alarmın bağlandığı listedeki **seferin** bilgisinden gelir; günlük kontrol vardır. Kullanıcı hikâyesindeki "hedef fiyat veya fiyat düşüşü" ifadesinden yalnızca "hedef fiyat" türü uygulanmıştır |
| Bildirim (uygulama içi, web ve mobil) | Uygulandı | Mobilde telefona anlık bildirim (Firebase Cloud Messaging) depoda yok; kapsam belgesinde "zamana bağlı olarak eklenecektir" denmişti |
| Fiyat geçmişi (kaydedilir ve rota için gösterilir) | Kısmen | Kontrol edilen fiyatlar `PriceHistory` tablosuna yazılıyor; kullanıcıya web ve mobilde alarmlı seferin "son fiyatı" gösteriliyor, rota için geçmiş ekranı/uç noktası yok |
| Yönetici: kullanıcı yönetimi | Kısmen | Kullanıcı ve rol **listesi** ile SerpApi kullanım göstergesi var; kullanıcıyı düzenleme/silme yok. Ek olarak alarm kontrolü ve sahte fiyat araçları eklendi |

**Kapsam dışı (kapsam belgesine göre):** bilet satın alma ve rezervasyon; iOS anlık bildirimi.

---

## 2. Kullanılan teknolojiler ve neden seçildikleri

Yığın tercihlerinin gerekçesi depoda ayrıca yazılı değildir; aşağıdaki "neden" sütunu kodda ve belgelerde görülen teknik gerekçeleri yansıtır.

| Teknoloji | Sürüm (depodan) | Kullanıldığı yer | Gerekçe |
|---|---|---|---|
| .NET / ASP.NET Core | `net10.0` (SDK 10.0.401 ile derlendi) | `api/`, `web/`, `data/` | API ve MVC web aynı dilde ve aynı veri katmanını paylaşır; Identity, JWT ve arka plan servisi hazır gelir |
| ASP.NET Core Identity | 10.0.16 | Kullanıcı, rol, parola, kilitleme | Parola özetleme, benzersiz e-posta, rol ve hesap kilitleme hazırdır; API ve web **aynı kullanıcı tablosunu** kullanır |
| Entity Framework Core + Npgsql | EF Core 10.0.16, Npgsql provider 10.0.3 | `data/` | Migration ile şema yönetimi; PostgreSQL'e özgü `jsonb`, `ON CONFLICT` ve danışma kilidi kullanılıyor |
| PostgreSQL | 18.6 ile denendi | Veritabanı | Arama önbelleği için `jsonb`, kota sayacı için atomik `INSERT ... ON CONFLICT`, alarm kontrolü için `pg_advisory_lock` |
| JWT (`Microsoft.AspNetCore.Authentication.JwtBearer`) | 10.0.16 | API kimlik doğrulaması | Mobil istemci çerez yerine belirteçle çalışır |
| Swashbuckle (Swagger UI) | 10.3.1 | API (yalnızca Development) | Uç noktaları denemek ve belgelemek için; "Bearer" şeması tanımlı |
| SerpApi (Google Flights) | — | Uçuş arama ve fiyat | Ücretsiz plan ayda 250 istek verir (`kapsam.md` bölüm 8); bu yüzden önbellek, kota ve simüle yedek eklendi |
| ADSB.lol | `v2/point`, `v2/callsign` uçları | Canlı uçak konumu | Anahtarsız, açık ADS-B verisi; yalnızca IP başına günlük sınır var (bölüm 7) |
| Flutter / Dart | Flutter 3.50.2 (Dart 3.14.2) ve 3.47.6 (Dart 3.13.5) ile denendi (`pubspec.yaml`: `sdk: ^3.13.5`) | `mobile/` (hedef Android; `ios/` yok, `web/` klasörü yalnızca tarayıcı önizlemesi için) | Tek kod tabanı; paketler: `http`, `flutter_secure_storage`, `flutter_map`, `latlong2`, `url_launcher` |
| Leaflet + OpenStreetMap | Leaflet 1.9.4 (unpkg CDN'den) | Web canlı harita | Bağımlılıksız, hafif harita kütüphanesi; mobilde karşılığı `flutter_map` |
| Bootstrap, jQuery, jQuery Validation | Bootstrap 5.3.3, jQuery 3.7.1, jQuery Validation 1.21.0 (`web/wwwroot/lib` dosya başlıklarından) | Web arayüzü ve form doğrulama | MVC şablonuyla gelen varsayılan arayüz kitleri |

**Yönetim araçları:** `dotnet-ef` (migration), `dotnet user-secrets` (gizli ayarlar), Git/GitHub (`loopBreakerr/ucus-takip-sistemi`), dbdiagram.io (ilk veri modeli diyagramı), `@softwaretechnik/dbml-renderer` (güncel `veri-modeli.png`, DBML'den), `@mermaid-js/mermaid-cli` (şema görselleri).

---

## 3. Sistem mimarisi

Çözüm üç .NET projesi ve bir Flutter uygulamasından oluşur:

- **`data/` (UcusTakip.Data):** varlıklar, `AppDbContext`, migration'lar ve **hem API hem web tarafından kullanılan servisler** (kişisel uçuş listesi, fiyat alarmı, bildirim, alarm kontrolü, fiyat sağlayıcıları, arama önbelleği).
- **`api/` (UcusTakip.Api):** JWT ile korunan REST API; SerpApi ve ADSB.lol istemcileri; günlük alarm kontrolünü yapan arka plan servisi.
- **`web/` (UcusTakip.Web):** MVC arayüz; çerezle giriş. Kullanıcıya ait verileri (liste, alarm, bildirim, yönetim) **doğrudan veritabanından** okur; yalnızca uçuş arama ve canlı harita için API'yi HTTP ile çağırır.
- **`mobile/`:** Flutter uygulaması; her şeyi API üzerinden yapar.

```mermaid
flowchart TB
    TR[Tarayıcı]
    MB[Flutter mobil<br/>Android]

    subgraph SUNUCU[Geliştirici makinesi]
        WEB[web<br/>ASP.NET Core MVC<br/>çerez ile giriş]
        API[api<br/>ASP.NET Core API<br/>JWT]
        BG[AlertCheckBackgroundService<br/>günde bir kontrol]
        DATA[data<br/>EF Core + ortak servisler]
        DB[(PostgreSQL)]
    end

    SERP[SerpApi<br/>Google Flights]
    ADSB[ADSB.lol<br/>canlı konum]

    TR -->|HTTPS, çerez| WEB
    MB -->|HTTP/JSON, Bearer JWT| API
    WEB -->|HTTP: uçuş arama, harita| API
    WEB -.->|"doğrudan: giriş, liste, alarm, bildirim, yönetim"| DATA
    API --> DATA
    BG --> DATA
    DATA --> DB
    API -->|"arama (önbellek ve kota sonrası)"| SERP
    API -->|"çağrı kodu, çevre uçaklar"| ADSB
```

Görsel: [docs/img/mimari.png](img/mimari.png)

**Alarm kontrolünün üç tetikleyicisi vardır:** API'deki arka plan servisi (açılıştan 1 dakika sonra, sonra `Alerts:IntervalHours`, varsayılan 24 saatte bir), `POST /api/admin/alerts/check` ve web yönetici sayfasındaki düğme. API ve web ayrı süreçler olduğu için çift bildirim üretilmesin diye kontrol, PostgreSQL danışma kilidiyle (`pg_advisory_lock`, anahtar 7461001) tek seferde yalnızca bir süreçte çalışır.

**Fiyat alarmı akışı:**

```mermaid
sequenceDiagram
    participant K as Kullanıcı
    participant S as Web / Mobil
    participant D as data servisleri
    participant B as Arka plan / Yönetici
    participant F as AlertPriceSource

    K->>S: Seferi listeye ekle
    K->>S: Hedef fiyat gir (USD)
    S->>D: PriceAlertService.AddAsync
    D-->>S: Alarm kuruldu (sefer başına tek aktif alarm)
    B->>D: AlertCheckService.RunAsync (advisory lock)
    D->>F: Sefer için güncel fiyat
    Note over F: önce yönetici sahte fiyatı, sonra simüle<br/>ya da SerpApi önbelleği. Dış istek atılmaz.
    F-->>D: Fiyat + kaynak
    D->>D: PriceHistory'ye yaz
    alt fiyat ≤ hedef ve daha önce tetiklenmedi
        D->>D: Notification ekle, TriggeredAt = şimdi
    else fiyat hedefin üstüne çıktı
        D->>D: TriggeredAt = null (alarm yeniden kurulur)
    end
    K->>S: Zil / bildirim listesi
    S->>D: NotificationService
```

Görsel: [docs/img/alarm-akisi.png](img/alarm-akisi.png)

---

## 4. Veri modeli

Veritabanında **16 tablo** vardır (5 migration; `__EFMigrationsHistory` hariç): 7 ASP.NET Core Identity tablosu ve 9 uygulama tablosu. Kaynak: `data/Entities`, `data/AppDbContext.cs`, `data/Migrations`.

### 4.1 Identity tabloları (7)

`AspNetUsers` (kullanıcı; `IdentityUser<int>` + `CreatedAt`), `AspNetRoles`, `AspNetUserRoles`, `AspNetUserClaims`, `AspNetRoleClaims`, `AspNetUserLogins`, `AspNetUserTokens`. Anahtarlar `int`'tir. Uygulama yalnızca kullanıcı, rol ve kullanıcı-rol tablolarını kullanır; `Admin` ve `User` rolleri API her başladığında yoksa oluşturulur. E-posta benzersizdir (`EmailIndex`).

### 4.2 Uygulama tabloları (9)

| Tablo | Önemli sütunlar | Amaç |
|---|---|---|
| `Flights` | `Id`, `FlightNumber` (10), `FlightDate`, `Origin` (3), `Destination` (3), `AircraftId?` | Takip edilen sefer (kullanıcılar arası ortak kayıt) |
| `Aircraft` | `Id`, `IcaoHex?` (benzersiz), `Callsign?` | Uçak kaydı. Şemada var; kodda **hiçbir yerde doldurulmuyor** (`AircraftId` atanmıyor), canlı takip veritabanına yazmaz |
| `UserFlights` | PK (`UserId`, `FlightId`); `AddedAt`, `FlightNumber`, `DepartureDate`, `Airline` (100), `DepartureTime`, `ArrivalTime`, `Price?`, `Currency?` | Kullanıcının kişisel uçuş listesi; kayıt anındaki sefer bilgisi kopyalanır. Benzersiz: (`UserId`, `FlightNumber`, `DepartureDate`) |
| `PriceAlerts` | `Id`, `UserId`, `Origin`, `Destination`, `TravelDate`, `TargetPrice` (18,2), `Currency`, `IsActive`, `CreatedAt`, `FlightId?`, `TriggeredAt?` | Fiyat alarmı |
| `PriceHistory` | `Id`, `Origin`, `Destination`, `TravelDate`, `FlightNumber`, `Source`, `Price`, `Currency`, `IsSimulated`, `CheckedAt` | Her alarm kontrolünde bakılan fiyat |
| `PriceOverrides` | `Id`, `FlightNumber`, `TravelDate`, `Price`, `CreatedAt` | Yöneticinin demo için tanımladığı geçici sahte fiyat. Benzersiz: (`FlightNumber`, `TravelDate`) |
| `Notifications` | `Id`, `UserId`, `AlertId?`, `Message`, `IsRead`, `CreatedAt` | Uygulama içi bildirim |
| `SearchCache` | `Id`, `Origin`, `Destination`, `TravelDate`, `ResponseJson` (jsonb), `FetchedAt` | SerpApi arama sonucu önbelleği. Benzersiz: (`Origin`, `Destination`, `TravelDate`) |
| `ApiUsage` | `Id`, `Month` ("2026-12", benzersiz), `RequestCount` | Aylık SerpApi istek sayacı |

### 4.3 İlişkiler

| İlişki | Silme davranışı |
|---|---|
| `Flights.AircraftId` → `Aircraft` | Boşalt (SET NULL) |
| `UserFlights.UserId` → `AspNetUsers` | Zincirleme sil |
| `UserFlights.FlightId` → `Flights` | Zincirleme sil |
| `PriceAlerts.UserId` → `AspNetUsers` | Zincirleme sil |
| `PriceAlerts (UserId, FlightId)` → `UserFlights` | Zincirleme sil (sefer listeden çıkarılınca alarmı da silinir) |
| `Notifications.UserId` → `AspNetUsers` | Zincirleme sil |
| `Notifications.AlertId` → `PriceAlerts` | Boşalt (alarm silinse de bildirim kalır) |

`PriceHistory`, `PriceOverrides`, `SearchCache` ve `ApiUsage` başka tablolara yabancı anahtarla bağlı değildir. Bir sefere aynı anda **tek aktif alarm** kuralı, `PriceAlerts (UserId, FlightId)` üzerinde `WHERE "IsActive" AND "FlightId" IS NOT NULL` süzgeçli benzersiz indeksle veritabanı düzeyinde de sağlanır. Ek indeksler: `PriceAlerts (UserId, IsActive)`, `Notifications (UserId, IsRead)`, `Flights (FlightNumber, FlightDate)`, `PriceHistory (Origin, Destination, TravelDate, CheckedAt)`.

### 4.4 Migration'lar

| Tarih | Migration | İçerik |
|---|---|---|
| 08.11.2026 | `BaslangicVeritabani` | 14 tablo: Identity (7) + Aircraft, ApiUsage, Flights, UserFlights, PriceAlerts, PriceHistory, Notifications |
| 15.11.2026 | `SearchCacheTablosu` | `SearchCache` |
| 05.12.2026 | `UserFlightAlanlari` | `UserFlights`'a 7 sütun + benzersiz indeks |
| 12.12.2026 | `FiyatAlarmiAlanlari` | `PriceAlerts.FlightId`, `TriggeredAt`; `PriceHistory.FlightNumber`, `Source`; indeks ve yabancı anahtar |
| 12.12.2026 | `SahteFiyatTablosu` | `PriceOverrides` |

### 4.5 Plan belgesindeki taslakla fark

Veri modeli üç aşamadan geçti:

| Aşama | Tablolar |
|---|---|
| **Plan belgesi** (web odaklı) | 4 tablo: `Users`, `Flights`, `Aircraft`, `UserFlights` |
| **Kapsam belgesi dönemi** (25.10.2026, `docs/veri-modeli.dbml` ve `veri-modeli.png`) | 8 tablo (dosyanın ilk sürümü): plandakilere ek olarak `PriceAlerts`, `PriceHistory`, `Notifications`, `ApiUsage` (fiyat alarmı, bildirim ve API kotası için). 15.11.2026'da DBML'e `SearchCache` eklenerek 9 tabloya çıktı; 19.12.2026'daki güncellemeye kadar DBML bu 9 tabloluk haliyle kaldı |
| **Gerçek şema** (19.12.2026) | 16 tablo (bölüm 4.1–4.2) |

**Güncel `docs/veri-modeli.dbml` gerçek şemadır:** 16 tabloyu, sütun adı ve tiplerini, birincil/yabancı anahtarları, benzersiz ve süzgeçli indeksleri, silme davranışlarını ve modeldeki varsayılan değerleri model anlık görüntüsüne (`data/Migrations/AppDbContextModelSnapshot.cs`) ve veritabanına göre birebir içerir; tablolar beş grupta toplanmıştır. `veri-modeli.png` bu DBML'den, yani gerçek şemadan yeniden üretildi.

Plandaki 4 tablodan gerçek şemaya farklar:

1. **`Users` → Identity.** Tek `Users` tablosu (`email`, `password_hash`, `role`) yerine 7 Identity tablosu kullanıldı; rol artık `AspNetRoles` / `AspNetUserRoles` ile tutulur, parola özeti `AspNetUsers` içindedir.
2. **Kapsam belgesiyle gelen tablolar:** `PriceAlerts`, `PriceHistory`, `Notifications`, `ApiUsage`.
3. **Sonradan eklenen tablolar:** `SearchCache` (15.11; DBML'e aynı gün eklendi) ve `PriceOverrides` (12.12; DBML'e 19.12.2026'daki güncellemeyle eklendi).
4. **`UserFlights` genişledi** (05.12): sefer bilgisi ve fiyat kopyalanıyor. DBML'e aynı gün işlendi.
5. **`PriceAlerts` ve `PriceHistory` genişledi** (12.12): alarmın bir sefere bağlanması (`FlightId`), tetiklenme zamanı (`TriggeredAt`), fiyat geçmişinde sefer numarası ve kaynak. Bu sütunlar DBML'e 19.12.2026'daki güncellemeyle eklendi.
6. **Adlandırma:** ilk DBML `snake_case` adlar kullanıyordu (örn. `flight_number`); gerçek şema `PascalCase`'dir (`FlightNumber`) ve güncel DBML gerçek adları kullanır. Geçmiş tablosu `PriceHistory` (tekil). Para alanları `decimal(18,2)`.
7. **Aircraft tablosunun doldurulmaması:** `Aircraft` ve `Flights.AircraftId` şemada duruyor ama kodda doldurulmuyor.
8. **Veri modeli diyagramı:** `veri-modeli.png` 25 Ekim'de eklenmişti ve şemadan geride kalmıştı; güncel DBML'den (gerçek şemadan) yeniden üretildi.

---

## 5. Roller ve yetkilendirme

### 5.1 Roller ve kimlik doğrulama

| Rol | Nasıl oluşur | Yetki |
|---|---|---|
| Ziyaretçi | Giriş yapmamış | Arama, canlı harita, çağrı koduyla uçak arama |
| Kullanıcı (`User`) | Kayıt olunca (web, API ve mobil) | + kendi uçuş listesi, alarmları ve bildirimleri |
| Yönetici (`Admin`) | API açılışında `Admin:Email` ve `Admin:Password` ayarlarından, hesap yoksa oluşturulur | + yönetim sayfaları, alarm kontrolü, sahte fiyat |

- **Web:** ASP.NET Core Identity çerezi; `/Account/Login`, süre 8 saat, kayan süre (sliding) açık. Form gönderimlerinde `ValidateAntiForgeryToken` kullanılır (anti-forgery belirteci olmadan alarm kurulamadığı duman testinde doğrulandı, #123).
- **API:** `Authorization: Bearer <JWT>`; HS256 imzalı, ömrü 8 saat, taleplerde `sub`, `email`, `jti` ve her rol için `role` bulunur. `Jwt:Key` en az 32 bayt olmalıdır; yoksa ya da kısaysa `/api/auth/*` **503** döner, arama uç noktaları çalışmaya devam eder. Kullanıcı verisi ve yönetici uç noktalarında 401 yanıtı da `{ "error": ... }` biçimindedir.
- **Mobil:** API'ye JWT ile bağlanır; belirteç `flutter_secure_storage` ile saklanır.
- **Parola kuralı** (api ve web ortak, `IdentitySetup`): en az 6 karakter ve en az 1 rakam; büyük/küçük harf ve sembol zorunlu değil. E-posta benzersizdir.
- **Veri yalıtımı:** kullanıcı kimliği her zaman oturumdan (JWT/çerez) alınır, istek gövdesinden değil. Duman testinde bir kullanıcının başkasının uçuşunu, alarmını ya da bildirimini silemediği/okuyamadığı doğrulandı (#20–22, #64, #68–69, #85–86, #139–141, #148–150).

### 5.2 Hesap kilitleme

Kilitleme için Identity'nin varsayılan kuralı kullanılır; depoda özel bir kilit ayarı yoktur: **5 hatalı denemede hesap 5 dakika kilitlenir**, doğru giriş sayacı sıfırlar. Kilit web ve API için ortaktır (aynı kullanıcı kaydı):

- API: 5. hatalı deneme dâhil kilit **423 Locked** döner; kilitliyken doğru parola da reddedilir ve parola denenmez.
- Web: giriş sayfasında "Hesap geçici olarak kilitlendi" iletisi; mobil, API'nin 423 iletisini ("… Hesap geçici olarak kilitlendi …") gösterir ve sonuna "Kilit 5 dakika sürer." ekler (`8d30f33`).
- Duman testi (#160–175): API'de kilitlenen hesap web'de, web'de kilitlenen hesap API'de de kilitli; sayaç doğru girişte sıfırlanır; var olmayan e-postayla denemeler 401 döner.

> Deneme sayısı duman testiyle doğrulandı: 5. hatalı deneme 423 verdi (#162). 5 dakikalık süre kod incelemesine göre Identity'nin varsayılan değeridir; elle denenmedi.

### 5.3 Hangi uç noktaya kim erişir

**API** (kaynak: `api/Controllers`, duman testi #1–97, #160–175):

| Uç nokta grubu | Ziyaretçi | Kullanıcı | Yönetici |
|---|:-:|:-:|:-:|
| `POST /api/auth/register`, `POST /api/auth/login` | ✓ | ✓ | ✓ |
| `GET /api/auth/me` | 401 | ✓ | ✓ |
| `GET /api/auth/users` | 401 | 403 | ✓ |
| `GET /api/flights/search` | ✓ | ✓ | ✓ |
| `GET /api/aircraft/*` | ✓ | ✓ | ✓ |
| `/api/userflights`, `/api/pricealerts`, `/api/notifications` | 401 | ✓ (yalnızca kendi kayıtları) | ✓ (yalnızca kendi kayıtları) |
| `/api/admin/*` | 401 | 403 | ✓ |

**Web** (kaynak: `web/Controllers`, duman testi #98–159):

| Sayfa | Ziyaretçi | Kullanıcı | Yönetici |
|---|:-:|:-:|:-:|
| `/`, `/Flights`, `/Flights/Details`, `/Map` ve harita proxy'leri (`/Map/Aircraft`, `/Map/Callsign`, `/Map/Flight`) | ✓ | ✓ | ✓ |
| `/Account/Register`, `/Account/Login` | ✓ | ana sayfaya yönlenir | ana sayfaya yönlenir |
| `POST /MyFlights/Add` ("Listeme ekle") | girişe yönlendirir, girişten sonra aynı sayfaya döner | ✓ | ✓ |
| `/MyFlights` (+ alarm kur/kaldır, sil), `/Notifications` (+ okundu) | 302 → giriş | ✓ | ✓ |
| `/Admin/Users`, `/Admin/Alerts` (+ kontrol, sahte fiyat) | 302 → giriş | 302 → `/Account/AccessDenied` | ✓ |

---

## 6. API uç noktaları

Taban adres geliştirmede `https://localhost:7114` (http profili: `http://localhost:5199`); Swagger arayüzü `/swagger` (yalnızca Development). Hata gövdesi genelde `{ "error": "..." }` biçimindedir. İstek gövdeleri: `AuthRequest(email, password)`, `AddPriceAlertRequest(userFlightId, targetPrice)`, `PriceOverrideRequest(flightNumber, date, price)`; uçuş ekleme gövdesi `AddUserFlightRequest` ile tanımlıdır.

| Yöntem | Yol | Yetki | Açıklama |
|---|---|---|---|
| POST | `/api/auth/register` | Herkes | Kayıt; `User` rolü verilir. 201, 400 (kural ihlali / aynı e-posta) |
| POST | `/api/auth/login` | Herkes | Giriş; `{ token, email, roles, expiresAt }`. 401 hatalı bilgi, **423** kilitli |
| GET | `/api/auth/me` | Giriş yapmış | Belirteçteki e-posta ve roller |
| GET | `/api/auth/users` | Yönetici | Kullanıcı e-postaları ve rolleri |
| GET | `/api/flights/search?from&to&date` | Herkes | Uçuş arama. `from`/`to` 3 harfli kod, `date` `yyyy-MM-dd` ve geçmiş olamaz. 400, 502 |
| GET | `/api/aircraft/nearby?lat&lon&dist` | Herkes | Noktanın çevresindeki uçaklar; `dist` 1–250 deniz mili (varsayılan 50). 400, **429**, 502. 30 sn önbellek |
| GET | `/api/aircraft/callsign/{callsign}` | Herkes | Çağrı koduyla (2–8 harf/rakam) uçak. 404, 429, 502. 10 sn önbellek |
| GET | `/api/aircraft/by-flight?flightNumber` | Herkes | Sefer numarasından çağrı kodu üretip uçağı arar (TK1865 → THY1865). 400 (desteklenmeyen havayolu), 404, 429, 502 |
| GET | `/api/userflights` | Giriş yapmış | Kullanıcının uçuş listesi |
| POST | `/api/userflights` | Giriş yapmış | Listeye sefer ekle. 201, 400, **409** (aynı sefer aynı gün zaten var) |
| DELETE | `/api/userflights/{id}` | Giriş yapmış | Listeden çıkar (`id` = seferin `Flights.Id` değeri); bağlı alarm da silinir. 204, 404 |
| GET | `/api/pricealerts` | Giriş yapmış | Kullanıcının alarmları (sefer bilgisi, tetiklenme durumu) ve son kontrol edilen fiyat: `lastPrice`, `lastCurrency`, `lastCheckedAt` (henüz kontrol edilmediyse hepsi `null`) |
| POST | `/api/pricealerts` | Giriş yapmış | Listedeki sefere hedef fiyat (USD). 201, 400, 404 (listede yok), **409** (zaten aktif alarm) |
| DELETE | `/api/pricealerts/{id}` | Giriş yapmış | Alarmı kaldır. 204, 404 |
| GET | `/api/notifications` | Giriş yapmış | Bildirim listesi |
| GET | `/api/notifications/unread-count` | Giriş yapmış | Okunmamış sayısı |
| POST | `/api/notifications/{id}/read` | Giriş yapmış | Okundu yap. 204, 404 |
| POST | `/api/notifications/read-all` | Giriş yapmış | Tümünü okundu yap |
| POST | `/api/admin/alerts/check` | Yönetici | Alarm kontrolünü şimdi çalıştırır; sayıları döner (bakılan, tetiklenen, yeniden kurulan, atlanan, pasifleşen, hatalı) |
| POST | `/api/admin/price-override` | Yönetici | Sefer + tarih için geçici sahte fiyat (USD) tanımlar. 200, 400 |
| DELETE | `/api/admin/price-override?flightNumber&date` | Yönetici | Sahte fiyatı kaldırır. 204, 400, 404 |

Uç nokta başına ayrıntılı örnek istek/yanıtlar Swagger arayüzünde ve `api/UcusTakip.Api.http` dosyasındadır.

---

## 7. Harici veri kaynakları

### 7.1 SerpApi (uçuş arama ve fiyat)

- **Kaynak:** [SerpApi Google Flights API](https://serpapi.com/google-flights-api) (erişim tarihi: 19 Aralık 2026). Ticari bir hizmettir; kullanım koşulları için resmî sayfaya bakınız.
- **Ne alınır:** Google Flights motoru (`engine=google_flights`), tek yön (`type=2`), para birimi USD. Yalnızca **aktarmasız (tek segmentli)** seçenekler alınır, çünkü seferler canlı uçak eşleştirmesinde sefer numarasıyla aranır. Aynı sefer numarası birden çok gelirse en ucuzu tutulur.
- **Zincir** (`FallbackPriceProvider`; yalnızca `Flights:Provider=SerpApi` ve `SerpApi:Key` varsa kurulur):
  1. **Önbellek:** `SearchCache`, **24 saat** (`Flights:CacheHours`). Aynı rota ve tarih için tek istek atılır; sonuç tüm kullanıcılara sunulur. Boş sonuç listesi de önbelleğe yazılır.
  2. **Aylık kota:** `ApiUsage` sayacı; varsayılan sınır **200** (`Flights:MonthlyLimit`). Sınır, ücretsiz plandaki 250 istek sınırının altında 50 istek güvenlik payı bırakmak için 200 seçilmiştir. Sayaç yalnızca **başarılı** istekte artar, atomik `INSERT ... ON CONFLICT` ile.
  3. **SerpApi isteği.**
  4. **Simüle yedek:** kota dolunca, sayaç okunamayınca ya da SerpApi hata/zaman aşımı verince simüle sağlayıcıya düşülür. Simüle sonuçlar önbelleğe **yazılmaz**.
- **"Sefer bulunamadı":** SerpApi sonuç yoksa 200 ile `error: "... any results ..."` döner; bu hata sayılmaz, **boş liste** olarak ele alınır (ve önbelleğe yazılır). Web arama sayfası boş listede "Sefer bulunamadı." gösterir. Ayrıca sefer detay sayfasında istenen sefer yeniden yapılan aramada yoksa "… numaralı sefer bu arama sonuçlarında bulunamadı" iletisi ve 404 görülür.
- **Kaynak şeffaflığı:** her yanıt hangi kaynaktan geldiğini taşır (`serpapi`, `cache`, `simulated`); web ve mobilde "sonuç kaynağı" rozeti gösterilir, simüle fiyatlar "simüle" diye işaretlenir.
- **Anahtar güvenliği:** SerpApi anahtarı yalnızca user-secrets'ta durur, loglanmaz ve hata iletilerine yazılmaz; kullanıcıya ham sağlayıcı hatası gösterilmez ("Uçuş servisine şu an ulaşılamıyor.").
- **Simüle sağlayıcı:** rota, tarih ve günün sayısından türetilen kararlı (aynı girdi, aynı sonuç) rastgelelikle fiyat üretir; varsayılan sağlayıcıdır, dış istek atmaz.
- **Alarm kontrolü SerpApi'ye hiçbir koşulda istek atmaz.** `Alerts:Provider=SerpApi` ise fiyat yalnızca arama önbelleğinden okunur; kayıt yoksa o alarm atlanır.

### 7.2 ADSB.lol (canlı uçak konumu)

- **Kaynak:** [ADSB.lol](https://www.adsb.lol/) (erişim tarihi: 19 Aralık 2026).
- **Kullanılan uçlar:** `v2/point/{lat}/{lon}/{dist}` (çevredeki uçaklar) ve `v2/callsign/{callsign}`. Konumu ya da kimliği olmayan uçaklar elenir. Alanlar: çağrı kodu, kayıt, tip, konum, irtifa (ft), yer hızı (kt), yön, yerde mi.
- **Önbellek:** API tarafında bellek içi; çevre sorgusu 30 sn, çağrı kodu sorgusu 10 sn.
- **Günlük kota ve 429:** ADSB.lol anahtarsız kullanımda IP başına günlük istek sınırı uygular; dolunca 429 döner. API bunu **429** olarak istemciye iletir (varsa `Retry-After` başlığıyla); diğer ADSB.lol hataları **502**'dir. Web haritası 429 alınca otomatik yenilemeyi **5 dakika** durdurur ve "Şimdi dene" düğmesi gösterir; harita normalde 30 sn'de bir, takip modunda 20 sn'de bir (çağrı koduyla) ve 60 sn'de bir (genel görünüm) yenilenir. Mobil harita normalde 30 sn'de bir, sefer takibinde 20 sn'de bir yenilenir; 429 alınca en az 3 dakika (`Retry-After` daha uzunsa o süre boyunca) istek göndermez, "Şimdi dene" düğmesi yoktur. Sınırın sayısal değeri bu belgede verilmemiştir.
- **Lisans ve atıf:** harita verisi için web'de "Veri: ADSB.lol (ODbL)" ve "© OpenStreetMap contributors" atfı gösterilir; mobilde ADSB.lol ve OpenStreetMap bağlantıları atıf olarak yer alır (mobildeki etikette "ODbL" ibaresi yoktur). Veri ODbL kapsamındadır, atıf gereklidir.

### 7.3 IATA → ICAO çağrı kodu eşleştirmesi

Sefer numarasındaki **IATA havayolu kodu** (örn. `TK`), ADS-B çağrı kodunda kullanılan **ICAO önekine** (`THY`) çevrilir ve sefer numarasıyla birleştirilir: `TK 1865` → `THY1865`. Davranış (`api/Services/AirlineCodes.cs`):

- Giriş `TK1865`, `TK 1865`, `tk1865` biçimlerini kabul eder; numaranın başındaki sıfırlar atılır (çağrı kodlarında yazılmaz).
- Tabloda **26 havayolu** vardır (örn. TK→THY, PC→PGT, LH→DLH, BA→BAW, EK→UAE, FR→RYR). Tabloda olmayan havayolu için "Bu havayolu için canlı takip desteklenmiyor." (400).
- FR, U2 ve W6 gibi bazı gruplar bağlı şirketlerinde farklı önek kullanır; yalnızca ana önek aranır.
- Eşleştirmenin sınırları bölüm 12'dedir.

---

## 8. Ek kapsam: mobil uygulama ve fiyat alarmı

Plan belgesi web odaklıdır; mobil uygulama ve fiyat alarmı proje kapsam belgesinde (docs/kapsam.md) tanımlanan ek kapsamdır.

### 8.1 Flutter mobil uygulaması

Android için Flutter uygulaması web ile **aynı API'yi** kullanır (varsayılan adres emülatörde `http://10.0.2.2:5199`; `--dart-define=API_BASE_URL=...` ile değiştirilir). Ekranlar (`mobile/lib/screens`): ana ekran ve alt gezinme, uçuş arama, sefer detayı, canlı harita (mini harita, irtifa göstergesi, kayıtlı seferden canlı takip, çağrı kodu sefer numarasından türetilir; tam ekran haritada elle çağrı kodu araması: bulunan uçağa gidilip ayrıntısı açılır, web'deki gibi sürekli takip modu yoktur), uçuş listem (alarm kurma ve alarmlı seferin son fiyatı dâhil), bildirimler (tek tek ya da topluca okundu; alt gezinmedeki okunmamış rozeti uygulama açıkken 30 sn'de bir yenilenir; sayı artarsa "Yeni bildirim var" banner'ı çıkar ve "Aç" bildirimler sekmesine götürür; ilk yüklemede, giriş/çıkışta, sayı aynı kalınca ya da azalınca çıkmaz), hesap (giriş/kayıt), yönetici için kullanıcı listesi ve alarm araçları. İstemci katmanı: `account`, `aircraft`, `alerts`, `flight`, `user_flights` API istemcileri. JWT `flutter_secure_storage` ile saklanır. Düz HTTP yalnızca debug yapılandırmasında ve yalnızca `10.0.2.2`, `localhost`, `127.0.0.1` için açıktır. Hedef platform Android'dir (`ios/` klasörü yok); `web/` klasörü yalnızca geliştirme sırasında tarayıcı önizlemesi içindir. Testler: 5 test dosyası, `flutter test` ile 32 test geçti (bölüm 10).

### 8.2 Fiyat alarmı ve bildirim sistemi

Kapsam belgesindeki ifade: "Fiyat alarmı: kullanıcı rota, tarih ve hedef fiyat belirler; sistem günde bir kez fiyatı kontrol eder." Uygulamada rota ve tarih, alarmın bağlandığı listedeki seferden alınır; kontrol günde bir kez (varsayılan 24 saat) yapılır. Kurallar (`PriceAlertService`, `AlertCheckService`):

- Alarm, kullanıcının **listesindeki bir sefere** hedef fiyatla (USD, 2 ondalık) kurulur; bir seferde aynı anda yalnızca **bir aktif alarm** olabilir (409).
- Kalkış saati geçmiş sefere alarm kurulamaz. Kontrol sırasında kalkışı geçen alarm pasife alınır.
- Fiyat hedefe eşit ya da hedefin altına indiğinde **bir kez** bildirim üretilir ("TK 1865 fiyatı hedefinize indi: 215 USD (hedef 220 USD)"); alarm "tetiklendi" olur. Fiyat hedefin üstüne çıkınca alarm **yeniden kurulur**, bir sonraki düşüşte yeniden bildirim gelir (duman testi #70–84).
- Her kontrolde bakılan fiyat `PriceHistory`'ye yazılır; aynı seferi bekleyen alarmlar için fiyat tek kez alınır.
- Fiyat kaynağı sırasıyla: yönetici sahte fiyatı → (`Alerts:Provider`'a göre) simüle fiyat ya da SerpApi arama önbelleği. Dış servise istek atılmaz.
- **Yönetici sahte fiyat aracı:** kapsam belgesindeki "simüle sağlayıcıda yöneticinin fiyatı elle değiştirebildiği test işlevi" karşılığıdır; veritabanında (`PriceOverrides`) tutulur ve kaldırılana kadar geçerlidir, arama sonuçlarına da yansır.
- **Arayüz:** web'de Uçuşlarım sayfasında "Alarm kur", zil ve bildirim sayfası, yönetici "Alarmlar ve sahte fiyat" sayfası; mobilde alarm kurma/kaldırma, bildirim listesi ve rozeti, yönetici alarm kontrolü ve sahte fiyat; alarmlı seferin son fiyatı hem web'de hem mobilde gösterilir. 5 dakikalık demo akışı [demo-senaryosu.md](demo-senaryosu.md) dosyasındadır.
- **Bildirim türü:** yalnızca uygulama içi bildirim vardır. Kapsam belgesinde "zamana bağlı olarak eklenecektir" denen Firebase Cloud Messaging (telefona anlık bildirim) depoda yoktur.

---

## 9. Güvenlik

| Konu | Uygulama |
|---|---|
| **Gizli bilgiler** | Bağlantı dizesi, `Jwt:Key`, `Admin:*`, `SerpApi:Key` yalnızca `dotnet user-secrets` (ya da ortam değişkeni) ile verilir; repoda yoktur. `.gitignore` `bin/`, `obj/`, `.vs/`, `*.user`, `.env`, `appsettings.Development.json`, `secrets.json` dosyalarını kapsar. `appsettings.json` dosyaları izlenir ve gizli değer içermez |
| **Sızıntı denetimi** | 27 Aralık 2026 itibarıyla çalışma ağacı ve tüm git geçmişi tarandı: geliştirme ortamındaki gerçek bağlantı dizesi, veritabanı parolası, `Jwt:Key`, SerpApi anahtarı ve yönetici bilgileri hiçbirinde bulunmadı; `appsettings.Development.json`, `secrets.json`, `.env`, keystore ve `local.properties` hiç commit edilmemiş |
| **Parola** | Identity parola özeti; en az 6 karakter + 1 rakam; benzersiz e-posta. Yönetici parolası belgelere ve betiklere yazılmaz, `Admin:Password` ayarından okunur |
| **Hesap kilitleme** | 5 hatalı denemede 5 dk (bölüm 5.2); API ve web ortak |
| **Rol kontrolü** | `[Authorize(Roles = "Admin")]` (API ve web); kullanıcı verisi uç noktalarında kimlik her zaman oturumdan alınır; başkasının kaydına erişim 404 döner |
| **Web istekleri** | Tüm POST formlarında anti-forgery belirteci; üretimde HSTS ve hata sayfası (Development dışında) |
| **API hataları** | Ham sağlayıcı hatası, SerpApi anahtarı ve istisna ayrıntıları kullanıcıya/loga yazılmaz |
| **CORS** | Yalnızca Development'ta ve yalnızca `http://localhost:7357` (Flutter web önizleme) için |
| **Mobil** | Belirteç `flutter_secure_storage`'da; düz HTTP yalnızca debug ve yerel adreslerde |

**NuGet güvenlik uyarıları: giderildi (19.12.2026).** `dotnet restore` çıktısında üç paket için NU1902/NU1903 uyarısı vardı. Üçü için de düzeltilmiş sürüm 10.0.16'dır; aynı ana sürüm içinde (10.0.x) kararlı yama sürümüne çıkılarak giderildi. Güncellemeden sonra `dotnet list package --vulnerable --include-transitive` üç projede de güvenlik açığı olan paket bildirmiyor ve `dotnet build` 0 uyarı, 0 hata veriyor.

| Paket | Önce | Sonra | Uyarı |
|---|---|---|---|
| `Microsoft.AspNetCore.Identity.EntityFrameworkCore` | 10.0.14 | 10.0.16 | NU1902, orta (GHSA-47j5-f64q-w7xc) |
| `Microsoft.Extensions.Identity.Core` (geçişli) | 10.0.14 | 10.0.16 | NU1902 orta, NU1903 yüksek (GHSA-fq9x-gv3c-8fxr) |
| `Microsoft.Bcl.Cryptography` (geçişli, API'ye doğrudan başvuru eklendi) | 10.0.2 | 10.0.16 | NU1903, yüksek (GHSA-jhxf-6qff-p2jg) |

Aynı ana sürüm içinde tutarlılık için `Microsoft.EntityFrameworkCore.Design`, `Microsoft.AspNetCore.Authentication.JwtBearer` ve `Microsoft.AspNetCore.OpenApi` paketleri de 10.0.16'ya çıkarıldı. Bu bildirimler ilgili .NET çalışma zamanı paketlerini de kapsar; geliştirme makinesindeki çalışma zamanı 10.0.12'dir ve onun güncellenmesi depo dışında, makine düzeyinde bir işlemdir.

**Bilinen güvenlik eksikleri:** (1) API'de giriş/kayıt için hız sınırlayıcı yoktur (yalnızca hesap kilidi); (2) JWT için yenileme veya iptal uç noktası yoktur, belirteç 8 saat geçerlidir; (3) Leaflet betiği ve stili `unpkg.com` CDN'inden yüklenir; sürüm sabit (`1.9.4`) ve `integrity` (SRI) öznitelikli olduğundan değiştirilmiş dosya çalışmaz, ancak harita CDN erişimine bağlıdır.

---

## 10. Test

Depoda **.NET birim test projesi yoktur**; API ve web, uçtan uca bir duman testi betiğiyle sınanır. Mobilde Flutter testleri vardır.

### 10.1 Duman testi (`docs/test/smoke-test.ps1`)

Betik çalışan API ve web'e karşı HTTP istekleri atar, sonuçları `docs/test/sonuc.md` dosyasına yazar. Dış servise (SerpApi, ADSB.lol) istek atmaz.

- **Sonuçlar:** `docs/test/sonuc.md` en son çalıştırmanın tam tablosunu içerir; 12 Aralık çalıştırmasının tablosu dosyanın git geçmişindeki önceki sürümündedir.

  | Tarih | Commit | Ortam | Sonuç |
  |---|---|---|---|
  | 12 Aralık 2026 | `9838b99` | Geliştirme ortamı | 177 kontrol: **177 PASS**, 0 FAIL, 0 SKIP (112 API + 65 web) |
  | 19 Aralık 2026 | `4b84781` üzerine, NuGet 10.0.16 güncellemesini içeren sürüm | Depodan temiz klon, ayrı veritabanı (`ucustakip_nuget_testi`); tam tablo `sonuc.md`'nin git geçmişinde | 177 kontrol: **177 PASS**, 0 FAIL, 0 SKIP |
  | 27 Aralık 2026 | `319c7ed` | Depodan temiz klon, geçici ayrı veritabanı (testten sonra silindi); tam tablo `sonuc.md` içinde | 177 kontrol: **177 PASS**, 0 FAIL, 0 SKIP |

  Aynı betik `d570970` sürümünde de temiz klonda 177/177 geçmişti; o çalıştırmanın ayrıntılı kaydı tutulmadı.

- Kapsam: kayıt/giriş/parola kuralları; token'sız/imzası bozuk/yetkisiz erişim (401/403); kişisel liste ve kullanıcılar arası yalıtım; aircraft parametre doğrulamaları; fiyat alarmı yaşam döngüsü (kurma, tetikleme, tekrar tetiklememe, yeniden kurulma, ikinci düşüş, silme, sefer silinince alarmın silinmesi); bildirimler (okundu, tümünü okundu, başkasının bildirimi); yönetici sahte fiyat ve alarm kontrolü; web sayfalarında rol yönlendirmeleri ve anti-forgery; hesap kilitleme (API ve web ortak kilit, sayaç sıfırlama, var olmayan e-posta).
- Betik test hesapları (`smoke-...@example.com`) ve `ZZ 99xx` seferleri bırakır; temizleme SQL'i `sonuc.md` içindedir.

**Sınırlar:** betik dış servisleri çağırmaz; gerçek SerpApi ve ADSB.lol yanıtlarıyla yapılan el testleri bölüm 10.3'tedir. Paralel isteklerle kilit/çakışma senaryosu içermez.

### 10.2 Flutter testleri

`mobile/test` altında 5 dosya (`aircraft_map`, `flight_api_client`, `notifications`, `user_flights`, `widget`). 19.12.2026'da temiz klonda `flutter test`: **23 test geçti**; `flutter analyze`: hata yok, 16 bilgi düzeyi uyarı (kullanımdan kalkan `material.dart` üyeleri). O tarihte `flutter build apk --debug` AGP 9.1.0 ile ancak `--android-skip-build-dependency-validation` bayrağıyla geçiyordu; AGP 9.1.1'e yükseltildikten sonra (Flutter 3.50.2) bayraksız derleme başarılı, `flutter test` yine 23/23 geçti; Flutter × AGP tablosu bölüm 11'dedir. 27.12.2026'da `f554ac1` üzerinde `flutter test`: **26 test geçti** (yeni banner testleri `notifications` dosyasındadır); `flutter analyze`: hata yok, 16 bilgi düzeyi uyarı. 27.12.2026'da Pixel_8 emülatöründe `f554ac1` ile elle (adb ile sürülen, otomatik test olmayan) bir denemede banner, alarm kontrolünün yanıtından yaklaşık 7,6 sn sonra göründü ve kontrol tekrarlandığında yinelenmedi. 27.12.2026'da `319c7ed` üzerinde `flutter test`: **32 test geçti** (son fiyat testleri `user_flights`, çağrı kodu araması testleri `aircraft_map` dosyasında); `flutter analyze`: hata yok, 16 bilgi düzeyi uyarı. Aynı sürüm emülatörde elle denendi: (A) alarm kartında kontrolden önce "Henüz kontrol edilmedi", sahte fiyat ve alarm kontrolünden sonra web'dekiyle aynı "Son fiyat" metni görüldü; (B) havadaki bir uçak çağrı koduyla bulundu, olmayan kodda "Bulunamadı", boş girdide uyarı çıktı. 429 ve ağ hatası durumları yalnızca widget testinde sınandı.

### 10.3 El ile test akışları

- [demo-senaryosu.md](demo-senaryosu.md): 10 adımlık fiyat alarmı ve bildirim akışı (kullanıcı + yönetici).
- `docs/kurulum.md`: web ve mobil çalıştırma; temiz kurulum denetimi (migration, API, web, duman testi, mobil derleme).
- **Gerçek SerpApi ve ADSB.lol ile el testleri yapılmıştır.** Kanıtlar:
  - `docs/samples/serpapi_ist_fco.json`: SerpApi'den alınmış gerçek yanıt (IST→FCO, 30.12.2026 kalkışı, `status: Success`, 15.11.2026 13:42 UTC).
  - `docs/samples/adsblol_ist.json`: ADSB.lol'dan alınmış gerçek yanıt (İstanbul çevresi, 39 uçak, 1.12.2026 08:30 UTC).
  - `docs/samples/adsblol_callsign.json`: çağrı koduyla sorgunun gerçek yanıtı (1 uçak, 5.12.2026 06:46 UTC).
  - `docs/test/sonuc.md`: duman testi dış servisleri çağırmaz; bu uç noktaların parametre doğrulamasını (#34–45) ve yetki davranışını sınar. Gerçek yanıtların ayrıştırılması bu örnek dosyalarla yapılan el testlerine dayanır.

---

## 11. Kurulum özeti

Ayrıntılı adımlar, gizli ayar tabloları ve sık karşılaşılan hatalar için **[kurulum.md](kurulum.md)** dosyasına bakın. Özet:

1. **Gereksinimler:** Git, .NET SDK 10.0.x, PostgreSQL (18.6 ile denendi), `dotnet-ef` 10.x; mobil için Flutter 3.50.2 (3.47.6 ile de denendi) ve Android Studio/SDK.
2. **Gizli ayarlar** (`dotnet user-secrets`, api ve web için ayrı): `ConnectionStrings:Default` (ikisinde de), `Jwt:Key` (≥32 bayt), `Admin:Email`/`Admin:Password`; isteğe bağlı `Flights:*`, `SerpApi:Key`, `Alerts:*`, web için `ApiBaseUrl`.
3. **Veritabanı:** `dotnet ef database update --project data --startup-project api` (rol `CREATEDB` yetkisine sahipse veritabanını da oluşturur). Roller ve yönetici hesabı API açılışında oluşur.
4. **Çalıştırma:** API (`https` profili, 7114) → web (`https` profili, 7107). Mobil için API `http` profiliyle (5199) başlatılır, emülatör `10.0.2.2:5199` adresini kullanır; web `ApiBaseUrl` ayarı `http://localhost:5199` yapılır.
5. **Doğrulama:** `docs/test/smoke-test.ps1`.

**Android derlemesi (Flutter × AGP):**

| Flutter | AGP | Sonuç |
|---|---|---|
| 3.50.2 (Furkan) | 9.1.0 | Bayraksız derleme AGP doğrulama hatasıyla durdu; `--android-skip-build-dependency-validation` ile geçti (19.12.2026 temiz kurulum denetimi) |
| 3.50.2 (Furkan) | 9.1.1 | `flutter build apk --debug` **bayraksız başarılı** (`app-debug.apk`, yaklaşık 8 dk 14 sn); `flutter test`: **23 test geçti** (20.12.2026, `b8748f4`) |
| 3.47.6, Dart 3.13.5 (Hakkı) | 9.1.0 | `flutter build apk --debug` **bayraksız başarılı**; `flutter test`: 23/23 geçti (20.12.2026, Hakkı'nın makinesi) |
| 3.47.6, Dart 3.13.5 (Hakkı) | 9.1.1 | `flutter build apk --debug` **bayraksız başarılı**; `flutter test`: 23/23 geçti (20.12.2026, Hakkı'nın makinesi) |

AGP 9.1.1 için Gradle 9.3.1 yeterlidir (AGP 9.1.x asgari Gradle sürümü 9.3.1). Derlemede Flutter, Gradle 9.3.1, AGP 9.1.1 ve Kotlin için "desteği yakında düşecek" uyarıları verir (önerilen: Gradle ≥ 9.5.0, AGP ≥ 9.3.1, Kotlin ≥ 2.4.20); bunlar uyarıdır, derlemeyi durdurmaz. Hakkı'nın satırları, kendi makinesinde ve kendi agent'ı ile hazırladığı 20 Aralık makine raporuna dayanır (bu çalışmada yeniden denenmedi). Hakkı'nın makinesinde `flutter analyze` analiz sunucusu hata verdi, `dart analyze` ise temiz çıktı.

Temiz kurulum denetiminde bulunan eksikler: README'deki kurulum bölümü boştu (denetimden sonra dolduruldu); `dotnet-ef` için araç manifesti yok; Android derlemesi AGP 9.1.0 ile Flutter 3.50.2'nin istediği en az 9.1.1 sürümü arasında uyumsuzdu (AGP 9.1.1'e yükseltilerek giderildi, yukarıdaki tablo); `mobile/pubspec.lock` izleniyor ve `flutter pub get` ile değişerek `git pull` çakışmasına yol açıyor.

---

## 12. Bilinen kısıtlar

1. **Harf ekli çağrı kodları.** Sefer numarasından türetilen çağrı kodu (`TK1865` → `THY1865`) gerçek çağrı koduyla her zaman tutmaz; `THY92A` gibi harfli kodlar bu yolla bulunamaz ve havada olsa bile 404 döner. Bu eşleştirme kapsam dışı bırakılmıştır (kod yorumları ve `by-flight` uç noktası belgesi).
2. **Takipte tarihin yok sayılması.** `by-flight` ve web/mobil "Canlı takip et" yalnızca sefer numarasını gönderir; seferin tarihi kullanılmaz. Aynı sefer numarasıyla şu an havada olan uçak, listedeki seferin tarihi başka bir gün olsa bile bulunur ve gösterilir. (Kod: `AircraftController.ByFlight` tarih parametresi almaz.) Canlı konum yalnızca **havadaki** uçaklar için vardır.
3. **Paralel girişte kilit aşımı.** API girişi, hesabın kilitli olup olmadığını okuyup parolayı denedikten sonra hatalı deneme sayacını ayrı bir adımda artırır (`AccessFailedAsync`); bu adımlar tek işlem içinde atomik değildir. Aynı hesaba aynı anda gelen çok sayıda hatalı istek sayacı gerçek deneme sayısından az artırabilir ve beş denemeyi aşabilir (kod incelemesine göre). Bu, kod incelemesine göre yazılmıştır; elle denenmedi. Duman testi yalnızca ardışık denemeleri sınar.
4. **ADSB.lol günlük kotası.** Anahtarsız kullanımda IP başına günlük istek sınırı vardır; dolunca harita ve takip 429 verir. Önlemler: sunucu tarafı 30/10 sn önbellek, seyrek yenileme, 429'da web'de 5 dk mola ve "Şimdi dene", mobilde en az 3 dk mola.
5. **Simüle fiyatlar.** Varsayılan sağlayıcı gerçek fiyat vermez; sonuçlar "simüle" rozetiyle işaretlenir. SerpApi kotası (ayda 200/250) dolunca da simüleye düşülür. Alarm kontrolü her zaman simüle fiyat, yönetici sahte fiyatı ya da SerpApi **önbelleği** kullanır; gerçek zamanlı SerpApi fiyatı kullanmaz.
6. **Fiyat ve alarm kapsamı.** Alarm yalnızca hedef fiyat türündedir ve yalnızca USD cinsindendir; "fiyat düşüşü" türü ve rota fiyat geçmişi ekranı yoktur. Tek aktarmasız seferler alınır.
7. **Saat dilimi.** Kalkış/varış saatleri havalimanı yerel saati olarak (saat dilimi bilgisi olmadan) saklanır; "kalkışı geçti" kontrolü sunucunun yerel saatiyle yapılır.
8. **Havayolu tablosu** 26 havayoluyla sınırlıdır.
9. **Bildirim.** Yalnızca uygulama içi; telefona anlık bildirim (FCM) yok. Mobildeki "Yeni bildirim var" banner'ı yalnızca uygulama açıkken çıkar; 30 sn'lik yenilemeye bağlı olduğu için gecikebilir.
10. **Kullanıcı yönetimi.** Yönetici kullanıcıları yalnızca listeler; düzenleme/silme yok (kullanıcı silen bir uç nokta bulunmaz).
11. **Aircraft tablosunun doldurulmaması.** `Aircraft` ve `Flights.AircraftId` şemada duruyor ama kodda doldurulmuyor.
12. **Fiyat geçmişinin arayüzde gösterilmemesi.** Kontrol edilen fiyatlar `PriceHistory` tablosuna yazılıyor; rota için geçmiş ekranı ya da uç noktası yok.
13. **Test ve altyapı.** .NET birim testi yok; Leaflet CDN'e bağımlı.
14. **Flutter'ın yeni sürüm uyarıları.** Android derlemesi Gradle 9.3.1, AGP 9.1.1 ve Kotlin ile "desteği yakında düşecek" uyarıları veriyor; Flutter Gradle ≥ 9.5.0, AGP ≥ 9.3.1 ve Kotlin ≥ 2.4.20 öneriyor. Uyarılar derlemeyi durdurmuyor (bayraksız derleme ve 32 test geçiyor); teslim öncesi risk almamak için bu sürümlere yükseltilmedi.

---

## 13. İş bölümü

### 13.1 Plan belgesindeki 9 haftalık plan

Plan belgesinde 9 haftalık bir takvim ve her hafta için bir **lider** tanımlıdır: 1–5. haftalarda Hakkı Erdem Çelik, 6–9. haftalarda Furkan Günel. "İkisi" yazan haftalarda iki üye birlikte çalışır.

| Hafta | Plan belgesindeki konu | Lider | Çalışan |
|:-:|---|---|---|
| 1 | Gereksinimler, ekran taslakları, API bağlantıları | Hakkı | ikisi |
| 2 | Web/API altyapısı | Hakkı | — |
| 3 | PostgreSQL, kayıt, roller | Hakkı | — |
| 4 | SerpApi arama ve detay | Hakkı | — |
| 5 | ADSB haritası | Hakkı | — |
| 6 | Kişisel liste ve sefer–uçak eşleştirmesi | Furkan | — |
| 7 | Yetkilendirme ve işlev testleri | Furkan | ikisi |
| 8 | Çalıştırılabilir sürüm, kurulum açıklaması ve rapor | Furkan | ikisi |
| 9 | Son kontroller ve teslim | Furkan | ikisi |

### 13.2 Plandan sapmalar

Plan belgesinde lider ve sorumlu üye haftalara göre atanmıştı. Uygulamada liderlik haftalık koordinasyon, sunum ve teslim sorumluluğu olarak yürütüldü; geliştirme iş bölümü Furkan Günel: web, API ve veri katmanı, Hakkı Erdem Çelik: Flutter mobil uygulama şeklinde gerçekleşti.

### 13.3 Git commit sayıları

`068d95e` commit'ine kadar (bu commit dâhil) depoda 87 commit vardır (`git shortlog -sn 068d95e`). Tablodaki `mobile/` dağılımı da aynı sayıma aittir.

| Üye | Toplam commit | `mobile/` altında dosya değiştiren | `mobile/` dışında dosya değiştiren |
|---|:-:|:-:|:-:|
| Furkan Günel | 72 | 4 (`.gitkeep`, Android Gradle Plugin yükseltmesi ve `mobile/README.md` düzeltmeleri) | 69 |
| Hakkı Erdem Çelik | 15 | 15 | 3 (`api/Program.cs` ve `api/Controllers/AuthController.cs`) |

Bir commit hem `mobile/` içindeki hem dışındaki dosyalara dokunabildiği için iki sütun birden sayılır; sütun toplamı toplam commit sayısından büyük olabilir.

Furkan Günel'in sayısına, git'te "Furkan" adıyla görünen ilk "Initial commit" dâhildir.

---

## 14. Sonuç ve gelecek çalışma

**Sonuç.** Ortak bir veri katmanı ve API üzerinde çalışan web ve Android uygulaması geliştirildi: kullanıcılar uçuş arayabiliyor, seferleri listelerine ekleyebiliyor, uçakları canlı haritada takip edebiliyor ve hedef fiyat alarmı kurup bildirim alabiliyor. SerpApi'nin sınırlı kotası önbellek, aylık sayaç ve simüle yedekle yönetildi; ADSB.lol'un günlük sınırı önbellek, seyrek yenileme ve 429 yönetimiyle karşılandı. Güvenlik tarafında rol bazlı yetkilendirme, hesap kilitleme, kullanıcı verisi yalıtımı ve gizli bilgilerin repo dışında tutulması sağlandı; 177 kontrollük duman testi ve 32 Flutter testi geçiyor. Kapsamın yönetici kullanıcı yönetimi, rota fiyat geçmişi ve telefona anlık bildirim kısımları tamamlanamadı (bölüm 1, 12).

**Gelecek çalışma (öncelik sırasına göre öneriler):**

1. `mobile/pubspec.lock` politikasını belirlemek.
2. Flutter'ın önerdiği daha yeni sürümlere geçmek: Gradle ≥ 9.5.0, AGP ≥ 9.3.1, Kotlin ≥ 2.4.20 (şu an Gradle 9.3.1, AGP 9.1.1; uyarılar derlemeyi durdurmuyor, teslim öncesi risk almamak için yükseltilmedi; bölüm 12).
3. Bağımlılık yama sürümlerinin düzenli izlenmesi (NuGet güvenlik uyarıları 19.12.2026'da giderildi, bölüm 9) ve geliştirme makinesindeki .NET çalışma zamanının güncellenmesi.
4. Fiyat geçmişinin arayüzde gösterilmemesinin giderilmesi (rota için fiyat geçmişi ekranı/uç noktası) ve "fiyat düşüşü" alarm türü.
5. Firebase Cloud Messaging ile Android anlık bildirimi.
6. Yöneticinin kullanıcı düzenleme/silme araçları.
7. Giriş için hız sınırlayıcı, JWT yenileme/iptal ve kilitlemenin eşzamanlı isteklere karşı sağlamlaştırılması.
8. Canlı takipte tarih kontrolü, havayolu tablosunun genişletilmesi ve harfli çağrı kodları için alternatif eşleştirme (örn. rota ve konuma dayalı).
9. .NET birim/entegrasyon testleri ve sürekli entegrasyon.
10. Aircraft tablosunun doldurulmamasının giderilmesi (tablonun kullanılması ya da kaldırılması).
11. Üretim dağıtımı için yapılandırma (HTTPS, gizli yönetimi, sağlık denetimi).

---

## 15. Kaynaklar ve lisanslar

**Proje içi belgeler:** [kapsam.md](kapsam.md), [veri-modeli.dbml](veri-modeli.dbml), [demo-senaryosu.md](demo-senaryosu.md), [kurulum.md](kurulum.md), [test/sonuc.md](test/sonuc.md), `mobile/README.md`, örnek API yanıtları `docs/samples/` (SerpApi ve ADSB.lol).

**Dış kaynaklar:**

| Kaynak | Adres | Kullanım |
|---|---|---|
| SerpApi — Google Flights API | https://serpapi.com/google-flights-api (erişim: 19 Aralık 2026) | Uçuş arama ve fiyat |
| ADSB.lol | https://www.adsb.lol/ (erişim: 19 Aralık 2026); API: `https://api.adsb.lol` | Canlı uçak konumu |
| OpenStreetMap | https://www.openstreetmap.org/copyright | Harita karoları ve atıf |
| Leaflet | https://leafletjs.com/ | Web haritası |
| ASP.NET Core, Entity Framework Core, Identity | https://learn.microsoft.com/aspnet/core | Uygulama çatısı ve belgeler |
| Npgsql EF Core sağlayıcısı, PostgreSQL | https://www.npgsql.org/efcore/ ; https://www.postgresql.org/docs/ | Veritabanı |
| Flutter, `flutter_map` | https://docs.flutter.dev/ ; https://pub.dev/packages/flutter_map | Mobil uygulama |
| dbdiagram.io | https://dbdiagram.io | İlk veri modeli diyagramı |
| dbml-renderer | https://github.com/softwaretechnik-berlin/dbml-renderer | Güncel veri modeli diyagramı |

**Lisanslar.** Proje lisansı: Ders projesi; lisans belirtilmemiştir. Kullanılan bileşenlerin lisansları aşağıdadır; bu tablo genel bilgidir, ayrıntı için paketlerin kendi sayfalarına bakınız:

| Bileşen | Lisans |
|---|---|
| ADSB.lol verisi | ODbL kapsamında, atıf gerekli |
| OpenStreetMap verisi | ODbL kapsamında, atıf gerekli: "© OpenStreetMap contributors" |
| Leaflet | BSD 2-Clause |
| Bootstrap, jQuery, jQuery Validation | MIT |
| ASP.NET Core, EF Core | MIT |
| Flutter | BSD 3-Clause |
| PostgreSQL | PostgreSQL License |
| SerpApi | Ticari hizmet; koşullar için resmî sayfaya bakınız |
