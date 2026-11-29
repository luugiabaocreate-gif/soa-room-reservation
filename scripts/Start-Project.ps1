<#
.SYNOPSIS
Starts the complete TH8 SOA Room Reservation deployment with one command.

.DESCRIPTION
Uses the single root docker-compose.yml to build and start the static Web UI,
API Gateway, Eureka, all business services, RabbitMQ and PostgreSQL databases.
It waits for application-level Actuator health and Eureka registration before
reporting PROJECT READY.

USAGE
  .\Start-Project.cmd
  .\Start-Project.cmd -NoWebUi
  .\Start-Project.cmd -SkipBuild
#>
[CmdletBinding()]
param(
    [switch]$SkipBuild,
    [switch]$NoWebUi,
    [ValidateRange(60, 900)]
    [int]$TimeoutSeconds = 360
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))

function Invoke-Compose {
    param([string[]]$ComposeArguments)

    & docker @ComposeArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Docker Compose failed with exit code $LASTEXITCODE."
    }
}

function Get-ConfiguredPort {
    param([string]$VariableName, [int]$DefaultPort)

    $value = [Environment]::GetEnvironmentVariable($VariableName, 'Process')
    if ([string]::IsNullOrWhiteSpace($value)) {
        return $DefaultPort
    }

    $parsed = 0
    if (-not [int]::TryParse($value, [ref]$parsed) -or $parsed -lt 1 -or $parsed -gt 65535) {
        throw "$VariableName must be a valid TCP port; received '$value'."
    }

    return $parsed
}

function Test-HttpOk {
    param([string]$Uri)

    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri $Uri -TimeoutSec 5
        return $response.StatusCode -ge 200 -and $response.StatusCode -lt 300
    }
    catch {
        return $false
    }
}

function Wait-ForHttp {
    param(
        [string]$Name,
        [string]$Uri,
        [datetime]$Deadline
    )

    Write-Host "Waiting for $Name at $Uri" -ForegroundColor DarkCyan
    while ((Get-Date) -lt $Deadline) {
        if (Test-HttpOk -Uri $Uri) {
            Write-Host "READY  $Name" -ForegroundColor Green
            return
        }
        Start-Sleep -Seconds 2
    }

    throw "$Name did not become healthy before the timeout. Run: docker compose logs --tail 120"
}

function Get-EurekaApplications {
    param([int]$RegistryPort)

    $response = Invoke-WebRequest `
        -UseBasicParsing `
        -Uri "http://localhost:$RegistryPort/eureka/apps" `
        -Headers @{ Accept = 'application/json' } `
        -TimeoutSec 5

    $payload = $response.Content | ConvertFrom-Json
    return @($payload.applications.application)
}

function Wait-ForEurekaRegistration {
    param([datetime]$Deadline, [int]$RegistryPort)

    $requiredServiceIds = @(
        'API-GATEWAY',
        'AUTH-SERVICE',
        'AUDIT-SERVICE',
        'RESERVATION-SERVICE',
        'ROOM-SERVICE'
    )

    Write-Host 'Waiting for all required Service IDs in Eureka' -ForegroundColor DarkCyan
    while ((Get-Date) -lt $Deadline) {
        try {
            $applications = @(Get-EurekaApplications -RegistryPort $RegistryPort)
            $registeredIds = @($applications | ForEach-Object { [string]$_.name })
            $missingIds = @($requiredServiceIds | Where-Object { $_ -notin $registeredIds })
            $roomApplication = @($applications | Where-Object { $_.name -eq 'ROOM-SERVICE' } | Select-Object -First 1)
            $roomInstanceCount = if ($roomApplication.Count -eq 1) { @($roomApplication[0].instance).Count } else { 0 }

            if ($missingIds.Count -eq 0 -and $roomInstanceCount -ge 2) {
                Write-Host 'READY  Eureka registration: 5 Service IDs and 2 ROOM-SERVICE instances' -ForegroundColor Green
                return
            }

            $missingText = if ($missingIds.Count -gt 0) { $missingIds -join ', ' } else { 'none' }
            Write-Host "  Eureka pending. Missing: $missingText; ROOM-SERVICE instances: $roomInstanceCount" -ForegroundColor DarkGray
        }
        catch {
            Write-Host '  Eureka registry is not queryable yet.' -ForegroundColor DarkGray
        }

        Start-Sleep -Seconds 3
    }

    throw 'Eureka did not reach the required registration state before the timeout. Open the dashboard and inspect Docker logs.'
}

