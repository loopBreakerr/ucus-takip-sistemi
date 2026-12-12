# Duman testi sonucu

Bu dosya `smoke-test.ps1` tarafından üretilir; elle düzenlemeyin.

- Tarih: 12.12.2026 11:31
- Test edilen sürüm (commit): 2e2131d
- API: https://localhost:7114
- Web: https://localhost:7107
- Not: http://localhost:5199 isteği https://localhost:7114 adresine yönlendirildi (307); testler bu adreste yapıldı.
- **Toplam 58 kontrol: 58 PASS, 0 FAIL, 0 SKIP.**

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
| 46 | Web | Ziyaretçi: GET / | 200 | 200 | PASS |
| 47 | Web | Ziyaretçi: GET /Flights | 200 | 200 | PASS |
| 48 | Web | Ziyaretçi: GET /Map | 200 | 200 | PASS |
| 49 | Web | Ziyaretçi: GET /Account/Login | 200 | 200 | PASS |
| 50 | Web | Ziyaretçi: GET /MyFlights | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 51 | Web | Ziyaretçi: GET /Admin/Users | 302 → /Account/Login | 302 → /Account/Login | PASS |
| 52 | Web | Normal kullanıcı: giriş formu | 302 → / | 302 → / | PASS |
| 53 | Web | Normal kullanıcı: GET /MyFlights | 200 | 200 | PASS |
| 54 | Web | Normal kullanıcı: GET /Admin/Users | 302 → /Account/AccessDenied | 302 → /Account/AccessDenied | PASS |
| 55 | Web | Yönetici: giriş formu | 302 → / | 302 → / | PASS |
| 56 | Web | Yönetici: GET /Admin/Users | 200, test kullanıcısı listede | 200 | PASS |
| 57 | API | Temizlik: kullanıcı A listesi boş | 200, kayıt kalmadı | 200 | PASS |
| 58 | API | Temizlik: kullanıcı B listesi boş | 200, kayıt kalmadı | 200 | PASS |

## Test verisi temizliği

Uçuş listesi kayıtlarını betik siler. Kullanıcı silen bir uç nokta olmadığından şu hesaplar veritabanında kalır:

- smoke-20261212-113138-a@example.com
- smoke-20261212-113138-b@example.com

pgAdmin'de önce kontrol edip sonra silmek için (rol bağlantıları kendiliğinden silinir):

```sql
SELECT "Email" FROM "AspNetUsers" WHERE "Email" LIKE 'smoke-%@example.com';
DELETE FROM "AspNetUsers" WHERE "Email" LIKE 'smoke-%@example.com';
-- Testin ortak Flights tablosunda bıraktığı iki sefer:
DELETE FROM "Flights" WHERE "FlightNumber" IN ('ZZ 9901', 'ZZ 9902');
```
