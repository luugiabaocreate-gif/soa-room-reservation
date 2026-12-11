<#
.SYNOPSIS
Runs the TH9-10 test suite (service testing, monitoring, communication
management) against the local Docker Compose stack and writes factual evidence.

.DESCRIPTION
Groups (run all by default, or choose with -Groups):

  FUNCTIONAL   API, business, integration and negative cases (no container change)
  DUPLICATE    repeated and concurrent identical requests           (scenario 5)
  MONITORING   health / liveness / readiness, restricted endpoints
  TRACE        one Correlation ID across Reservation, Room, Audit   (scenario 1, 7)
  PERFORMANCE  response time of 20 requests
  ASYNC        Audit Service stopped, then restarted                 (scenario 3, 6)
  FAILURE      both Room instances stopped, then restarted          (scenario 3, 6)
  SLOW         Room answers after 5 s, Consumer timeout is 3 s      (scenario 4, 6)
  READINESS    reservation-db stopped: liveness vs readiness

ASYNC, FAILURE, SLOW and READINESS change container state on purpose
(stop/start/recreate). The script never runs "docker compose down -v", so the
PostgreSQL volumes survive. Test reservations are cancelled at the end of each
group; cancelled rows remain in reservation_db as history.

-Baseline records the behaviour of the build that is running BEFORE the TH9-10
images are built (run it first, then "docker compose up -d --build").

Output: docs/testing/th9-10/results
  th910-<group>-<stamp>.json            raw requests, responses, log lines
  test-execution-report-<stamp>.md      summary table + every test case in the
                                        course template with actual results
  run-history.md                        one line per run
No JWT, password or .env value is written to any evidence file.
Windows PowerShell 5.1+. Requires the stack to be up and healthy.
#>
[CmdletBinding()]
param(
    [string]$GatewayUrl = 'http://localhost:8088',
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\..\docs\testing\th9-10\results'),
    [string[]]$Groups = @('FUNCTIONAL', 'DUPLICATE', 'MONITORING', 'TRACE', 'PERFORMANCE', 'ASYNC', 'FAILURE', 'SLOW', 'READINESS'),
    [switch]$Baseline,
    [int]$PerformanceRequests = 10,
    [int]$ConcurrentRequests = 10,
    [int]$HealthTimeoutSeconds = 300,
    [int]$DiscoveryTimeoutSeconds = 180,
    [string]$DemoPassword = 'DemoPassword123!'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http

$RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
# Accept "-Groups A,B" also when the list arrives as one string (powershell -File).
$Groups = @($Groups | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToUpperInvariant() } | Where-Object { $_ })
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$RunStarted = Get-Date
$RunStamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$Http = New-Object System.Net.Http.HttpClient
# Long enough for the slow-Provider case (3 attempts x 3 s) and for a health
# check that waits for a stopped database (connection timeout 30 s).
$Http.Timeout = [TimeSpan]::FromSeconds(100)
$AllServices = @('rabbitmq', 'room-db', 'reservation-db', 'auth-db', 'service-registry', 'auth-service',
    'room-service-1', 'room-service-2', 'reservation-service', 'audit-service', 'api-gateway', 'web-ui')
$RoomServices = @('room-service-1', 'room-service-2')
$DirectUrls = [ordered]@{
    'service-registry'    = 'http://localhost:8761'
    'auth-service'        = 'http://localhost:8083'
    'room-service-1'      = 'http://localhost:8080'
    'room-service-2'      = 'http://localhost:8084'
    'reservation-service' = 'http://localhost:8081'
    'audit-service'       = 'http://localhost:8082'
    'api-gateway'         = 'http://localhost:8088'
}
$ReservationDirectUrl = $DirectUrls['reservation-service']
$CorrelationHeader = 'X-Correlation-Id'
$UuidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'

# ---------------------------------------------------------------- helpers ---

function Get-GatewayUrl {
    param([string]$Path)
    return $GatewayUrl.TrimEnd('/') + $Path
}

function ConvertFrom-JsonSafe {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return $Text | ConvertFrom-Json } catch { return $null }
}

function Get-JsonValue {
    param($Object, [string]$Name)
    if ($null -eq $Object) { return $null }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

function New-HttpRequest {
    param([string]$Method, [string]$Url, [string]$Token, $Body, [string]$RawBody, [string]$CorrelationId)

    $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::new($Method), [Uri]$Url)
    if ($Token) {
        $request.Headers.Authorization = [System.Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer', $Token)
    }
    if ($CorrelationId) {
        [void]$request.Headers.TryAddWithoutValidation($CorrelationHeader, $CorrelationId)
    }
    $json = $null
    if ($RawBody) {
        $json = $RawBody
    } elseif ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Depth 6 -Compress
    }
    if ($null -ne $json) {
        $request.Content = [System.Net.Http.StringContent]::new($json, [System.Text.Encoding]::UTF8, 'application/json')
    }
    return $request
}

function ConvertTo-HttpResult {
    param($Response, [string]$Method, [string]$Url, [string]$CorrelationId, [int]$DurationMs)

    $raw = $Response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    $returnedId = ''
    if ($Response.Headers.Contains($CorrelationHeader)) {
        $returnedId = [string](@($Response.Headers.GetValues($CorrelationHeader))[0])
    }
    return [PSCustomObject]@{
        at = (Get-Date).ToString('o'); method = $Method; url = $Url
        status = [int]$Response.StatusCode; durationMs = $DurationMs
        sentCorrelationId = [string]$CorrelationId; correlationId = $returnedId
        body = $raw; json = (ConvertFrom-JsonSafe $raw)
    }
}

function Invoke-Http {
    param([string]$Method, [string]$Url, [string]$Token, $Body, [string]$RawBody, [string]$CorrelationId)

    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $request = New-HttpRequest -Method $Method -Url $Url -Token $Token -Body $Body -RawBody $RawBody -CorrelationId $CorrelationId
        $response = $Http.SendAsync($request).GetAwaiter().GetResult()
        $watch.Stop()
        return ConvertTo-HttpResult $response $Method $Url $CorrelationId ([int]$watch.ElapsedMilliseconds)
    }
    catch {
        $watch.Stop()
        return [PSCustomObject]@{
            at = (Get-Date).ToString('o'); method = $Method; url = $Url
            status = 0; durationMs = [int]$watch.ElapsedMilliseconds
            sentCorrelationId = [string]$CorrelationId; correlationId = ''
            body = $_.Exception.GetBaseException().Message; json = $null
        }
    }
}

function Get-ErrorCode {
    param($Result)
    return [string](Get-JsonValue $Result.json 'code')
}

function Test-Response {
    param($Result, [int]$Status, [string]$Code)
    return ($Result.status -eq $Status -and (Get-ErrorCode $Result) -eq $Code)
}

function ConvertTo-Evidence {
    # Raw response without the parsed copy. Never pass a login response here.
    param($Result)
    if ($null -eq $Result) { return $null }
    return ($Result | Select-Object at, method, url, status, durationMs, sentCorrelationId, correlationId, body)
}

function Get-Token {
    param([string]$Username)
    $result = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/auth/login') -Body @{ username = $Username; password = $DemoPassword }
    $token = Get-JsonValue $result.json 'accessToken'
    if ($result.status -ne 200 -or [string]::IsNullOrWhiteSpace([string]$token)) {
        throw "Login $Username via Gateway failed (HTTP $($result.status)). Is the stack healthy?"
    }
    return [string]$token
}

function Invoke-Compose {
    param([string[]]$Arguments)
    # docker compose prints progress on stderr; in Windows PowerShell 5.1 that
    # would become a terminating error under 'Stop', so judge by exit code only.
    $ErrorActionPreference = 'Continue'
    Push-Location $RepositoryRoot
    try {
        $output = (& docker compose @Arguments 2>&1 | Out-String).Trim()
        $code = $LASTEXITCODE
    }
    finally { Pop-Location }
    $line = "docker compose $($Arguments -join ' ') -> exit $code"
    Write-Host "  $line"
    if ($code -ne 0) { throw "$line`n$output" }
    return $line
}