try {
    Set-Location $RepositoryRoot

    if ($null -eq (Get-Command 'docker' -ErrorAction SilentlyContinue)) {
        throw 'Cannot find Docker CLI. Start Docker Desktop, wait for Engine running, then run this command again.'
    }

    & docker version --format '{{.Server.Version}}' *> $null
    if ($LASTEXITCODE -ne 0) {
        throw 'Docker Engine is not available. Start Docker Desktop and wait for Engine running.'
    }

    # Validates .env secrets and makes configured host ports available to this script.
    . (Join-Path $PSScriptRoot 'Import-LocalEnv.ps1')

    $registryPort = Get-ConfiguredPort -VariableName 'SERVICE_REGISTRY_PORT' -DefaultPort 8761
    $gatewayPort = Get-ConfiguredPort -VariableName 'API_GATEWAY_PORT' -DefaultPort 8088
    $authPort = Get-ConfiguredPort -VariableName 'AUTH_SERVICE_PORT' -DefaultPort 8083
    $roomOnePort = Get-ConfiguredPort -VariableName 'ROOM_SERVICE_1_PORT' -DefaultPort 8080
    $roomTwoPort = Get-ConfiguredPort -VariableName 'ROOM_SERVICE_2_PORT' -DefaultPort 8084
    $reservationPort = Get-ConfiguredPort -VariableName 'RESERVATION_SERVICE_PORT' -DefaultPort 8081
    $auditPort = Get-ConfiguredPort -VariableName 'AUDIT_SERVICE_PORT' -DefaultPort 8082
    $webUiPort = Get-ConfiguredPort -VariableName 'WEB_UI_PORT' -DefaultPort 5173

    $composeArguments = @('compose', 'up', '-d')
    if (-not $SkipBuild) {
        $composeArguments += '--build'
    }
    if ($NoWebUi) {
        # Explicit targets keep the Dockerized UI stopped while Compose still
        # starts every transitive backend dependency of API Gateway.
        $composeArguments += @(
            'service-registry',
            'auth-service',
            'room-service-1',
            'room-service-2',
            'reservation-service',
            'audit-service',
            'api-gateway'
        )
    }

    Write-Host "Starting TH8 deployment from $RepositoryRoot" -ForegroundColor Cyan
    Invoke-Compose -ComposeArguments $composeArguments

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    Wait-ForHttp -Name 'Service Registry' -Uri "http://localhost:$registryPort/actuator/health" -Deadline $deadline
    Wait-ForHttp -Name 'API Gateway' -Uri "http://localhost:$gatewayPort/actuator/health" -Deadline $deadline
    Wait-ForHttp -Name 'Auth Service' -Uri "http://localhost:$authPort/actuator/health" -Deadline $deadline
    Wait-ForHttp -Name 'Room Service 1' -Uri "http://localhost:$roomOnePort/actuator/health" -Deadline $deadline
    Wait-ForHttp -Name 'Room Service 2' -Uri "http://localhost:$roomTwoPort/actuator/health" -Deadline $deadline
    Wait-ForHttp -Name 'Reservation Service' -Uri "http://localhost:$reservationPort/actuator/health" -Deadline $deadline
    Wait-ForHttp -Name 'Audit Service' -Uri "http://localhost:$auditPort/actuator/health" -Deadline $deadline
    Wait-ForEurekaRegistration -Deadline $deadline -RegistryPort $registryPort

    if (-not $NoWebUi) {
        Wait-ForHttp -Name 'Web UI' -Uri "http://localhost:$webUiPort/" -Deadline $deadline
    }

    Write-Host ''
    Write-Host 'PROJECT READY' -ForegroundColor Green
    if (-not $NoWebUi) {
        Write-Host "  Web UI:           http://localhost:$webUiPort"
    }
    Write-Host "  API Gateway:      http://localhost:$gatewayPort/actuator/health"
    Write-Host "  Eureka Dashboard: http://localhost:$registryPort"
    Write-Host '  Stop everything:  .\Stop-Project.cmd'
}
catch {
    Write-Host ''
    Write-Error $_.Exception.Message
    exit 1
}
