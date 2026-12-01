// Canlı uçak haritası (Leaflet + OpenStreetMap). Veri: GET /Map/Aircraft (sunucu API'yi çağırır).
(function () {
    'use strict';

    const el = document.getElementById('map');
    if (!el) return;

    const $count = document.getElementById('map-count');
    const $updated = document.getElementById('map-updated');
    const $loading = document.getElementById('map-loading');
    const $error = document.getElementById('map-error');
    const $hint = document.getElementById('map-hint');

    if (typeof L === 'undefined') {
        $error.textContent = 'Harita kütüphanesi yüklenemedi. Sayfayı yenileyin.';
        $error.classList.remove('d-none');
        return;
    }

    const url = el.dataset.url;
    const REFRESH_MS = 15000;      // otomatik yenileme
    const MOVE_DEBOUNCE_MS = 600;  // kaydırma/yakınlaştırma sonrası bekleme
    const MIN_DIST_NM = 1;
    const MAX_DIST_NM = 250;
    const METERS_PER_NM = 1852;

    const COLOR_GROUND = '#8a8f98';
    const COLOR_LOW = '#e8590c';   // < 5.000 ft
    const COLOR_MID = '#0d6efd';   // < 20.000 ft (ya da irtifa bilinmiyor)
    const COLOR_HIGH = '#7048e8';  // >= 20.000 ft

    // Üstten bakış uçak simgesi, burnu yukarı (kuzey) bakar; yön kadar döndürülür.
    const PLANE_SVG =
        '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2c.8 0 1.4.9 1.4 2v5.2l8.1 4.6v2.1l-8.1-2.3v4.6l2.2 1.7V22L12 21l-3.6 1v-1.1l2.2-1.7v-4.6l-8.1 2.3v-2.1l8.1-4.6V4c0-1.1.6-2 1.4-2z"/></svg>';

    const map = L.map(el, {
        center: [parseFloat(el.dataset.lat), parseFloat(el.dataset.lon)],
        zoom: parseInt(el.dataset.zoom, 10),
        minZoom: 5,
        worldCopyJump: true
    });

    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
        maxZoom: 19,
        attribution: '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a> contributors'
    }).addTo(map);

    const layer = L.layerGroup().addTo(map);
    const markers = new Map(); // hex -> { marker, sig, gen }
    let generation = 0;

    // ---- Simge ve metinler -------------------------------------------------

    function colorFor(a) {
        if (a.onGround) return COLOR_GROUND;
        const alt = a.altitudeFeet;
        if (typeof alt !== 'number') return COLOR_MID;
        if (alt < 5000) return COLOR_LOW;
        if (alt < 20000) return COLOR_MID;
        return COLOR_HIGH;
    }

    function headingOf(a) {
        return typeof a.headingDegrees === 'number' && isFinite(a.headingDegrees) ? a.headingDegrees : null;
    }

    function makeIcon(a) {
        const heading = headingOf(a);
        const rotate = heading === null ? '' : ' style="transform:rotate(' + heading.toFixed(0) + 'deg)"';
        return L.divIcon({
            className: 'plane-icon',
            html: '<div class="plane" style="--c:' + colorFor(a) + '"><div' + rotate + '>' + PLANE_SVG + '</div></div>',
            iconSize: [26, 26],
            iconAnchor: [13, 13],
            tooltipAnchor: [0, -12],
            popupAnchor: [0, -12]
        });
    }

    function label(a) {
        return a.callsign || a.hex;
    }

    // Popup içeriği DOM ile kurulur (textContent): veriden gelen metin HTML olarak yorumlanmaz.
    function popupContent(a) {
        const box = document.createElement('div');
        const title = document.createElement('strong');
        title.textContent = a.callsign ? a.callsign : 'Çağrı kodu yok (' + a.hex + ')';
        const alt = document.createElement('div');
        if (a.onGround) alt.textContent = 'Yerde';
        else if (typeof a.altitudeFeet === 'number') alt.textContent = 'İrtifa: ' + a.altitudeFeet.toLocaleString('tr-TR') + ' ft';
        else alt.textContent = 'İrtifa: bilinmiyor';
        box.append(title, alt);
        return box;
    }

    function signature(a) {
        const h = headingOf(a);
        return colorFor(a) + '|' + (h === null ? '' : Math.round(h));
    }

    function upsert(a) {
        if (typeof a.latitude !== 'number' || typeof a.longitude !== 'number') return;
        const pos = [a.latitude, a.longitude];
        const sig = signature(a);
        let entry = markers.get(a.hex);

        if (!entry) {
            const marker = L.marker(pos, {
                icon: makeIcon(a),
                keyboard: false,
                zIndexOffset: a.onGround ? -1000 : 0
            });
            marker.bindTooltip(label(a), { direction: 'top' });
            marker.bindPopup(popupContent(a));
            marker.addTo(layer);
            entry = { marker: marker, sig: sig, gen: generation };
            markers.set(a.hex, entry);
            return;
        }

        entry.marker.setLatLng(pos);
        if (entry.sig !== sig) {
            entry.marker.setIcon(makeIcon(a));
            entry.marker.setZIndexOffset(a.onGround ? -1000 : 0);
            entry.sig = sig;
        }
        entry.marker.setTooltipContent(label(a));
        entry.marker.setPopupContent(popupContent(a));
        entry.gen = generation;
    }

    function render(data) {
        generation++;
        data.aircraft.forEach(upsert);

        // Bu cevapta olmayan uçakları kaldır (yalnızca başarılı cevapta; hata olursa son işaretçiler kalır).
        markers.forEach(function (entry, hex) {
            if (entry.gen !== generation) {
                layer.removeLayer(entry.marker);
                markers.delete(hex);
            }
        });
    }

    // ---- Görünür alandan yarıçap -------------------------------------------

    // Merkezden en uzak köşeye mesafe (deniz mili), 1-250 arasına kıstırılır.
    function visibleRadius() {
        const center = map.getCenter().wrap();
        const bounds = map.getBounds();
        const meters = Math.max(
            map.distance(center, bounds.getNorthEast()),
            map.distance(center, bounds.getSouthWest()));
        const raw = Math.ceil(meters / METERS_PER_NM);
        return {
            lat: center.lat,
            lon: center.lng,
            dist: Math.min(MAX_DIST_NM, Math.max(MIN_DIST_NM, raw)),
            clamped: raw > MAX_DIST_NM
        };
    }

    // ---- Yükleme -----------------------------------------------------------

    let controller = null;
    let lastLoadAt = 0; // son isteğin başladığı an (ms)
    let refreshTimer = null;
    let moveTimer = null;

    function setLoading(on) {
        $loading.classList.toggle('d-none', !on);
    }

    function scheduleRefresh() {
        clearTimeout(refreshTimer);
        if (document.hidden) return; // sekme gizliyken yenileme durur
        refreshTimer = setTimeout(load, REFRESH_MS);
    }

    async function load() {
        clearTimeout(refreshTimer);
        if (controller) controller.abort(); // en son istek geçerli
        lastLoadAt = Date.now();
        const mine = new AbortController();
        controller = mine;
        setLoading(true);

        const v = visibleRadius();
        $hint.classList.toggle('d-none', !v.clamped);
        const query = 'lat=' + v.lat.toFixed(4) + '&lon=' + v.lon.toFixed(4) + '&dist=' + v.dist;

        try {
            const response = await fetch(url + '?' + query, {
                signal: mine.signal,
                cache: 'no-store',
                headers: { 'Accept': 'application/json' }
            });
            const data = await response.json().catch(function () { return null; });
            if (!response.ok || !data || !Array.isArray(data.aircraft)) {
                throw new Error('Geçersiz cevap (' + response.status + ')');
            }

            render(data);
            $count.textContent = String(data.aircraft.length);
            $updated.textContent = new Date().toLocaleTimeString('tr-TR', { hour12: false });
            $error.classList.add('d-none');
        } catch (err) {
            if (err && err.name === 'AbortError') return; // yerine yeni istek başladı
            // Hata: uyarı göster; harita, sayaç ve son işaretçiler olduğu gibi kalır.
            $error.textContent = 'Uçak verisine şu an ulaşılamıyor.';
            $error.classList.remove('d-none');
        } finally {
            if (controller === mine) {
                controller = null;
                setLoading(false);
                scheduleRefresh();
            }
        }
    }

    // Kaydırma/yakınlaştırma bitince kısa bir beklemeden sonra yeniden yükle (her harekette istek atma).
    map.on('moveend', function () {
        clearTimeout(moveTimer);
        moveTimer = setTimeout(load, MOVE_DEBOUNCE_MS);
    });

    document.addEventListener('visibilitychange', function () {
        if (document.hidden) {
            clearTimeout(refreshTimer);
            clearTimeout(moveTimer);
        } else if (Date.now() - lastLoadAt >= REFRESH_MS) {
            load(); // veri eskidiyse hemen yenile
        } else {
            scheduleRefresh(); // taze veri var: yalnızca sayacı yeniden başlat
        }
    });

    load();
})();
