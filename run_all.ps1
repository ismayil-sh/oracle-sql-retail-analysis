# =====================================================================
# run_all.ps1 - builds and runs the whole project against Oracle (XE 21c):
#   1. drop + create tables and indexes      (sql/01_schema)
#   2. load the CSV files with SQL*Loader    (sql/02_load)
#   3. data-quality checks                   (sql/03_data_quality)
#   4. reporting views                       (sql/04_views)
#   5. analysis queries -> results/*.md      (sql/05_analysis)
#
# Prerequisites: Oracle Database (XE is free), sqlplus and sqlldr on PATH,
# and the CASPIAN user (sql/00_setup/01_create_schema_user.sql).
# Usage:  powershell -ExecutionPolicy Bypass -File run_all.ps1 [-Service //localhost:1521/XEPDB1] [-AnalysisOnly]
#         -AnalysisOnly skips steps 1-3 (tables and data already loaded)
# The password is read from $env:CASPIAN_PASSWORD or asked for. It is never stored in the
# project: it only goes into short-lived files in %TEMP% that are deleted as soon as each step ends.
# =====================================================================
param([string]$Service = '//localhost:1521/XEPDB1', [string]$User = 'caspian', [switch]$AnalysisOnly)
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$env:NLS_LANG = 'AMERICAN_AMERICA.AL32UTF8'      # '.' as decimal separator, UTF-8 client
$env:NLS_DATE_FORMAT = 'YYYY-MM-DD'
if (-not $env:CASPIAN_PASSWORD) {
    $s = Read-Host "Password for $User" -AsSecureString
    $env:CASPIAN_PASSWORD = [Net.NetworkCredential]::new('', $s).Password
}
$logDir = Join-Path $Root 'sql\02_load\logs'; New-Item -ItemType Directory -Force $logDir | Out-Null

function Invoke-SqlFile([string]$file, [string]$spool = $null) {
    # A short wrapper script connects and runs the file, so the password is not on the command line.
    # It is written without a byte-order mark (sqlplus cannot read one) and deleted straight away.
    $lines = @("CONNECT $User/`"$($env:CASPIAN_PASSWORD)`"@$Service", 'SET ECHO OFF FEEDBACK OFF')
    if ($spool) { $lines += "SPOOL `"$spool`"" }
    $lines += "@`"$file`""
    if ($spool) { $lines += 'SPOOL OFF' }
    $lines += 'EXIT'
    $wrapper = Join-Path $env:TEMP "caspian_run_$PID.sql"
    try {
        [IO.File]::WriteAllText($wrapper, ($lines -join "`r`n") + "`r`n", (New-Object System.Text.UTF8Encoding $false))
        $out = sqlplus -S -L /nolog "@$wrapper"
    } finally { Remove-Item $wrapper -ErrorAction SilentlyContinue }
    if ($LASTEXITCODE -ne 0 -or ($out -match 'ORA-|SP2-')) { $out | Select-Object -Last 25 | Write-Host; throw "SQL error in $file" }
    return $out
}

$sw = [Diagnostics.Stopwatch]::StartNew()
if (-not $AnalysisOnly) {
    "== 1. schema"
    Invoke-SqlFile (Join-Path $Root 'sql\01_schema\00_drop_tables.sql') | Out-Null
    Invoke-SqlFile (Join-Path $Root 'sql\01_schema\01_create_tables.sql') | Select-String 'created'
    Invoke-SqlFile (Join-Path $Root 'sql\01_schema\02_create_indexes.sql') | Select-String 'created'

    "== 2. load (SQL*Loader, conventional path: every constraint is checked on load)"
    $parfile = Join-Path $env:TEMP "caspian_ldr_$PID.par"
    try {
        # all arguments go into a temporary parameter file: keeps the password off the command
        # line and lets file paths contain spaces
        foreach ($ctl in Get-ChildItem (Join-Path $Root 'sql\02_load\*.ctl') | Sort-Object Name) {
            $table = $ctl.BaseName -replace '^\d+_', ''
            $data = Join-Path $Root "data\$table.csv"
            $log = Join-Path $logDir "$table.log"
            Set-Content $parfile -Encoding ASCII -Value @(
                "userid=$User/`"$($env:CASPIAN_PASSWORD)`"@$Service",
                "control=`"$($ctl.FullName)`"", "data=`"$data`"", "log=`"$log`"", "bad=`"$logDir\$table.bad`"",
                'silent=(header,feedback)')
            sqlldr parfile="$parfile" | Out-Null
            if ($LASTEXITCODE -ne 0) { if (Test-Path $log) { Get-Content $log -Tail 20 }; throw "sqlldr failed for $table (exit $LASTEXITCODE)" }
            $loaded = (Select-String -Path $log -Pattern '(\d+) Rows? successfully loaded').Matches[0].Groups[1].Value
            "  {0,-16} {1,7} rows" -f $table, $loaded
        }
    } finally { Remove-Item $parfile -ErrorAction SilentlyContinue }

    "== 3. data quality"
    $dq = Join-Path $Root 'results\data_quality_checks.txt'
    Invoke-SqlFile (Join-Path $Root 'sql\03_data_quality\01_data_quality_checks.sql') $dq | Out-Null
    $fail = @(Select-String -Path $dq -Pattern '\bFAIL\b').Count
    "  checks written to results\data_quality_checks.txt - FAIL rows: $fail"
}

"== 4. views"
foreach ($f in Get-ChildItem (Join-Path $Root 'sql\04_views\*.sql') | Sort-Object Name) { Invoke-SqlFile $f.FullName | Select-String 'created' }

"== 5. analysis"
foreach ($f in Get-ChildItem (Join-Path $Root 'sql\05_analysis\*.sql') | Sort-Object Name) {
    $csv = Join-Path $env:TEMP ("caspian_" + $f.BaseName + '.csv')
    Invoke-SqlFile $f.FullName $csv | Out-Null
    # turn the spooled CSV blocks (each starts with a '### Qnn ...' PROMPT line) into markdown tables
    $md = New-Object System.Collections.Generic.List[string]
    $md.Add("# Results: $($f.BaseName)"); $md.Add(''); $md.Add("Generated by run_all.ps1 from sql/05_analysis/$($f.Name). Synthetic data.")
    $block = $null
    $flush = {
        if ($block -and $block.Count -gt 1) {
            $rows = $block | ConvertFrom-Csv
            $cols = $rows[0].PSObject.Properties.Name
            $md.Add('| ' + ($cols -join ' | ') + ' |'); $md.Add('|' + (($cols | ForEach-Object { '---' }) -join '|') + '|')
            # Oracle prints 0.19 as .19 - add the leading zero for readability
            foreach ($r in $rows) { $md.Add('| ' + (($cols | ForEach-Object { $r.$_ -replace '^(-?)\.(\d)', '${1}0.$2' }) -join ' | ') + ' |') }
        }
    }
    foreach ($line in Get-Content $csv -Encoding UTF8) {
        if ($line -match '^### ') { & $flush; $block = New-Object System.Collections.Generic.List[string]; $md.Add(''); $md.Add('## ' + $line.Substring(4)); $md.Add(''); continue }
        if ($null -ne $block -and $line.Trim() -ne '') { $block.Add($line) }
    }
    & $flush
    $out = Join-Path $Root ("results\" + $f.BaseName + '.md')
    [IO.File]::WriteAllLines($out, $md, (New-Object Text.UTF8Encoding $false))
    Remove-Item $csv
    "  {0,-36} -> results\{1}.md" -f $f.Name, $f.BaseName
}
"Done in {0:N0} s" -f $sw.Elapsed.TotalSeconds
