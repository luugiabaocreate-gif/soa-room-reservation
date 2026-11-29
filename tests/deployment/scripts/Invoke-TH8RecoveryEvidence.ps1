<#
.SYNOPSIS
Runs the TH8 failure/recovery cases DEP04-DEP07 and CONC01 against the local
Docker Compose stack and records factual evidence.

.DESCRIPTION
This script CHANGES container state on purpose (stop/start/restart/down/up).
It never runs "docker compose down -v", so named PostgreSQL volumes survive.

  DEP04  Stop room-service-2 -> room-1 keeps serving -> start -> room-2 rejoins
  DEP05  Stop both Room instances -> controlled 503 (not 401/500), no
         Reservation written -> start both again
  DEP06  Create a Reservation -> restart reservation-db + reservation-service
         -> the same Reservation is still returned
  DEP07  docker compose down (no -v) -> up -d -> stack healthy -> DEP06
         Reservation still exists
  CONC01 N parallel POSTs for the same room/time slot -> exactly one 201,
         the others 409 ROOM_SCHEDULE_CONFLICT (no double booking)

Every case writes a JSON file with the raw steps to docs/test/results and the
run ends with a Markdown PASS/FAIL table that can be pasted into
docs/test/deployment-test-cases.md. Requires the stack to be up and healthy
first (run Invoke-TH8ReadinessEvidence.ps1). Windows PowerShell 5.1+.
#>
[CmdletBinding()]
param(
    [string]$GatewayUrl = 'http://localhost:8088',
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\..\..\docs\test\results'),
    [string[]]$Cases = @('DEP04', 'DEP05', 'DEP06', 'DEP07', 'CONC01'),
    [int]$ConcurrentRequests = 10,
    [int]$HealthTimeoutSeconds = 300,
    [int]$DiscoveryTimeoutSeconds = 180,
    [string]$DemoPassword = 'DemoPassword123!'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http

$RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$RunStamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$Http = New-Object System.Net.Http.HttpClient
$Http.Timeout = [TimeSpan]::FromSeconds(30)
$AllServices = @('rabbitmq', 'room-db', 'reservation-db', 'auth-db', 'service-registry', 'auth-service',
    'room-service-1', 'room-service-2', 'reservation-service', 'audit-service', 'api-gateway', 'web-ui')

# ---------------------------------------------------------------- helpers ---

function New-ApiRequest {
    param([string]$Method, [string]$Path, [string]$Token, $Body)

    $request = [System.Net.Http.HttpRequestMessage]::new(
        [System.Net.Http.HttpMethod]::new($Method),
        [Uri]($GatewayUrl.TrimEnd('/') + $Path))
    if ($Token) {
        $request.Headers.Authorization = [System.Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer', $Token)
    }
    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Depth 6 -Compress
        $request.Content = [System.Net.Http.StringContent]::new($json, [System.Text.Encoding]::UTF8, 'application/json')
    }
    return $request
}

function ConvertTo-ApiResult {
    param($Response, [string]$Method, [string]$Path)

    $raw = $Response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    $json = $null
    if (-not [string]::IsNullOrWhiteSpace($raw)) {
        try { $json = $raw | ConvertFrom-Json } catch { $json = $null }
    }
    return [PSCustomObject]@{
        at = (Get-Date).ToString('o'); method = $Method; path = $Path
        status = [int]$Response.StatusCode; body = $raw; json = $json
    }
}

function Invoke-Api {
    param([string]$Method, [string]$Path, [string]$Token, $Body)

    try {
        $response = $Http.SendAsync((New-ApiRequest $Method $Path $Token $Body)).GetAwaiter().GetResult()
        return ConvertTo-ApiResult $response $Method $Path
    }
    catch {
        return [PSCustomObject]@{
            at = (Get-Date).ToString('o'); method = $Method; path = $Path
            status = 0; body = $_.Exception.Message; json = $null
        }
    }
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

function Get-Token {
    param([string]$Username)
    $result = Invoke-Api 'POST' '/api/v1/auth/login' $null @{ username = $Username; password = $DemoPassword }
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
        $id = (& docker compose ps -q $Service 2>$null | Select-Object -First 1)
        if ([string]::IsNullOrWhiteSpace($id)) { return 'missing' }
        $health = (& docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' $id 2>$null | Out-String).Trim()
        return $health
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

function Wait-BusinessReady {
    # TH8 lesson: container "healthy" != business ready. After a restart the
    # Gateway/Reservation Eureka + LoadBalancer caches need ~30-90 s before
    # AUTH-SERVICE and ROOM-SERVICE are routable again. Poll the real business
    # path (login -> Room list -> Reservation->Room probe) until it works.
    param([string]$Reason)
    $started = Get-Date
    $deadline = $started.AddSeconds($DiscoveryTimeoutSeconds)
    $last = ''
    while ((Get-Date) -lt $deadline) {
        $login = Invoke-Api 'POST' '/api/v1/auth/login' $null @{ username = 'student01'; password = $DemoPassword }
        $token = [string](Get-JsonValue $login.json 'accessToken')
        if ($login.status -eq 200 -and $token) {
            $rooms = Invoke-Api 'GET' '/api/v2/rooms?page=0&size=1' $token $null
            $probe = Invoke-Probe $token
            if ($rooms.status -eq 200 -and $probe.status -eq 200) {
                $seconds = [int]((Get-Date) - $started).TotalSeconds
                Write-Host "  business-ready after $seconds s ($Reason)"
                return $token
            }
            $last = "login=200 rooms=$($rooms.status) probe=$($probe.status)"
        } else {
            $last = "login=$($login.status)"
        }
        Start-Sleep -Seconds 3
    }
    throw "Not business-ready after $DiscoveryTimeoutSeconds s ($Reason); last: $last"
}

function Invoke-Probe {
    param([string]$Token)
    $result = Invoke-Api 'GET' '/api/v1/discovery/room-provider' $Token $null
    $instance = [string](Get-JsonValue $result.json 'instanceId')
    return [PSCustomObject]@{ at = $result.at; status = $result.status; instanceId = $instance; body = $result.body }
}

function Get-AvailableRoom {
    param([string]$Token)
    $result = Invoke-Api 'GET' '/api/v2/rooms?status=AVAILABLE&minCapacity=12&page=0&size=1&sort=id,asc' $Token $null
    $content = @(Get-JsonValue $result.json 'content')
    if ($result.status -ne 200 -or $content.Count -eq 0) {
        throw "No AVAILABLE room with capacity >= 12 found (HTTP $($result.status))."
    }
    return $content[0]
}

function New-ReservationBody {
    param($Room, [datetime]$Start, [string]$Purpose)
    return @{
        roomId = [long](Get-JsonValue $Room 'id')
        requesterId = 'STUDENT-001'; requesterName = 'Student One'
        purpose = $Purpose
        startTime = $Start.ToString('yyyy-MM-ddTHH:mm:ss')
        endTime = $Start.AddHours(1).ToString('yyyy-MM-ddTHH:mm:ss')
        attendeeCount = 10
    }
}

function Get-UniqueFutureSlot {
    # Far-future, random slot so repeated runs never collide with each other.
    $random = New-Object System.Random
    return (Get-Date).Date.AddDays(400 + $random.Next(0, 3000)).AddHours(7 + $random.Next(0, 10))
}

function Find-OwnReservation {
    param([string]$Token, [long]$ReservationId)
    $result = Invoke-Api 'GET' '/api/v1/reservations' $Token $null
    $found = @($result.json | Where-Object { $null -ne $_ -and [long](Get-JsonValue $_ 'id') -eq $ReservationId })
    return [PSCustomObject]@{ status = $result.status; found = ($found.Count -eq 1); record = ($found | Select-Object -First 1) }
}

function Save-Case {
    param([string]$Case, [hashtable]$Data)
    $file = Join-Path $OutputDirectory ("th8-{0}-{1}.json" -f $Case.ToLowerInvariant(), $RunStamp)
    $Data | ConvertTo-Json -Depth 8 | Set-Content -Path $file -Encoding UTF8
    return [System.IO.Path]::GetFileName($file)
}

$Summary = New-Object System.Collections.Generic.List[object]
function Add-Summary {
    param([string]$Case, [bool]$Pass, [string]$Actual, [string]$Evidence)
    $Summary.Add([PSCustomObject]@{
        case = $Case; time = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'); actual = $Actual
        result = $(if ($Pass) { 'PASS' } else { 'FAIL' }); evidence = $Evidence
    })
    Write-Host ("[{0}] {1}: {2}" -f $(if ($Pass) { 'PASS' } else { 'FAIL' }), $Case, $Actual)
}

# ------------------------------------------------------------------ start ---

Write-Host "TH8 recovery evidence run $RunStamp against $GatewayUrl"
if (-not (Wait-Healthy $AllServices)) { throw 'Stack is not healthy. Start it first: .\Start-Project.cmd' }
$studentToken = Wait-BusinessReady 'initial'

if ($Cases -contains 'DEP04') {
    try {
    Write-Host 'DEP04: one Room instance down'
    $steps = New-Object System.Collections.Generic.List[object]
    $steps.Add((Invoke-Compose @('stop', 'room-service-2')))
    # Eureka/LoadBalancer caches need time; record the transition honestly.
    $probes = New-Object System.Collections.Generic.List[object]
    $stableRoom1 = 0
    $deadline = (Get-Date).AddSeconds($DiscoveryTimeoutSeconds)
    while ((Get-Date) -lt $deadline -and $stableRoom1 -lt 10) {
        $probe = Invoke-Probe $studentToken
        $probes.Add($probe)
        if ($probe.status -eq 200 -and $probe.instanceId -like '*room-1*') { $stableRoom1++ } else { $stableRoom1 = 0 }
        Start-Sleep -Milliseconds 1500
    }
    $steps.Add((Invoke-Compose @('start', 'room-service-2')))
    $null = Wait-Healthy @('room-service-2')
    $rejoined = $false
    $deadline = (Get-Date).AddSeconds($DiscoveryTimeoutSeconds)
    while ((Get-Date) -lt $deadline -and -not $rejoined) {
        $probe = Invoke-Probe $studentToken
        $probes.Add($probe)
        if ($probe.status -eq 200 -and $probe.instanceId -like '*room-2*') { $rejoined = $true } else { Start-Sleep -Seconds 2 }
    }
    $transitionErrors = @($probes | Where-Object { $_.status -ne 200 }).Count
    $pass = ($stableRoom1 -ge 10 -and $rejoined)
    $evidence = Save-Case 'DEP04' @{ steps = $steps; probes = $probes; consecutiveRoom1Successes = $stableRoom1; room2Rejoined = $rejoined; transitionErrors = $transitionErrors }
    Add-Summary 'DEP04' $pass ("room-1 served $stableRoom1 consecutive probes while room-2 was stopped; room-2 rejoined=$rejoined; non-200 during Eureka transition=$transitionErrors") $evidence
    }
    catch {
        Add-Summary 'DEP04' $false ("ERROR: " + $_.Exception.Message) ''
    }
}

if ($Cases -contains 'DEP05') {
    try {
    Write-Host 'DEP05: all Room instances down'
    $steps = New-Object System.Collections.Generic.List[object]
    $room = Get-AvailableRoom $studentToken
    $before = Invoke-Api 'GET' '/api/v1/reservations' $studentToken $null
    $countBefore = @($before.json).Count
    $steps.Add((Invoke-Compose @('stop', 'room-service-1', 'room-service-2')))
    Start-Sleep -Seconds 5
    $probe = Invoke-Probe $studentToken
    $create = Invoke-Api 'POST' '/api/v1/reservations' $studentToken (New-ReservationBody $room (Get-UniqueFutureSlot) 'TH8 DEP05 must not be stored')
    $after = Invoke-Api 'GET' '/api/v1/reservations' $studentToken $null
    $countAfter = @($after.json).Count
    $steps.Add((Invoke-Compose @('start', 'room-service-1', 'room-service-2')))
    $null = Wait-Healthy @('room-service-1', 'room-service-2')
    $recoveryStart = Get-Date
    $studentToken = Wait-BusinessReady 'after starting both Room instances'
    $recoverySeconds = [int]((Get-Date) - $recoveryStart).TotalSeconds
    $controlled = @(503, 504)
    $pass = ($controlled -contains $probe.status) -and ($controlled -contains $create.status) -and ($countAfter -eq $countBefore)
    $evidence = Save-Case 'DEP05' @{ steps = $steps; probe = $probe; createReservation = $create; reservationsBefore = $countBefore; reservationsAfter = $countAfter; businessRecoverySeconds = $recoverySeconds }
    Add-Summary 'DEP05' $pass ("probe HTTP $($probe.status) $((Get-JsonValue (ConvertFrom-JsonSafe $probe.body) 'code')), POST reservation HTTP $($create.status) $((Get-JsonValue $create.json 'code')); reservations $countBefore -> $countAfter; business recovered after $recoverySeconds s") $evidence
    }
    catch {
        Add-Summary 'DEP05' $false ("ERROR: " + $_.Exception.Message) ''
    }
}

$persistedId = $null
if ($Cases -contains 'DEP06') {
    try {
    Write-Host 'DEP06: data survives DB/service restart'
    $steps = New-Object System.Collections.Generic.List[object]
    $null = Wait-Healthy $AllServices
    $studentToken = Wait-BusinessReady 'before DEP06'
    $room = Get-AvailableRoom $studentToken
    $created = Invoke-Api 'POST' '/api/v1/reservations' $studentToken (New-ReservationBody $room (Get-UniqueFutureSlot) 'TH8 DEP06 persistence check')
    $persistedId = [long](Get-JsonValue $created.json 'id')
    $steps.Add((Invoke-Compose @('restart', 'reservation-db')))
    $steps.Add((Invoke-Compose @('restart', 'reservation-service')))
    $null = Wait-Healthy @('reservation-db', 'reservation-service', 'api-gateway')
    $studentToken = Wait-BusinessReady 'after restarting reservation-db + reservation-service'
    $check = Find-OwnReservation $studentToken $persistedId
    $pass = ($created.status -eq 201 -and $check.found)
    $evidence = Save-Case 'DEP06' @{ steps = $steps; created = $created; afterRestart = $check }
    Add-Summary 'DEP06' $pass ("created reservation id=$persistedId (HTTP $($created.status)); found after restart of reservation-db + reservation-service=$($check.found)") $evidence
    }
    catch {
        Add-Summary 'DEP06' $false ("ERROR: " + $_.Exception.Message) ''
    }
}

if ($Cases -contains 'DEP07') {
    try {
    Write-Host 'DEP07: whole stack down/up without -v'
    $steps = New-Object System.Collections.Generic.List[object]
    $steps.Add((Invoke-Compose @('down')))
    $steps.Add((Invoke-Compose @('up', '-d')))
    $healthy = Wait-Healthy $AllServices
    $studentToken = Wait-BusinessReady 'after docker compose down/up'
    $check = $null
    if ($null -ne $persistedId) { $check = Find-OwnReservation $studentToken $persistedId }
    $dataOk = ($null -eq $persistedId) -or ($null -ne $check -and $check.found)
    $pass = $healthy -and $dataOk
    $evidence = Save-Case 'DEP07' @{ steps = $steps; allHealthy = $healthy; reservationId = $persistedId; afterRecreate = $check }
    Add-Summary 'DEP07' $pass ("all 12 services healthy after down/up=$healthy; DEP06 reservation id=$persistedId still present=$dataOk") $evidence
    }
    catch {
        Add-Summary 'DEP07' $false ("ERROR: " + $_.Exception.Message) ''
    }
}

if ($Cases -contains 'CONC01') {
    try {
    Write-Host "CONC01: $ConcurrentRequests parallel bookings of one slot"
    $null = Wait-Healthy $AllServices
    $studentToken = Wait-BusinessReady 'before CONC01'
    $room = Get-AvailableRoom $studentToken
    $slot = Get-UniqueFutureSlot
    $tasks = @()
    for ($i = 1; $i -le $ConcurrentRequests; $i++) {
        $body = New-ReservationBody $room $slot "TH8 CONC01 parallel request $i"
        $tasks += $Http.SendAsync((New-ApiRequest 'POST' '/api/v1/reservations' $studentToken $body))
    }
    try { [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$tasks) } catch { }
    $results = @($tasks | ForEach-Object {
        if ($_.IsFaulted) {
            [PSCustomObject]@{ at = (Get-Date).ToString('o'); method = 'POST'; path = '/api/v1/reservations'; status = 0; body = $_.Exception.GetBaseException().Message; json = $null }
        } else {
            ConvertTo-ApiResult $_.Result 'POST' '/api/v1/reservations'
        }
    })
    $created = @($results | Where-Object { $_.status -eq 201 }).Count
    $conflicts = @($results | Where-Object { $_.status -eq 409 }).Count
    $pass = ($created -eq 1 -and $conflicts -eq ($ConcurrentRequests - 1))
    $evidence = Save-Case 'CONC01' @{ roomId = (Get-JsonValue $room 'id'); slot = $slot.ToString('s'); responses = $results; created = $created; conflicts = $conflicts }
    Add-Summary 'CONC01' $pass ("$ConcurrentRequests parallel POST same room/slot -> $created x 201, $conflicts x 409") $evidence
    }
    catch {
        Add-Summary 'CONC01' $false ("ERROR: " + $_.Exception.Message) ''
    }
}

# ---------------------------------------------------------------- summary ---

$markdown = New-Object System.Text.StringBuilder
[void]$markdown.AppendLine("# TH8 recovery evidence - run $RunStamp")
[void]$markdown.AppendLine('')
[void]$markdown.AppendLine('| Mã | Thời gian | Kết quả thực tế | PASS/FAIL | Evidence |')
[void]$markdown.AppendLine('|---|---|---|---|---|')
foreach ($row in $Summary) {
    [void]$markdown.AppendLine("| $($row.case) | $($row.time) | $($row.actual) | $($row.result) | [$($row.evidence)]($($row.evidence)) |")
}
$summaryFile = Join-Path $OutputDirectory "th8-recovery-summary-$RunStamp.md"
$markdown.ToString() | Set-Content -Path $summaryFile -Encoding UTF8
Write-Host ''
Write-Host $markdown.ToString()
Write-Host "Summary written to $summaryFile"

$Http.Dispose()
if (@($Summary | Where-Object { $_.result -eq 'FAIL' }).Count -gt 0) { exit 1 }