function Get-ServiceHealth {
    param([string]$Service)
    $ErrorActionPreference = 'Continue'
    Push-Location $RepositoryRoot
    try {
        $id = (& docker compose ps -a -q $Service 2>$null | Select-Object -First 1)
        if ([string]::IsNullOrWhiteSpace($id)) { return 'missing' }
        $health = (& docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' $id 2>$null | Out-String).Trim()
        return $health
    }
    finally { Pop-Location }
}

function Get-ContainerState {
    param([string]$Service)
    $ErrorActionPreference = 'Continue'
    Push-Location $RepositoryRoot
    try {
        $id = (& docker compose ps -a -q $Service 2>$null | Select-Object -First 1)
        if ([string]::IsNullOrWhiteSpace($id)) { return 'missing' }
        return (& docker inspect --format '{{.State.Status}}' $id 2>$null | Out-String).Trim()
    }
    finally { Pop-Location }
}

function Wait-Healthy {
    param([string[]]$Services)
    $deadline = (Get-Date).AddSeconds($HealthTimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $pending = @($Services | Where-Object { (Get-ServiceHealth $_) -ne 'healthy' })
        if ($pending.Count -eq 0) { return $true }
        Start-Sleep -Seconds 5
    }
    Write-Warning "Timed out waiting for healthy: $($Services -join ', ')"
    return $false
}

function Get-Snippet {
    # First 160 characters of a response body on one line, for error messages.
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $flat = $Text -replace "`r?`n", ' '
    if ($flat.Length -gt 160) { $flat = $flat.Substring(0, 160) }
    return $flat
}

function Get-ErrorText {
    # Error message plus the script line that raised it.
    param($ErrorRecord)
    $line = 0
    try { $line = $ErrorRecord.InvocationInfo.ScriptLineNumber } catch { $line = 0 }
    return "$($ErrorRecord.Exception.Message) (script line $line)"
}

function Invoke-Probe {
    param([string]$Token)
    $result = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v1/discovery/room-provider') -Token $Token
    $instance = [string](Get-JsonValue $result.json 'instanceId')
    return [PSCustomObject]@{ at = $result.at; status = $result.status; instanceId = $instance; body = $result.body }
}

function Wait-BusinessReady {
    # Container "healthy" != business ready. After a restart the Gateway and
    # Reservation Eureka + LoadBalancer caches need ~30-90 s before
    # AUTH-SERVICE and ROOM-SERVICE are routable again. Poll the real business
    # path (login -> Room list -> Reservation->Room probe) until it works.
    param([string]$Reason, [int]$TimeoutSeconds = 0)
    if ($TimeoutSeconds -le 0) { $TimeoutSeconds = $DiscoveryTimeoutSeconds }
    $started = Get-Date
    $deadline = $started.AddSeconds($TimeoutSeconds)
    $last = ''
    while ((Get-Date) -lt $deadline) {
        $login = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/auth/login') -Body @{ username = 'student01'; password = $DemoPassword }
        $token = [string](Get-JsonValue $login.json 'accessToken')
        if ($login.status -eq 200 -and $token) {
            $rooms = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/rooms?page=0&size=1') -Token $token
            $probe = Invoke-Probe $token
            if ($rooms.status -eq 200 -and $probe.status -eq 200) {
                $seconds = [int]((Get-Date) - $started).TotalSeconds
                Write-Host "  business-ready after $seconds s ($Reason)"
                return $token
            }
            $last = "login=200 rooms=$($rooms.status) probe=$($probe.status)"
            if ($rooms.status -ne 200) { $last = $last + ' roomsBody=' + (Get-Snippet $rooms.body) }
            if ($probe.status -ne 200) { $last = $last + ' probeBody=' + (Get-Snippet $probe.body) }
        } else {
            $last = "login=$($login.status)"
        }
        Start-Sleep -Seconds 3
    }
    throw "Not business-ready after $TimeoutSeconds s ($Reason); last: $last"
}

function Get-AvailableRoom {
    param([string]$Token)
    $result = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/rooms?status=AVAILABLE&minCapacity=12&page=0&size=1&sort=id,asc') -Token $Token
    $content = @(Get-JsonValue $result.json 'content' | Where-Object { $null -ne $_ })
    if ($result.status -ne 200 -or $content.Count -eq 0) {
        throw "No AVAILABLE room with capacity >= 12 found (HTTP $($result.status))."
    }
    return $content[0]
}

function New-ReservationBody {
    param([long]$RoomId, [datetime]$Start, [string]$Purpose, [int]$Attendees = 10)
    return @{
        roomId = $RoomId
        requesterId = 'STUDENT-001'; requesterName = 'Student One'
        purpose = $Purpose
        startTime = $Start.ToString('yyyy-MM-ddTHH:mm:ss')
        endTime = $Start.AddHours(1).ToString('yyyy-MM-ddTHH:mm:ss')
        attendeeCount = $Attendees
    }
}

$SlotRandom = New-Object System.Random
function Get-UniqueFutureSlot {
    # Far-future, random slot so repeated runs never collide with each other.
    return (Get-Date).Date.AddDays(400 + $SlotRandom.Next(0, 3000)).AddHours(7 + $SlotRandom.Next(0, 10))
}

function Get-ReservationTotal {
    # Number of reservations the caller may see (a STUDENT sees only their own).
    param([string]$Token)
    $result = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/reservations?page=0&size=1') -Token $Token
    $total = Get-JsonValue $result.json 'totalElements'
    if ($result.status -ne 200 -or $null -eq $total) { return -1 }
    return [long]$total
}

function Find-Reservation {
    param([string]$Token, [long]$ReservationId)
    $result = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $Token
    $found = @($result.json | Where-Object { $null -ne $_ -and [long](Get-JsonValue $_ 'id') -eq $ReservationId })
    $record = $null
    $status = ''
    if ($found.Count -ge 1) {
        $record = $found[0]
        $status = [string](Get-JsonValue $record 'status')
    }
    return [PSCustomObject]@{ httpStatus = $result.status; found = ($found.Count -eq 1); reservationStatus = $status; record = $record }
}

function Invoke-Cancel {
    param([string]$Token, $ReservationId)
    if ($null -eq $ReservationId) { return $null }
    return Invoke-Http -Method 'PATCH' -Url (Get-GatewayUrl "/api/v1/reservations/$ReservationId/cancel") -Token $Token
}

function Get-CreatedId {
    param($Result)
    if ($Result.status -ne 201) { return $null }
    return Get-JsonValue $Result.json 'id'
}

function Get-LogLines {
    # Lines of one service's container log, written since this run started,
    # that contain the given text (plain text match, no wildcard).
    param([string]$Service, [string]$Contains)
    $ErrorActionPreference = 'Continue'
    $minutes = [int]([Math]::Ceiling(((Get-Date) - $RunStarted).TotalMinutes)) + 2
    Push-Location $RepositoryRoot
    try {
        $text = (& docker compose logs --no-color --since "${minutes}m" $Service 2>&1 | Out-String)
    }
    finally { Pop-Location }
    $lines = @($text -split "`r?`n" | Where-Object { $_ -and $_.Contains($Contains) })
    return $lines
}

function Wait-LogLines {
    param([string]$Service, [string]$Contains, [int]$Minimum = 1, [int]$TimeoutSeconds = 20)
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $lines = @()
    while ($true) {
        $lines = @(Get-LogLines $Service $Contains)
        if ($lines.Count -ge $Minimum -or (Get-Date) -ge $deadline) { break }
        Start-Sleep -Seconds 2
    }
    return $lines
}

function Get-RoomLogLines {
    param([string]$Contains)
    $all = @()
    foreach ($service in $RoomServices) {
        $all += @(Get-LogLines $service $Contains)
    }
    return $all
}

function Save-Evidence {
    param([string]$Name, $Data)
    $file = Join-Path $OutputDirectory ("th910-{0}-{1}.json" -f $Name.ToLowerInvariant(), $RunStamp)
    $Data | ConvertTo-Json -Depth 10 | Set-Content -Path $file -Encoding UTF8
    return [System.IO.Path]::GetFileName($file)
}

function Get-Stats {
    # Plain arrays and integer arithmetic only: typed arrays and generic lists
    # raised "Argument types do not match" in Windows PowerShell 5.1.
    param($Values)
    $numbers = @()
    foreach ($item in @($Values)) {
        if ($null -ne $item) { $numbers += [int]$item }
    }
    $count = $numbers.Count
    if ($count -eq 0) {
        return [PSCustomObject]@{ count = 0; minMs = 0; avgMs = 0; p95Ms = 0; maxMs = 0 }
    }
    $sorted = @($numbers | Sort-Object)
    $sum = 0
    foreach ($number in $sorted) { $sum = $sum + $number }
    # Nearest-rank 95th percentile: the smallest rank with rank/count >= 0.95.
    $rank = 1
    while (($rank * 100) -lt ($count * 95)) { $rank = $rank + 1 }
    $average = [int]($sum / $count)
    return [PSCustomObject]@{
        count = $count; minMs = $sorted[0]; avgMs = $average
        p95Ms = $sorted[$rank - 1]; maxMs = $sorted[$count - 1]
    }
}

$Results = New-Object System.Collections.Generic.List[object]
function Add-Result {
    param([string]$Id, [bool]$Pass, [string]$HttpStatus, [string]$Actual, [string]$Evidence, [switch]$Skipped)
    $state = 'FAIL'
    if ($Skipped) { $state = 'SKIPPED' } elseif ($Pass) { $state = 'PASS' }
    $Results.Add([PSCustomObject]@{
        id = $Id; result = $state; http = $HttpStatus; actual = $Actual; evidence = $Evidence
        time = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    })
    Write-Host ("[{0}] {1}: HTTP {2} - {3}" -f $state, $Id, $HttpStatus, $Actual)
}

function Add-GroupError {
    # A group stopped early: every case of the group that has no result yet is
    # reported as FAIL with the error, so nothing silently disappears.
    param([string[]]$Ids, [string]$Message)
    foreach ($id in $Ids) {
        $existing = @($Results | Where-Object { $_.id -eq $id })
        if ($existing.Count -eq 0) {
            Add-Result $id $false '-' ("ERROR: " + $Message) ''
        }
    }
}

function ConvertTo-Cell {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return (($Text -replace '\|', '/') -replace "`r?`n", ' ')
}

# --------------------------------------------------------------- baseline ---

if ($Baseline) {
    Write-Host "TH9-10 BASELINE (before improvement) run $RunStamp against $GatewayUrl"
    $token = Wait-BusinessReady 'baseline'
    $room = Get-AvailableRoom $token
    $roomId = [long](Get-JsonValue $room 'id')
    $created = New-Object System.Collections.Generic.List[object]

    # B1 - reservation in the past
    $past = (Get-Date).Date.AddDays(-1).AddHours(9)
    $totalBefore = Get-ReservationTotal $token
    $pastResult = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $token -Body (New-ReservationBody $roomId $past 'TH9-10 baseline: start time in the past')
    $totalAfter = Get-ReservationTotal $token
    $pastId = Get-CreatedId $pastResult
    if ($null -ne $pastId) { $created.Add($pastId) }

    # B2 - correlation id
    $cid = "th910-$RunStamp-baseline"
    $traceResult = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $token -CorrelationId $cid -Body (New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 baseline: correlation id')
    $traceId = Get-CreatedId $traceResult
    if ($null -ne $traceId) { $created.Add($traceId) }
    Start-Sleep -Seconds 3
    $reservationLines = @(Get-LogLines 'reservation-service' $cid)
    $roomLines = @(Get-RoomLogLines $cid)

    # B3 - probes
    $liveness = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health/liveness')
    $readiness = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health/readiness')

    foreach ($id in $created) { $null = Invoke-Cancel $token $id }

    $newBuild = -not [string]::IsNullOrWhiteSpace($traceResult.correlationId)
    $data = [ordered]@{
        purpose = 'Behaviour of the build that was running BEFORE the TH9-10 improvement'
        runningBuild = $(if ($newBuild) { 'TH9-10 (already improved) - this is NOT a before-state' } else { 'before TH9-10' })
        pastStartTime = [ordered]@{
            request = 'POST /api/v1/reservations with startTime = yesterday 09:00'
            response = (ConvertTo-Evidence $pastResult)
            reservationsBefore = $totalBefore; reservationsAfter = $totalAfter
        }
        correlationId = [ordered]@{
            sent = $cid; returnedHeader = $traceResult.correlationId; httpStatus = $traceResult.status
            reservationLogLinesWithId = $reservationLines.Count; roomLogLinesWithId = $roomLines.Count
        }
        probes = [ordered]@{ livenessHttp = $liveness.status; readinessHttp = $readiness.status }
        cleanup = 'reservations created by this baseline were cancelled'
    }
    $file = Join-Path $OutputDirectory "th910-baseline-before-$RunStamp.json"
    $data | ConvertTo-Json -Depth 8 | Set-Content -Path $file -Encoding UTF8

    Write-Host ''
    Write-Host "Past start time      : HTTP $($pastResult.status) $(Get-ErrorCode $pastResult); reservations $totalBefore -> $totalAfter"
    Write-Host "Correlation ID       : returned header = '$($traceResult.correlationId)'; log lines with id: reservation=$($reservationLines.Count), room=$($roomLines.Count)"
    Write-Host "Liveness / readiness : HTTP $($liveness.status) / HTTP $($readiness.status)"
    Write-Host "Baseline written to $file"
    if ($newBuild) {
        Write-Warning 'The running containers already use the TH9-10 build, so this file does not show the state before the improvement.'
    } else {
        Write-Host 'Next: docker compose up -d --build   then run this script again without -Baseline.'
    }
    $Http.Dispose()
    return
}

# ------------------------------------------------------------------ start ---

Write-Host "TH9-10 evidence run $RunStamp against $GatewayUrl"
Write-Host "Groups: $($Groups -join ', ')"
if (-not (Wait-Healthy $AllServices)) { throw 'Stack is not healthy. Start it first: docker compose up -d --build' }
$studentToken = Wait-BusinessReady 'initial'

$check = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/reservations?page=0&size=1') -Token $studentToken
if ([string]::IsNullOrWhiteSpace($check.correlationId)) {
    throw 'Reservation Service does not return X-Correlation-Id: the containers still run the old build. Run: docker compose up -d --build'
}

$CatalogFile = Join-Path $PSScriptRoot 'test-cases.json'
# No @(...) here: Windows PowerShell 5.1 emits a JSON array as ONE object.
$Catalog = Get-Content -Path $CatalogFile -Raw -Encoding UTF8 | ConvertFrom-Json

# ------------------------------------------------------------- FUNCTIONAL ---

if ($Groups -contains 'FUNCTIONAL') {
    $groupIds = @('TC-API-01', 'TC-API-02', 'TC-API-03', 'TC-API-04', 'TC-API-05', 'TC-API-06',
        'TC-BUS-01', 'TC-BUS-02', 'TC-BUS-03', 'TC-BUS-04', 'TC-BUS-05', 'TC-BUS-06', 'TC-BUS-07', 'TC-BUS-08',
        'TC-INT-02', 'TC-INT-03', 'TC-NEG-01', 'TC-NEG-02', 'TC-NEG-03', 'TC-NEG-04', 'TC-NEG-05')
    $ev = [ordered]@{}
    $file = "th910-functional-$RunStamp.json"
    try {
        Write-Host 'FUNCTIONAL: API, business, integration and negative cases'
        $student = Get-Token 'student01'
        $student2 = Get-Token 'student02'
        $manager = Get-Token 'roommanager01'
        $room = Get-AvailableRoom $student
        $roomId = [long](Get-JsonValue $room 'id')
        $capacity = [int](Get-JsonValue $room 'capacity')
        $postUrl = Get-GatewayUrl '/api/v1/reservations'

        # --- API
        $login = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/auth/login') -Body @{ username = 'student01'; password = $DemoPassword }
        $hasToken = -not [string]::IsNullOrWhiteSpace([string](Get-JsonValue $login.json 'accessToken'))
        $ev['TC-API-01'] = [ordered]@{ url = $login.url; status = $login.status; durationMs = $login.durationMs; accessTokenPresent = $hasToken; note = 'the response body is not stored because it contains a JWT' }
        Add-Result 'TC-API-01' ($login.status -eq 200 -and $hasToken) "$($login.status)" "accessToken present=$hasToken; $($login.durationMs) ms" $file

        $r = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/rooms?status=AVAILABLE&page=0&size=5') -Token $student
        $content = @(Get-JsonValue $r.json 'content' | Where-Object { $null -ne $_ })
        $notAvailable = @($content | Where-Object { [string](Get-JsonValue $_ 'status') -ne 'AVAILABLE' })
        $ev['TC-API-02'] = ConvertTo-Evidence $r
        Add-Result 'TC-API-02' ($r.status -eq 200 -and $content.Count -ge 1 -and $notAvailable.Count -eq 0) "$($r.status)" "$($content.Count) rooms returned, all AVAILABLE=$($notAvailable.Count -eq 0)" $file

        $r = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl "/api/v1/rooms/$roomId") -Token $student
        $fieldsOk = ($null -ne (Get-JsonValue $r.json 'id')) -and ($null -ne (Get-JsonValue $r.json 'code')) -and ($null -ne (Get-JsonValue $r.json 'capacity')) -and ($null -ne (Get-JsonValue $r.json 'status'))
        $ev['TC-API-03'] = ConvertTo-Evidence $r
        Add-Result 'TC-API-03' ($r.status -eq 200 -and $fieldsOk) "$($r.status)" "room id=$roomId code=$(Get-JsonValue $r.json 'code') capacity=$(Get-JsonValue $r.json 'capacity') status=$(Get-JsonValue $r.json 'status')" $file

        $r = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/reservations?page=0&size=5') -Token $student
        $ev['TC-API-04'] = ConvertTo-Evidence $r
        Add-Result 'TC-API-04' ($r.status -eq 200 -and $null -ne (Get-JsonValue $r.json 'totalElements')) "$($r.status)" "totalElements=$(Get-JsonValue $r.json 'totalElements')" $file

        $r = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v1/reservations')
        $ev['TC-API-05'] = ConvertTo-Evidence $r
        Add-Result 'TC-API-05' (Test-Response $r 401 'AUTHENTICATION_REQUIRED') "$($r.status)" "code=$(Get-ErrorCode $r)" $file

        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $manager -Body (New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-API-06 wrong role')
        $ev['TC-API-06'] = ConvertTo-Evidence $r
        Add-Result 'TC-API-06' (Test-Response $r 403 'ACCESS_DENIED') "$($r.status)" "code=$(Get-ErrorCode $r)" $file
        $null = Invoke-Cancel $manager (Get-CreatedId $r)

        # --- Business
        $slot1 = Get-UniqueFutureSlot
        $totalBefore = Get-ReservationTotal $student
        $body1 = New-ReservationBody $roomId $slot1 'TH9-10 TC-BUS-01 happy path'
        $body1['requesterId'] = 'SPOOFED-999'
        $body1['requesterName'] = 'Spoofed Name'
        $create1 = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body $body1
        $totalAfter = Get-ReservationTotal $student
        $id1 = Get-CreatedId $create1
        $owner = [string](Get-JsonValue $create1.json 'requesterId')
        $ev['TC-BUS-01'] = [ordered]@{ response = (ConvertTo-Evidence $create1); reservationsBefore = $totalBefore; reservationsAfter = $totalAfter }
        Add-Result 'TC-BUS-01' ($create1.status -eq 201 -and [string](Get-JsonValue $create1.json 'status') -eq 'CONFIRMED' -and $owner -eq 'STUDENT-001' -and $totalAfter -eq ($totalBefore + 1)) "$($create1.status)" "id=$id1 status=$(Get-JsonValue $create1.json 'status') requesterId=$owner; reservations $totalBefore -> $totalAfter" $file
        if ($null -eq $id1) { throw "TC-BUS-01 did not create a reservation (HTTP $($create1.status) $(Get-ErrorCode $create1)); the dependent cases cannot run." }
        $id1 = [long]$id1

        $own = Find-Reservation $student $id1
        $other = Find-Reservation $student2 $id1
        $ev['TC-BUS-02'] = [ordered]@{ student01 = ($own | Select-Object httpStatus, found, reservationStatus); student02 = ($other | Select-Object httpStatus, found) }
        Add-Result 'TC-BUS-02' ($own.found -and $own.reservationStatus -eq 'CONFIRMED' -and -not $other.found) "$($own.httpStatus)" "student01 sees id=$id1 ($($own.reservationStatus)); student02 sees it=$($other.found)" $file

        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student2 -Body (New-ReservationBody $roomId $slot1.AddMinutes(30) 'TH9-10 TC-BUS-03 overlapping slot')
        $ev['TC-BUS-03'] = ConvertTo-Evidence $r
        Add-Result 'TC-BUS-03' (Test-Response $r 409 'ROOM_SCHEDULE_CONFLICT') "$($r.status)" "code=$(Get-ErrorCode $r)" $file
        $null = Invoke-Cancel $student2 (Get-CreatedId $r)

        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body (New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-BUS-04 above capacity' ($capacity + 1))
        $ev['TC-BUS-04'] = ConvertTo-Evidence $r
        Add-Result 'TC-BUS-04' (Test-Response $r 409 'ROOM_NOT_AVAILABLE') "$($r.status)" "code=$(Get-ErrorCode $r); capacity=$capacity, requested=$($capacity + 1)" $file
        $null = Invoke-Cancel $student (Get-CreatedId $r)

        $r = Invoke-Cancel $student2 $id1
        $still = Find-Reservation $student $id1
        $ev['TC-BUS-05'] = [ordered]@{ response = (ConvertTo-Evidence $r); statusAfter = $still.reservationStatus }
        Add-Result 'TC-BUS-05' ((Test-Response $r 403 'ACCESS_DENIED') -and $still.reservationStatus -eq 'CONFIRMED') "$($r.status)" "code=$(Get-ErrorCode $r); reservation still $($still.reservationStatus)" $file

        $r = Invoke-Cancel $student $id1
        $after = Find-Reservation $student $id1
        $ev['TC-BUS-06'] = [ordered]@{ response = (ConvertTo-Evidence $r); foundAfter = $after.found; statusAfter = $after.reservationStatus }
        Add-Result 'TC-BUS-06' ($r.status -eq 200 -and [string](Get-JsonValue $r.json 'status') -eq 'CANCELLED' -and $after.found -and $after.reservationStatus -eq 'CANCELLED') "$($r.status)" "status=$(Get-JsonValue $r.json 'status'); record still exists=$($after.found)" $file

        $r = Invoke-Cancel $student $id1
        $ev['TC-BUS-07'] = ConvertTo-Evidence $r
        Add-Result 'TC-BUS-07' (Test-Response $r 409 'RESERVATION_NOT_CANCELLABLE') "$($r.status)" "code=$(Get-ErrorCode $r)" $file

        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student2 -Body (New-ReservationBody $roomId $slot1 'TH9-10 TC-BUS-08 slot released by cancel')
        $ev['TC-BUS-08'] = ConvertTo-Evidence $r
        Add-Result 'TC-BUS-08' ($r.status -eq 201 -and [string](Get-JsonValue $r.json 'status') -eq 'CONFIRMED') "$($r.status)" "status=$(Get-JsonValue $r.json 'status') id=$(Get-JsonValue $r.json 'id')" $file
        $null = Invoke-Cancel $student2 (Get-CreatedId $r)

        # --- Integration: Provider business errors
        $totalBefore = Get-ReservationTotal $student
        $cid = "th910-$RunStamp-int02"
        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -CorrelationId $cid -Body (New-ReservationBody 999999 (Get-UniqueFutureSlot) 'TH9-10 TC-INT-02 unknown room')
        $totalAfter = Get-ReservationTotal $student
        Start-Sleep -Seconds 2
        $lines = @(Get-LogLines 'reservation-service' $cid)
        $calls = @($lines | Where-Object { $_.Contains('Calling Room Service') })
        $ev['TC-INT-02'] = [ordered]@{ response = (ConvertTo-Evidence $r); reservationsBefore = $totalBefore; reservationsAfter = $totalAfter; providerCalls = $calls.Count; reservationLog = $lines }
        Add-Result 'TC-INT-02' ((Test-Response $r 404 'ROOM_NOT_FOUND') -and $totalAfter -eq $totalBefore -and $calls.Count -le 1) "$($r.status)" "code=$(Get-ErrorCode $r); reservations $totalBefore -> $totalAfter; Provider called $($calls.Count) time(s), no retry" $file

        $maintenance = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/rooms?status=MAINTENANCE&page=0&size=1') -Token $student
        $maintenanceRooms = @(Get-JsonValue $maintenance.json 'content' | Where-Object { $null -ne $_ })
        if ($maintenanceRooms.Count -eq 0) {
            Add-Result 'TC-INT-03' $false '-' 'No room in MAINTENANCE state exists, so the case could not run' $file -Skipped
        } else {
            $maintenanceId = [long](Get-JsonValue $maintenanceRooms[0] 'id')
            $totalBefore = Get-ReservationTotal $student
            $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body (New-ReservationBody $maintenanceId (Get-UniqueFutureSlot) 'TH9-10 TC-INT-03 room in maintenance' 1)
            $totalAfter = Get-ReservationTotal $student
            $ev['TC-INT-03'] = [ordered]@{ roomId = $maintenanceId; response = (ConvertTo-Evidence $r); reservationsBefore = $totalBefore; reservationsAfter = $totalAfter }
            Add-Result 'TC-INT-03' ((Test-Response $r 409 'ROOM_NOT_AVAILABLE') -and $totalAfter -eq $totalBefore) "$($r.status)" "room id=$maintenanceId; code=$(Get-ErrorCode $r); reservations $totalBefore -> $totalAfter" $file
            $null = Invoke-Cancel $student (Get-CreatedId $r)
        }

        # --- Negative: invalid input
        $totalBeforeNegative = Get-ReservationTotal $student

        $missing = New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-NEG-01 missing startTime'
        $missing.Remove('startTime')
        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body $missing
        $ev['TC-NEG-01'] = ConvertTo-Evidence $r
        Add-Result 'TC-NEG-01' (Test-Response $r 400 'VALIDATION_ERROR') "$($r.status)" "code=$(Get-ErrorCode $r)" $file
        $null = Invoke-Cancel $student (Get-CreatedId $r)

        $reversed = New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-NEG-02 end before start'
        $reversedStart = $reversed['startTime']
        $reversed['startTime'] = $reversed['endTime']
        $reversed['endTime'] = $reversedStart
        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body $reversed
        $ev['TC-NEG-02'] = ConvertTo-Evidence $r
        Add-Result 'TC-NEG-02' (Test-Response $r 400 'INVALID_RESERVATION_TIME') "$($r.status)" "code=$(Get-ErrorCode $r)" $file
        $null = Invoke-Cancel $student (Get-CreatedId $r)

        $past = (Get-Date).Date.AddDays(-1).AddHours(9)
        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body (New-ReservationBody $roomId $past 'TH9-10 TC-NEG-03 start time in the past')
        $ev['TC-NEG-03'] = ConvertTo-Evidence $r
        Add-Result 'TC-NEG-03' (Test-Response $r 400 'INVALID_RESERVATION_TIME') "$($r.status)" "code=$(Get-ErrorCode $r); startTime=$($past.ToString('yyyy-MM-ddTHH:mm:ss'))" $file
        $null = Invoke-Cancel $student (Get-CreatedId $r)

        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -RawBody '{"roomId": 1, "startTime": '
        $hasTrace = ($r.body -match 'Exception') -or ($r.body -match '\sat\s+[a-z]+\.')
        $ev['TC-NEG-04'] = ConvertTo-Evidence $r
        Add-Result 'TC-NEG-04' ((Test-Response $r 400 'INVALID_REQUEST_FORMAT') -and -not $hasTrace) "$($r.status)" "code=$(Get-ErrorCode $r); stack trace in response=$hasTrace" $file

        $r = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body (New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-NEG-05 zero attendees' 0)
        $ev['TC-NEG-05'] = ConvertTo-Evidence $r
        Add-Result 'TC-NEG-05' (Test-Response $r 400 'VALIDATION_ERROR') "$($r.status)" "code=$(Get-ErrorCode $r)" $file
        $null = Invoke-Cancel $student (Get-CreatedId $r)

        $totalAfterNegative = Get-ReservationTotal $student
        $ev['negative-data-check'] = [ordered]@{ reservationsBefore = $totalBeforeNegative; reservationsAfter = $totalAfterNegative; unchanged = ($totalAfterNegative -eq $totalBeforeNegative) }
        Write-Host "  data check after TC-NEG-01..05: reservations $totalBeforeNegative -> $totalAfterNegative"
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
    }
    $null = Save-Evidence 'functional' $ev
}

# -------------------------------------------------------------- DUPLICATE ---

if ($Groups -contains 'DUPLICATE') {
    $groupIds = @('TC-DUP-01', 'TC-DUP-02')
    $ev = [ordered]@{}
    $file = "th910-duplicate-$RunStamp.json"
    try {
        Write-Host 'DUPLICATE: repeated and concurrent identical requests'
        $student = Get-Token 'student01'
        $room = Get-AvailableRoom $student
        $roomId = [long](Get-JsonValue $room 'id')
        $postUrl = Get-GatewayUrl '/api/v1/reservations'

        $body = New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-DUP-01 same request sent twice'
        $totalBefore = Get-ReservationTotal $student
        $first = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body $body
        $second = Invoke-Http -Method 'POST' -Url $postUrl -Token $student -Body $body
        $totalAfter = Get-ReservationTotal $student
        $ev['TC-DUP-01'] = [ordered]@{ first = (ConvertTo-Evidence $first); second = (ConvertTo-Evidence $second); reservationsBefore = $totalBefore; reservationsAfter = $totalAfter }
        Add-Result 'TC-DUP-01' ($first.status -eq 201 -and (Test-Response $second 409 'ROOM_SCHEDULE_CONFLICT') -and $totalAfter -eq ($totalBefore + 1)) "$($first.status), $($second.status)" "first=$($first.status), second=$($second.status) $(Get-ErrorCode $second); reservations $totalBefore -> $totalAfter" $file
        $null = Invoke-Cancel $student (Get-CreatedId $first)
        $null = Invoke-Cancel $student (Get-CreatedId $second)

        $slot = Get-UniqueFutureSlot
        $totalBefore = Get-ReservationTotal $student
        $tasks = @()
        for ($i = 1; $i -le $ConcurrentRequests; $i++) {
            $parallelBody = New-ReservationBody $roomId $slot "TH9-10 TC-DUP-02 parallel request $i"
            $tasks += $Http.SendAsync((New-HttpRequest -Method 'POST' -Url $postUrl -Token $student -Body $parallelBody))
        }
        try { [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$tasks) } catch { }
        $responses = @($tasks | ForEach-Object {
            if ($_.IsFaulted -or $_.IsCanceled) {
                [PSCustomObject]@{ at = (Get-Date).ToString('o'); method = 'POST'; url = $postUrl; status = 0; durationMs = 0; sentCorrelationId = ''; correlationId = ''; body = 'request failed'; json = $null }
            } else {
                ConvertTo-HttpResult $_.Result 'POST' $postUrl '' 0
            }
        })
        $totalAfter = Get-ReservationTotal $student
        $createdCount = @($responses | Where-Object { $_.status -eq 201 }).Count
        $conflictCount = @($responses | Where-Object { $_.status -eq 409 }).Count
        $ev['TC-DUP-02'] = [ordered]@{ roomId = $roomId; slot = $slot.ToString('s'); created = $createdCount; conflicts = $conflictCount; reservationsBefore = $totalBefore; reservationsAfter = $totalAfter; responses = @($responses | ForEach-Object { ConvertTo-Evidence $_ }) }
        Add-Result 'TC-DUP-02' ($createdCount -eq 1 -and $conflictCount -eq ($ConcurrentRequests - 1) -and $totalAfter -eq ($totalBefore + 1)) '201 x1, 409' "$ConcurrentRequests parallel POST same room/slot -> $createdCount x 201, $conflictCount x 409; reservations $totalBefore -> $totalAfter" $file
        foreach ($response in $responses) { $null = Invoke-Cancel $student (Get-CreatedId $response) }
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
    }
    $null = Save-Evidence 'duplicate' $ev
}

# ------------------------------------------------------------- MONITORING ---

if ($Groups -contains 'MONITORING') {
    $groupIds = @('TC-MON-01', 'TC-MON-02')
    $ev = [ordered]@{}
    $file = "th910-monitoring-$RunStamp.json"
    try {
        Write-Host 'MONITORING: health, liveness, readiness and restricted endpoints'
        $rows = New-Object System.Collections.Generic.List[object]
        $bad = 0
        foreach ($service in $DirectUrls.Keys) {
            foreach ($path in @('/actuator/health', '/actuator/health/liveness', '/actuator/health/readiness')) {
                $r = Invoke-Http -Method 'GET' -Url ($DirectUrls[$service] + $path)
                $state = [string](Get-JsonValue $r.json 'status')
                $leaks = ($r.body -match '"components"') -or ($r.body -match '"details"')
                if ($r.status -ne 200 -or $state -ne 'UP' -or $leaks) { $bad++ }
                $rows.Add([PSCustomObject]@{ service = $service; endpoint = $path; http = $r.status; status = $state; showsInternalDetails = $leaks; body = $r.body })
            }
        }
        $ev['TC-MON-01'] = $rows
        Add-Result 'TC-MON-01' ($bad -eq 0) '200' "$($rows.Count) checks on $($DirectUrls.Count) processes (health, liveness, readiness); not OK=$bad" $file

        $student = Get-Token 'student01'
        $admin = Get-Token 'admin01'
        $anonymous = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/metrics')
        $asStudent = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/metrics') -Token $student
        $asAdmin = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/metrics') -Token $admin
        $requestsMetric = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/metrics/http.server.requests') -Token $admin
        $envResult = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/env') -Token $admin
        $hasRequestMetric = $asAdmin.body -match 'http\.server\.requests'
        $ev['TC-MON-02'] = [ordered]@{
            metricsAnonymous = (ConvertTo-Evidence $anonymous); metricsStudent = (ConvertTo-Evidence $asStudent)
            metricsAdminHttp = $asAdmin.status; metricsAdminListsHttpServerRequests = $hasRequestMetric
            httpServerRequests = (ConvertTo-Evidence $requestsMetric); envAdmin = (ConvertTo-Evidence $envResult)
        }
        Add-Result 'TC-MON-02' ($anonymous.status -eq 401 -and $asStudent.status -eq 403 -and $asAdmin.status -eq 200 -and $hasRequestMetric -and $envResult.status -ne 200) "$($anonymous.status), $($asStudent.status), $($asAdmin.status), $($envResult.status)" "metrics: anonymous=$($anonymous.status), student=$($asStudent.status), admin=$($asAdmin.status) (http.server.requests listed=$hasRequestMetric); env as admin=$($envResult.status)" $file
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
    }
    $null = Save-Evidence 'monitoring' $ev
}

# ------------------------------------------------------------------ TRACE ---

if ($Groups -contains 'TRACE') {
    $groupIds = @('TC-INT-01', 'TC-TRACE-01', 'TC-TRACE-02', 'TC-TRACE-03')
    $ev = [ordered]@{}
    $file = "th910-trace-$RunStamp.json"
    try {
        Write-Host 'TRACE: one Correlation ID across services'
        $student = Get-Token 'student01'
        $room = Get-AvailableRoom $student
        $roomId = [long](Get-JsonValue $room 'id')

        $cid = "th910-$RunStamp-trace01"
        $create = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $student -CorrelationId $cid -Body (New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-TRACE-01 correlation id')
        $createdId = Get-CreatedId $create
        $reservationLines = @(Wait-LogLines 'reservation-service' $cid 2 20)
        $roomLines = @(Get-RoomLogLines $cid)
        $auditLines = @(Wait-LogLines 'audit-service' $cid 1 20)
        $found = $false
        if ($null -ne $createdId) { $found = (Find-Reservation $student ([long]$createdId)).found }
        $trace = [ordered]@{
            correlationId = $cid; response = (ConvertTo-Evidence $create); reservationFoundInData = $found
            reservationServiceLog = $reservationLines; roomServiceLog = $roomLines; auditServiceLog = $auditLines
        }
        $ev['TC-INT-01'] = $trace
        $ev['TC-TRACE-01'] = 'same evidence as TC-INT-01'
        Add-Result 'TC-INT-01' ($create.status -eq 201 -and [string](Get-JsonValue $create.json 'status') -eq 'CONFIRMED' -and $found -and $reservationLines.Count -ge 1 -and $roomLines.Count -ge 1) "$($create.status)" "id=$createdId $(Get-JsonValue $create.json 'status'), found in data=$found; log lines: reservation=$($reservationLines.Count), room=$($roomLines.Count); $($create.durationMs) ms" $file
        $servicesWithId = 0
        if ($reservationLines.Count -ge 1) { $servicesWithId++ }
        if ($roomLines.Count -ge 1) { $servicesWithId++ }
        if ($auditLines.Count -ge 1) { $servicesWithId++ }
        Add-Result 'TC-TRACE-01' ($create.correlationId -eq $cid -and $reservationLines.Count -ge 1 -and $roomLines.Count -ge 1) "$($create.status)" "response header echoes id=$($create.correlationId -eq $cid); same id in $servicesWithId services (reservation=$($reservationLines.Count), room=$($roomLines.Count), audit=$($auditLines.Count) lines)" $file
        $null = Invoke-Cancel $student $createdId

        $r = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/reservations?page=0&size=1') -Token $student
        $ev['TC-TRACE-02'] = [ordered]@{ status = $r.status; generatedCorrelationId = $r.correlationId }
        Add-Result 'TC-TRACE-02' ($r.status -eq 200 -and $r.correlationId -match $UuidPattern) "$($r.status)" "generated X-Correlation-Id=$($r.correlationId)" $file

        $forged = "bad id $RunStamp ERROR forged=line"
        $r = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/reservations?page=0&size=1') -Token $student -CorrelationId $forged
        Start-Sleep -Seconds 2
        $forgedLines = @(Get-LogLines 'reservation-service' "ERROR forged=line")
        $ev['TC-TRACE-03'] = [ordered]@{ sent = $forged; status = $r.status; returnedCorrelationId = $r.correlationId; logLinesContainingSentText = $forgedLines.Count }
        Add-Result 'TC-TRACE-03' ($r.status -eq 200 -and $r.correlationId -ne $forged -and $r.correlationId -match $UuidPattern -and $forgedLines.Count -eq 0) "$($r.status)" "sent an unsafe id; returned a new UUID=$($r.correlationId -match $UuidPattern); log lines containing the sent text=$($forgedLines.Count)" $file
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
    }
    $null = Save-Evidence 'trace' $ev
}

# ------------------------------------------------------------ PERFORMANCE ---

if ($Groups -contains 'PERFORMANCE') {
    $groupIds = @('TC-PERF-01')
    $ev = [ordered]@{}
    $file = "th910-performance-$RunStamp.json"
    try {
        Write-Host "PERFORMANCE: $PerformanceRequests create + $PerformanceRequests query requests"
        $student = Get-Token 'student01'
        $room = Get-AvailableRoom $student
        $roomId = [long](Get-JsonValue $room 'id')
        $creates = @()
        $queries = @()
        for ($i = 1; $i -le $PerformanceRequests; $i++) {
            $cid = "th910-$RunStamp-perf-c" + $i.ToString('00')
            $createResult = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $student -CorrelationId $cid -Body (New-ReservationBody $roomId (Get-UniqueFutureSlot) "TH9-10 TC-PERF-01 request $i")
            $creates += $createResult
        }
        for ($i = 1; $i -le $PerformanceRequests; $i++) {
            $cid = "th910-$RunStamp-perf-q" + $i.ToString('00')
            $queryResult = Invoke-Http -Method 'GET' -Url (Get-GatewayUrl '/api/v2/reservations?page=0&size=10') -Token $student -CorrelationId $cid
            $queries += $queryResult
        }
        Start-Sleep -Seconds 2
        # Server-side processing time from the Reservation Service access log.
        $serverTimes = @()
        $accessLines = @(Get-LogLines 'reservation-service' "cid=th910-$RunStamp-perf-")
        foreach ($line in $accessLines) {
            if ($line.Contains('equest completed') -and $line -match 'durationMs=(\d+)') {
                $serverTimes += [int]$Matches[1]
            }
        }
        $createTimes = @($creates | ForEach-Object { $_.durationMs })
        $queryTimes = @($queries | ForEach-Object { $_.durationMs })
        $createStats = Get-Stats $createTimes
        $queryStats = Get-Stats $queryTimes
        $serverStats = Get-Stats $serverTimes
        $createOk = @($creates | Where-Object { $_.status -eq 201 }).Count
        $queryOk = @($queries | Where-Object { $_.status -eq 200 }).Count
        $slow = @($creates | Where-Object { $_.durationMs -ge 1000 }).Count + @($queries | Where-Object { $_.durationMs -ge 1000 }).Count
        $ev['TC-PERF-01'] = [ordered]@{
            note = 'sequential functional measurement in a test environment, not a load test'
            createReservation = [ordered]@{ ok = $createOk; statsClientSide = $createStats; requests = @($creates | ForEach-Object { $_ | Select-Object at, status, durationMs, sentCorrelationId }) }
            queryReservations = [ordered]@{ ok = $queryOk; statsClientSide = $queryStats; requests = @($queries | ForEach-Object { $_ | Select-Object at, status, durationMs, sentCorrelationId }) }
            reservationServiceAccessLog = [ordered]@{ linesMatched = $serverTimes.Count; statsServerSide = $serverStats }
            requestsAtOrAbove1000ms = $slow
        }
        $pass = ($createOk -eq $PerformanceRequests -and $queryOk -eq $PerformanceRequests -and $createStats.p95Ms -lt 3000 -and $queryStats.p95Ms -lt 3000)
        Add-Result 'TC-PERF-01' $pass '201, 200' "POST x$($PerformanceRequests): ok=$createOk min/avg/p95/max=$($createStats.minMs)/$($createStats.avgMs)/$($createStats.p95Ms)/$($createStats.maxMs) ms; GET x$($PerformanceRequests): ok=$queryOk min/avg/p95/max=$($queryStats.minMs)/$($queryStats.avgMs)/$($queryStats.p95Ms)/$($queryStats.maxMs) ms; server-side avg=$($serverStats.avgMs) ms over $($serverStats.count) log lines; requests >= 1000 ms: $slow" $file
        foreach ($response in $creates) { $null = Invoke-Cancel $student (Get-CreatedId $response) }
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
    }
    $null = Save-Evidence 'performance' $ev
}

# ------------------------------------------------------------------ ASYNC ---

if ($Groups -contains 'ASYNC') {
    $groupIds = @('TC-FAIL-03', 'TC-REC-03')
    $ev = [ordered]@{}
    $file = "th910-async-$RunStamp.json"
    $steps = New-Object System.Collections.Generic.List[object]
    try {
        Write-Host 'ASYNC: Audit Service stopped, then restarted'
        $student = Wait-BusinessReady 'before ASYNC'
        $room = Get-AvailableRoom $student
        $roomId = [long](Get-JsonValue $room 'id')
        $createdId = $null
        try {
            $steps.Add((Invoke-Compose @('stop', 'audit-service')))
            $auditState = Get-ContainerState 'audit-service'
            $cid = "th910-$RunStamp-async01"
            $create = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $student -CorrelationId $cid -Body (New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-FAIL-03 audit consumer stopped')
            $createdId = Get-CreatedId $create
            Start-Sleep -Seconds 3
            $auditWhileDown = @(Get-LogLines 'audit-service' "reservationId=$createdId,")
            $publishLines = @(Get-LogLines 'reservation-service' $cid)
            $ev['TC-FAIL-03'] = [ordered]@{ auditContainerState = $auditState; response = (ConvertTo-Evidence $create); auditLogLinesWhileStopped = $auditWhileDown.Count; reservationServiceLog = $publishLines }
            Add-Result 'TC-FAIL-03' ($auditState -ne 'running' -and $create.status -eq 201 -and [string](Get-JsonValue $create.json 'status') -eq 'CONFIRMED' -and $auditWhileDown.Count -eq 0) "$($create.status)" "audit-service container=$auditState; reservation id=$createdId $(Get-JsonValue $create.json 'status'); audit log lines for it while stopped=$($auditWhileDown.Count)" $file
        }
        finally {
            $steps.Add((Invoke-Compose @('start', 'audit-service')))
        }
        $recoveryStart = Get-Date
        $healthy = Wait-Healthy @('audit-service')
        $auditAfter = @()
        if ($null -ne $createdId) { $auditAfter = @(Wait-LogLines 'audit-service' "reservationId=$createdId," 1 90) }
        $seconds = [int]((Get-Date) - $recoveryStart).TotalSeconds
        $ev['TC-REC-03'] = [ordered]@{ steps = $steps; auditHealthy = $healthy; secondsUntilEventLogged = $seconds; auditServiceLog = $auditAfter }
        Add-Result 'TC-REC-03' ($healthy -and $auditAfter.Count -ge 1) '-' "audit-service healthy=$healthy; queued event for reservation id=$createdId consumed after restart=$($auditAfter.Count -ge 1) (within $seconds s)" $file
        $null = Invoke-Cancel $student $createdId
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
    }
    $null = Save-Evidence 'async' $ev
}

# ---------------------------------------------------------------- FAILURE ---

if ($Groups -contains 'FAILURE') {
    $groupIds = @('TC-FAIL-01', 'TC-REC-01')
    $ev = [ordered]@{}
    $file = "th910-failure-$RunStamp.json"
    $steps = New-Object System.Collections.Generic.List[object]
    try {
        Write-Host 'FAILURE: both Room instances stopped, then restarted'
        $student = Wait-BusinessReady 'before FAILURE'
        $room = Get-AvailableRoom $student
        $roomId = [long](Get-JsonValue $room 'id')
        $body = New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-FAIL-01 then TC-REC-01'
        $totalBefore = Get-ReservationTotal $student
        try {
            $steps.Add((Invoke-Compose @('stop', 'room-service-1', 'room-service-2')))
            Start-Sleep -Seconds 5
            $cid = "th910-$RunStamp-fail01"
            $failed = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $student -CorrelationId $cid -Body $body
            $totalDown = Get-ReservationTotal $student
            $consumerContainer = Get-ServiceHealth 'reservation-service'
            $consumerHealth = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health')
            $lines = @(Wait-LogLines 'reservation-service' $cid 1 15)
            $attempts = @($lines | Where-Object { $_.Contains('Calling Room Service') }).Count
            $hasTrace = ($failed.body -match 'Exception') -or ($failed.body -match '\sat\s+[a-z]+\.')
            $ev['TC-FAIL-01'] = [ordered]@{
                response = (ConvertTo-Evidence $failed); reservationsBefore = $totalBefore; reservationsWhileProviderDown = $totalDown
                consumerContainerHealth = $consumerContainer; consumerActuatorHealthHttp = $consumerHealth.status; consumerActuatorHealthBody = $consumerHealth.body
                providerCallAttemptsLogged = $attempts; stackTraceInResponse = $hasTrace; reservationServiceLog = $lines
            }
            $controlled = (@(503, 504) -contains $failed.status) -and ((Get-ErrorCode $failed) -like 'ROOM_SERVICE_*')
            Add-Result 'TC-FAIL-01' ($controlled -and $failed.durationMs -lt 30000 -and -not $hasTrace -and $totalDown -eq $totalBefore -and $consumerHealth.status -eq 200) "$($failed.status)" "code=$(Get-ErrorCode $failed) after $($failed.durationMs) ms ($attempts Provider call attempts logged); reservations $totalBefore -> $totalDown; Reservation container=$consumerContainer, /actuator/health=$($consumerHealth.status) while the business flow fails" $file
        }
        finally {
            $steps.Add((Invoke-Compose @('start', 'room-service-1', 'room-service-2')))
        }
        $recoveryStart = Get-Date
        $healthy = Wait-Healthy $RoomServices
        $healthySeconds = [int]((Get-Date) - $recoveryStart).TotalSeconds
        $readiness = Invoke-Http -Method 'GET' -Url ($DirectUrls['room-service-1'] + '/actuator/health/readiness')
        # Wait long enough to MEASURE a slow recovery instead of aborting, then
        # judge the measured time against the limit below.
        $student = Wait-BusinessReady 'after starting both Room instances' 660
        $businessSeconds = [int]((Get-Date) - $recoveryStart).TotalSeconds
        $afterHealthySeconds = $businessSeconds - $healthySeconds
        $recoveryLimitSeconds = 120
        $gatewayLog = @()
        if ($afterHealthySeconds -gt $recoveryLimitSeconds) {
            $gatewayLog = @(Get-LogLines 'api-gateway' 'refused' | Select-Object -Last 10)
        }
        $cid = "th910-$RunStamp-rec01"
        $retried = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $student -CorrelationId $cid -Body $body
        $retriedId = Get-CreatedId $retried
        $found = $false
        if ($null -ne $retriedId) { $found = (Find-Reservation $student ([long]$retriedId)).found }
        $totalAfter = Get-ReservationTotal $student
        $lines = @(Wait-LogLines 'reservation-service' $cid 1 15)
        $ev['TC-REC-01'] = [ordered]@{
            steps = $steps; roomContainersHealthy = $healthy; secondsUntilContainersHealthy = $healthySeconds
            roomReadinessHttp = $readiness.status; secondsUntilBusinessReady = $businessSeconds
            secondsFromHealthyToBusinessReady = $afterHealthySeconds; recoveryLimitSeconds = $recoveryLimitSeconds
            gatewayLogWhenRecoveryWasSlow = $gatewayLog
            response = (ConvertTo-Evidence $retried); reservationFoundInData = $found
            reservationsBefore = $totalBefore; reservationsAfterRecovery = $totalAfter; reservationServiceLog = $lines
        }
        Add-Result 'TC-REC-01' ($healthy -and $readiness.status -eq 200 -and $retried.status -eq 201 -and $found -and $afterHealthySeconds -le $recoveryLimitSeconds) "$($retried.status)" "containers healthy after $healthySeconds s, business ready $afterHealthySeconds s later (limit $recoveryLimitSeconds s); same request now id=$retriedId $(Get-JsonValue $retried.json 'status'), found in data=$found; reservations $totalBefore -> $totalAfter" $file
        $null = Invoke-Cancel $student $retriedId
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
    }
    $null = Save-Evidence 'failure' $ev
}

# ------------------------------------------------------------------- SLOW ---

if ($Groups -contains 'SLOW') {
    $groupIds = @('TC-FAIL-02', 'TC-REC-02')
    $ev = [ordered]@{}
    $file = "th910-slow-provider-$RunStamp.json"
    $steps = New-Object System.Collections.Generic.List[object]
    try {
        Write-Host 'SLOW: Room answers after 5 s, Consumer read timeout is 3 s (test-only delay)'
        $student = Wait-BusinessReady 'before SLOW'
        $room = Get-AvailableRoom $student
        $roomId = [long](Get-JsonValue $room 'id')
        $body = New-ReservationBody $roomId (Get-UniqueFutureSlot) 'TH9-10 TC-FAIL-02 then TC-REC-02'
        try {
            $steps.Add((Invoke-Compose @('-f', 'docker-compose.yml', '-f', 'docker-compose.th9-slow-provider.yml', 'up', '-d', '--no-deps', 'room-service-1', 'room-service-2')))
            $null = Wait-Healthy $RoomServices
            $student = Wait-BusinessReady 'slow Provider active'
            $totalBefore = Get-ReservationTotal $student
            $cid = "th910-$RunStamp-slow01"
            $slowResult = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $student -CorrelationId $cid -Body $body
            $totalAfter = Get-ReservationTotal $student
            # The delayed Provider requests finish a few seconds after the Consumer gave up.
            Start-Sleep -Seconds 8
            $lines = @(Get-LogLines 'reservation-service' $cid)
            $failedAttempts = @($lines | Where-Object { $_.Contains('Room Service call failed') })
            $roomLines = @(Get-RoomLogLines $cid)
            $delayed = @($roomLines | Where-Object { $_.Contains('TEST-ONLY: delaying') }).Count
            $ev['TC-FAIL-02'] = [ordered]@{
                providerDelayMs = 5000; consumerReadTimeoutMs = 3000; consumerMaxAttempts = 3
                response = (ConvertTo-Evidence $slowResult); reservationsBefore = $totalBefore; reservationsAfter = $totalAfter
                failedAttemptsLogged = $failedAttempts.Count; providerRequestsDelayed = $delayed
                reservationServiceLog = $lines; roomServiceLog = $roomLines
            }
            Add-Result 'TC-FAIL-02' ((Test-Response $slowResult 504 'ROOM_SERVICE_TIMEOUT') -and $slowResult.durationMs -ge 3000 -and $slowResult.durationMs -lt 30000 -and $totalAfter -eq $totalBefore) "$($slowResult.status)" "code=$(Get-ErrorCode $slowResult) after $($slowResult.durationMs) ms; $($failedAttempts.Count) timed-out attempts logged by the Consumer; Provider delayed $delayed request(s); reservations $totalBefore -> $totalAfter" $file
        }
        finally {
            # Always remove the test delay, even when a step above failed.
            $steps.Add((Invoke-Compose @('up', '-d', '--no-deps', 'room-service-1', 'room-service-2')))
        }
        $null = Wait-Healthy $RoomServices
        $student = Wait-BusinessReady 'after removing the test delay'
        $cid = "th910-$RunStamp-rec02"
        $retried = Invoke-Http -Method 'POST' -Url (Get-GatewayUrl '/api/v1/reservations') -Token $student -CorrelationId $cid -Body $body
        $retriedId = Get-CreatedId $retried
        $ev['TC-REC-02'] = [ordered]@{ steps = $steps; response = (ConvertTo-Evidence $retried) }
        Add-Result 'TC-REC-02' ($retried.status -eq 201 -and [string](Get-JsonValue $retried.json 'status') -eq 'CONFIRMED') "$($retried.status)" "delay removed; same request now id=$retriedId $(Get-JsonValue $retried.json 'status') in $($retried.durationMs) ms" $file
        $null = Invoke-Cancel $student $retriedId
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
        Write-Warning 'If Room Service is still slow, remove the test delay with: docker compose up -d --no-deps room-service-1 room-service-2'
    }
    $null = Save-Evidence 'slow-provider' $ev
}

# -------------------------------------------------------------- READINESS ---

if ($Groups -contains 'READINESS') {
    $groupIds = @('TC-MON-03')
    $ev = [ordered]@{}
    $file = "th910-readiness-$RunStamp.json"
    $steps = New-Object System.Collections.Generic.List[object]
    try {
        Write-Host 'READINESS: reservation-db stopped (the readiness call may take up to 30 s)'
        $null = Wait-BusinessReady 'before READINESS'
        $livenessBefore = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health/liveness')
        $readinessBefore = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health/readiness')
        $livenessDown = $null
        $readinessDown = $null
        try {
            $steps.Add((Invoke-Compose @('stop', 'reservation-db')))
            Start-Sleep -Seconds 3
            $livenessDown = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health/liveness')
            $readinessDown = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health/readiness')
        }
        finally {
            $steps.Add((Invoke-Compose @('start', 'reservation-db')))
        }
        $null = Wait-Healthy @('reservation-db')
        $recoveryStart = Get-Date
        $readinessAfter = $null
        $deadline = (Get-Date).AddSeconds(180)
        while ((Get-Date) -lt $deadline) {
            $readinessAfter = Invoke-Http -Method 'GET' -Url ($ReservationDirectUrl + '/actuator/health/readiness')
            if ($readinessAfter.status -eq 200) { break }
            Start-Sleep -Seconds 3
        }
        $seconds = [int]((Get-Date) - $recoveryStart).TotalSeconds
        $null = Wait-Healthy @('reservation-service')
        $null = Wait-BusinessReady 'after starting reservation-db'
        $ev['TC-MON-03'] = [ordered]@{
            steps = $steps
            before = [ordered]@{ livenessHttp = $livenessBefore.status; readinessHttp = $readinessBefore.status }
            databaseStopped = [ordered]@{ liveness = (ConvertTo-Evidence $livenessDown); readiness = (ConvertTo-Evidence $readinessDown) }
            afterDatabaseStarted = [ordered]@{ readiness = (ConvertTo-Evidence $readinessAfter); secondsUntilReady = $seconds }
        }
        Add-Result 'TC-MON-03' ($livenessDown.status -eq 200 -and $readinessDown.status -eq 503 -and $readinessAfter.status -eq 200) "$($livenessDown.status), $($readinessDown.status), $($readinessAfter.status)" "database stopped: liveness=$($livenessDown.status), readiness=$($readinessDown.status) (answered in $($readinessDown.durationMs) ms); database started: readiness=$($readinessAfter.status) after $seconds s" $file
    }
    catch {
        Add-GroupError $groupIds (Get-ErrorText $_)
        Write-Warning 'If reservation-db is still stopped, start it with: docker compose start reservation-db'
    }
    $null = Save-Evidence 'readiness' $ev
}

# ----------------------------------------------------------------- report ---

$passCount = @($Results | Where-Object { $_.result -eq 'PASS' }).Count
$failCount = @($Results | Where-Object { $_.result -eq 'FAIL' }).Count
$skipCount = @($Results | Where-Object { $_.result -eq 'SKIPPED' }).Count

$report = New-Object System.Text.StringBuilder
[void]$report.AppendLine("# TH9-10 - Test Execution Report (lần chạy $RunStamp)")
[void]$report.AppendLine('')
[void]$report.AppendLine("- Thời gian chạy: $($RunStarted.ToString('yyyy-MM-dd HH:mm:ss')) đến $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))")
[void]$report.AppendLine("- Môi trường: Docker Compose trên máy cục bộ, gọi qua API Gateway $GatewayUrl")
[void]$report.AppendLine("- Nhóm kiểm thử đã chạy: $($Groups -join ', ')")
[void]$report.AppendLine("- Kết quả: **$passCount PASS**, **$failCount FAIL**, $skipCount SKIPPED trên $($Results.Count) test case")
[void]$report.AppendLine('- Sinh tự động bởi `tests/th9-10/Invoke-TH910Evidence.ps1`; file minh chứng nằm cùng thư mục với báo cáo này.')
[void]$report.AppendLine('')
[void]$report.AppendLine('## 1. Bảng tổng hợp')
[void]$report.AppendLine('')
[void]$report.AppendLine('| Test Case ID | Loại | Expected | Actual | HTTP | Status | Evidence |')
[void]$report.AppendLine('|---|---|---|---|---|---|---|')
foreach ($case in $Catalog) {
    $row = @($Results | Where-Object { $_.id -eq $case.id }) | Select-Object -First 1
    if ($null -eq $row) { continue }
    $evidenceCell = ''
    if ($row.evidence) { $evidenceCell = "[$($row.evidence)]($($row.evidence))" }
    [void]$report.AppendLine("| $($case.id) | $($case.types -join ' / ') | $(ConvertTo-Cell $case.expected) | $(ConvertTo-Cell $row.actual) | $(ConvertTo-Cell $row.http) | $($row.result) | $evidenceCell |")
}
[void]$report.AppendLine('')
[void]$report.AppendLine('## 2. Chi tiết từng test case theo mẫu')
foreach ($case in $Catalog) {
    $row = @($Results | Where-Object { $_.id -eq $case.id }) | Select-Object -First 1
    if ($null -eq $row) { continue }
    $stepText = ''
    $number = 1
    foreach ($step in $case.steps) {
        $stepText += "$number. $step. "
        $number++
    }
    $evidenceCell = ''
    if ($row.evidence) { $evidenceCell = "[$($row.evidence)]($($row.evidence))" }
    $analysis = [string]$case.analysis
    if ($row.result -eq 'FAIL') { $analysis = 'FAIL: Kết quả thực tế khác kết quả mong đợi. Cần xác định nguyên nhân là lỗi hệ thống, lỗi cấu hình, lỗi dữ liệu hay lỗi test setup. ' + $analysis }
    if ($row.result -eq 'SKIPPED') { $analysis = 'Chưa chạy được trong lần này. ' + $analysis }
    if ([string]::IsNullOrWhiteSpace($analysis)) { $analysis = 'Kết quả đúng mong đợi' }
    $scenario = [string]$case.scenario
    if ([string]::IsNullOrWhiteSpace($scenario)) { $scenario = '-' }
    [void]$report.AppendLine('')
    [void]$report.AppendLine("### $($case.id): $($case.name)")
    [void]$report.AppendLine('')
    [void]$report.AppendLine('| Trường | Nội dung |')
    [void]$report.AppendLine('|---|---|')
    [void]$report.AppendLine("| Test Case ID | $($case.id) |")
    [void]$report.AppendLine("| Test Case Name | $(ConvertTo-Cell $case.name) |")
    [void]$report.AppendLine("| Test Type | $($case.types -join ' / ') |")
    [void]$report.AppendLine("| Kịch bản bắt buộc (mục 8.2) | $scenario |")
    [void]$report.AppendLine("| Objective | $(ConvertTo-Cell $case.objective) |")
    [void]$report.AppendLine("| Preconditions | $(ConvertTo-Cell $case.preconditions) |")
    [void]$report.AppendLine("| Input Data | $(ConvertTo-Cell $case.input) |")
    [void]$report.AppendLine("| Steps | $(ConvertTo-Cell $stepText.Trim()) |")
    [void]$report.AppendLine("| Expected Result | $(ConvertTo-Cell $case.expected) |")
    [void]$report.AppendLine("| Actual Result | $(ConvertTo-Cell $row.actual) |")
    [void]$report.AppendLine("| HTTP Status | $(ConvertTo-Cell $row.http) |")
    [void]$report.AppendLine("| Execution Status | $($row.result) ($($row.time)) |")
    [void]$report.AppendLine("| Evidence | $evidenceCell |")
    [void]$report.AppendLine("| Analysis | $(ConvertTo-Cell $analysis) |")
    [void]$report.AppendLine("| Improvement | $(ConvertTo-Cell ([string]$case.improvement)) |")
}

$reportFile = Join-Path $OutputDirectory "test-execution-report-$RunStamp.md"
$report.ToString() | Set-Content -Path $reportFile -Encoding UTF8

# One line per run, so the history of runs (before and after each fix) stays
# readable without opening every report.
$historyFile = Join-Path $OutputDirectory 'run-history.md'
if (-not (Test-Path $historyFile)) {
    $historyHeader = @(
        '# TH9-10 - Lịch sử các lần chạy',
        '',
        '| Lần chạy | Nhóm | Số test case | PASS | FAIL | SKIPPED | Test case FAIL | Báo cáo |',
        '|---|---|---|---|---|---|---|---|'
    )
    $historyHeader | Set-Content -Path $historyFile -Encoding UTF8
}
$failedIds = @($Results | Where-Object { $_.result -eq 'FAIL' } | ForEach-Object { $_.id }) -join ', '
if ([string]::IsNullOrWhiteSpace($failedIds)) { $failedIds = '-' }
$historyRow = "| $RunStamp | $($Groups -join ', ') | $($Results.Count) | $passCount | $failCount | $skipCount | $failedIds | [test-execution-report-$RunStamp.md](test-execution-report-$RunStamp.md) |"
Add-Content -Path $historyFile -Value $historyRow -Encoding UTF8

Write-Host ''
Write-Host "TH9-10 result: $passCount PASS, $failCount FAIL, $skipCount SKIPPED of $($Results.Count) test cases"
Write-Host "Report written to $reportFile"

$Http.Dispose()
if ($failCount -gt 0) { exit 1 }
