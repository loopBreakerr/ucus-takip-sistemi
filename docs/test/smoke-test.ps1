<#
.SYNOPSIS
    Yetkilendirme ve temel akışlar için duman testi (API + web).

.DESCRIPTION
    Çalışan API ve web uygulamasına istek atar, her kontrol için PASS/FAIL yazar ve
    sonucu docs/test/sonuc.md dosyasına tablo olarak kaydeder.

    - Dış servislere (ADSB.lol, SerpApi) istek attırmaz: uçak uçlarında yalnızca doğrulama
      hataları denenir, uçuş araması hiç çağrılmaz.
    - Geliştirme sertifikası denetimi yalnızca bu betiğin istemcilerinde ve yalnızca localhost için atlanır.
    - Yönetici e-postası ve şifresi api projesinin user-secrets'ından okunur; ekrana ve rapora yazılmaz.
    - Test hesapları silinmez (silme ucu yok); eklenen uçuş kayıtları betik tarafından silinir.
    - Hesap kilitleme yalnızca bu betiğin açtığı test hesaplarında denenir; yönetici hesabı kilitlenmez.
      Kilidi açmak beklenmez: normal giriş yeni bir test hesabıyla doğrulanır.
    - Fiyat alarmı akışı yöneticinin geçici sahte fiyatıyla yürür (API ZZ 9904, web ZZ 9907); sahte fiyat sonunda
      kaldırılır. Alarm kontrolü veritabanındaki tüm aktif alarmları tarar (yalnızca geliştirme ortamı).

    Windows PowerShell 5.1 gerekir.

.EXAMPLE
    dotnet run --project api --launch-profile https
    dotnet run --project web --launch-profile https
    powershell -ExecutionPolicy Bypass -File docs\test\smoke-test.ps1
#>
[CmdletBinding()]
param(
    [string]$ApiUrl = 'http://localhost:5199',
    [string]$WebUrl = 'https://localhost:7107'
)

$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSEdition -ne 'Desktop') {
    Write-Host 'Bu betik Windows PowerShell 5.1 ile çalıştırılmalıdır (powershell.exe).'
    exit 2
}

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$reportPath = Join-Path $PSScriptRoot 'sonuc.md'

Add-Type -AssemblyName System.Net.Http
if (-not ('SmokeCert' -as [type])) {
    Add-Type -ReferencedAssemblies 'System.Net.Http' -TypeDefinition @'
using System;
using System.Net.Http;
using System.Net.Security;
using System.Security.Cryptography.X509Certificates;

public static class SmokeCert
{
    // Geçersiz sertifika yalnızca localhost için kabul edilir.
    public static Func<HttpRequestMessage, X509Certificate2, X509Chain, SslPolicyErrors, bool> LoopbackOnly =
        (request, certificate, chain, errors) => errors == SslPolicyErrors.None || request.RequestUri.IsLoopback;
}
'@
}

# ---- HTTP yardımcıları --------------------------------------------------------

# Her istemcinin kendi çerez kutusu vardır (ziyaretçi, kullanıcı, yönetici ayrı oturum).
# Yönlendirmeler izlenmez: 302 durum kodunun kendisi kontrol edilir.
function New-SmokeClient {
    $handler = New-Object System.Net.Http.HttpClientHandler
    $handler.AllowAutoRedirect = $false
    $handler.CookieContainer = New-Object System.Net.CookieContainer
    $handler.ServerCertificateCustomValidationCallback = [SmokeCert]::LoopbackOnly
    $client = New-Object System.Net.Http.HttpClient($handler)
    $client.Timeout = [TimeSpan]::FromSeconds(30)
    return $client
}

function Send-SmokeRequest {
    param($Client, [string]$Method, [string]$Url, [string]$Json, [hashtable]$Form, [string]$Token)

    $request = New-Object System.Net.Http.HttpRequestMessage((New-Object System.Net.Http.HttpMethod($Method)), $Url)
    if ($Token) {
        $request.Headers.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer', $Token)
    }
    if ($Json) {
        $request.Content = New-Object System.Net.Http.StringContent($Json, [System.Text.Encoding]::UTF8, 'application/json')
    }
    if ($Form) {
        $pairs = ($Form.GetEnumerator() | ForEach-Object {
                [Uri]::EscapeDataString($_.Key) + '=' + [Uri]::EscapeDataString([string]$_.Value)
            }) -join '&'
        $request.Content = New-Object System.Net.Http.StringContent($pairs, [System.Text.Encoding]::UTF8, 'application/x-www-form-urlencoded')
    }

    try {
        $response = $Client.SendAsync($request).GetAwaiter().GetResult()
        $location = ''
        if ($response.Headers.Location) { $location = $response.Headers.Location.ToString() }
        return [pscustomobject]@{
            Status   = [int]$response.StatusCode
            Body     = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            Location = $location
        }
    }
    catch {
        # Bağlantı kurulamadı: durum kodu 0.
        return [pscustomobject]@{ Status = 0; Body = $_.Exception.GetBaseException().Message; Location = '' }
    }
}

# ---- Sonuç kaydı --------------------------------------------------------------

$script:results = New-Object System.Collections.Generic.List[object]

function Add-Check {
    param([string]$Section, [string]$Name, [string]$Expected, [string]$Actual, [string]$Outcome)

    $script:results.Add([pscustomobject]@{
            No = $script:results.Count + 1; Section = $Section; Name = $Name
            Expected = $Expected; Actual = $Actual; Outcome = $Outcome
        })
    $color = @{ PASS = 'Green'; FAIL = 'Red'; SKIP = 'Yellow' }[$Outcome]
    Write-Host ('[{0}] {1,-3} {2} | beklenen: {3} | gelen: {4}' -f $Outcome, $Section, $Name, $Expected, $Actual) -ForegroundColor $color
}

# Durum kodunu (ve istenirse ek bir koşulu) denetler.
function Test-Check {
    param([string]$Section, [string]$Name, $Response, [int]$Expected, [bool]$Also = $true, [string]$AlsoText = '')

    $expectedText = "$Expected"
    if ($AlsoText) { $expectedText = "$Expected, $AlsoText" }
    $actualText = "$($Response.Status)"
    if ($Response.Status -eq 0) { $actualText = "bağlantı yok: $($Response.Body)" }
    elseif ($AlsoText -and -not $Also) { $actualText = "$($Response.Status), koşul sağlanmadı" }

    $outcome = 'FAIL'
    if ($Response.Status -eq $Expected -and $Also) { $outcome = 'PASS' }
    Add-Check $Section $Name $expectedText $actualText $outcome
}

