<#
.SYNOPSIS
  Creates a verified, timestamped PostgreSQL backup (custom format) outside the project and Docker.
.PARAMETER BackupDir
  Where backups are stored. Default: C:\UniversityCabinetBackups
.PARAMETER KeepLast
  If greater than 0, keep only this many newest backups and delete older backup files
  (exact filename match only). Default 0 = never delete anything.
.PARAMETER CheckOnly
  Only checks settings, tools and the database connection (read-only). Creates no backup.
#>
[CmdletBinding()]
param(
    [string]$BackupDir = 'C:\UniversityCabinetBackups',
    [int]$KeepLast = 0,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

$projectRoot = Split-Path -Parent $PSScriptRoot
$exitCode = 0
$partial = $null

try {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
    $script:LogFile = Join-Path $BackupDir 'backup.log'

    $db        = Get-DbSettings -ProjectRoot $projectRoot
    $pgDump    = Get-PgTool 'pg_dump'
    $pgRestore = Get-PgTool 'pg_restore'
    $psql      = Get-PgTool 'psql'
    $env:PGPASSWORD = $db.Password

    Write-Log "Database '$($db.Database)' on $($db.DbHost):$($db.Port), user '$($db.User)'"
    Write-Log ("Tool: " + (& $pgDump --version))

    $info = Invoke-PgSql -Psql $psql -Db $db -DatabaseName $db.Database -Sql `
        "SELECT 'server ' || current_setting('server_version') || ', database size ' || pg_size_pretty(pg_database_size(current_database()));"
    if ($info.ExitCode -ne 0) { throw "Cannot connect to the database: $($info.Error)" }
    Write-Log ("Connection OK: " + $info.Output.Trim())

    if ($CheckOnly) {
        Write-Log "CheckOnly: no backup was created."
    }
    else {
        $stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
        $final   = Join-Path $BackupDir ("{0}_{1}.dump" -f $db.Database, $stamp)
        $partial = "$final.partial"

        Write-Log "Running pg_dump (custom format) -> $final"
        $r = Invoke-Pg -Exe $pgDump -Arguments @(
            '-h', $db.DbHost, '-p', [string]$db.Port, '-U', $db.User, '-d', $db.Database,
            '--no-password', '-Fc', '-Z', '6', '-f', $partial)
        if ($r.ExitCode -ne 0) { throw "pg_dump failed (exit $($r.ExitCode)): $($r.Error)" }

        $size = (Get-Item $partial).Length
        if ($size -lt 1024) { throw "Backup file is suspiciously small ($size bytes)." }

        $v = Invoke-Pg -Exe $pgRestore -Arguments @('--list', $partial)
        if ($v.ExitCode -ne 0) { throw "Integrity check failed, pg_restore cannot read the archive: $($v.Error)" }
        $dataEntries = @($v.Output -split "`r?`n" | Where-Object { $_ -match '\sTABLE DATA\s' }).Count
        if ($dataEntries -lt 1) { throw 'Integrity check failed: the archive contains no table data.' }

        Move-Item -Path $partial -Destination $final
        $partial = $null
        $hash = (Get-FileHash -Path $final -Algorithm SHA256).Hash
        Set-Content -Path "$final.sha256" -Value ("{0}  {1}" -f $hash, (Split-Path $final -Leaf)) -Encoding Ascii

        Write-Log ("Backup OK: {0} ({1:N1} KB, {2} tables with data, SHA256 {3})" -f (Split-Path $final -Leaf), ($size / 1KB), $dataEntries, $hash)

        if ($KeepLast -gt 0) {
            $pattern = '^' + [regex]::Escape($db.Database) + '_\d{8}_\d{6}\.dump$'
            $old = Get-ChildItem -Path $BackupDir -File |
                Where-Object { $_.Name -match $pattern } |
                Sort-Object Name -Descending |
                Select-Object -Skip $KeepLast
            foreach ($f in $old) {
                Remove-Item -LiteralPath $f.FullName
                Remove-Item -LiteralPath "$($f.FullName).sha256" -ErrorAction SilentlyContinue
                Write-Log "Retention: removed old backup file $($f.Name)"
            }
        }
    }
}
catch {
    Write-Log "BACKUP FAILED: $($_.Exception.Message)" 'ERROR'
    if ($partial -and (Test-Path $partial)) { Remove-Item $partial -ErrorAction SilentlyContinue }
    $exitCode = 1
}
finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}
exit $exitCode