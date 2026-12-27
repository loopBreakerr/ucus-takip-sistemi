# Duman testi sonucu

Bu dosya `smoke-test.ps1` tarafından üretilir; elle düzenlemeyin.

- Tarih: 27.12.2026 15:47
- Test edilen sürüm (commit): 319c7ed
- API: http://localhost:5299
- Web: https://localhost:7207
- **Toplam 177 kontrol: 177 PASS, 0 FAIL, 0 SKIP.**

| No | Bölüm | Kontrol | Beklenen | Gelen | Sonuç |
|---:|---|---|---|---|---|
| 1 | API | Token yok: GET /api/userflights | 401 | 401 | PASS |
| 2 | API | Token yok: POST /api/userflights | 401 | 401 | PASS |
| 3 | API | Token yok: DELETE /api/userflights/{id} | 401 | 401 | PASS |
| 4 | API | Kayıt (kullanıcı A) | 201 | 201 | PASS |
| 5 | API | Kayıt (kullanıcı B) | 201 | 201 | PASS |
| 6 | API | Aynı e-postayla tekrar kayıt | 400 | 400 | PASS |
| 7 | API | Kısa şifreyle kayıt | 400 | 400 | PASS |
| 8 | API | Rakamsız şifreyle kayıt | 400 | 400 | PASS |
| 9 | API | Yanlış şifreyle giriş | 401 | 401 | PASS |
| 10 | API | Doğru girişte token (kullanıcı A) | 200, token dolu | 200 | PASS |
| 11 | API | Doğru girişte token (kullanıcı B) | 200, token dolu | 200 | PASS |
| 12 | API | GET /api/auth/me (token ile) | 200, kendi e-postası | 200 | PASS |
| 13 | API | GET /api/auth/me (token'sız) | 401 | 401 | PASS |
| 14 | API | GET /api/auth/me (imzası bozuk token) | 401 | 401 | PASS |
| 15 | API | A sefer ekler | 201, id döner | 201 | PASS |
| 16 | API | A aynı seferi tekrar ekler | 409 | 409 | PASS |
| 17 | API | Geçersiz gövde (eksik alanlar) | 400 | 400 | PASS |
| 18 | API | Geçersiz gövde (bozuk JSON) | 400 | 400 | PASS |
| 19 | API | A listeler | 200, eklenen sefer listede | 200 | PASS |
| 20 | API | B'nin listesi A'nın seferini göstermez | 200, A'nın seferi yok | 200 | PASS |
| 21 | API | B, A'nın kaydını silmeyi dener | 404 | 404 | PASS |
| 22 | API | B'nin denemesinden sonra A'nın kaydı durur | 200, sefer listede | 200 | PASS |
| 23 | API | B kendi seferini ekler | 201 | 201 | PASS |
| 24 | API | A'nın listesi B'nin seferini göstermez | 200, B'nin seferi yok | 200 | PASS |
| 25 | API | B, A ile aynı seferi ekleyebilir | 201 | 201 | PASS |
| 26 | API | B ortak seferi kendi listesinden siler | 204 | 204 | PASS |
| 27 | API | B silince A'nın aynı seferi durur | 200, sefer listede | 200 | PASS |
| 28 | API | Sahibi kendi kaydını siler | 204 | 204 | PASS |
| 29 | API | Silinmiş kaydı tekrar silme | 404 | 404 | PASS |
| 30 | API | Normal kullanıcı: GET /api/auth/users | 403 | 403 | PASS |
| 31 | API | Token yok: GET /api/auth/users | 401 | 401 | PASS |
| 32 | API | Yönetici girişi | 200, token dolu | 200 | PASS |
| 33 | API | Yönetici: GET /api/auth/users | 200 | 200 | PASS |
| 34 | API | aircraft: lat aralık dışı | 400 | 400 | PASS |
| 35 | API | aircraft: lon aralık dışı | 400 | 400 | PASS |
| 36 | API | aircraft: lat sayı değil | 400 | 400 | PASS |
| 37 | API | aircraft: lat eksik | 400 | 400 | PASS |
| 38 | API | aircraft: dist 0 | 400 | 400 | PASS |
| 39 | API | aircraft: dist 251 | 400 | 400 | PASS |
| 40 | API | aircraft: çağrı kodu tek karakter | 400 | 400 | PASS |
| 41 | API | aircraft: çağrı kodu 9 karakter | 400 | 400 | PASS |
| 42 | API | aircraft: çağrı kodunda tire | 400 | 400 | PASS |
| 43 | API | aircraft: sefer numarası yok | 400 | 400 | PASS |
| 44 | API | aircraft: sefer numarası rakamsız | 400 | 400 | PASS |
| 45 | API | aircraft: desteklenmeyen havayolu | 400 | 400 | PASS |
| 46 | API | Token yok: GET /api/pricealerts | 401 | 401 | PASS |
| 47 | API | Token yok: POST /api/pricealerts | 401 | 401 | PASS |
| 48 | API | Token yok: DELETE /api/pricealerts/1 | 401 | 401 | PASS |
| 49 | API | Token yok: GET /api/notifications | 401 | 401 | PASS |
| 50 | API | Token yok: GET /api/notifications/unread-count | 401 | 401 | PASS |
| 51 | API | Token yok: POST /api/notifications/1/read | 401 | 401 | PASS |
| 52 | API | Token yok: POST /api/notifications/read-all | 401 | 401 | PASS |
| 53 | API | Token yok: POST /api/admin/alerts/check | 401 | 401 | PASS |
| 54 | API | Token yok: POST /api/admin/price-override | 401 | 401 | PASS |
| 55 | API | Normal kullanıcı: POST /api/admin/alerts/check | 403 | 403 | PASS |
| 56 | API | Normal kullanıcı: POST /api/admin/price-override | 403 | 403 | PASS |
| 57 | API | Normal kullanıcı: DELETE /api/admin/price-override | 403 | 403 | PASS |
| 58 | API | Yönetici: sahte fiyat 300 tanımlar | 200 | 200 | PASS |
| 59 | API | Yönetici: geçersiz tarihli sahte fiyat | 400 | 400 | PASS |
| 60 | API | Alarm: A takip edeceği seferi ekler | 201, id döner | 201 | PASS |
| 61 | API | Alarm: geçersiz hedef (0) | 400 | 400 | PASS |
| 62 | API | Alarm: geçersiz hedef (negatif) | 400 | 400 | PASS |
| 63 | API | Alarm: geçersiz hedef (eksik) | 400 | 400 | PASS |
| 64 | API | Alarm: B, A'nın seferine alarm kurmayı dener | 404 | 404 | PASS |
| 65 | API | Alarm: A hedef 200 USD ile kurar | 201, id döner | 201 | PASS |
| 66 | API | Alarm: aynı sefere ikinci alarm | 409 | 409 | PASS |
| 67 | API | Alarm: A kendi alarmını sefer bilgisiyle görür | 200, sefer bilgisi | 200 | PASS |
| 68 | API | Alarm: B'nin listesinde A'nın alarmı yok | 200, alarm yok | 200 | PASS |
| 69 | API | Alarm: B, A'nın alarmını silmeyi dener | 404 | 404 | PASS |
| 70 | API | Kontrol: fiyat 300, hedefin üstünde | 200, en az 1 alarm bakıldı, hata yok | 200 | PASS |
| 71 | API | Fiyat hedefin üstündeyken bildirim yok | 0 bildirim, 0 okunmamış | 0 bildirim, 0 okunmamış | PASS |
| 72 | API | Sahte fiyat 150 (hedefin altı) | 200 | 200 | PASS |
| 73 | API | Kontrol: fiyat 150 | 200, en az 1 alarm bakıldı, hata yok | 200 | PASS |
| 74 | API | Bildirim oluştu | 1 bildirim, 1 okunmamış; en yeni: ZZ 9904 fiyatı hedefinize indi: 150 USD (hedef 200 USD) | 1 bildirim, 1 okunmamış; en yeni: ZZ 9904 fiyatı hedefinize indi: 150 USD (hedef 200 USD) | PASS |
| 75 | API | Alarm tetiklendi durumunda | isTriggered=True | isTriggered=True | PASS |
| 76 | API | Kontrol tekrar: fiyat hâlâ 150 | 200, en az 1 alarm bakıldı, hata yok | 200 | PASS |
| 77 | API | Aynı düşüş için yeni bildirim yok | 1 bildirim, 1 okunmamış | 1 bildirim, 1 okunmamış | PASS |
| 78 | API | Sahte fiyat 250 (hedefin üstü) | 200 | 200 | PASS |
| 79 | API | Kontrol: fiyat 250 | 200, en az 1 alarm bakıldı, hata yok | 200 | PASS |
| 80 | API | Alarm yeniden kuruldu | isTriggered=False | isTriggered=False | PASS |
| 81 | API | Fiyat yükselince bildirim yok | 1 bildirim, 1 okunmamış | 1 bildirim, 1 okunmamış | PASS |
| 82 | API | Sahte fiyat 180 (yeniden altı) | 200 | 200 | PASS |
| 83 | API | Kontrol: fiyat 180 | 200, en az 1 alarm bakıldı, hata yok | 200 | PASS |
| 84 | API | İkinci düşüşte yeniden bildirim | 2 bildirim, 2 okunmamış; en yeni: ZZ 9904 fiyatı hedefinize indi: 180 USD (hedef 200 USD) | 2 bildirim, 2 okunmamış; en yeni: ZZ 9904 fiyatı hedefinize indi: 180 USD (hedef 200 USD) | PASS |
| 85 | API | B, A'nın bildirimlerini görmez | 0 bildirim, 0 okunmamış | 0 bildirim, 0 okunmamış | PASS |
| 86 | API | B, A'nın bildirimini okundu yapamaz | 404 | 404 | PASS |
| 87 | API | A bir bildirimi okundu yapar | 204 | 204 | PASS |
| 88 | API | Okunmamış sayısı 1 | 2 bildirim, 1 okunmamış | 2 bildirim, 1 okunmamış | PASS |
| 89 | API | A tümünü okundu yapar | 200, 1 kayıt | 200 | PASS |
| 90 | API | Okunmamış sayısı 0 | 2 bildirim, 0 okunmamış | 2 bildirim, 0 okunmamış | PASS |
| 91 | API | Alarm: sahibi siler | 204 | 204 | PASS |
| 92 | API | Alarm: silinmiş alarmı tekrar silme | 404 | 404 | PASS |
| 93 | API | Alarm: silinen alarmın yerine yenisi kurulur | 201 | 201 | PASS |
| 94 | API | Alarm: sefer listeden çıkarılır | 204 | 204 | PASS |
| 95 | API | Alarm: seferle birlikte alarm da silinir | 200, alarm kalmadı | 200 | PASS |
| 96 | API | Yönetici: sahte fiyatı kaldırır | 204 | 204 | PASS |
| 97 | API | Yönetici: olmayan sahte fiyatı kaldırma | 404 | 404 | PASS |
| 98 | Web | Ziyaretçi: GET / | 200 | 200 | PASS |
| 99 | Web | Ziyaretçi: GET /Flights | 200 | 200 | PASS |
| 100 | Web | Ziyaretçi: GET /Map | 200 | 200 | PASS |
| 101 | Web | Ziyaretçi: GET /Account/Login | 200 | 200 | PASS |
| 102 | Web | Ziyaretçi: GET /MyFlights | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 103 | Web | Ziyaretçi: GET /Notifications | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 104 | Web | Ziyaretçi: GET /Admin/Users | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 105 | Web | Ziyaretçi: GET /Admin/Alerts | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 106 | Web | Ziyaretçi: POST /MyFlights/SetAlert | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 107 | Web | Ziyaretçi: POST /Notifications/ReadAll | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 108 | Web | Ziyaretçi: POST /Admin/CheckAlerts | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 109 | Web | Ziyaretçi: POST /Admin/SetOverride | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 110 | Web | Normal kullanıcı: giriş formu | 302 → / | 302 → / | PASS |
| 111 | Web | Normal kullanıcı: GET /MyFlights | 200 | 200 | PASS |
| 112 | Web | Normal kullanıcı: GET /Admin/Users | 302 → /Account/AccessDenied | 302 → /Account/AccessDenied | PASS |
| 113 | Web | Yönetici: giriş formu | 302 → / | 302 → / | PASS |
| 114 | Web | Yönetici: GET /Admin/Users | 200, test kullanıcısı listede | 200 | PASS |
| 115 | Web | Normal kullanıcı: GET /Admin/Alerts | 302 → /Account/AccessDenied | 302 → /Account/AccessDenied | PASS |
| 116 | Web | Normal kullanıcı: POST /Admin/CheckAlerts | 302 → /Account/AccessDenied | 302 → /Account/AccessDenied | PASS |
| 117 | Web | Normal kullanıcı: POST /Admin/SetOverride | 302 → /Account/AccessDenied | 302 → /Account/AccessDenied | PASS |
| 118 | Web | Normal kullanıcı: POST /Admin/RemoveOverride | 302 → /Account/AccessDenied | 302 → /Account/AccessDenied | PASS |
| 119 | Web | Yönetici: GET /Admin/Alerts | 200 | 200 | PASS |
| 120 | Web | Alarm: A web akışı için sefer ekler | 201, id döner | 201 | PASS |
| 121 | Web | İkinci kullanıcı: giriş formu | 302 → / | 302 → / | PASS |
| 122 | Web | Uçuşlarım: alarm formu görünür | 200; ZZ 9907; Alarm kur | 200 | PASS |
| 123 | Web | Anti-forgery token olmadan alarm kurulamaz | 400 | 400 | PASS |
| 124 | Web | Alarm: geçersiz hedef 'abc' | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 125 | Web | Alarm: geçersiz hedef 'abc': mesaj | 200; Alarm kurulamadı | 200 | PASS |
| 126 | Web | Alarm: geçersiz hedef '0' | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 127 | Web | Alarm: geçersiz hedef '0': mesaj | 200; Alarm kurulamadı | 200 | PASS |
| 128 | Web | Alarm: geçersiz hedef '-5' | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 129 | Web | Alarm: geçersiz hedef '-5': mesaj | 200; Alarm kurulamadı | 200 | PASS |
| 130 | Web | Alarm: geçersiz hedef '1.250' | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 131 | Web | Alarm: geçersiz hedef '1.250': mesaj | 200; Alarm kurulamadı | 200 | PASS |
| 132 | Web | Alarm: B, A'nın seferine kuramaz | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 133 | Web | Alarm: B, A'nın seferine kuramaz: mesaj | 200; Listenizde böyle bir sefer yok. | 200 | PASS |
| 134 | Web | Yönetici: sahte fiyat 300 | 302 → /Admin/Alerts | 302 → /Admin/Alerts | PASS |
| 135 | Web | Yönetici: sahte fiyat 300: mesaj | 200; Sahte fiyat kaydedildi | 200 | PASS |
| 136 | Web | Alarm: A 200 USD hedefle kurar | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 137 | Web | Alarm: A 200 USD hedefle kurar: mesaj | 200; hedefli alarm kuruldu | 200 | PASS |
| 138 | Web | Uçuşlarım: aktif alarm | 200; >Aktif<; <strong>200 USD</strong>; Alarmı kaldır | 200 | PASS |
| 139 | Web | Uçuşlarım: B, A'nın seferini ve alarmını görmez | 200; 'ZZ 9907' yok; 'Alarmı kaldır' yok | 200 | PASS |
| 140 | Web | Alarm: B, A'nın alarmını silemez | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 141 | Web | Alarm: B, A'nın alarmını silemez: mesaj | 200; Alarm bulunamadı. | 200 | PASS |
| 142 | Web | Yönetici: sahte fiyat 150 | 302 → /Admin/Alerts | 302 → /Admin/Alerts | PASS |
| 143 | Web | Yönetici: sahte fiyat 150: mesaj | 200; Sahte fiyat kaydedildi | 200 | PASS |
| 144 | Web | Yönetici: alarmları kontrol et | 302 → /Admin/Alerts | 302 → /Admin/Alerts | PASS |
| 145 | Web | Yönetici: alarmları kontrol et: mesaj | 200; Kontrol tamamlandı | 200 | PASS |
| 146 | Web | Uçuşlarım: tetiklenen alarm ve son fiyat | 200; >Tetiklendi<; Son fiyat: 150 USD; aria-label="Bildirimler, 1 okunmamış" | 200 | PASS |
| 147 | Web | Bildirimler: yeni bildirim vurgulu | 200; ZZ 9907 fiyatı hedefinize indi: 150 USD (hedef 200 USD); notification-unread; Tümünü okundu say | 200 | PASS |
| 148 | Web | Bildirimler: B, A'nın bildirimini görmez | 200; 'ZZ 9907 fiyatı hedefinize indi: 150 USD (hedef 200 USD)' yok | 200 | PASS |
| 149 | Web | Bildirim: B, A'nınkini okundu yapamaz | 302 → /Notifications | 302 → /Notifications | PASS |
| 150 | Web | Bildirim: B, A'nınkini okundu yapamaz: mesaj | 200; Bildirim bulunamadı. | 200 | PASS |
| 151 | Web | Bildirim: A okundu yapar | 302 → /Notifications | 302 → /Notifications | PASS |
| 152 | Web | Zilde okunmamış kalmaz | 200; ZZ 9907 fiyatı hedefinize indi: 150 USD (hedef 200 USD); aria-label="Bildirimler"; 'notification-unread' yok; 'Tümünü okundu say' yok | 200 | PASS |
| 153 | Web | Bildirim: tümünü okundu say | 302 → /Notifications | 302 → /Notifications | PASS |
| 154 | Web | Alarm: A kaldırır | 302 → /MyFlights | 302 → /MyFlights | PASS |
| 155 | Web | Alarm: A kaldırır: mesaj | 200; Fiyat alarmı kaldırıldı. | 200 | PASS |
| 156 | Web | Uçuşlarım: alarm formu geri gelir | 200; Alarm kur; 'Alarmı kaldır' yok | 200 | PASS |
| 157 | Web | Yönetici: sahte fiyatı kaldırır | 302 → /Admin/Alerts | 302 → /Admin/Alerts | PASS |
| 158 | Web | Yönetici: sahte fiyatı kaldırır: mesaj | 200; Sahte fiyat kaldırıldı. | 200 | PASS |
| 159 | Web | Yönetici: listede sahte fiyat kalmaz | 200; 'ZZ9907' yok | 200 | PASS |
| 160 | API | Kilit testi: API kilidi hesabı açılır | 201 | 201 | PASS |
| 161 | API | Yanlış şifre, 1-4. deneme | 401 401 401 401 | 401 401 401 401 | PASS |
| 162 | API | Yanlış şifre, 5. deneme (kilitlenir) | 423, hata mesajı | 423 | PASS |
| 163 | API | Kilitliyken doğru şifre | 423, hata mesajı | 423 | PASS |
| 164 | API | Kilitliyken yanlış şifre | 423, hata mesajı | 423 | PASS |
| 165 | Web | API'de kilitlenen hesap web'de de kilitli (doğru şifre) | 200, kilit mesajı | 200 | PASS |
| 166 | Web | Kilitli hesapla oturum açılmamış | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 167 | API | Kilit testi: web kilidi hesabı açılır | 201 | 201 | PASS |
| 168 | Web | 5 yanlış denemede web'de kilitlenir | 200, kilit mesajı | 200 | PASS |
| 169 | API | Web'de kilitlenen hesap API'de de kilitli (doğru şifre) | 423, hata mesajı | 423 | PASS |
| 170 | API | Kilit testi: sayaç hesabı açılır | 201 | 201 | PASS |
| 171 | API | Sayaç: 4 yanlış deneme | 401 401 401 401 | 401 401 401 401 | PASS |
| 172 | API | Sayaç: başka hesaplar kilitliyken doğru giriş | 200, token dolu | 200 | PASS |
| 173 | API | Sayaç: doğru girişten sonra 4 yanlış deneme daha | 401 401 401 401 | 401 401 401 401 | PASS |
| 174 | API | Sayaç sıfırlandığı için hâlâ kilitli değil | 200, token dolu | 200 | PASS |
| 175 | API | Var olmayan e-posta, 6 deneme | 401 401 401 401 401 401 | 401 401 401 401 401 401 | PASS |
| 176 | API | Temizlik: kullanıcı A listesi boş | 200, kayıt kalmadı | 200 | PASS |
| 177 | API | Temizlik: kullanıcı B listesi boş | 200, kayıt kalmadı | 200 | PASS |

## Test verisi temizliği

Uçuş listesi kayıtlarını betik siler. Kullanıcı silen bir uç nokta olmadığından şu hesaplar veritabanında kalır:

- smoke-20261227-154747-a@example.com
- smoke-20261227-154747-b@example.com
- smoke-20261227-154747-kilit@example.com
- smoke-20261227-154747-webkilit@example.com
- smoke-20261227-154747-sayac@example.com

pgAdmin'de önce kontrol edip sonra silmek için (rol bağlantıları kendiliğinden silinir):

```sql
SELECT "Email" FROM "AspNetUsers" WHERE "Email" LIKE 'smoke-%@example.com';
DELETE FROM "AspNetUsers" WHERE "Email" LIKE 'smoke-%@example.com';
-- Testin ortak Flights ve PriceHistory tablolarında bıraktığı satırlar (bildirimler kullanıcıyla silinir):
DELETE FROM "Flights" WHERE "FlightNumber" IN ('ZZ 9901', 'ZZ 9902', 'ZZ 9904', 'ZZ 9907');
DELETE FROM "PriceHistory" WHERE "FlightNumber" IN ('ZZ 9904', 'ZZ 9907');
```

## Flutter testleri ve emülatör denemesi (elle eklendi)

Bu bölümü `smoke-test.ps1` üretmez; betik yeniden çalıştırılırsa silinir.

Yukarıdaki duman testi 27.12.2026'da `319c7ed` commit'inin temiz bir klonunda, geçici ve ayrı bir veritabanıyla (5299/7207 portları) çalıştırıldı; veritabanı testten sonra silindiği için "Test verisi temizliği" bölümündeki SQL'i çalıştırmak gerekmez.

| Tarih | Commit | Kontrol | Sonuç |
|---|---|---|---|
| 27.12.2026 | `319c7ed` | `dotnet build UcusTakip.sln` (temiz klon) | 0 uyarı, 0 hata |
| 27.12.2026 | `319c7ed` | `flutter test` (`mobile/`) | 32/32 geçti |
| 27.12.2026 | `319c7ed` | `flutter analyze` (`mobile/`) | hata yok, 16 bilgi düzeyi uyarı |
| 27.12.2026 | `f554ac1` | Emülatör denemesi (Pixel_8; elle, adb ile; otomatik test değil) | "Yeni bildirim var" alarm kontrolünden yaklaşık 7,6 sn sonra göründü; tekrar kontrolde yinelenmedi |
| 27.12.2026 | `319c7ed` | Emülatör denemesi: son fiyat | Kontrolden önce "Henüz kontrol edilmedi", sonra web'dekiyle aynı "Son fiyat: … USD (tarih)" metni |
| 27.12.2026 | `319c7ed` | Emülatör denemesi: çağrı kodu araması | Havadaki bir uçak bulundu; olmayan kodda "Bulunamadı"; boş girdide uyarı |
