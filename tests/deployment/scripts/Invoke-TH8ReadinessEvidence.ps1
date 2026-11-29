<#
.SYNOPSIS
Records factual TH8 readiness evidence without changing container state.

.DESCRIPTION
Captures Docker Compose health, Actuator health of each Spring application and
Eureka Service IDs/instance count. It exits non-zero if the full local stack is
not ready. It deliberately does not claim persistence or failure/recovery
results; those are recorded separately through DEP04–DEP07.
#>
[CmdletBinding()]
param(
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\..\..\docs\test\results')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))

function Get-ConfiguredPort {
    param([string]$VariableName, [int]$DefaultPort)

    $value = [Environment]::GetEnvironmentVariable($VariableName, 'Process')
    if ([string]::IsNullOrWhiteSpace($value)) { return $DefaultPort }

    $port = 0
    if (-not [int]::TryParse($value, [ref]$port) -or $port -lt 1 -or $port -gt 65535) {
        throw "$VariableName must be a valid TCP port; received '$value'."
    }

    return $port
}

function Get-HealthResult {
    param([string]$Name, [string]$Uri)

    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri $Uri -TimeoutSec 8
        $rawResponse = if ($response.Content -is [byte[]]) { [System.Text.Encoding]::UTF8.GetString($response.Content) } else { [string]$response.Content }
        # Read the documented Actuator JSON status directly. This avoids a
        # PowerShell object-property false negative while still requiring UP.
        $statusMatch = [regex]::Match($rawResponse, '"status"\s*:\s*"(?<status>[^"]+)"')

        if (-not $statusMatch.Success) {
            $preview = ($rawResponse -replace '[\r\n]+', ' ').Trim()
            if ($preview.Length -gt 600) { $preview = $preview.Substring(0, 600) + '…' }

            return [PSCustomObject]@{
                name = $Name; uri = $Uri; httpStatus = [int]$response.StatusCode
                actuatorStatus = 'INVALID_RESPONSE'; success = $false
                error = "Actuator response has no JSON status property. Response: $preview"
            }
        }

        $actuatorStatus = $statusMatch.Groups['status'].Value
        return [PSCustomObject]@{
            name = $Name; uri = $Uri; httpStatus = [int]$response.StatusCode
            actuatorStatus = $actuatorStatus
            success = ($response.StatusCode -eq 200 -and $actuatorStatus -eq 'UP')
        }
    }
    catch {
        return [PSCustomObject]@{
            name = $Name; uri = $Uri; httpStatus = $null
            actuatorStatus = 'UNREACHABLE'; success = $false; error = $_.Exception.Message
        }
    }
}

