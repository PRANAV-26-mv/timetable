<#
.SYNOPSIS
  1-command Smart Time database backup & restore helper (JSON + MySQL Workbench .sql).

.EXAMPLE (Export JSON + MySQL .sql backup locally):
  .\scripts\backup_restore.ps1 -Action backup -ApiUrl "https://smart-timetable-ai.onrender.com" -Token "<SUPER_ADMIN_JWT>"

.EXAMPLE (Restore JSON backup into a NEW database/server):
  .\scripts\backup_restore.ps1 -Action restore -ApiUrl "https://new-smart-time.onrender.com" -Token "<NEW_SUPER_ADMIN_JWT>" -File ".\backups\smart_time_backup.json"
#>
param(
  [Parameter(Mandatory=$true)][ValidateSet("backup","restore")] [string]$Action,
  [string]$ApiUrl = "https://smart-timetable-ai.onrender.com",
  [Parameter(Mandatory=$true)] [string]$Token,
  [string]$File = ""
)

$ErrorActionPreference = "Stop"
$base = $ApiUrl.TrimEnd("/")
$headers = @{ Authorization = "Bearer $Token" }

if ($Action -eq "backup") {
  New-Item -ItemType Directory -Force -Path ".\backups" | Out-Null
  $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
  $jsonOut = ".\backups\smart_time_backup_$stamp.json"
  $sqlOut  = ".\backups\smart_time_mysql_$stamp.sql"

  Invoke-WebRequest -Uri "$base/api/admin/backup/export" -Headers $headers -OutFile $jsonOut
  Invoke-WebRequest -Uri "$base/api/admin/backup/export-mysql" -Headers $headers -OutFile $sqlOut

  Write-Host "Saved JSON backup : $jsonOut" -ForegroundColor Green
  Write-Host "Saved MySQL .sql  : $sqlOut (open directly in MySQL Workbench!)" -ForegroundColor Cyan
}
else {
  if (-not $File -or -not (Test-Path $File)) {
    throw "Please provide an existing JSON backup file via -File <path>."
  }
  $resp = curl.exe -s -X POST "$base/api/admin/backup/import" `
    -H "Authorization: Bearer $Token" `
    -F "file=@$File"
  Write-Host "Restore response: $resp" -ForegroundColor Green
}