# Yönlendirme: 302 ve hedef yol beklenen sayfa olmalı (sorgu kısmı rapora yazılmaz).
function Test-Redirect {
    param([string]$Section, [string]$Name, $Response, [string]$TargetPath)

    $path = ''
    if ($Response.Location) {
        $path = (New-Object System.Uri((New-Object System.Uri($WebUrl)), $Response.Location)).AbsolutePath
    }
    $actual = "$($Response.Status)"
    if ($path) { $actual = "$($Response.Status) → $path" }
    $outcome = 'FAIL'
    if ($Response.Status -eq 302 -and $path -eq $TargetPath) { $outcome = 'PASS' }
    Add-Check $Section $Name "302 → $TargetPath" $actual $outcome
}

# JSON dizisini öğe öğe döndürür (PowerShell 5.1'de dizi tek nesne olarak gelebiliyor).
function Get-JsonItems {
    param([string]$Json)
    try { $parsed = $Json | ConvertFrom-Json } catch { return }
    @($parsed) | Where-Object { $null -ne $_ }
}

function Get-JsonValue {
    param([string]$Json, [string]$Property)
    try { return ($Json | ConvertFrom-Json).$Property } catch { return $null }
}

# Listede verilen sefer numarası var mı? Liste 200 dönmüyorsa $null.
function Test-InList {
    param($ListResponse, [string]$FlightNumber)
    if ($ListResponse.Status -ne 200) { return $null }
    return [bool](@(Get-JsonItems $ListResponse.Body) | Where-Object { $_.flightNumber -eq $FlightNumber })
}

# ---- Hazırlık -----------------------------------------------------------------

$api = New-SmokeClient
$visitor = New-SmokeClient
$startedAt = Get-Date
$stamp = $startedAt.ToString('yyyyMMdd-HHmmss')

# API, HTTP isteğini HTTPS'e yönlendiriyorsa (https profili) doğrudan HTTPS adresi kullanılır;
# yönlendirme izlenseydi Authorization başlığı kaybolurdu.
$apiNote = ''
$probe = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/me"
if (@(301, 302, 307, 308) -contains $probe.Status -and $probe.Location -like 'https://*') {
    $target = (New-Object System.Uri($probe.Location)).GetLeftPart([System.UriPartial]::Authority)
    $apiNote = "$ApiUrl isteği $target adresine yönlendirildi ($($probe.Status)); testler bu adreste yapıldı."
    Write-Host $apiNote -ForegroundColor Yellow
    $ApiUrl = $target
    $probe = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/me"
}
if ($probe.Status -eq 0) {
    Write-Host "API'ye ulaşılamadı ($ApiUrl): $($probe.Body)" -ForegroundColor Red
    exit 2
}
if ($probe.Status -eq 503) {
    Write-Host 'API kimlik doğrulaması yapılandırılmamış (Jwt:Key).' -ForegroundColor Red
    exit 2
}
$webProbe = Send-SmokeRequest $visitor 'GET' "$WebUrl/"
if ($webProbe.Status -eq 0) {
    Write-Host "Web'e ulaşılamadı ($WebUrl): $($webProbe.Body)" -ForegroundColor Red
    exit 2
}

# Test şifresi her çalıştırmada rastgele üretilir ve hiçbir yere yazılmaz.
$password = 'Smk' + [Guid]::NewGuid().ToString('N').Substring(0, 12) + '7'
$emailA = "smoke-$stamp-a@example.com"
$emailB = "smoke-$stamp-b@example.com"
$createdEmails = New-Object System.Collections.Generic.List[string]
$tokens = @{}

function New-AuthBody {
    param([string]$Email, [string]$Secret)
    return (@{ email = $Email; password = $Secret } | ConvertTo-Json -Compress)
}

# Sabit sefer numarası ve tarih: ortak Flights tablosunda her çalıştırmada yeni satır birikmez.
function New-FlightBody {
    param([string]$FlightNumber)
    return (@{
            flightNumber = $FlightNumber; airline = 'Duman Testi Havayolu'; from = 'IST'; to = 'ESB'
            departureTime = '2027-06-15T09:00:00'; arrivalTime = '2027-06-15T10:05:00'
            price = 1000; currency = 'TRY'
        } | ConvertTo-Json -Compress)
}

$flightA = 'ZZ 9901'
$flightB = 'ZZ 9902'
$alertFlight = 'ZZ 9904'
$alertDate = '2027-06-15'
$overrideSet = $false
$webFlight = 'ZZ 9907'
$webOverrideSet = $false
$adminWeb = $null

