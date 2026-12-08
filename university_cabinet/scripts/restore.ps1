<#
.SYNOPSIS
  Restores a backup into a NEW database. Cannot restore into production or any existing database.
.PARAMETER BackupFile
  Path to a .dump file created by backup.ps1.
.PARAMETER TargetDatabase
  Name of the new database. Must start with "<production name>_". Default: <production name>_restore_test
.PARAMETER CompareWithProduction
  Also prints production row counts (read-only SELECT count(*)) next to the restored counts.
.PARAMETER Force
  Skips the typed confirmation (for automation).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$BackupFile,
    [string]$TargetDatabase = '',
    [string]$LogDir = 'C:\UniversityCabinetBackups',
    [switch]$CompareWithProduction,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

$projectRoot = Split-Path -Parent $PSScriptRoot
$exitCode = 0

try {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
    $script:LogFile = Join-Path $LogDir 'restore.log'

    $db        = Get-DbSettings -ProjectRoot $projectRoot
    $pgRestore = Get-PgTool 'pg_restore'
    $psql      = Get-PgTool 'psql'
    $prod      = $db.Database.ToLowerInvariant()

    # ---- Guards: these run before any database connection ----
    if ($prod -notmatch '^[a-z][a-z0-9_]*$') { throw 'Production database name has unexpected characters; refusing to continue.' }
    if (-not $TargetDatabase) { $TargetDatabase = "${prod}_restore_test" }
    $TargetDatabase = $TargetDatabase.ToLowerInvariant()
    if ($TargetDatabase -notmatch '^[a-z][a-z0-9_]{0,62}$') { throw 'TargetDatabase may only contain lowercase letters, digits and underscores.' }
    if ($TargetDatabase -eq $prod) { throw "REFUSED: '$TargetDatabase' is the production database. This script never restores into production." }
    if (@('postgres', 'template0', 'template1') -contains $TargetDatabase) { throw "REFUSED: '$TargetDatabase' is a system database." }
    if (-not $TargetDatabase.StartsWith("${prod}_")) { throw "TargetDatabase must start with '${prod}_' (for example ${prod}_restore_test)." }

    # ---- Backup file checks ----
    if (-not (Test-Path -LiteralPath $BackupFile -PathType Leaf)) { throw "Backup file not found: $BackupFile" }
    $BackupFile = (Resolve-Path -LiteralPath $BackupFile).Path
    $sidecar = "$BackupFile.sha256"
    if (Test-Path -LiteralPath $sidecar) {
        $expected = ((Get-Content -LiteralPath $sidecar -Raw).Trim() -split '\s+')[0]
        $actual = (Get-FileHash -LiteralPath $BackupFile -Algorithm SHA256).Hash
        if ($expected -ne $actual) { throw 'Checksum mismatch: the backup file is corrupted or was modified.' }
        Write-Log 'Checksum OK.'
    }
    else {
        Write-Log 'No .sha256 file next to the backup; checksum check skipped.' 'WARN'
    }
    $v = Invoke-Pg -Exe $pgRestore -Arguments @('--list', $BackupFile)
    if ($v.ExitCode -ne 0) { throw "pg_restore cannot read this file: $($v.Error)" }
    Write-Log 'Archive structure OK.'

    $env:PGPASSWORD = $db.Password

    # ---- Target must not exist (never overwrite, never drop) ----
    $r = Invoke-PgSql -Psql $psql -Db $db -DatabaseName 'postgres' -Sql "SELECT 1 FROM pg_database WHERE datname = '$TargetDatabase';"
    if ($r.ExitCode -ne 0) { throw "Cannot connect to PostgreSQL: $($r.Error)" }
    if ($r.Output.Trim() -eq '1') { throw "Database '$TargetDatabase' already exists. This script never overwrites or drops a database; choose a new name with -TargetDatabase." }

    # Use the same encoding as production so non-ASCII text restores correctly (read-only query).
    $r = Invoke-PgSql -Psql $psql -Db $db -DatabaseName $db.Database -Sql 'SELECT pg_encoding_to_char(encoding) FROM pg_database WHERE datname = current_database();'
    $encoding = $r.Output.Trim()
    if ($r.ExitCode -ne 0 -or $encoding -notmatch '^[A-Za-z0-9_]+$') { throw 'Could not determine the production database encoding.' }

    if (-not $Force) {
        Write-Host ''
        Write-Host "About to CREATE a new database '$TargetDatabase' (encoding $encoding) and load this backup into it:"
        Write-Host "  $(Split-Path $BackupFile -Leaf)"
        Write-Host "Production database '$($db.Database)' will NOT be modified."
        $answer = Read-Host 'Type the new database name to continue'
        if ($answer -ne $TargetDatabase) { throw 'Confirmation did not match. Nothing was changed.' }
    }

    # ---- Create and restore ----
    $r = Invoke-PgSql -Psql $psql -Db $db -DatabaseName 'postgres' -Sql "CREATE DATABASE $TargetDatabase TEMPLATE template0 ENCODING '$encoding';"
    if ($r.ExitCode -ne 0) { throw "Could not create '$TargetDatabase': $($r.Error)" }
    Write-Log "Created database '$TargetDatabase'."

    Write-Log 'Restoring (single transaction, may take a moment)...'
    $r = Invoke-Pg -Exe $pgRestore -Arguments @(
        '-h', $db.DbHost, '-p', [string]$db.Port, '-U', $db.User, '-d', $TargetDatabase,
        '--no-password', '--no-owner', '--no-privileges', '--single-transaction', $BackupFile)
    if ($r.ExitCode -ne 0) {
        throw "pg_restore failed (exit $($r.ExitCode)): $($r.Error). The empty database '$TargetDatabase' was left in place for inspection and was NOT dropped."
    }
    Write-Log "Restore into '$TargetDatabase' completed."

    # ---- Verification ----
    $restored = Get-TableCounts -Psql $psql -Db $db -DatabaseName $TargetDatabase
    if ($restored.Count -eq 0) { throw 'The restored database has no tables in the public schema.' }
    $prodCounts = $null
    if ($CompareWithProduction) { $prodCounts = Get-TableCounts -Psql $psql -Db $db -DatabaseName $db.Database }

    Write-Host ''
    if ($prodCounts) {
        Write-Host ('{0,-34} {1,10} {2,12}  {3}' -f 'Table', 'Restored', 'Production', 'Status')
        foreach ($t in $restored.Keys) {
            $p = $prodCounts[$t]
            $status = if ($p -eq $restored[$t]) { 'same' } else { 'differs (data may have changed since the backup)' }
            Write-Host ('{0,-34} {1,10} {2,12}  {3}' -f $t, $restored[$t], $p, $status)
        }
    }
    else {
        Write-Host ('{0,-34} {1,10}' -f 'Table', 'Rows')
        foreach ($t in $restored.Keys) { Write-Host ('{0,-34} {1,10}' -f $t, $restored[$t]) }
    }
    Write-Host ''
    Write-Log "Done. Inspect '$TargetDatabase' in pgAdmin. Production was not touched."
}
catch {
    Write-Log "RESTORE FAILED: $($_.Exception.Message)" 'ERROR'
    $exitCode = 1
}
finally {
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
}
exit $exitCode