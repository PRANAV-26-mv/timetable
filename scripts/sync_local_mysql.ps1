<#
.SYNOPSIS
  1-command Smart Time sync: pulls live backup from Render and automatically
  updates your local MySQL server (MySQL Workbench) — or pushes a local JSON
  backup up to a new Render database.

.EXAMPLE (Pull Render -> auto-update local MySQL Workbench):
  .\scripts\sync_local_mysql.ps1

.EXAMPLE (Pull with custom API URL / MySQL user / database):
  .\scripts\sync_local_mysql.ps1 -ApiUrl "https://smart-timetable-ai.onrender.com" -MysqlUser "root" -MysqlDatabase "smart_time"

.EXAMPLE (Push local JSON backup -> NEW Render database):
  .\scripts\sync_local_mysql.ps1 -Action push -ApiUrl "https://new-smart-time.onrender.com"

.NOTES
  Optional environment variables (to avoid typing passwords every run):
    $env:SMART_TIME_EMAIL
    $env:SMART_TIME_ADMIN_PASSWORD
    $env:MYSQL_PWD   (or $env:MYSQL_PASSWORD)
  Passwords are never hardcoded, logged, or saved to disk.
#>
param(
  [ValidateSet("pull", "push")] [string]$Action = "pull",
  [string]$ApiUrl = "https://smart-timetable-ai.onrender.com",
  [string]$Email = $(if ($env:SMART_TIME_EMAIL) { $env:SMART_TIME_EMAIL } else { "pranavmvelu9659@gmail.com" }),
  [string]$Token = "",
  [string]$File = "",
  [string]$MysqlExe = "",
  [string]$MysqlHost = "127.0.0.1",
  [int]$MysqlPort = 3306,
  [string]$MysqlUser = "root",
  [string]$MysqlDatabase = "smart_time",
  [switch]$SkipMysqlImport,
  [switch]$SkipDownload
)

$ErrorActionPreference = "Stop"
$base = $ApiUrl.TrimEnd("/")

function Find-MysqlExe {
  param([string]$ExplicitPath)
  if ($ExplicitPath) {
    if (Test-Path $ExplicitPath) { return (Resolve-Path $ExplicitPath).Path }
    throw "Specified -MysqlExe not found: $ExplicitPath"
  }
  $onPath = Get-Command mysql -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue
  if ($onPath -and (Test-Path $onPath)) { return $onPath }

  $candidates = @(
    "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe",
    "C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe",
    "C:\Program Files\MySQL\MySQL Server 9.0\bin\mysql.exe",
    "C:\Program Files\MySQL\MySQL Server 5.7\bin\mysql.exe",
    "C:\xampp\mysql\bin\mysql.exe"
  )
  foreach ($c in $candidates) {
    if (Test-Path $c) { return $c }
  }
  $found = Get-ChildItem "C:\Program Files\MySQL" -Recurse -Filter "mysql.exe" -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
  if ($found) { return $found }
  return $null
}

