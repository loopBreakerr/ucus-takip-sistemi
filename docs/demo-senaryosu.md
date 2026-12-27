# Demo senaryosu: fiyat alarmı ve bildirim

Web akışı yaklaşık 5 dakika, ardından isteğe bağlı mobil akış. Fiyat akışı dış servise istek atmaz (simüle fiyat + sahte fiyat); yalnızca mobildeki çağrı kodu araması adımı (M8) ADSB.lol'a istek atar.

## Hazırlık

1. Veritabanını güncelle:

   ```powershell
   dotnet ef database update --project data --startup-project api
   ```

2. API'yi ve web'i ayrı terminallerde başlat:

   ```powershell
   dotnet run --project api --launch-profile https
   ```

   ```powershell
   dotnet run --project web --launch-profile https
   ```

3. Web: <https://localhost:7107>. Yönetici hesabı api user-secrets'taki `Admin:Email` / `Admin:Password` değerleridir.
4. İki oturum aç: normal bir pencerede **kullanıcı**, gizli pencerede **yönetici**.

## Adımlar

| # | Kim | Yapılacak | Beklenen |
|---|---|---|---|
| 1 | Kullanıcı | **Kayıt ol** / **Giriş yap** | Üst menüde zil ve **Uçuşlarım** görünür |
| 2 | Kullanıcı | **Uçuş Ara**: IST → ESB, ileri bir tarih. Bir seferde **Listeme ekle** | "… listenize eklendi." |
| 3 | Kullanıcı | **Uçuşlarım**: hedef fiyat olarak `40` yaz, **Alarm kur** | Satırda **Aktif**, hedef 40 USD |
| 4 | Yönetici | **Yönetim → Alarmlar ve sahte fiyat**: aynı sefer numarası, aynı kalkış tarihi, fiyat `35`, **Sahte fiyatı kaydet** | Sahte fiyat listede görünür |
| 5 | Yönetici | **Alarmları şimdi kontrol et** | "Kontrol tamamlandı: … 1 tetiklendi" |
| 6 | Kullanıcı | Sayfayı yenile | Zilde **1**; satırda **Tetiklendi**, "Son fiyat: 35 USD" |
| 7 | Kullanıcı | Zile tıkla | Vurgulu bildirim: "… fiyatı hedefinize indi: 35 USD (hedef 40 USD)" |
| 8 | Kullanıcı | **Okundu** | Vurgu ve zildeki sayı kaybolur |
| 9 | Yönetici | Sahte fiyatın yanında **Kaldır** | Liste boşalır |
| 10 | Kullanıcı | **Uçuşlarım → Alarmı kaldır** | Hedef fiyat kutusu geri gelir |

## Mobil adımlar (Android emülatörü)

Web akışından sonra, aynı kullanıcı hesabı ve aynı seferle yapılır.

**Hazırlık:** mobil uygulama API'ye `http://10.0.2.2:5199` adresinden bağlanır. `https` profili bu adresteki istekleri yönlendirdiği için API'yi durdurup `http` profiliyle yeniden başlat:

```powershell
dotnet run --project api --launch-profile http
```

Emülatörü başlat, ayrı bir terminalde uygulamayı çalıştır:

```powershell
cd mobile
flutter run -d emulator-5554
```

Web açık kalabilir: yönetici sayfası ve **Uçuşlarım** doğrudan veritabanını kullanır. Web'de uçuş araması ya da canlı harita da gösterilecekse [kurulum.md](kurulum.md) bölüm 5.3'teki `ApiBaseUrl` ayarı gerekir.

Alarm kur → sahte fiyat → **Alarmları şimdi kontrol et** → rozet ve banner akışı 27.12.2026'da Pixel_8 emülatöründe denendi (banner `f554ac1`, son fiyat ve çağrı kodu araması `319c7ed`; hedef 5000, sahte fiyat 1000). Denemede yönetici adımları web sayfasından değil, aynı işi yapan API uç noktalarından yapıldı.

| # | Kim | Yapılacak | Beklenen | Emülatörde |
|---|---|---|---|---|
| M1 | Kullanıcı (mobil) | **Hesabım → Giriş yap** (web'deki hesap) | Oturum açılır | Denendi |
| M2 | Kullanıcı (mobil) | **Uçuşlarım**: web'de eklenen seferde **Hedef fiyat** olarak `40` yaz, **Alarm kur** | Seferde **Aktif**, hedef 40.00 USD; sefer daha önce kontrol edilmediyse "Henüz kontrol edilmedi", edildiyse "Son fiyat: … USD (tarih)" | Denendi |
| M3 | Yönetici (web) | Aynı sefer numarası ve kalkış tarihi için `35` yaz, **Sahte fiyatı kaydet**, sonra **Alarmları şimdi kontrol et** | "Kontrol tamamlandı: … 1 tetiklendi" | Web'den denenmedi (API ile yapıldı) |
| M4 | Kullanıcı (mobil) | Uygulama açık kalsın, en geç 30 sn bekle; çıkan uyarıda **Aç** | Rozette **1** ve "Yeni bildirim var"; **Aç** ile Bildirimler sekmesinde "… fiyatı hedefinize indi: 35 USD (hedef 40 USD)" | Denendi |
| M5 | Kullanıcı (mobil) | **Okundu say** | Rozet kaybolur | Denenmedi |
| M6 | Kullanıcı (mobil) | **Uçuşlarım → Listeyi yenile**, sonra **Alarmı kaldır** | Önce **Tetiklendi** ve "Son fiyat: 35 USD (tarih)"; kaldırınca hedef fiyat kutusu geri gelir | Yenileme ve son fiyat denendi; **Alarmı kaldır** denenmedi |
| M7 | Yönetici (web) | Sahte fiyatın yanında **Kaldır** | Liste boşalır | Web'den denenmedi (API ile yapıldı) |
| M8 | Kullanıcı (mobil) | **Uçuş Ara → Tam ekran aç**; haritada görünen bir uçağın çağrı kodunu yaz, **Ara** | Harita uçağa gider ve ayrıntısı açılır (sürekli takip başlamaz); olmayan kodda "Bulunamadı: …" | Denendi |

Sefer mobilden de eklenebilir: **Uçuş Ara → Detayı gör → Uçuşlarıma ekle** (denendi). Yönetici adımları mobilde **Hesabım → Alarmlar ve sahte fiyat** ekranından da yapılabilir (denenmedi); ancak telefonda hesap değiştirince sayaç sıfırlandığı için banner çıkmaz. Banner'ı göstermek için mobilde kullanıcı hesabında kal ve yönetici adımlarını web'den yap.

## Bilinmesi gerekenler

- Hedefi seferin görünen fiyatının epey altında seç (örnekte 40). Yüksek bir hedef, sahte fiyat girmeden de tetiklenebilir.
- Aynı düşüş için ikinci bildirim üretilmez. Tekrar göstermek için sahte fiyatı hedefin üstüne çekip kontrol et, sonra yeniden altına çek.
- Simüle sefer numaraları her gün değişir; seferi demodan hemen önce ekle.
- Günlük otomatik kontrol API'de çalışır (açılıştan 1 dakika sonra, sonra 24 saatte bir); web'deki düğme aynı kontrolü hemen yapar.
- Sahte fiyat veritabanında tutulur; kaldırılmazsa kalır ve arama sonuçlarına da yansır (API simüle sağlayıcıdayken).
