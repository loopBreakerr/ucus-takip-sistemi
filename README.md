# Web ve Mobil Uçuş Takip Sistemi

BLM4581 Ağ Tabanlı Teknolojiler ve Uygulamaları dönem projesi (2026-2027 Güz).
Grup: TRackers — Hakkı Erdem Çelik, Furkan Günel

Kullanıcıların uçuş arayıp seferleri hesabına kaydedebildiği ve uçuşları harita üzerinde canlı takip edebildiği web ve mobil uygulama.

## Klasörler
- `docs/` — kapsam, veri modeli, ekran taslakları, örnek API cevapları
- `api/` — ASP.NET Core API
- `web/` — ASP.NET Core MVC web uygulaması
- `mobile/` — Flutter mobil uygulaması

## Teknolojiler
ASP.NET Core (MVC + API), Flutter, PostgreSQL, SerpApi, ADSB.lol

## Kurulum
Uygulama; web (ASP.NET Core MVC), Android (Flutter) ve ortak bir ASP.NET Core API üzerinden çalışır. Kullanıcı rota ve tarihe göre uçuş fiyatlarını arar, seferleri kendi listesine ekler ve hedef fiyat alarmı kurar; fiyat hedefe inince bildirim alır. Canlı harita, ADSB.lol verisiyle uçakları gösterir. API ve web aynı PostgreSQL veritabanını kullanır; fiyatlar varsayılan olarak simüle edilir, gerçek fiyat için SerpApi ayarlanabilir.

**Teknolojiler:** ASP.NET Core 10 (API + MVC), Entity Framework Core, PostgreSQL, Flutter, SerpApi, ADSB.lol.

Gereksinimler, veritabanı, gizli ayarlar, çalıştırma sırası ve sık karşılaşılan hatalar için **[docs/kurulum.md](docs/kurulum.md)** dosyasına bak.