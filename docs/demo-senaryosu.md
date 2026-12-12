# Demo senaryosu: fiyat alarmı ve bildirim

Süre yaklaşık 5 dakika. Dış servise istek gitmez (simüle fiyat + sahte fiyat).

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

## Bilinmesi gerekenler

- Hedefi seferin görünen fiyatının epey altında seç (örnekte 40). Yüksek bir hedef, sahte fiyat girmeden de tetiklenebilir.
- Aynı düşüş için ikinci bildirim üretilmez. Tekrar göstermek için sahte fiyatı hedefin üstüne çekip kontrol et, sonra yeniden altına çek.
- Simüle sefer numaraları her gün değişir; seferi demodan hemen önce ekle.
- Günlük otomatik kontrol API'de çalışır (açılıştan 1 dakika sonra, sonra 24 saatte bir); web'deki düğme aynı kontrolü hemen yapar.
- Sahte fiyat veritabanında tutulur; kaldırılmazsa kalır ve arama sonuçlarına da yansır (API simüle sağlayıcıdayken).
