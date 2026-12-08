function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Write-Host $line
    if ($script:LogFile) { Add-Content -Path $script:LogFile -Value $line }
}

function Get-PgTool {
    param([string]$Name)
    $cmd = Get-Command "$Name.exe" -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $root = 'C:\Program Files\PostgreSQL'
    if (Test-Path $root) {
        $found = Get-ChildItem $root -Directory |
            Sort-Object { [int]($_.Name -replace '\D', '0') } -Descending |
            ForEach-Object { Join-Path $_.FullName "bin\$Name.exe" } |
            Where-Object { Test-Path $_ } |
            Select-Object -First 1
        if ($found) { return $found }
    }
    throw "$Name.exe was not found on PATH or under $root."
}

function Get-DbSettings {
    param([string]$ProjectRoot)
    $envFile = Join-Path $ProjectRoot '.env'
    if (-not (Test-Path $envFile)) { throw ".env was not found in the project root." }
    $line = Get-Content $envFile | Where-Object { $_ -match '^\s*DATABASE_URL_WINDOWS\s*=' } | Select-Object -First 1
    if (-not $line) { throw 'DATABASE_URL_WINDOWS is not set in .env.' }
    $value = ($line -split '=', 2)[1].Trim().Trim('"').Trim("'")
    if ($value -match '^[A-Za-z0-9+._-]+://([^:/@]+):(.*)@([^@/:]+):(\d+)/([^?\s]+)') {
        return [pscustomobject]@{
            User     = [Uri]::UnescapeDataString($Matches[1])
            Password = [Uri]::UnescapeDataString($Matches[2])
            DbHost   = $Matches[3]
            Port     = $Matches[4]
            Database = $Matches[5]
        }
    }
    throw 'DATABASE_URL_WINDOWS has an unexpected format (expected scheme://user:password@host:port/database).'
}
function Invoke-Pg {
    param([string]$Exe, [string[]]$Arguments)
    $out = [IO.Path]::GetTempFileName()
    $err = [IO.Path]::GetTempFileName()
    try {
        $argString = ($Arguments | ForEach-Object {
            if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
        }) -join ' '
        $p = Start-Process -FilePath $Exe -ArgumentList $argString -NoNewWindow -Wait -PassThru `
            -RedirectStandardOutput $out -RedirectStandardError $err
        return [pscustomobject]@{
            ExitCode = $p.ExitCode
            Output   = "$(Get-Content $out -Raw)"
            Error    = "$(Get-Content $err -Raw)".Trim()
        }
    }
    finally {
        Remove-Item $out, $err -ErrorAction SilentlyContinue
    }
}

function Invoke-PgSql {
    param([string]$Psql, $Db, [string]$DatabaseName, [string]$Sql)
    $file = [IO.Path]::GetTempFileName()
    try {
        Set-Content -Path $file -Value $Sql -Encoding Ascii
        return Invoke-Pg -Exe $Psql -Arguments @(
            '-h', $Db.DbHost, '-p', [string]$Db.Port, '-U', $Db.User, '-d', $DatabaseName,
            '--no-password', '-X', '-v', 'ON_ERROR_STOP=1', '-t', '-A', '-f', $file)
    }
    finally {
        Remove-Item $file -ErrorAction SilentlyContinue
    }
}

function Get-TableCounts {
    param([string]$Psql, $Db, [string]$DatabaseName)
    $sql = @'
SELECT table_name || '|' || (xpath('/row/c/text()', query_to_xml(format('SELECT count(*) AS c FROM %I.%I', table_schema, table_name), false, true, '')))[1]::text
FROM information_schema.tables
WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
ORDER BY table_name;
'@
    $r = Invoke-PgSql -Psql $Psql -Db $Db -DatabaseName $DatabaseName -Sql $sql
    if ($r.ExitCode -ne 0) { throw "Could not read table counts from '$DatabaseName': $($r.Error)" }
    $counts = [ordered]@{}
    foreach ($line in ($r.Output -split "`r?`n")) {
        if ($line -match '^(.+)\|(\d+)$') { $counts[$Matches[1]] = [int64]$Matches[2] }
    }
    return $counts
}