function Read-PlainSecret {
  param([string]$PromptText)
  $secure = Read-Host -Prompt $PromptText -AsSecureString
  $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  try {
    return [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
  }
  finally {
    [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
  }
}

function Get-SmartTimeToken {
  if ($Token) { return $Token }

  $adminPass = $env:SMART_TIME_ADMIN_PASSWORD
  if (-not $adminPass) {
    $adminPass = Read-PlainSecret -Prompt "Smart Time Super Admin password ($Email)"
  }
  if (-not $adminPass) {
    throw "Super Admin password cannot be empty."
  }

  Write-Host "Logging in to $base ..." -ForegroundColor Cyan
  $body = @{ email = $Email; password = $adminPass } | ConvertTo-Json -Compress
  try {
    $loginResp = Invoke-RestMethod -Method Post -Uri "$base/api/auth/login" `
      -ContentType "application/json; charset=utf-8" `
      -Body ([System.Text.Encoding]::UTF8.GetBytes($body)) `
      -TimeoutSec 120
  }
  catch {
    $msg = $_.Exception.Message
    throw "Login failed on $base ($msg). Check your email/password or wait for Render to wake up and try again."
  }

  if (-not $loginResp.access_token) {
    throw "Login response did not contain an access_token."
  }
  return $loginResp.access_token
}

function Invoke-CurlDownload {
  param([string]$Url, [string]$BearerToken, [string]$OutFile)
  $httpCode = & curl.exe -sS -L --max-time 180 `
    -H "Authorization: Bearer $BearerToken" `
    -w "%{http_code}" `
    -o $OutFile `
    $Url
  if ($LASTEXITCODE -ne 0 -or $httpCode -ne "200") {
    $detail = ""
    if (Test-Path $OutFile) {
      $detail = (Get-Content -Path $OutFile -Raw -ErrorAction SilentlyContinue)
      Remove-Item -Path $OutFile -Force -ErrorAction SilentlyContinue
    }
    throw "Download failed ($httpCode) from $Url. $detail"
  }
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$backupDir = Join-Path $repoRoot "backups"
New-Item -ItemType Directory -Force -Path $backupDir | Out-Null

if ($Action -eq "pull") {
  $resolvedMysql = $null
  if (-not $SkipMysqlImport) {
    $resolvedMysql = Find-MysqlExe -ExplicitPath $MysqlExe
    if (-not $resolvedMysql) {
      throw "Could not find mysql.exe. Pass -MysqlExe 'C:\path\to\mysql.exe' or use -SkipMysqlImport."
    }
    Write-Host "Using MySQL client : $resolvedMysql" -ForegroundColor DarkGray
  }

  $jsonLatest  = Join-Path $backupDir "smart_time_backup_latest.json"
  $sqlLatest   = Join-Path $backupDir "smart_time_mysql_latest.sql"

  if ($SkipDownload) {
    if (-not (Test-Path $sqlLatest)) {
      throw "No local backup found at $sqlLatest. Run without -SkipDownload first."
    }
    Write-Host "Using existing local SQL dump : $sqlLatest" -ForegroundColor Cyan
  }
  else {
    $jwt = Get-SmartTimeToken
    $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $jsonStamped = Join-Path $backupDir "smart_time_backup_$stamp.json"
    $sqlStamped  = Join-Path $backupDir "smart_time_mysql_$stamp.sql"

    Write-Host "Downloading live JSON backup from Render ..." -ForegroundColor Cyan
    Invoke-CurlDownload -Url "$base/api/admin/backup/export" -BearerToken $jwt -OutFile $jsonStamped
    Copy-Item -Path $jsonStamped -Destination $jsonLatest -Force

    Write-Host "Downloading live MySQL .sql dump from Render ..." -ForegroundColor Cyan
    Invoke-CurlDownload -Url "$base/api/admin/backup/export-mysql" -BearerToken $jwt -OutFile $sqlStamped
    Copy-Item -Path $sqlStamped -Destination $sqlLatest -Force

    Write-Host "Saved JSON backup : $jsonLatest" -ForegroundColor Green
    Write-Host "Saved MySQL .sql  : $sqlLatest" -ForegroundColor Green
  }

  if ($SkipMysqlImport) {
    Write-Host "Skipped local MySQL import (-SkipMysqlImport)." -ForegroundColor Yellow
    exit 0
  }

  # Read local MySQL password (process-scoped only; never persisted or logged)
  $prevMysqlPwd = $env:MYSQL_PWD
  $tempMysqlPwd = $env:MYSQL_PWD
  if (-not $tempMysqlPwd -and $env:MYSQL_PASSWORD) {
    $tempMysqlPwd = $env:MYSQL_PASSWORD
  }
  if ($null -eq $tempMysqlPwd) {
    $tempMysqlPwd = Read-PlainSecret -Prompt "Local MySQL password for '$MysqlUser'@$MysqlHost (press Enter if blank)"
  }

  $errLog = [System.IO.Path]::GetTempFileName()
  $outLog = [System.IO.Path]::GetTempFileName()
  $sqlToImport = $sqlLatest
  $tmpSqlDb = $null
  try {
    if ($tempMysqlPwd -ne "") {
      $env:MYSQL_PWD = $tempMysqlPwd
    }
    else {
      Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    }

    if ($MysqlDatabase -ne "smart_time") {
      $tmpSqlDb = [System.IO.Path]::GetTempFileName()
      $rawSql = [System.IO.File]::ReadAllText($sqlLatest, [System.Text.Encoding]::UTF8)
      $rawSql = $rawSql.Replace('`smart_time`', "``$MysqlDatabase``")
      [System.IO.File]::WriteAllText($tmpSqlDb, $rawSql, [System.Text.UTF8Encoding]::new($false))
      $sqlToImport = $tmpSqlDb
    }

    Write-Host "Importing all 12 tables into local MySQL ($MysqlDatabase) ..." -ForegroundColor Cyan
    $importArgs = @(
      "--host=$MysqlHost",
      "--port=$MysqlPort",
      "--user=$MysqlUser",
      "--default-character-set=utf8mb4"
    )
    $proc = Start-Process -FilePath $resolvedMysql `
      -ArgumentList $importArgs `
      -RedirectStandardInput $sqlToImport `
      -RedirectStandardOutput $outLog `
      -RedirectStandardError $errLog `
      -Wait -NoNewWindow -PassThru

    if ($proc.ExitCode -ne 0) {
      $errText = Get-Content -Path $errLog -Raw -ErrorAction SilentlyContinue
      if ($errText -match "ERROR 1045") {
        throw "MySQL login failed (ERROR 1045) for '$MysqlUser'@$MysqlHost. Enter your LOCAL MySQL Workbench password (not your Smart Time password), or pass -MysqlUser <user>. Tip: add -SkipDownload to retry importing without re-downloading from Render."
      }
      throw "MySQL import failed (exit $($proc.ExitCode)). $errText"
    }

    # Verify live row counts directly from local MySQL
    $verifySql = @"
SELECT 'users' AS table_name, COUNT(*) AS row_count FROM ``$MysqlDatabase``.users
UNION ALL SELECT 'timetables', COUNT(*) FROM ``$MysqlDatabase``.timetables
UNION ALL SELECT 'classes', COUNT(*) FROM ``$MysqlDatabase``.classes
UNION ALL SELECT 'custom_reminders', COUNT(*) FROM ``$MysqlDatabase``.custom_reminders
UNION ALL SELECT 'mess_menu_items', COUNT(*) FROM ``$MysqlDatabase``.mess_menu_items
UNION ALL SELECT 'announcements', COUNT(*) FROM ``$MysqlDatabase``.announcements
UNION ALL SELECT 'holidays', COUNT(*) FROM ``$MysqlDatabase``.holidays
UNION ALL SELECT 'special_working_days', COUNT(*) FROM ``$MysqlDatabase``.special_working_days
UNION ALL SELECT 'class_overrides', COUNT(*) FROM ``$MysqlDatabase``.class_overrides
UNION ALL SELECT 'notification_settings', COUNT(*) FROM ``$MysqlDatabase``.notification_settings
UNION ALL SELECT 'notification_history', COUNT(*) FROM ``$MysqlDatabase``.notification_history
UNION ALL SELECT 'system_control', COUNT(*) FROM ``$MysqlDatabase``.system_control;
"@
    $countOut = & $resolvedMysql `
      "--host=$MysqlHost" `
      "--port=$MysqlPort" `
      "--user=$MysqlUser" `
      "--default-character-set=utf8mb4" `
      "--table" `
      "-e" $verifySql 2>&1

    Write-Host ""
    Write-Host "Local MySQL database '$MysqlDatabase' updated automatically!" -ForegroundColor Green
    $countOut | ForEach-Object { Write-Host $_ }
    Write-Host ""
    Write-Host "In MySQL Workbench: click the Refresh icon on SCHEMAS -> $MysqlDatabase -> Tables." -ForegroundColor Cyan
  }
  finally {
    if ($null -ne $prevMysqlPwd) {
      $env:MYSQL_PWD = $prevMysqlPwd
    }
    else {
      Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    }
    Remove-Item -Path $errLog, $outLog -Force -ErrorAction SilentlyContinue
    if ($tmpSqlDb) {
      Remove-Item -Path $tmpSqlDb -Force -ErrorAction SilentlyContinue
    }
  }
}
else {
  $jsonFile = $File
  if (-not $jsonFile) {
    $jsonFile = Join-Path $backupDir "smart_time_backup_latest.json"
  }
  if (-not (Test-Path $jsonFile)) {
    throw "Backup file not found: $jsonFile. Run '.\scripts\sync_local_mysql.ps1' first or pass -File <path>."
  }
  $resolvedJson = (Resolve-Path $jsonFile).Path
  $jsonParent = Split-Path -Parent $resolvedJson
  $jsonLeaf = Split-Path -Leaf $resolvedJson

  $jwt = Get-SmartTimeToken
  Write-Host "Uploading $resolvedJson to $base/api/admin/backup/import ..." -ForegroundColor Cyan
  $respFile = [System.IO.Path]::GetTempFileName()
  Push-Location $jsonParent
  try {
    $httpCode = & curl.exe -sS --max-time 180 `
      -X POST "$base/api/admin/backup/import" `
      -H "Authorization: Bearer $jwt" `
      -F "file=@$jsonLeaf" `
      -w "%{http_code}" `
      -o $respFile
    $respBody = Get-Content -Path $respFile -Raw -ErrorAction SilentlyContinue
    if ($LASTEXITCODE -ne 0 -or $httpCode -ne "200") {
      throw "Restore failed ($httpCode): $respBody"
    }
    Write-Host "Restore complete: $respBody" -ForegroundColor Green
  }
  finally {
    Pop-Location
    Remove-Item -Path $respFile -Force -ErrorAction SilentlyContinue
  }
}