function Get-ComposeServiceResult {
    param([string]$Name)

    $containerIds = @(
        & docker compose ps -q $Name 2>$null |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    if ($LASTEXITCODE -ne 0) {
        throw "docker compose ps -q $Name failed."
    }

    if ($containerIds.Count -ne 1) {
        return [PSCustomObject]@{
            service = $Name; state = 'MISSING'; health = 'UNKNOWN'; success = $false
            error = "Expected exactly one running container but found $($containerIds.Count)."
        }
    }

    $stateJson = ((& docker inspect --format '{{json .State}}' $containerIds[0] 2>&1) | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        return [PSCustomObject]@{
            service = $Name; state = 'INSPECT_FAILED'; health = 'UNKNOWN'; success = $false
            error = $stateJson
        }
    }

    try {
        $state = $stateJson | ConvertFrom-Json -ErrorAction Stop
        $containerState = [string]$state.Status
        $healthProperty = $state.PSObject.Properties['Health']
        $healthStatus = if ($null -ne $healthProperty -and $null -ne $healthProperty.Value) {
            [string]$healthProperty.Value.Status
        } else {
            'NO_HEALTHCHECK'
        }

        return [PSCustomObject]@{
            service = $Name; state = $containerState; health = $healthStatus
            success = ($containerState -eq 'running' -and $healthStatus -eq 'healthy')
        }
    }
    catch {
        return [PSCustomObject]@{
            service = $Name; state = 'INVALID_INSPECT_JSON'; health = 'UNKNOWN'; success = $false
            error = $_.Exception.Message
        }
    }
}

try {
    Set-Location $RepositoryRoot
    . (Join-Path $RepositoryRoot 'scripts\Import-LocalEnv.ps1')

    $ports = @{
        Registry = Get-ConfiguredPort 'SERVICE_REGISTRY_PORT' 8761
        Gateway = Get-ConfiguredPort 'API_GATEWAY_PORT' 8088
        Auth = Get-ConfiguredPort 'AUTH_SERVICE_PORT' 8083
        Room1 = Get-ConfiguredPort 'ROOM_SERVICE_1_PORT' 8080
        Room2 = Get-ConfiguredPort 'ROOM_SERVICE_2_PORT' 8084
        Reservation = Get-ConfiguredPort 'RESERVATION_SERVICE_PORT' 8081
        Audit = Get-ConfiguredPort 'AUDIT_SERVICE_PORT' 8082
    }

    $composePs = & docker compose ps 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw 'docker compose ps failed.' }

    $expectedComposeServices = @(
        'rabbitmq', 'room-db', 'reservation-db', 'auth-db',
        'service-registry', 'auth-service', 'room-service-1', 'room-service-2',
        'reservation-service', 'audit-service', 'api-gateway', 'web-ui'
    )
    $compose = @($expectedComposeServices | ForEach-Object { Get-ComposeServiceResult $_ })
    $composeIssues = @($compose | Where-Object { -not $_.success })

    $health = @(
        Get-HealthResult 'service-registry' "http://localhost:$($ports.Registry)/actuator/health"
        Get-HealthResult 'api-gateway' "http://localhost:$($ports.Gateway)/actuator/health"
        Get-HealthResult 'auth-service' "http://localhost:$($ports.Auth)/actuator/health"
        Get-HealthResult 'room-service-1' "http://localhost:$($ports.Room1)/actuator/health"
        Get-HealthResult 'room-service-2' "http://localhost:$($ports.Room2)/actuator/health"
        Get-HealthResult 'reservation-service' "http://localhost:$($ports.Reservation)/actuator/health"
        Get-HealthResult 'audit-service' "http://localhost:$($ports.Audit)/actuator/health"
    )

    $eureka = Invoke-WebRequest -UseBasicParsing -Uri "http://localhost:$($ports.Registry)/eureka/apps" -Headers @{ Accept = 'application/json' } -TimeoutSec 8
    $applications = @((($eureka.Content | ConvertFrom-Json).applications.application))
    $serviceIds = @($applications | ForEach-Object { [string]$_.name } | Sort-Object -Unique)
    $roomApp = @($applications | Where-Object { $_.name -eq 'ROOM-SERVICE' } | Select-Object -First 1)
    $roomInstanceCount = if ($roomApp.Count -eq 1) { @($roomApp[0].instance).Count } else { 0 }
    $requiredIds = @('API-GATEWAY', 'AUTH-SERVICE', 'AUDIT-SERVICE', 'RESERVATION-SERVICE', 'ROOM-SERVICE')
    $missingIds = @($requiredIds | Where-Object { $_ -notin $serviceIds })

    $summary = [PSCustomObject]@{
        recordedAt = (Get-Date).ToString('o')
        compose = [PSCustomObject]@{
            services = $compose
            unhealthyOrMissingServices = @($composeIssues | ForEach-Object { $_.service })
        }
        health = $health
        eureka = [PSCustomObject]@{
            serviceIds = $serviceIds
            roomInstanceCount = $roomInstanceCount
            missingRequiredIds = $missingIds
        }
        readinessPassed = (
            $composeIssues.Count -eq 0 -and
            @($health | Where-Object { -not $_.success }).Count -eq 0 -and
            $missingIds.Count -eq 0 -and
            $roomInstanceCount -ge 2
        )
    }

    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $summaryPath = Join-Path $OutputDirectory "th8-readiness-$stamp.json"
    $composePath = Join-Path $OutputDirectory "th8-compose-ps-$stamp.txt"
    $summary | ConvertTo-Json -Depth 8 | Set-Content -Encoding utf8 -Path $summaryPath
    Set-Content -Encoding utf8 -Path $composePath -Value $composePs

    $summary | ConvertTo-Json -Depth 8
    Write-Host "Saved factual readiness evidence: $summaryPath" -ForegroundColor Cyan
    Write-Host "Saved Compose status: $composePath" -ForegroundColor Cyan

    if (-not $summary.readinessPassed) {
        throw 'TH8 readiness is not complete. Read the saved files and docker compose logs before retrying.'
    }
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}
