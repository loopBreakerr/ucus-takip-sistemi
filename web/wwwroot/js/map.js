// Canlı uçak haritası (Leaflet + OpenStreetMap). Veri: GET /Map/Aircraft (sunucu API'yi çağırır).
(function () {
    'use strict';

    const el = document.getElementById('map');
    if (!el) return;

    const $count = document.getElementById('map-count');
    const $updated = document.getElementById('map-updated');
    const $loading = document.getElementById('map-loading');
    const $alert = document.getElementById('map-alert');

    const $panelCol = document.getElementById('map-panel-col');
    const $panel = document.getElementById('map-panel');
    const $panelEmpty = document.getElementById('panel-empty');
    const $panelDetail = document.getElementById('panel-detail');
    const $panelMissing = document.getElementById('panel-missing');
    const $panelClose = document.getElementById('panel-close');
    const panelFields = {
        title: document.getElementById('panel-title'),
        status: document.getElementById('panel-status'),
        registration: document.getElementById('panel-registration'),
        type: document.getElementById('panel-type'),
        hex: document.getElementById('panel-hex'),
        altitude: document.getElementById('panel-altitude'),
        speed: document.getElementById('panel-speed'),
        heading: document.getElementById('panel-heading'),
        position: document.getElementById('panel-position')
    };

    // ---- Uyarı alanı (sabit yer: görünür/gizli olması haritayı kaydırmaz) ----

    let loadFailed = false;
    let rangeClamped = false;
    let fatalMessage = null;

    function updateAlert() {
        let text = null;
        let kind = 'alert-danger';
        if (fatalMessage) {
            text = fatalMessage;
        } else if (loadFailed) {
            text = 'Uçak verisine şu an ulaşılamıyor.';
        } else if (rangeClamped) {
            text = 'Alan 250 deniz miliyle sınırlı; yakınlaştırın.';
            kind = 'alert-info';
        }
        $alert.classList.remove('alert-danger', 'alert-info');
        $alert.classList.add(kind);
        $alert.classList.toggle('invisible', text === null);
        $alert.textContent = text === null ? ' ' : text;
    }

    if (typeof L === 'undefined') {
        fatalMessage = 'Harita kütüphanesi yüklenemedi. Sayfayı yenileyin.';
        updateAlert();
        return;
    }

    const url = el.dataset.url;
    const REFRESH_MS = 15000;      // otomatik yenileme
    const MOVE_DEBOUNCE_MS = 600;  // kaydırma/yakınlaştırma sonrası bekleme
    const MIN_DIST_NM = 1;
    const MAX_DIST_NM = 250;
    const METERS_PER_NM = 1852;
    const METERS_PER_FOOT = 0.3048;
    const KMH_PER_KNOT = 1.852;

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
    const markers = new Map(); // hex -> { marker, sig, gen, data }
    let generation = 0;
    let selectedHex = null;
    let selectedData = null;   // seçili uçağın bilinen son verisi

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

    function makeIcon(a, selected) {
        const heading = headingOf(a);
        const rotate = heading === null ? '' : ' style="transform:rotate(' + heading.toFixed(0) + 'deg)"';
        return L.divIcon({
            className: 'plane-icon',
            html: '<div class="plane' + (selected ? ' selected' : '') + '" style="--c:' + colorFor(a) + '"><div' + rotate + '>' + PLANE_SVG + '</div></div>',
            iconSize: [26, 26],
            iconAnchor: [13, 13],
            tooltipAnchor: [0, -12]
        });
    }

    function label(a) {
        return a.callsign || a.hex;
    }

    function zIndexFor(a, selected) {
        return selected ? 1000 : (a.onGround ? -1000 : 0);
    }

    function signature(a, selected) {
        const h = headingOf(a);
        return colorFor(a) + '|' + (h === null ? '' : Math.round(h)) + '|' + (selected ? 's' : '');
    }

    function upsert(a) {
        if (typeof a.latitude !== 'number' || typeof a.longitude !== 'number') return;
        const pos = [a.latitude, a.longitude];
        const selected = a.hex === selectedHex;
        const sig = signature(a, selected);
        let entry = markers.get(a.hex);

        if (!entry) {
            const marker = L.marker(pos, {
                icon: makeIcon(a, selected),
                keyboard: false,
                zIndexOffset: zIndexFor(a, selected)
            });
            marker.bindTooltip(label(a), { direction: 'top' });
            marker.on('click', function () { select(a.hex); });
            marker.addTo(layer);
            entry = { marker: marker, sig: sig, gen: generation, data: a };
            markers.set(a.hex, entry);
            return;
        }

        entry.data = a;
        entry.marker.setLatLng(pos);
        if (entry.sig !== sig) {
            entry.marker.setIcon(makeIcon(a, selected));
            entry.marker.setZIndexOffset(zIndexFor(a, selected));
            entry.sig = sig;
        }
        entry.marker.setTooltipContent(label(a));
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

        refreshSelected();
    }

    // ---- Seçim ve ayrıntı paneli -------------------------------------------

    // Panel metinleri textContent ile yazılır: veriden gelen metin HTML olarak yorumlanmaz.
    function dash(value) {
        return value === null || value === undefined || value === '' ? '-' : String(value);
    }

    function fmtNumber(n) {
        return n.toLocaleString('tr-TR');
    }

    function fillPanel(a) {
        panelFields.title.textContent = a.callsign ? a.callsign : 'Bilinmiyor';
        panelFields.registration.textContent = dash(a.registration);
        panelFields.type.textContent = dash(a.type);
        panelFields.hex.textContent = dash(a.hex);

        if (a.onGround) {
            panelFields.status.textContent = 'Yerde';
            panelFields.status.className = 'badge text-bg-secondary';
        } else {
            panelFields.status.textContent = 'Havada';
            panelFields.status.className = 'badge text-bg-success';
        }

        if (typeof a.altitudeFeet === 'number') {
            panelFields.altitude.textContent =
                fmtNumber(a.altitudeFeet) + ' ft (' + fmtNumber(Math.round(a.altitudeFeet * METERS_PER_FOOT)) + ' m)';
        } else {
            panelFields.altitude.textContent = '-';
        }

        if (typeof a.groundSpeedKnots === 'number') {
            panelFields.speed.textContent =
                fmtNumber(Math.round(a.groundSpeedKnots)) + ' knot (' + fmtNumber(Math.round(a.groundSpeedKnots * KMH_PER_KNOT)) + ' km/sa)';
        } else {
            panelFields.speed.textContent = '-';
        }

        const heading = headingOf(a);
        panelFields.heading.textContent = heading === null ? '-' : Math.round(heading) + '°';

        panelFields.position.textContent =
            typeof a.latitude === 'number' && typeof a.longitude === 'number'
                ? a.latitude.toFixed(4) + ', ' + a.longitude.toFixed(4)
                : '-';
    }

    function showPanel(stale) {
        $panelEmpty.classList.add('d-none');
        $panelDetail.classList.remove('d-none');
        $panelCol.classList.add('is-open');
        $panelMissing.classList.toggle('d-none', !stale);
        $panel.classList.toggle('is-stale', stale);
    }

    function hidePanel() {
        $panelDetail.classList.add('d-none');
        $panelEmpty.classList.remove('d-none');
        $panelCol.classList.remove('is-open');
        $panel.classList.remove('is-stale');
    }

    function refreshMarker(hex) {
        const entry = hex ? markers.get(hex) : null;
        if (!entry) return;
        const selected = hex === selectedHex;
        entry.sig = signature(entry.data, selected);
        entry.marker.setIcon(makeIcon(entry.data, selected));
        entry.marker.setZIndexOffset(zIndexFor(entry.data, selected));
    }

    function select(hex) {
        const previous = selectedHex;
        const entry = markers.get(hex);
        if (!entry) return;

        selectedHex = hex;
        selectedData = entry.data;
        refreshMarker(previous);
        refreshMarker(hex);
        fillPanel(selectedData);
        showPanel(false);

        // Dar ekranda panel haritanın altında açılır: görünür olsun.
        if (window.matchMedia('(max-width: 991.98px)').matches) {
            $panelCol.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
        }
    }

    function deselect() {
        if (selectedHex === null) return;
        const previous = selectedHex;
        selectedHex = null;
        selectedData = null;
        refreshMarker(previous);
        hidePanel();
    }

    // Yenilemeden sonra seçili uçağı hex ile bul ve paneli güncelle.
    // Uçak cevapta yoksa ya da görünür alanın dışındaysa panel kapanmaz, "görünmüyor" uyarısı çıkar.
    function refreshSelected() {
        if (selectedHex === null) return;

        const entry = markers.get(selectedHex);
        const inView = entry && map.getBounds().contains(entry.marker.getLatLng());

        if (entry) selectedData = entry.data;
        fillPanel(selectedData);
        showPanel(!inView);
    }

    $panelClose.addEventListener('click', deselect);
    map.on('click', deselect); // haritaya boş yere tıklamak seçimi kaldırır (işaretçi tıklaması buraya yayılmaz)
    document.addEventListener('keydown', function (e) {
        if (e.key === 'Escape') deselect();
    });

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
        rangeClamped = v.clamped;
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

            loadFailed = false;
            render(data);
            $count.textContent = String(data.aircraft.length);
            $updated.textContent = new Date().toLocaleTimeString('tr-TR', { hour12: false });
        } catch (err) {
            if (err && err.name === 'AbortError') return; // yerine yeni istek başladı
            // Hata: uyarı göster; harita, sayaç, son işaretçiler ve panel olduğu gibi kalır.
            loadFailed = true;
        } finally {
            if (controller === mine) {
                controller = null;
                setLoading(false);
                updateAlert();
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

    updateAlert();
    load();
})();
