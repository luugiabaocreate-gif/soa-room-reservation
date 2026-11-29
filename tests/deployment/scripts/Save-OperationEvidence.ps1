<#
.SYNOPSIS
Saves operation evidence for TX2 question 2.5: Actuator health of every Spring
service and the recent logs of the services involved in the reservation flow.

.DESCRIPTION
Read-only: it does not stop or restart anything. Run it while the stack is up
(and, if you want, right after a failure/recovery test so the logs show it).
Output goes to docs/test/results with one timestamp per run:
  op-health-<ts>.json          HTTP status + Actuator status of 7 endpoints
  op-logs-<service>-<ts>.txt   last N log lines of each selected service
Logs never contain passwords or full JWTs (the services do not log them).
#>
[CmdletBinding()]
param(
    [string[]]$Services = @('reservation-service', 'room-service-1', 'room-service-2', 'auth-service', 'api-gateway'),
    [int]$Tail = 150,
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\..\..\docs\test\results')
)

$ErrorActionPreference = 'Continue'
$RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

$endpoints = [ordered]@{
    'service-registry'    = 'http://localhost:8761/actuator/health'
    'api-gateway'         = 'http://localhost:8088/actuator/health'
    'auth-service'        = 'http://localhost:8083/actuator/health'
    'room-service-1'      = 'http://localhost:8080/actuator/health'
    'room-service-2'      = 'http://localhost:8084/actuator/health'
    'reservation-service' = 'http://localhost:8081/actuator/health'
    'audit-service'       = 'http://localhost:8082/actuator/health'
}

$health = @()
foreach ($name in $endpoints.Keys) {
    $uri = $endpoints[$name]
    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri $uri -TimeoutSec 8
        # Actuator answers application/vnd.spring-boot.actuator.v3+json, which
        # Windows PowerShell 5.1 returns as byte[]: decode it before reading.
        $body = if ($response.Content -is [byte[]]) { [System.Text.Encoding]::UTF8.GetString($response.Content) } else { [string]$response.Content }
        $status = ([regex]::Match($body, '"status"\s*:\s*"(?<s>[^"]+)"')).Groups['s'].Value
        $health += [PSCustomObject]@{ service = $name; uri = $uri; httpStatus = [int]$response.StatusCode; actuatorStatus = $status; body = $body }
    }
    catch {
        $health += [PSCustomObject]@{ service = $name; uri = $uri; httpStatus = $null; actuatorStatus = 'UNREACHABLE'; body = $_.Exception.Message }
    }
}
$healthFile = Join-Path $OutputDirectory "op-health-$stamp.json"
[PSCustomObject]@{ recordedAt = (Get-Date).ToString('o'); endpoints = $health } |
    ConvertTo-Json -Depth 4 | Set-Content -Path $healthFile -Encoding UTF8
$health | Format-Table service, httpStatus, actuatorStatus -AutoSize | Out-String | Write-Host

Push-Location $RepositoryRoot
try {
    foreach ($service in $Services) {
        $logFile = Join-Path $OutputDirectory "op-logs-$service-$stamp.txt"
        $lines = & docker compose logs --no-color --timestamps --tail $Tail $service 2>&1 | ForEach-Object { "$_" }
        $lines | Set-Content -Path $logFile -Encoding UTF8
        Write-Host ("Saved {0} log lines of {1} -> {2}" -f @($lines).Count, $service, [System.IO.Path]::GetFileName($logFile))
    }
}
finally { Pop-Location }

Write-Host "Saved health evidence -> $([System.IO.Path]::GetFileName($healthFile))"
