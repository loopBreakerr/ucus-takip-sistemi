# Web ve Mobil Uçuş Takip Sistemi

BLM4581 Ağ Tabanlı Teknolojiler ve Uygulamaları dönem projesi (2026-2027 Güz).
Grup: TRackers — Hakkı Erdem Çelik, Furkan Günel

Uygulama; web (ASP.NET Core MVC), Android (Flutter) ve ortak bir ASP.NET Core API üzerinden çalışır. Kullanıcı rota ve tarihe göre uçuş fiyatlarını arar, seferleri kendi listesine ekler ve hedef fiyat alarmı kurar; fiyat hedefe inince bildirim alır. Canlı harita, ADSB.lol verisiyle uçakları gösterir. API ve web aynı PostgreSQL veritabanını kullanır; fiyatlar varsayılan olarak simüle edilir, gerçek fiyat için SerpApi ayarlanabilir.

## Klasörler
- `docs/` — kapsam, veri modeli, proje raporu, kurulum kılavuzu, demo senaryosu, test sonucu, örnek API cevapları
- `api/` — ASP.NET Core API
- `web/` — ASP.NET Core MVC web uygulaması
- `data/` — API ve web'in ortak veri katmanı (varlıklar, migration'lar, servisler)
- `mobile/` — Flutter mobil uygulaması

## Teknolojiler
ASP.NET Core 10 (API + MVC), Entity Framework Core, PostgreSQL, Flutter, SerpApi, ADSB.lol.

## Kurulum
Gereksinimler, veritabanı, gizli ayarlar, çalıştırma sırası ve sık karşılaşılan hatalar için **[docs/kurulum.md](docs/kurulum.md)** dosyasına bak.
