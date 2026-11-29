<#
.SYNOPSIS
Stops the complete TH8 Docker Compose deployment without deleting persistent data.

.USAGE
From the repository root:
  .\Stop-Project.cmd
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))

try {
    if ($null -eq (Get-Command 'docker' -ErrorAction SilentlyContinue)) {
        throw 'Cannot find Docker CLI. Start Docker Desktop and run this command again.'
    }

    Set-Location $RepositoryRoot
    Write-Host 'Stopping TH8 Docker Compose stack (named volumes are preserved)' -ForegroundColor Cyan
    & docker compose down --remove-orphans
    if ($LASTEXITCODE -ne 0) {
        throw "Docker Compose failed with exit code $LASTEXITCODE."
    }

    Write-Host 'PROJECT STOPPED. PostgreSQL and RabbitMQ volumes were not deleted.' -ForegroundColor Green
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}
