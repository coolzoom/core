param([string]$Sql = "", [string]$SqlFileIn = "", [string]$OutFile = "D:\GitHub\core\contrib\m160\_out.txt")
$ErrorActionPreference = 'Continue'
$mysqld = 'C:\Program Files\MariaDB 13.0\bin\mysqld.exe'
$mysql  = 'C:\Program Files\MariaDB 13.0\bin\mysql.exe'

function Wait-Port([int]$port, [int]$seconds = 30) {
    for ($i = 0; $i -lt $seconds * 2; $i++) {
        if (Test-NetConnection -ComputerName 127.0.0.1 -Port $port -InformationLevel Quiet -WarningAction SilentlyContinue) { return $true }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

if (-not (Wait-Port 3306 2)) {
    Start-Process -FilePath $mysqld -ArgumentList '--defaults-file="C:\Program Files\MariaDB 13.0\data\my.ini"' -WindowStyle Hidden | Out-Null
    if (-not (Wait-Port 3306 40)) { "mysqld failed to start" | Out-File -Encoding utf8 $OutFile; exit 1 }
}

$sqlFile = "D:\GitHub\core\contrib\m160\_q.sql"
if ($SqlFileIn -ne "") { Copy-Item -Force $SqlFileIn $sqlFile } else { Set-Content -Path $sqlFile -Value $Sql -Encoding utf8 }
& $mysql --user=root --password=root --host=127.0.0.1 --batch --raw vmangos_mangos --execute="source $($sqlFile -replace '\\','/')" 2>&1 |
    Out-File -Encoding utf8 $OutFile
"done" | Out-File -Append -Encoding utf8 $OutFile