try {
    # ---- API: token yok -------------------------------------------------------
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights"
    Test-Check 'API' 'Token yok: GET /api/userflights' $r 401
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json (New-FlightBody $flightA)
    Test-Check 'API' 'Token yok: POST /api/userflights' $r 401
    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/userflights/1"
    Test-Check 'API' 'Token yok: DELETE /api/userflights/{id}' $r 401

    # ---- API: kayıt ve giriş --------------------------------------------------
    foreach ($email in @($emailA, $emailB)) {
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/register" -Json (New-AuthBody $email $password)
        if ($r.Status -eq 201) { $createdEmails.Add($email) }
        $label = 'A'
        if ($email -eq $emailB) { $label = 'B' }
        Test-Check 'API' "Kayıt (kullanıcı $label)" $r 201
    }

    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/register" -Json (New-AuthBody $emailA $password)
    Test-Check 'API' 'Aynı e-postayla tekrar kayıt' $r 400

    foreach ($weak in @(
            @{ Name = 'Kısa şifreyle kayıt'; Email = "smoke-$stamp-kisa@example.com"; Secret = 'a1b2' },
            @{ Name = 'Rakamsız şifreyle kayıt'; Email = "smoke-$stamp-rakamsiz@example.com"; Secret = 'abcdefghij' })) {
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/register" -Json (New-AuthBody $weak.Email $weak.Secret)
        if ($r.Status -eq 201) { $createdEmails.Add($weak.Email) }
        Test-Check 'API' $weak.Name $r 400
    }

    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/login" -Json (New-AuthBody $emailA 'yanlis-sifre-1')
    Test-Check 'API' 'Yanlış şifreyle giriş' $r 401

    foreach ($email in @($emailA, $emailB)) {
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/login" -Json (New-AuthBody $email $password)
        $label = 'A'
        if ($email -eq $emailB) { $label = 'B' }
        $tokens[$label] = Get-JsonValue $r.Body 'token'
        Test-Check 'API' "Doğru girişte token (kullanıcı $label)" $r 200 ([bool]$tokens[$label]) 'token dolu'
    }
    if (-not $tokens['A'] -or -not $tokens['B']) {
        throw 'Test kullanıcıları için token alınamadı; devam edilemiyor.'
    }
    $tokenA = $tokens['A']
    $tokenB = $tokens['B']

    # ---- API: /api/auth/me ----------------------------------------------------
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/me" -Token $tokenA
    Test-Check 'API' 'GET /api/auth/me (token ile)' $r 200 ((Get-JsonValue $r.Body 'email') -eq $emailA) 'kendi e-postası'
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/me"
    Test-Check 'API' "GET /api/auth/me (token'sız)" $r 401
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/me" -Token ($tokenA.Substring(0, $tokenA.Length - 6) + 'AAAAAA')
    Test-Check 'API' 'GET /api/auth/me (imzası bozuk token)' $r 401

    # ---- API: userflights -----------------------------------------------------
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json (New-FlightBody $flightA) -Token $tokenA
    $idA = Get-JsonValue $r.Body 'id'
    Test-Check 'API' 'A sefer ekler' $r 201 ([bool]$idA) 'id döner'

    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json (New-FlightBody $flightA) -Token $tokenA
    Test-Check 'API' 'A aynı seferi tekrar ekler' $r 409

    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json '{"flightNumber":"ZZ 9903"}' -Token $tokenA
    Test-Check 'API' 'Geçersiz gövde (eksik alanlar)' $r 400
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json '{bozuk json' -Token $tokenA
    Test-Check 'API' 'Geçersiz gövde (bozuk JSON)' $r 400

    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights" -Token $tokenA
    Test-Check 'API' 'A listeler' $r 200 ((Test-InList $r $flightA) -eq $true) 'eklenen sefer listede'

    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights" -Token $tokenB
    Test-Check 'API' "B'nin listesi A'nın seferini göstermez" $r 200 ((Test-InList $r $flightA) -eq $false) "A'nın seferi yok"

    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/userflights/$idA" -Token $tokenB
    Test-Check 'API' "B, A'nın kaydını silmeyi dener" $r 404
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights" -Token $tokenA
    Test-Check 'API' "B'nin denemesinden sonra A'nın kaydı durur" $r 200 ((Test-InList $r $flightA) -eq $true) 'sefer listede'

    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json (New-FlightBody $flightB) -Token $tokenB
    Test-Check 'API' 'B kendi seferini ekler' $r 201
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights" -Token $tokenA
    Test-Check 'API' "A'nın listesi B'nin seferini göstermez" $r 200 ((Test-InList $r $flightB) -eq $false) "B'nin seferi yok"

    # Ortak Flights satırı: B aynı seferi ekleyip silince A'nın kaydı etkilenmemeli.
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json (New-FlightBody $flightA) -Token $tokenB
    $sharedId = Get-JsonValue $r.Body 'id'
    Test-Check 'API' "B, A ile aynı seferi ekleyebilir" $r 201
    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/userflights/$sharedId" -Token $tokenB
    Test-Check 'API' 'B ortak seferi kendi listesinden siler' $r 204
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights" -Token $tokenA
    Test-Check 'API' "B silince A'nın aynı seferi durur" $r 200 ((Test-InList $r $flightA) -eq $true) 'sefer listede'

    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/userflights/$idA" -Token $tokenA
    Test-Check 'API' 'Sahibi kendi kaydını siler' $r 204
    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/userflights/$idA" -Token $tokenA
    Test-Check 'API' 'Silinmiş kaydı tekrar silme' $r 404

    # ---- API: yönetici ucu ----------------------------------------------------
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/users" -Token $tokenA
    Test-Check 'API' 'Normal kullanıcı: GET /api/auth/users' $r 403
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/users"
    Test-Check 'API' 'Token yok: GET /api/auth/users' $r 401

    # Yönetici bilgisi yalnızca user-secrets'tan.
    $admin = @{}
    foreach ($line in (& dotnet user-secrets list --project (Join-Path $repoRoot 'api'))) {
        $parts = $line -split ' = ', 2
        if ($parts.Count -eq 2 -and $parts[0] -like 'Admin:*') { $admin[$parts[0]] = $parts[1] }
    }
    $adminReady = $false
    if ($admin['Admin:Email'] -and $admin['Admin:Password']) {
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/login" -Json (New-AuthBody $admin['Admin:Email'] $admin['Admin:Password'])
        $adminToken = Get-JsonValue $r.Body 'token'
        $adminReady = [bool]$adminToken
        Test-Check 'API' 'Yönetici girişi' $r 200 $adminReady 'token dolu'
        if ($adminReady) {
            $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/auth/users" -Token $adminToken
            Test-Check 'API' 'Yönetici: GET /api/auth/users' $r 200
        }
    }
    else {
        Add-Check 'API' 'Yönetici: GET /api/auth/users' '200' 'Admin:Email / Admin:Password tanımlı değil' 'SKIP'
    }

    # ---- API: uçak uçları (yalnızca doğrulama; dış servise istek gitmez) -------
    foreach ($case in @(
            @{ Name = 'lat aralık dışı'; Path = 'nearby?lat=91&lon=29&dist=50' },
            @{ Name = 'lon aralık dışı'; Path = 'nearby?lat=41&lon=181&dist=50' },
            @{ Name = 'lat sayı değil'; Path = 'nearby?lat=abc&lon=29&dist=50' },
            @{ Name = 'lat eksik'; Path = 'nearby?lon=29&dist=50' },
            @{ Name = 'dist 0'; Path = 'nearby?lat=41&lon=29&dist=0' },
            @{ Name = 'dist 251'; Path = 'nearby?lat=41&lon=29&dist=251' },
            @{ Name = 'çağrı kodu tek karakter'; Path = 'callsign/A' },
            @{ Name = 'çağrı kodu 9 karakter'; Path = 'callsign/ABCDEFGHI' },
            @{ Name = 'çağrı kodunda tire'; Path = 'callsign/TH-Y1' },
            @{ Name = 'sefer numarası yok'; Path = 'by-flight' },
            @{ Name = 'sefer numarası rakamsız'; Path = 'by-flight?flightNumber=TK' },
            @{ Name = 'desteklenmeyen havayolu'; Path = 'by-flight?flightNumber=ZZ100' })) {
        $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/aircraft/$($case.Path)"
        Test-Check 'API' "aircraft: $($case.Name)" $r 400
    }

    # ---- Fiyat alarmı ve bildirim ---------------------------------------------
    foreach ($case in @(
            'GET /api/pricealerts', 'POST /api/pricealerts', 'DELETE /api/pricealerts/1',
            'GET /api/notifications', 'GET /api/notifications/unread-count',
            'POST /api/notifications/1/read', 'POST /api/notifications/read-all',
            'POST /api/admin/alerts/check', 'POST /api/admin/price-override')) {
        $method, $path = $case -split ' ', 2
        $body = $null
        if ($method -eq 'POST') { $body = '{}' }
        $r = Send-SmokeRequest $api $method "$ApiUrl$path" -Json $body
        Test-Check 'API' "Token yok: $case" $r 401
    }

    $overrideBody = @{ flightNumber = $alertFlight; date = $alertDate; price = 100 } | ConvertTo-Json -Compress
    $overridePath = "$ApiUrl/api/admin/price-override?flightNumber=$([Uri]::EscapeDataString($alertFlight))&date=$alertDate"
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/admin/alerts/check" -Token $tokenA
    Test-Check 'API' 'Normal kullanıcı: POST /api/admin/alerts/check' $r 403
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/admin/price-override" -Json $overrideBody -Token $tokenA
    Test-Check 'API' 'Normal kullanıcı: POST /api/admin/price-override' $r 403
    $r = Send-SmokeRequest $api 'DELETE' $overridePath -Token $tokenA
    Test-Check 'API' 'Normal kullanıcı: DELETE /api/admin/price-override' $r 403

    function Set-TestPrice {
        param([int]$Price)
        $body = @{ flightNumber = $alertFlight; date = $alertDate; price = $Price } | ConvertTo-Json -Compress
        return Send-SmokeRequest $api 'POST' "$ApiUrl/api/admin/price-override" -Json $body -Token $adminToken
    }

    function Invoke-AlertCheck {
        param([string]$Name)
        $response = Send-SmokeRequest $api 'POST' "$ApiUrl/api/admin/alerts/check" -Token $adminToken
        $ok = ((Get-JsonValue $response.Body 'checked') -ge 1) -and ((Get-JsonValue $response.Body 'failed') -eq 0)
        Test-Check 'API' $Name $response 200 $ok 'en az 1 alarm bakıldı, hata yok'
    }

    function Test-Notifications {
        param([string]$Name, [string]$Token, [int]$Count, [int]$Unread, [string]$Newest)

        $list = Send-SmokeRequest $api 'GET' "$ApiUrl/api/notifications" -Token $Token
        $items = @(Get-JsonItems $list.Body)
        $unreadNow = Get-JsonValue (Send-SmokeRequest $api 'GET' "$ApiUrl/api/notifications/unread-count" -Token $Token).Body 'count'
        $ok = $list.Status -eq 200 -and $items.Count -eq $Count -and $unreadNow -eq $Unread
        $expected = "$Count bildirim, $Unread okunmamış"
        $actual = "$($items.Count) bildirim, $unreadNow okunmamış"
        if ($Newest) {
            $expected = "$expected; en yeni: $Newest"
            if ($items.Count -gt 0) { $actual = "$actual; en yeni: $($items[0].message)" }
            $ok = $ok -and $items.Count -gt 0 -and $items[0].message -eq $Newest
        }
        $outcome = 'FAIL'
        if ($ok) { $outcome = 'PASS' }
        Add-Check 'API' $Name $expected $actual $outcome
    }

    function Test-Triggered {
        param([string]$Name, [bool]$Expected)

        $list = Send-SmokeRequest $api 'GET' "$ApiUrl/api/pricealerts" -Token $tokenA
        $alert = @(Get-JsonItems $list.Body) | Where-Object { $_.id -eq $alertId }
        $outcome = 'FAIL'
        if ($alert -and $alert.isTriggered -eq $Expected) { $outcome = 'PASS' }
        Add-Check 'API' $Name "isTriggered=$Expected" "isTriggered=$($alert.isTriggered)" $outcome
    }

    function New-AlertBody {
        param($UserFlightId, $TargetPrice)
        return (@{ userFlightId = $UserFlightId; targetPrice = $TargetPrice } | ConvertTo-Json -Compress)
    }

    # Sahte fiyat alarmdan ÖNCE hedefin üstüne konur: arka plan kontrolü araya girse de tetiklemez.
    if ($adminReady) {
        $r = Set-TestPrice 300
        $overrideSet = $r.Status -eq 200
        Test-Check 'API' 'Yönetici: sahte fiyat 300 tanımlar' $r 200
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/admin/price-override" -Json '{"flightNumber":"ZZ 9904","date":"abc","price":1}' -Token $adminToken
        Test-Check 'API' 'Yönetici: geçersiz tarihli sahte fiyat' $r 400
    }

    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json (New-FlightBody $alertFlight) -Token $tokenA
    $alertFlightId = Get-JsonValue $r.Body 'id'
    Test-Check 'API' 'Alarm: A takip edeceği seferi ekler' $r 201 ([bool]$alertFlightId) 'id döner'

    foreach ($bad in @(@{ Name = '0'; Value = 0 }, @{ Name = 'negatif'; Value = -5 }, @{ Name = 'eksik'; Value = $null })) {
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/pricealerts" -Json (New-AlertBody $alertFlightId $bad.Value) -Token $tokenA
        Test-Check 'API' "Alarm: geçersiz hedef ($($bad.Name))" $r 400
    }
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/pricealerts" -Json (New-AlertBody $alertFlightId 200) -Token $tokenB
    Test-Check 'API' "Alarm: B, A'nın seferine alarm kurmayı dener" $r 404

    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/pricealerts" -Json (New-AlertBody $alertFlightId 200) -Token $tokenA
    $alertId = Get-JsonValue $r.Body 'id'
    Test-Check 'API' 'Alarm: A hedef 200 USD ile kurar' $r 201 ([bool]$alertId) 'id döner'
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/pricealerts" -Json (New-AlertBody $alertFlightId 150) -Token $tokenA
    Test-Check 'API' 'Alarm: aynı sefere ikinci alarm' $r 409

    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/pricealerts" -Token $tokenA
    $mine = @(Get-JsonItems $r.Body) | Where-Object { $_.id -eq $alertId }
    Test-Check 'API' 'Alarm: A kendi alarmını sefer bilgisiyle görür' $r 200 ($mine.flightNumber -eq $alertFlight -and $mine.from -eq 'IST') 'sefer bilgisi'
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/pricealerts" -Token $tokenB
    $theirs = @(Get-JsonItems $r.Body) | Where-Object { $_.id -eq $alertId }
    Test-Check 'API' "Alarm: B'nin listesinde A'nın alarmı yok" $r 200 (-not $theirs) 'alarm yok'
    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/pricealerts/$alertId" -Token $tokenB
    Test-Check 'API' "Alarm: B, A'nın alarmını silmeyi dener" $r 404

    if ($adminReady) {
        Invoke-AlertCheck 'Kontrol: fiyat 300, hedefin üstünde'
        Test-Notifications 'Fiyat hedefin üstündeyken bildirim yok' $tokenA 0 0

        $r = Set-TestPrice 150
        Test-Check 'API' 'Sahte fiyat 150 (hedefin altı)' $r 200
        Invoke-AlertCheck 'Kontrol: fiyat 150'
        Test-Notifications 'Bildirim oluştu' $tokenA 1 1 "$alertFlight fiyatı hedefinize indi: 150 USD (hedef 200 USD)"
        Test-Triggered 'Alarm tetiklendi durumunda' $true

        Invoke-AlertCheck 'Kontrol tekrar: fiyat hâlâ 150'
        Test-Notifications 'Aynı düşüş için yeni bildirim yok' $tokenA 1 1

        $r = Set-TestPrice 250
        Test-Check 'API' 'Sahte fiyat 250 (hedefin üstü)' $r 200
        Invoke-AlertCheck 'Kontrol: fiyat 250'
        Test-Triggered 'Alarm yeniden kuruldu' $false
        Test-Notifications 'Fiyat yükselince bildirim yok' $tokenA 1 1

        $r = Set-TestPrice 180
        Test-Check 'API' 'Sahte fiyat 180 (yeniden altı)' $r 200
        Invoke-AlertCheck 'Kontrol: fiyat 180'
        Test-Notifications 'İkinci düşüşte yeniden bildirim' $tokenA 2 2 "$alertFlight fiyatı hedefinize indi: 180 USD (hedef 200 USD)"

        Test-Notifications "B, A'nın bildirimlerini görmez" $tokenB 0 0
        $list = Send-SmokeRequest $api 'GET' "$ApiUrl/api/notifications" -Token $tokenA
        $noteId = @(Get-JsonItems $list.Body)[0].id
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/notifications/$noteId/read" -Token $tokenB
        Test-Check 'API' "B, A'nın bildirimini okundu yapamaz" $r 404
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/notifications/$noteId/read" -Token $tokenA
        Test-Check 'API' 'A bir bildirimi okundu yapar' $r 204
        Test-Notifications 'Okunmamış sayısı 1' $tokenA 2 1
        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/notifications/read-all" -Token $tokenA
        Test-Check 'API' 'A tümünü okundu yapar' $r 200 ((Get-JsonValue $r.Body 'updated') -eq 1) '1 kayıt'
        Test-Notifications 'Okunmamış sayısı 0' $tokenA 2 0
    }
    else {
        Add-Check 'API' 'Alarm akışı (kontrol ve bildirim)' 'yönetici girişi' 'yönetici girişi yapılamadı' 'SKIP'
    }

    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/pricealerts/$alertId" -Token $tokenA
    Test-Check 'API' 'Alarm: sahibi siler' $r 204
    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/pricealerts/$alertId" -Token $tokenA
    Test-Check 'API' 'Alarm: silinmiş alarmı tekrar silme' $r 404

    # Sefer listeden çıkarılınca alarmı da silinmeli.
    $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/pricealerts" -Json (New-AlertBody $alertFlightId 200) -Token $tokenA
    Test-Check 'API' 'Alarm: silinen alarmın yerine yenisi kurulur' $r 201
    $r = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/userflights/$alertFlightId" -Token $tokenA
    Test-Check 'API' 'Alarm: sefer listeden çıkarılır' $r 204
    $r = Send-SmokeRequest $api 'GET' "$ApiUrl/api/pricealerts" -Token $tokenA
    Test-Check 'API' 'Alarm: seferle birlikte alarm da silinir' $r 200 (@(Get-JsonItems $r.Body).Count -eq 0) 'alarm kalmadı'

    if ($adminReady) {
        $r = Send-SmokeRequest $api 'DELETE' $overridePath -Token $adminToken
        if ($r.Status -eq 204) { $overrideSet = $false }
        Test-Check 'API' 'Yönetici: sahte fiyatı kaldırır' $r 204
        $r = Send-SmokeRequest $api 'DELETE' $overridePath -Token $adminToken
        Test-Check 'API' 'Yönetici: olmayan sahte fiyatı kaldırma' $r 404
    }

    # ---- Web: ziyaretçi -------------------------------------------------------
    foreach ($page in @('/', '/Flights', '/Map', '/Account/Login')) {
        $r = Send-SmokeRequest $visitor 'GET' "$WebUrl$page"
        Test-Check 'Web' "Ziyaretçi: GET $page" $r 200
    }
    foreach ($page in @('/MyFlights', '/Notifications', '/Admin/Users', '/Admin/Alerts')) {
        $r = Send-SmokeRequest $visitor 'GET' "$WebUrl$page"
        Test-Redirect 'Web' "Ziyaretçi: GET $page" $r '/Account/Login'
    }
    foreach ($action in @('/MyFlights/SetAlert', '/Notifications/ReadAll', '/Admin/CheckAlerts', '/Admin/SetOverride')) {
        $r = Send-SmokeRequest $visitor 'POST' "$WebUrl$action" -Form @{ x = '1' }
        Test-Redirect 'Web' "Ziyaretçi: POST $action" $r '/Account/Login'
    }

    # ---- Web: giriş -----------------------------------------------------------
    # Giriş formunu gönderir; anti-forgery token sayfadan alınır. Token yoksa $null döner.
    function Send-WebLogin {
        param($Client, [string]$Email, [string]$Secret)

        $loginPage = Send-SmokeRequest $Client 'GET' "$WebUrl/Account/Login"
        $match = [regex]::Match($loginPage.Body, 'name="__RequestVerificationToken"[^>]*value="([^"]+)"')
        if (-not $match.Success) { return $null }
        return Send-SmokeRequest $Client 'POST' "$WebUrl/Account/Login" -Form @{
            Email = $Email; Password = $Secret; RememberMe = 'false'
            '__RequestVerificationToken' = $match.Groups[1].Value
        }
    }

    # Başarılı giriş 302 ile ana sayfaya döner.
    function Connect-Web {
        param([string]$Label, $Client, [string]$Email, [string]$Secret)

        $response = Send-WebLogin $Client $Email $Secret
        if ($null -eq $response) {
            Add-Check 'Web' "${Label}: anti-forgery token sayfada" 'token var' 'bulunamadı' 'FAIL'
            return $false
        }
        Test-Redirect 'Web' "${Label}: giriş formu" $response '/'
        return ($response.Status -eq 302)
    }

    $userWeb = New-SmokeClient
    if (Connect-Web 'Normal kullanıcı' $userWeb $emailA $password) {
        $r = Send-SmokeRequest $userWeb 'GET' "$WebUrl/MyFlights"
        Test-Check 'Web' 'Normal kullanıcı: GET /MyFlights' $r 200

        $r = Send-SmokeRequest $userWeb 'GET' "$WebUrl/Admin/Users"
        if ($r.Status -eq 403) {
            Add-Check 'Web' 'Normal kullanıcı: GET /Admin/Users' '403 ya da AccessDenied' '403' 'PASS'
        }
        else {
            Test-Redirect 'Web' 'Normal kullanıcı: GET /Admin/Users' $r '/Account/AccessDenied'
        }
    }

    # ---- Web: yardımcılar -----------------------------------------------------
    # Sayfa metni HTML kodlamasından arındırılmış olarak (Türkçe harfler &#x...; biçiminde gelir).
    function Get-WebText {
        param($Client, [string]$Path)
        $response = Send-SmokeRequest $Client 'GET' "$WebUrl$Path"
        return [pscustomobject]@{ Status = $response.Status; Body = [System.Net.WebUtility]::HtmlDecode($response.Body) }
    }

    # Anti-forgery token oturuma bağlıdır; çıkış formu her sayfada olduğu için ana sayfadan alınır.
    function Send-WebForm {
        param($Client, [string]$Path, [hashtable]$Fields = @{}, [switch]$NoToken)

        if (-not $NoToken) {
            $page = Send-SmokeRequest $Client 'GET' "$WebUrl/"
            $match = [regex]::Match($page.Body, 'name="__RequestVerificationToken"[^>]*value="([^"]+)"')
            $Fields['__RequestVerificationToken'] = $match.Groups[1].Value
        }
        if ($Fields.Count -eq 0) { $Fields['x'] = '1' }
        return Send-SmokeRequest $Client 'POST' "$WebUrl$Path" -Form $Fields
    }

    # Sayfa 200 dönmeli, verilen metinler bulunmalı / bulunmamalı.
    function Test-Page {
        param([string]$Name, $Client, [string]$Path, [string[]]$Contains = @(), [string[]]$Missing = @())

        $page = Get-WebText $Client $Path
        $problems = @()
        foreach ($item in $Contains) { if (-not $page.Body.Contains($item)) { $problems += "yok: $item" } }
        foreach ($item in $Missing) { if ($page.Body.Contains($item)) { $problems += "olmamalı: $item" } }
        $expected = @($Contains) + @($Missing | ForEach-Object { "'$_' yok" })
        $actual = "$($page.Status)"
        if ($problems.Count -gt 0) { $actual = "$($page.Status); " + ($problems -join '; ') }
        $outcome = 'FAIL'
        if ($page.Status -eq 200 -and $problems.Count -eq 0) { $outcome = 'PASS' }
        Add-Check 'Web' $Name ("200; " + ($expected -join '; ')) $actual $outcome
    }

    # POST → 302 → hedef sayfada beklenen mesaj.
    function Test-WebAction {
        param([string]$Name, $Client, [string]$Path, [hashtable]$Fields, [string]$Target, [string]$Message)

        $response = Send-WebForm $Client $Path $Fields
        Test-Redirect 'Web' $Name $response $Target
        Test-Page "${Name}: mesaj" $Client $Target -Contains @($Message)
    }

    # Yönetici şifresi API'de doğrulanmadıysa web'de denenmez (hatalı denemeler hesabı kilitler).
    if ($adminReady) {
        $adminWeb = New-SmokeClient
        if (Connect-Web 'Yönetici' $adminWeb $admin['Admin:Email'] $admin['Admin:Password']) {
            $r = Send-SmokeRequest $adminWeb 'GET' "$WebUrl/Admin/Users"
            Test-Check 'Web' 'Yönetici: GET /Admin/Users' $r 200 ($r.Body.Contains($emailA)) 'test kullanıcısı listede'
        }
    }
    else {
        Add-Check 'Web' 'Yönetici: GET /Admin/Users' '200' 'yönetici girişi yapılamadı' 'SKIP'
    }

    # ---- Web: yönetici alt sayfaları ------------------------------------------
    $r = Send-SmokeRequest $userWeb 'GET' "$WebUrl/Admin/Alerts"
    Test-Redirect 'Web' 'Normal kullanıcı: GET /Admin/Alerts' $r '/Account/AccessDenied'
    $webOverride = @{ flightNumber = $webFlight; date = $alertDate; price = '100' }
    foreach ($action in @('/Admin/CheckAlerts', '/Admin/SetOverride', '/Admin/RemoveOverride')) {
        $r = Send-WebForm $userWeb $action $webOverride.Clone()
        Test-Redirect 'Web' "Normal kullanıcı: POST $action" $r '/Account/AccessDenied'
    }

    # ---- Web: fiyat alarmı ve bildirim ----------------------------------------
    if ($adminReady -and $adminWeb) {
        $r = Send-SmokeRequest $adminWeb 'GET' "$WebUrl/Admin/Alerts"
        Test-Check 'Web' 'Yönetici: GET /Admin/Alerts' $r 200

        $r = Send-SmokeRequest $api 'POST' "$ApiUrl/api/userflights" -Json (New-FlightBody $webFlight) -Token $tokenA
        $webFlightId = Get-JsonValue $r.Body 'id'
        Test-Check 'Web' 'Alarm: A web akışı için sefer ekler' $r 201 ([bool]$webFlightId) 'id döner'

        $userWebB = New-SmokeClient
        $null = Connect-Web 'İkinci kullanıcı' $userWebB $emailB $password

        Test-Page 'Uçuşlarım: alarm formu görünür' $userWeb '/MyFlights' -Contains @($webFlight, 'Alarm kur')
        $alertFields = @{ userFlightId = "$webFlightId"; targetPrice = '200' }
        $r = Send-WebForm $userWeb '/MyFlights/SetAlert' $alertFields.Clone() -NoToken
        Test-Check 'Web' 'Anti-forgery token olmadan alarm kurulamaz' $r 400
        foreach ($bad in @('abc', '0', '-5', '1.250')) {
            Test-WebAction "Alarm: geçersiz hedef '$bad'" $userWeb '/MyFlights/SetAlert' @{ userFlightId = "$webFlightId"; targetPrice = $bad } '/MyFlights' 'Alarm kurulamadı'
        }
        Test-WebAction "Alarm: B, A'nın seferine kuramaz" $userWebB '/MyFlights/SetAlert' $alertFields.Clone() '/MyFlights' 'Listenizde böyle bir sefer yok.'

        # Sahte fiyat alarmdan önce hedefin üstüne konur.
        $overrideFields = @{ flightNumber = $webFlight; date = $alertDate; price = '300' }
        Test-WebAction 'Yönetici: sahte fiyat 300' $adminWeb '/Admin/SetOverride' $overrideFields.Clone() '/Admin/Alerts' 'Sahte fiyat kaydedildi'
        $webOverrideSet = $true

        Test-WebAction 'Alarm: A 200 USD hedefle kurar' $userWeb '/MyFlights/SetAlert' $alertFields.Clone() '/MyFlights' 'hedefli alarm kuruldu'
        Test-Page 'Uçuşlarım: aktif alarm' $userWeb '/MyFlights' -Contains @('>Aktif<', '<strong>200 USD</strong>', 'Alarmı kaldır')
        $page = Get-WebText $userWeb '/MyFlights'
        $webAlertId = [regex]::Match($page.Body, 'name="alertId" value="(\d+)"').Groups[1].Value
        Test-Page "Uçuşlarım: B, A'nın seferini ve alarmını görmez" $userWebB '/MyFlights' -Missing @($webFlight, 'Alarmı kaldır')
        Test-WebAction "Alarm: B, A'nın alarmını silemez" $userWebB '/MyFlights/RemoveAlert' @{ alertId = $webAlertId } '/MyFlights' 'Alarm bulunamadı.'

        $overrideFields.price = '150'
        Test-WebAction 'Yönetici: sahte fiyat 150' $adminWeb '/Admin/SetOverride' $overrideFields.Clone() '/Admin/Alerts' 'Sahte fiyat kaydedildi'
        Test-WebAction 'Yönetici: alarmları kontrol et' $adminWeb '/Admin/CheckAlerts' @{} '/Admin/Alerts' 'Kontrol tamamlandı'

        $message = "$webFlight fiyatı hedefinize indi: 150 USD (hedef 200 USD)"
        Test-Page 'Uçuşlarım: tetiklenen alarm ve son fiyat' $userWeb '/MyFlights' -Contains @('>Tetiklendi<', 'Son fiyat: 150 USD', 'aria-label="Bildirimler, 1 okunmamış"')
        Test-Page 'Bildirimler: yeni bildirim vurgulu' $userWeb '/Notifications' -Contains @($message, 'notification-unread', 'Tümünü okundu say')
        Test-Page "Bildirimler: B, A'nın bildirimini görmez" $userWebB '/Notifications' -Missing @($message)

        $page = Get-WebText $userWeb '/Notifications'
        $webNoteId = [regex]::Match($page.Body, 'name="id" value="(\d+)"').Groups[1].Value
        Test-WebAction "Bildirim: B, A'nınkini okundu yapamaz" $userWebB '/Notifications/Read' @{ id = $webNoteId } '/Notifications' 'Bildirim bulunamadı.'
        $r = Send-WebForm $userWeb '/Notifications/Read' @{ id = $webNoteId }
        Test-Redirect 'Web' 'Bildirim: A okundu yapar' $r '/Notifications'
        Test-Page 'Zilde okunmamış kalmaz' $userWeb '/Notifications' -Contains @($message, 'aria-label="Bildirimler"') -Missing @('notification-unread', 'Tümünü okundu say')
        $r = Send-WebForm $userWeb '/Notifications/ReadAll'
        Test-Redirect 'Web' 'Bildirim: tümünü okundu say' $r '/Notifications'

        Test-WebAction 'Alarm: A kaldırır' $userWeb '/MyFlights/RemoveAlert' @{ alertId = $webAlertId } '/MyFlights' 'Fiyat alarmı kaldırıldı.'
        Test-Page 'Uçuşlarım: alarm formu geri gelir' $userWeb '/MyFlights' -Contains @('Alarm kur') -Missing @('Alarmı kaldır')

        Test-WebAction 'Yönetici: sahte fiyatı kaldırır' $adminWeb '/Admin/RemoveOverride' $overrideFields.Clone() '/Admin/Alerts' 'Sahte fiyat kaldırıldı.'
        Test-Page 'Yönetici: listede sahte fiyat kalmaz' $adminWeb '/Admin/Alerts' -Missing @('ZZ9907')
        $webOverrideSet = $false
    }
    else {
        Add-Check 'Web' 'Fiyat alarmı ve bildirim akışı' 'yönetici girişi' 'yönetici girişi yapılamadı' 'SKIP'
    }

    # ---- Hesap kilitleme (yalnızca bu betiğin açtığı hesaplarda) ---------------
    $invalidMessage = 'E-posta veya parola hatalı.'
    $lockedMessage = 'Çok fazla hatalı deneme. Hesap geçici olarak kilitlendi, lütfen daha sonra tekrar deneyin.'
    $wrong = 'yanlis-sifre-1'

    function Send-Login {
        param([string]$Email, [string]$Secret)
        return Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/login" -Json (New-AuthBody $Email $Secret)
    }

    # Aynı şifreyle art arda dener; her cevabın durum kodu ve hata mesajı beklenen olmalı.
    function Test-Attempts {
        param([string]$Name, [string]$Email, [string]$Secret, [int]$Count, [int]$Expected, [string]$Message)

        $responses = @(1..$Count | ForEach-Object { Send-Login $Email $Secret })
        $bad = @($responses | Where-Object { $_.Status -ne $Expected -or (Get-JsonValue $_.Body 'error') -ne $Message })
        $outcome = 'FAIL'
        if ($bad.Count -eq 0) { $outcome = 'PASS' }
        Add-Check 'API' $Name (@($Expected) * $Count -join ' ') (@($responses.Status) -join ' ') $outcome
    }

    function Test-ApiStatus {
        param([string]$Name, [string]$Email, [string]$Secret, [int]$Expected, [string]$Message)

        $response = Send-Login $Email $Secret
        if ($Expected -eq 200) {
            Test-Check 'API' $Name $response 200 ([bool](Get-JsonValue $response.Body 'token')) 'token dolu'
        }
        else {
            Test-Check 'API' $Name $response $Expected ((Get-JsonValue $response.Body 'error') -eq $Message) 'hata mesajı'
        }
    }

    function New-TestAccount {
        param([string]$Label, [string]$Suffix)

        $email = "smoke-$stamp-$Suffix@example.com"
        $response = Send-SmokeRequest $api 'POST' "$ApiUrl/api/auth/register" -Json (New-AuthBody $email $password)
        if ($response.Status -eq 201) { $createdEmails.Add($email) }
        Test-Check 'API' "Kilit testi: $Label hesabı açılır" $response 201
        return $email
    }

    # 1) API'de kilitlenen hesap
    $lockEmail = New-TestAccount 'API kilidi' 'kilit'
    Test-Attempts 'Yanlış şifre, 1-4. deneme' $lockEmail $wrong 4 401 $invalidMessage
    Test-ApiStatus 'Yanlış şifre, 5. deneme (kilitlenir)' $lockEmail $wrong 423 $lockedMessage
    Test-ApiStatus 'Kilitliyken doğru şifre' $lockEmail $password 423 $lockedMessage
    Test-ApiStatus 'Kilitliyken yanlış şifre' $lockEmail $wrong 423 $lockedMessage

    $lockedWeb = New-SmokeClient
    $r = Send-WebLogin $lockedWeb $lockEmail $password
    $text = [System.Net.WebUtility]::HtmlDecode($r.Body)
    Test-Check 'Web' "API'de kilitlenen hesap web'de de kilitli (doğru şifre)" $r 200 ($text -match 'kilitlendi') 'kilit mesajı'
    $r = Send-SmokeRequest $lockedWeb 'GET' "$WebUrl/MyFlights"
    Test-Redirect 'Web' 'Kilitli hesapla oturum açılmamış' $r '/Account/Login'

    # 2) Web'de kilitlenen hesap API'de de kilitli olmalı
    $webLockEmail = New-TestAccount 'web kilidi' 'webkilit'
    $webClient = New-SmokeClient
    $responses = @(1..5 | ForEach-Object { Send-WebLogin $webClient $webLockEmail $wrong })
    $locked = [System.Net.WebUtility]::HtmlDecode($responses[4].Body) -match 'kilitlendi'
    Test-Check 'Web' "5 yanlış denemede web'de kilitlenir" $responses[4] 200 $locked 'kilit mesajı'
    Test-ApiStatus "Web'de kilitlenen hesap API'de de kilitli (doğru şifre)" $webLockEmail $password 423 $lockedMessage

    # 3) Başka hesap etkilenmez; doğru giriş sayacı sıfırlar (4 + 4 yanlış deneme kilitlemez)
    $counterEmail = New-TestAccount 'sayaç' 'sayac'
    Test-Attempts 'Sayaç: 4 yanlış deneme' $counterEmail $wrong 4 401 $invalidMessage
    Test-ApiStatus 'Sayaç: başka hesaplar kilitliyken doğru giriş' $counterEmail $password 200
    Test-Attempts 'Sayaç: doğru girişten sonra 4 yanlış deneme daha' $counterEmail $wrong 4 401 $invalidMessage
    Test-ApiStatus 'Sayaç sıfırlandığı için hâlâ kilitli değil' $counterEmail $password 200

    # 4) Var olmayan e-postada sayaç tutulmaz
    Test-Attempts 'Var olmayan e-posta, 6 deneme' "smoke-$stamp-yok@example.com" $wrong 6 401 $invalidMessage
}
catch {
    Add-Check '-' 'Betik yarıda kaldı' 'tamamlanmalı' $_.Exception.Message 'FAIL'
}
finally {
    # Test yarıda kaldıysa sahte fiyat bellekte kalmasın.
    if ($overrideSet) {
        $null = Send-SmokeRequest $api 'DELETE' $overridePath -Token $adminToken
    }
    if ($webOverrideSet) {
        $webOverridePath = "$ApiUrl/api/admin/price-override?flightNumber=$([Uri]::EscapeDataString($webFlight))&date=$alertDate"
        $null = Send-SmokeRequest $api 'DELETE' $webOverridePath -Token $adminToken
    }

    # ---- Temizlik: test kullanıcılarının uçuş kayıtları -----------------------
    foreach ($label in @($tokens.Keys | Sort-Object)) {
        if (-not $tokens[$label]) { continue }
        $list = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights" -Token $tokens[$label]
        foreach ($item in @(Get-JsonItems $list.Body)) {
            if ($item.id) {
                $null = Send-SmokeRequest $api 'DELETE' "$ApiUrl/api/userflights/$($item.id)" -Token $tokens[$label]
            }
        }
        $list = Send-SmokeRequest $api 'GET' "$ApiUrl/api/userflights" -Token $tokens[$label]
        $left = @(Get-JsonItems $list.Body).Count
        Test-Check 'API' "Temizlik: kullanıcı $label listesi boş" $list 200 ($left -eq 0) 'kayıt kalmadı'
    }
}

