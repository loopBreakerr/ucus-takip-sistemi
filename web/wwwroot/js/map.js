// Canlı uçak haritası (Leaflet + OpenStreetMap). Veri: GET /Map/Aircraft, /Map/Callsign, /Map/Flight
// (sunucu API'yi çağırır). Sayfa parametreleri: ?callsign=THY661 ya da ?flight=TK1865.
(function () {
    'use strict';

    const el = document.getElementById('map');
    if (!el) return;

    const $count = document.getElementById('map-count');
    const $updated = document.getElementById('map-updated');
    const $loading = document.getElementById('map-loading');
    const $alert = document.getElementById('map-alert');
    const $retry = document.getElementById('map-retry');

    const $panelCol = document.getElementById('map-panel-col');
    const $panel = document.getElementById('map-panel');
    const $panelEmpty = document.getElementById('panel-empty');
    const $panelDetail = document.getElementById('panel-detail');
    const $panelMissing = document.getElementById('panel-missing');
    const $panelClose = document.getElementById('panel-close');
    const $panelTracking = document.getElementById('panel-tracking');
    const $panelTrackingText = document.getElementById('panel-tracking-text');
    const $panelResume = document.getElementById('panel-resume');
    const $search = document.getElementById('map-search');
    const $searchInput = document.getElementById('map-search-input');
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
    let lookupFailed = false;   // arama/takip sorgusu sunucuya ya da veri servisine ulaşamadı
    let searchMessage = null;   // bulunamadı / geçersiz arama mesajı
    let rateLimitMessage = null; // doluysa istek sınırı molası var (otomatik istek gitmez)

    function updateAlert() {
        let text = null;
        let kind = 'alert-danger';
        let wrap = false;
        if (fatalMessage) {
            text = fatalMessage;
        } else if (rateLimitMessage) {
            text = rateLimitMessage;
            wrap = true;
        } else if (loadFailed || lookupFailed) {
            text = 'Uçak verisine şu an ulaşılamıyor.';
        } else if (searchMessage) {
            text = searchMessage;
            kind = 'alert-warning';
            wrap = true;
        } else if (rangeClamped) {
            text = 'Alan 250 deniz miliyle sınırlı; yakınlaştırın.';
            kind = 'alert-info';
        }
        $alert.classList.remove('alert-danger', 'alert-info', 'alert-warning');
        $alert.classList.add(kind);
        $alert.classList.toggle('is-wrap', wrap);
        $alert.classList.toggle('invisible', text === null);
        $retry.classList.toggle('d-none', rateLimitMessage === null);
        $alert.textContent = text === null ? ' ' : text;
    }

    if (typeof L === 'undefined') {
        fatalMessage = 'Harita kütüphanesi yüklenemedi. Sayfayı yenileyin.';
        updateAlert();
        return;
    }

    const url = el.dataset.url;
    const callsignUrl = el.dataset.callsignUrl;
    const flightUrl = el.dataset.flightUrl;
    const SEARCH_ZOOM = 9;
    const CALLSIGN_NOT_FOUND = 'Bu çağrı koduyla havada bir uçak görünmüyor.';
    const FLIGHT_NOT_FOUND = 'Bu sefer şu an havada görünmüyor. Yalnızca havada olan seferler izlenebilir.';
    const MISSING_TEXT = 'Bu uçak şu an görünmüyor.';
    const LOST_TEXT = 'Uçak artık görünmüyor (inmiş olabilir).';
    const RATE_LIMIT_TEXT = 'Uçak verisi günlük istek sınırına ulaştı, daha sonra tekrar deneyin.';
    // İstek aralıkları: veri kaynağının günlük kotası sınırlı, sıklığı buradan ayarlayın.
    const REFRESH_MS = 30000;                 // haritanın otomatik yenilemesi
    const TRACKING_NEARBY_MS = 60000;         // takip modunda haritadaki genel yenileme
    const TRACK_MS = 20000;                   // takip edilen uçağın çağrı koduyla sorgulanması
    const RATE_LIMIT_PAUSE_MS = 5 * 60000;    // istek sınırına ulaşılınca otomatik yenileme molası
    const MOVE_DEBOUNCE_MS = 600;             // kaydırma/yakınlaştırma sonrası bekleme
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
    // Uçak verisinin atfı (ODbL lisansı).
    map.attributionControl.addAttribution('Veri: <a href="https://adsb.lol" target="_blank" rel="noopener">ADSB.lol</a> (ODbL)');

    const layer = L.layerGroup().addTo(map);
    const markers = new Map(); // hex -> { marker, sig, gen, data }
    let generation = 0;
    let selectedHex = null;
    let selectedData = null;   // seçili uçağın bilinen son verisi
    let tracked = null;        // arama ile bulunan uçağın takibi: { callsign, hex, following, lost }
    let trackTimer = null;
    let lastTrackAt = 0;
    let pendingSearch = null;  // sonra yapılacak arama: { value, byFlight } (sekme gizli ya da istek sınırı)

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

    // Leaflet metin ipucunu HTML olarak yorumlar; düğüm verilerek veri metin olarak yazılır.
    function tooltipFor(a) {
        const node = document.createElement('span');
        node.textContent = label(a);
        return node;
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
            marker.bindTooltip(tooltipFor(a), { direction: 'top' });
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
        entry.marker.setTooltipContent(tooltipFor(a));
        entry.gen = generation;
    }

    function render(data) {
        generation++;
        // Takip edilen uçağı yalnızca çağrı kodu sorgusu günceller (iki kaynak arasında sıçramasın).
        const trackedHex = tracked ? tracked.hex : null;
        data.aircraft.forEach(function (a) {
            if (a.hex !== trackedHex) upsert(a);
        });

        // Bu cevapta olmayan uçakları kaldır (yalnızca başarılı cevapta; hata olursa son işaretçiler kalır).
        // Takip edilen uçak görünür alanın dışında olsa da haritada kalır.
        markers.forEach(function (entry, hex) {
            if (entry.gen !== generation && hex !== trackedHex) {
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

    function showPanel(stale, staleText) {
        $panelMissing.textContent = staleText || MISSING_TEXT;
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

    function updateTrackingUi() {
        $panelTracking.classList.toggle('d-none', tracked === null);
        if (tracked === null) return;
        if (!tracked.following) $panelTrackingText.textContent = 'Takip durduruldu: harita elle kaydırıldı.';
        else if (rateLimitMessage) $panelTrackingText.textContent = 'Güncelleme duraklatıldı (istek sınırı).';
        else if (tracked.lost) $panelTrackingText.textContent = 'Yeniden görünürse takip sürer.';
        else $panelTrackingText.textContent = 'Takip ediliyor (' + TRACK_MS / 1000 + ' saniyede bir güncellenir).';
        $panelResume.classList.toggle('d-none', tracked.following);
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

        if (tracked && tracked.hex !== hex) stopTracking(); // başka uçak seçildi
        searchMessage = null;
        updateAlert();

        selectedHex = hex;
        selectedData = entry.data;
        refreshMarker(previous);
        refreshMarker(hex);
        fillPanel(selectedData);
        showPanel(tracked !== null && tracked.lost, LOST_TEXT);
        updateTrackingUi();
        revealPanel();
    }

    // Dar ekranda panel haritanın altında açılır: görünür olsun.
    function revealPanel() {
        if (window.matchMedia('(max-width: 991.98px)').matches) {
            $panelCol.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
        }
    }

    function deselect() {
        if (selectedHex === null) return;
        stopTracking();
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
        if (tracked) return; // takip edilen uçağın paneli çağrı kodu sorgusuyla güncellenir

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

    // ---- Arama ve takip ----------------------------------------------------

    function normalizeCode(value) {
        // Türkçe klavyedeki İ/ı de I sayılır; boşluklar atılır.
        return String(value || '').replace(/\s+/g, '').replace(/[İı]/g, 'I').toUpperCase();
    }

    async function fetchJson(address) {
        try {
            const response = await fetch(address, { cache: 'no-store', headers: { 'Accept': 'application/json' } });
            const data = await response.json().catch(function () { return null; });
            return { status: response.status, data: data };
        } catch (err) {
            return { status: 0, data: null };
        }
    }

    function hasPosition(data) {
        const a = data && data.aircraft;
        return !!a && !!a.hex && typeof a.latitude === 'number' && typeof a.longitude === 'number';
    }

    // Takip edilen uçağın yeni verisini işaretçiye ve panele yazar.
    function applyTracked(a) {
        const previous = selectedHex;
        if (tracked.hex && tracked.hex !== a.hex) {
            const old = markers.get(tracked.hex);
            if (old) {
                layer.removeLayer(old.marker);
                markers.delete(tracked.hex);
            }
        }
        tracked.hex = a.hex;
        tracked.lost = false;
        selectedHex = a.hex;
        selectedData = a;
        if (previous !== a.hex) refreshMarker(previous);
        upsert(a);
        fillPanel(a);
        showPanel(false);
        updateTrackingUi();
    }

    function startTracking(a, callsign) {
        stopTracking();
        tracked = { callsign: callsign, hex: null, following: true, lost: false };
        lastLoadZoom = null; // yeni yere atlayınca haritadaki uçaklar bir kez yüklensin
        map.setView([a.latitude, a.longitude], SEARCH_ZOOM);
        applyTracked(a);
        revealPanel();
        lastTrackAt = Date.now();
        scheduleTrack();
        scheduleRefresh(); // takip modunda genel yenileme seyrekleşir
    }

    function stopTracking() {
        clearTimeout(trackTimer);
        tracked = null;
        lookupFailed = false;
        updateTrackingUi();
        updateAlert();
        scheduleRefresh();
    }

    function scheduleTrack() {
        clearTimeout(trackTimer);
        if (!tracked || document.hidden || rateLimitMessage) return;
        trackTimer = setTimeout(refreshTracked, TRACK_MS);
    }

    // Görünür alandan bağımsız: uçak çağrı koduyla yeniden sorgulanır.
    async function refreshTracked() {
        clearTimeout(trackTimer);
        const mine = tracked;
        if (!mine || document.hidden || rateLimitMessage) return;
        lastTrackAt = Date.now();

        const result = await fetchJson(callsignUrl + '?callsign=' + encodeURIComponent(mine.callsign));
        if (result.status === 429) {
            enterRateLimit(result.data);
            return;
        }
        if (tracked !== mine) return; // bu arada takip bitti ya da değişti

        if (result.status === 200 && hasPosition(result.data)) {
            lookupFailed = false;
            applyTracked(result.data.aircraft);
            if (mine.following) map.panTo([result.data.aircraft.latitude, result.data.aircraft.longitude]);
        } else if (result.status === 404) {
            // Son bilinen veri soluk olarak kalır; uçak yeniden görünürse takip sürer.
            lookupFailed = false;
            mine.lost = true;
            showPanel(true, LOST_TEXT);
            updateTrackingUi();
        } else {
            lookupFailed = true;
        }

        updateAlert();
        scheduleTrack();
    }

    function pauseFollowing() {
        if (!tracked || !tracked.following) return;
        tracked.following = false;
        updateTrackingUi();
    }

    function resumeFollowing() {
        if (!tracked) return;
        tracked.following = true;
        updateTrackingUi();
        lastLoadZoom = null; // elle kaydırılan yerden geri dönülüyor: bir kez yükle
        const entry = markers.get(tracked.hex);
        if (entry) map.panTo(entry.marker.getLatLng());
        refreshTracked();
    }

    let searchSequence = 0;

    // byFlight: sefer numarasıyla (?flight=), aksi halde çağrı koduyla arar.
    async function search(value, byFlight) {
        const mine = ++searchSequence;
        pendingSearch = null;
        const address = byFlight
            ? flightUrl + '?flightNumber=' + encodeURIComponent(value)
            : callsignUrl + '?callsign=' + encodeURIComponent(value);

        searchMessage = null;
        lookupFailed = false;
        updateAlert();
        setLoading(true);

        const result = await fetchJson(address);
        if (mine !== searchSequence) return; // daha yeni bir arama var
        setLoading(controller !== null);

        if (result.status === 429) {
            pendingSearch = { value: value, byFlight: byFlight }; // sınır açılınca yeniden denenir
            enterRateLimit(result.data);
            return;
        }

        // Veri servisi cevap verdiyse istek sınırı molası biter.
        const resumed = rateLimitMessage !== null && (result.status === 200 || result.status === 404);
        if (resumed) clearRateLimit();

        if (result.status === 200 && hasPosition(result.data)) {
            const a = result.data.aircraft;
            const callsign = normalizeCode(a.callsign || result.data.searchedCallsign || value);
            $searchInput.value = callsign;
            startTracking(a, callsign);
        } else if (result.status === 404) {
            searchMessage = byFlight ? FLIGHT_NOT_FOUND : CALLSIGN_NOT_FOUND;
        } else if (result.status === 400) {
            searchMessage = (result.data && result.data.error) || 'Geçersiz arama.';
        } else {
            lookupFailed = true;
        }
        updateAlert();
        if (resumed) {
            scheduleTrack();
            scheduleRefresh();
        }
    }

    $search.addEventListener('submit', function (e) {
        e.preventDefault();
        const code = normalizeCode($searchInput.value);
        if (!code) {
            searchMessage = 'Çağrı kodu yazın (örn. THY661).';
            updateAlert();
            return;
        }
        $searchInput.value = code;
        search(code, false);
    });

    // Yalnızca kullanıcının kaydırması takibi durdurur (programatik panTo dragstart üretmez).
    map.on('dragstart', pauseFollowing);
    el.addEventListener('keydown', function (e) {
        if (e.key.indexOf('Arrow') === 0) pauseFollowing();
    });
    $panelResume.addEventListener('click', resumeFollowing);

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

    // ---- İstek sınırı (429) ------------------------------------------------

    let rateLimitTimer = null;
    let rateLimitedUntil = 0;

    // Otomatik istekler durur; süre dolunca ya da "Şimdi dene" ile bir kez daha denenir.
    function enterRateLimit(body) {
        rateLimitMessage = (body && body.error) || RATE_LIMIT_TEXT;
        rateLimitedUntil = Date.now() + RATE_LIMIT_PAUSE_MS;
        loadFailed = false;
        lookupFailed = false;
        clearTimeout(refreshTimer);
        clearTimeout(moveTimer);
        clearTimeout(trackTimer);
        clearTimeout(rateLimitTimer);
        rateLimitTimer = setTimeout(retryNow, RATE_LIMIT_PAUSE_MS);
        updateTrackingUi();
        updateAlert();
    }

    function clearRateLimit() {
        clearTimeout(rateLimitTimer);
        rateLimitMessage = null;
        updateTrackingUi();
        updateAlert();
    }

    function retryNow() {
        clearRateLimit();
        if (!document.hidden) resumeRequests(true); // gizliyse sekme görünür olunca sürer
    }

    // Bekleyen aramayı, takibi ve haritayı sürdürür. now: veri taze olsa da hemen sorgula.
    function resumeRequests(now) {
        if (pendingSearch) search(pendingSearch.value, pendingSearch.byFlight);
        if (tracked) {
            if (now || Date.now() - lastTrackAt >= TRACK_MS) refreshTracked();
            else scheduleTrack();
        }
        if (now || Date.now() - lastLoadAt >= refreshInterval()) load();
        else scheduleRefresh();
    }

    $retry.addEventListener('click', retryNow);

    // ---- Yükleme -----------------------------------------------------------

    let controller = null;
    let lastLoadAt = 0; // son isteğin başladığı an (ms)
    let refreshTimer = null;
    let moveTimer = null;
    let lastLoadZoom = null; // son yüklemedeki yakınlık

    function setLoading(on) {
        $loading.classList.toggle('d-none', !on);
    }

    function refreshInterval() {
        return tracked ? TRACKING_NEARBY_MS : REFRESH_MS;
    }

    function scheduleRefresh() {
        clearTimeout(refreshTimer);
        if (document.hidden || rateLimitMessage) return; // sekme gizliyken ve sınırda yenileme durur
        refreshTimer = setTimeout(load, Math.max(0, refreshInterval() - (Date.now() - lastLoadAt)));
    }

    async function load() {
        clearTimeout(refreshTimer);
        if (document.hidden) {
            lastLoadAt = 0; // görünür olunca hemen yükle
            return;
        }
        if (rateLimitMessage) return;
        if (controller) controller.abort(); // en son istek geçerli
        lastLoadAt = Date.now();
        lastLoadZoom = map.getZoom();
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
            if (response.status === 429) {
                enterRateLimit(data);
                return;
            }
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
    // Takipte haritayı uçağa kaydırmak yükleme başlatmaz (yoksa seyrek yenileme anlamsız kalır).
    map.on('moveend', function () {
        if (tracked && tracked.following && map.getZoom() === lastLoadZoom) return;
        clearTimeout(moveTimer);
        moveTimer = setTimeout(load, MOVE_DEBOUNCE_MS);
    });

    document.addEventListener('visibilitychange', function () {
        if (document.hidden) {
            clearTimeout(refreshTimer);
            clearTimeout(moveTimer);
            clearTimeout(trackTimer);
            return;
        }

        if (rateLimitMessage) {
            if (Date.now() >= rateLimitedUntil) retryNow();
            return;
        }

        resumeRequests(false); // veri eskidiyse hemen yenile, tazeyse yalnızca sayacı başlat
    });

    updateAlert();

    const params = new URLSearchParams(window.location.search);
    const flightParam = (params.get('flight') || '').trim();
    const callsignParam = normalizeCode(params.get('callsign'));
    if (callsignParam) {
        $searchInput.value = callsignParam;
        pendingSearch = { value: callsignParam, byFlight: false };
    } else if (flightParam) {
        pendingSearch = { value: flightParam, byFlight: true };
    }

    if (!document.hidden) resumeRequests(true); // arka planda açılan sekme görünene dek bekler
})();