# ---- Özet ve rapor ------------------------------------------------------------

$passed = @($script:results | Where-Object { $_.Outcome -eq 'PASS' }).Count
$failed = @($script:results | Where-Object { $_.Outcome -eq 'FAIL' }).Count
$skipped = @($script:results | Where-Object { $_.Outcome -eq 'SKIP' }).Count
$summary = "Toplam $($script:results.Count) kontrol: $passed PASS, $failed FAIL, $skipped SKIP."

Write-Host ''
Write-Host $summary
Write-Host 'Oluşturulan test hesapları (elle silinecek):'
$createdEmails | ForEach-Object { Write-Host "  $_" }

$commit = ''
try { $commit = (& git -C $repoRoot rev-parse --short HEAD) } catch { $commit = 'bilinmiyor' }

function Format-Cell {
    param([string]$Text)
    return ($Text -replace '\|', '\|' -replace '\r?\n', ' ')
}

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add('# Duman testi sonucu')
$lines.Add('')
$lines.Add('Bu dosya `smoke-test.ps1` tarafından üretilir; elle düzenlemeyin.')
$lines.Add('')
$lines.Add("- Tarih: $($startedAt.ToString('dd.MM.yyyy HH:mm'))")
$lines.Add("- Test edilen sürüm (commit): $commit")
$lines.Add("- API: $ApiUrl")
$lines.Add("- Web: $WebUrl")
if ($apiNote) { $lines.Add("- Not: $apiNote") }
$lines.Add("- **$summary**")
$lines.Add('')
$lines.Add('| No | Bölüm | Kontrol | Beklenen | Gelen | Sonuç |')
$lines.Add('|---:|---|---|---|---|---|')
foreach ($row in $script:results) {
    $lines.Add(('| {0} | {1} | {2} | {3} | {4} | {5} |' -f $row.No, $row.Section,
            (Format-Cell $row.Name), (Format-Cell $row.Expected), (Format-Cell $row.Actual), $row.Outcome))
}
$lines.Add('')
$lines.Add('## Test verisi temizliği')
$lines.Add('')
$lines.Add('Uçuş listesi kayıtlarını betik siler. Kullanıcı silen bir uç nokta olmadığından şu hesaplar veritabanında kalır:')
$lines.Add('')
foreach ($email in $createdEmails) { $lines.Add("- $email") }
$lines.Add('')
$lines.Add('pgAdmin''de önce kontrol edip sonra silmek için (rol bağlantıları kendiliğinden silinir):')
$lines.Add('')
$lines.Add('```sql')
$lines.Add('SELECT "Email" FROM "AspNetUsers" WHERE "Email" LIKE ''smoke-%@example.com'';')
$lines.Add('DELETE FROM "AspNetUsers" WHERE "Email" LIKE ''smoke-%@example.com'';')
$lines.Add('-- Testin ortak Flights ve PriceHistory tablolarında bıraktığı satırlar (bildirimler kullanıcıyla silinir):')
$lines.Add('DELETE FROM "Flights" WHERE "FlightNumber" IN (''ZZ 9901'', ''ZZ 9902'', ''ZZ 9904'', ''ZZ 9907'');')
$lines.Add('DELETE FROM "PriceHistory" WHERE "FlightNumber" IN (''ZZ 9904'', ''ZZ 9907'');')
$lines.Add('```')

[System.IO.File]::WriteAllText($reportPath, ($lines -join "`r`n") + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Rapor: $reportPath"

if ($failed -gt 0) { exit 1 }
exit 0
