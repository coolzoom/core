# Copyright (C) 2026-present  VMaNGOS  https://github.com/vmangos
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program; if not, write to the Free Software
# Foundation, Inc., 59 Temple Place, Suite 330, Boston, MA  02111-1307  USA

# Windows one-shot setup: dependencies, build, database, config, and run.
# 推荐通过同目录的 setup.cmd 调用（自动处理执行策略）：
#
#   contrib\windows\setup.cmd              # interactive menu
#   contrib\windows\setup.cmd 1|2|3|4|5
#   contrib\windows\setup.cmd deps|build|db|config|extract|run|start|stop|status
#
# Common environment variables (cmd: set NAME=value, PowerShell: $env:NAME="value"):
#   PREFIX            install directory (default: <repo>\opt\vmangos)
#   WOW_CLIENT        WoW client root that contains Data\ (enables extraction)
#   CLIENT_BUILD      client build to emulate (default: 5875)
#   MYSQL_USER        database user (default: root)
#   MYSQL_PASS        database password (default: root)
#   MYSQL_PORT        database port (default: 3306)
#   MYSQL_ROOT_PASSWORD
#                     local root password (default: root)
#   MYSQL_CLIENT      full path of mysql.exe (optional, auto-detected)
#   DB_PREFIX         database name prefix, e.g. vmangos_ (default: auto-detect;
#                     when the default realmd/mangos/characters/logs are already
#                     used by another server, vmangos_* names are picked)
#   DB_REALMD DB_MANGOS DB_CHARACTERS DB_LOGS
#                     override individual database names
#   LOGIN_PORT        realmd listen port (default: 3724)
#   WORLD_PORT        mangosd and realmlist port (default: 8085)
#   REALM_NAME        realm name (default: VMaNGOS)
#   REALM_ADDRESS     address sent to the client (default: 127.0.0.1)
#   REALM_BUILDS      builds accepted by realmlist (default: 5875 6141)
#   ARCH              target arch: x64 (default) or Win32
#   BUILD_CONFIG      Release (default) or Debug
#   CMAKE_GENERATOR   override auto-detected VS generator
#   RESET_DB=1        drop and reimport the four databases
#   FORCE_EXTRACT=1   extract client data even if maps already exist
#
#   USAGE:  set WOW_CLIENT=C:\Games\WoW-1.12 && contrib\windows\setup.cmd
#   with client data extraction:
#           set WOW_CLIENT=C:\Games\WoW-1.12 && contrib\windows\setup.cmd extract

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$ROOT = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Env([string]$Name, [string]$Default) {
    $value = [Environment]::GetEnvironmentVariable($Name)
    if ([string]::IsNullOrEmpty($value)) { return $Default }
    return $value
}

$PREFIX             = Env 'PREFIX' (Join-Path $ROOT 'opt\vmangos')
$DATA_DIR           = Env 'DATA_DIR' (Join-Path $PREFIX 'data')
$LOG_DIR            = Env 'LOG_DIR' (Join-Path $PREFIX 'logs')
$RUN_DIR            = Env 'RUN_DIR' (Join-Path $PREFIX 'run')
$CACHE_DIR          = Env 'CACHE_DIR' (Join-Path $PREFIX 'var\cache')
$BUILD_DIR          = Env 'BUILD_DIR' (Join-Path $ROOT 'build')

$CLIENT_BUILD       = Env 'CLIENT_BUILD' '5875'
$MYSQL_USER         = Env 'MYSQL_USER' 'root'
$MYSQL_PASS         = Env 'MYSQL_PASS' 'root'
$MYSQL_PORT         = Env 'MYSQL_PORT' '3306'
$MYSQL_ROOT_PASSWORD= Env 'MYSQL_ROOT_PASSWORD' 'root'
$LOGIN_PORT         = Env 'LOGIN_PORT' '3724'
$WORLD_PORT         = Env 'WORLD_PORT' '8085'
$REALM_NAME         = Env 'REALM_NAME' 'VMaNGOS'
$REALM_ADDRESS      = Env 'REALM_ADDRESS' '127.0.0.1'
$REALM_BUILDS       = Env 'REALM_BUILDS' '5875 6141'
$DB_REPO            = Env 'DB_REPO' 'vmangos/core'
$DB_TAG             = Env 'DB_TAG' 'db_latest'
$RESET_DB           = Env 'RESET_DB' '0'
$FORCE_EXTRACT      = Env 'FORCE_EXTRACT' '0'
$DETACH             = Env 'DETACH' '0'
$ARCH               = Env 'ARCH' 'x64'
$BUILD_CONFIG       = Env 'BUILD_CONFIG' 'Release'

$JOBS = [int](Env 'JOBS' ([Environment]::ProcessorCount))

function Step([string]$Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Die([string]$Message) {
    Write-Host "错误: $Message" -ForegroundColor Red
    exit 1
}

# PS 5.1 下 $ErrorActionPreference='Stop' 会把原生命令的 stderr
# 变成终止性 NativeCommandError（重定向也挡不住）。统一在 Continue
# 作用域里跑外部命令，用 $LASTEXITCODE 判断成败。
function Invoke-Native([scriptblock]$Block) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Block
    } catch {
        $global:LASTEXITCODE = 1
    }
    $ErrorActionPreference = $prev
}

function Show-Usage {
    @"
用法: setup.cmd [1-5] [选项]

  1  安装环境
  2  编译
  3  导入数据库（账号 root / root）
  4  写配置
  5  启动服务器

不带参数时会显示这个菜单并等待输入。也可以直接执行 setup.cmd 3。

其它命令: all deps build db config extract run start stop restart status check

  stop [realmd|mangosd]     停止指定服务端（不带参数=全部停止）
  restart [realmd|mangosd]  重启指定服务端（不带参数=全部重启）

选项:
  --reset   删除并重新导入数据库（也可设 RESET_DB=1）
  --detach  启动时让 mangosd 在后台运行
  -h, --help

客户端 realmlist.wtf:

  set realmlist ${REALM_ADDRESS}

世界服控制台里创建账号:

  account create admin admin
  account set gmlevel admin 6
"@
}

function Get-ServerStatusText {
    $realmd = if ($pidT = Get-ServerPid "$RUN_DIR\realmd.pid") {
        $port = if (Test-PortOpen ([int]$LOGIN_PORT)) { '监听中' } else { '端口未监听' }
        "realmd 运行中(pid $pidT, $port)"
    } else { 'realmd 未运行' }
    $mangosd = if ($pidT = Get-ServerPid "$RUN_DIR\mangosd.pid") {
        $port = if (Test-PortOpen ([int]$WORLD_PORT)) { '监听中' } else { '端口未监听' }
        "mangosd 运行中(pid $pidT, $port)"
    } else { 'mangosd 未运行' }
    return "$realmd | $mangosd"
}

function Show-Menu {
    Write-Host ""
    Write-Host "当前状态: $(Get-ServerStatusText)" -ForegroundColor Cyan
    @"
请选择要执行的步骤:

  1  安装环境
  2  编译
  3  导入数据库
  4  写配置
  5  启动服务器（前台控制台）
  e  提取客户端数据 dbc/maps/vmaps/mmaps（extract）

  6  后台启动服务端（start）
  7  重启服务端（restart）
  8  停止服务端（stop）
  9  完整状态检测（check）

  也可以直接输入命令，例如: stop realmd / restart mangosd

"@
}

function Test-PortOpen([int]$Port) {
    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $async = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne(500)) { return $false }
        $client.EndConnect($async)
        return $true
    } catch {
        return $false
    } finally {
        if ($client) { $client.Close() }
    }
}

function Find-Exe([string[]]$Candidates) {
    foreach ($candidate in $Candidates) {
        if ($candidate -and (Test-Path $candidate)) { return (Resolve-Path $candidate).Path }
    }
    return $null
}

function Find-Cmake {
    $fromPath = Get-Command cmake.exe -ErrorAction SilentlyContinue
    if ($fromPath) { return $fromPath.Source }
    return Find-Exe @("$env:ProgramFiles\CMake\bin\cmake.exe", "${env:ProgramFiles(x86)}\CMake\bin\cmake.exe")
}

function Find-Vswhere {
    return Find-Exe @("${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe",
                     "$env:ProgramFiles\Microsoft Visual Studio\Installer\vswhere.exe")
}

function Get-VSGenerator {
    if ($env:CMAKE_GENERATOR) { return $env:CMAKE_GENERATOR }
    $vswhere = Find-Vswhere
    if (-not $vswhere) { return $null }
    $version = Invoke-Native { & $vswhere -latest -products * `
        -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
        -property installationVersion 2>$null }
    if (-not $version) { return $null }
    $major = ([string]$version).Split('.')[0]
    switch ($major) {
        '18' { return 'Visual Studio 18 2026' }
        '17' { return 'Visual Studio 17 2022' }
        '16' { return 'Visual Studio 16 2019' }
        '15' { return 'Visual Studio 15 2017' }
        default { return $null }
    }
}

function Find-MysqlExe {
    if ($env:MYSQL_CLIENT -and (Test-Path $env:MYSQL_CLIENT)) {
        return (Resolve-Path $env:MYSQL_CLIENT).Path
    }
    $fromPath = Get-Command mysql.exe -ErrorAction SilentlyContinue
    if ($fromPath) { return $fromPath.Source }

    $candidates = @()
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $base) { continue }
        $candidates += Get-ChildItem "$base\MariaDB*\bin\mysql.exe" -ErrorAction SilentlyContinue | ForEach-Object FullName
        $candidates += Get-ChildItem "$base\MySQL\MySQL Server*\bin\mysql.exe" -ErrorAction SilentlyContinue | ForEach-Object FullName
        $candidates += Get-ChildItem "$base\MySQL\MySQL*\bin\mysql.exe" -ErrorAction SilentlyContinue | ForEach-Object FullName
    }
    $candidates += 'C:\xampp\mysql\bin\mysql.exe'
    $candidates += Get-ChildItem 'C:\wamp64\bin\mysql\*\bin\mysql.exe' -ErrorAction SilentlyContinue | ForEach-Object FullName
    $candidates += Get-ChildItem 'C:\phpstudy_pro\Extensions\MySQL*\bin\mysql.exe' -ErrorAction SilentlyContinue | ForEach-Object FullName
    return Find-Exe $candidates
}

function Test-MysqlAuth([string[]]$AuthArgs) {
    $exe = $script:MysqlExe
    Invoke-Native { & $exe --protocol=TCP -h 127.0.0.1 -P $MYSQL_PORT @AuthArgs -e "SELECT 1" *>$null } | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Find-MysqlAuth {
    if (-not $script:MysqlExe) {
        $script:MysqlExe = Find-MysqlExe
    }
    if (-not $script:MysqlExe) { return $false }
    if ($MYSQL_USER -ne 'root' -and (Test-MysqlAuth @('-u', $MYSQL_USER, "-p$MYSQL_PASS"))) {
        $script:MysqlArgs = @('-u', $MYSQL_USER, "-p$MYSQL_PASS")
        return $true
    }
    if (Test-MysqlAuth @('-u', 'root', "-p$MYSQL_ROOT_PASSWORD")) {
        $script:MysqlArgs = @('-u', 'root', "-p$MYSQL_ROOT_PASSWORD")
        return $true
    }
    if (Test-MysqlAuth @('-u', 'root')) {
        $script:MysqlArgs = @('-u', 'root')
        return $true
    }
    return $false
}

function Invoke-Mysql([string]$Sql, [string]$Database = '', [switch]$Force) {
    $exe = $script:MysqlExe
    $callArgs = @('--protocol=TCP', '-h', '127.0.0.1', '-P', $MYSQL_PORT) + $script:MysqlArgs
    if ($Database) { $callArgs += $Database }
    if ($Force) { $callArgs += '--force' }
    $callArgs += @('-e', $Sql)
    $output = Invoke-Native { & $exe @callArgs 2>$null }
    if (-not $Force -and $LASTEXITCODE -ne 0) { Die "SQL 执行失败: $Sql" }
    return $output
}

function Invoke-MysqlScalar([string]$Sql, [string]$Database = '') {
    $exe = $script:MysqlExe
    $callArgs = @('--protocol=TCP', '-h', '127.0.0.1', '-P', $MYSQL_PORT, '--batch', '--skip-column-names') + $script:MysqlArgs
    if ($Database) { $callArgs += $Database }
    $callArgs += @('-e', $Sql)
    $output = Invoke-Native { & $exe @callArgs 2>$null }
    if ($LASTEXITCODE -ne 0) { Die "SQL 执行失败: $Sql" }
    return (($output | Out-String).Trim())
}

function Quote-Arg([string]$s) {
    return '"' + ($s -replace '(\\*)"', '$1$1\"') + '"'
}

function Invoke-MysqlFile([string]$Database, [string]$File) {
    Step "导入 $Database <- $(Split-Path $File -Leaf)"
    $argList = @('--protocol=TCP', '-h', '127.0.0.1', '-P', $MYSQL_PORT) + $script:MysqlArgs +
        @('--max-allowed-packet=1G', "--init-command=SET SESSION sql_mode='NO_ENGINE_SUBSTITUTION'", $Database)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:MysqlExe
    $psi.Arguments = ($argList | ForEach-Object { Quote-Arg $_ }) -join ' '
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $stderrTask = $proc.StandardError.ReadToEndAsync()
    $fs = [IO.File]::OpenRead($File)
    try {
        $fs.CopyTo($proc.StandardInput.BaseStream)
    } finally {
        $fs.Dispose()
        $proc.StandardInput.Close()
    }
    $proc.WaitForExit()
    $stderr = $stderrTask.Result
    if ($proc.ExitCode -ne 0) { Die "导入失败 ${File}:`n$stderr" }
    $filtered = ($stderr -split "`n" | Where-Object { $_ -and $_ -notmatch 'password on the command line' }) -join "`n"
    if ($filtered.Trim()) { Write-Host $filtered -ForegroundColor Yellow }
}

function Wait-ForMysql {
    if (-not $script:MysqlExe) { $script:MysqlExe = Find-MysqlExe }
    if (-not $script:MysqlExe) {
        Die "找不到 mysql 客户端 (mysql.exe)。请安装 MySQL/MariaDB，或设置 MYSQL_CLIENT 指向 mysql.exe。"
    }
    for ($i = 0; $i -lt 60; $i++) {
        if (Find-MysqlAuth) { return }
        Start-Sleep -Seconds 1
    }
    Die "数据库在 ${MYSQL_PORT} 端口上没有在 60 秒内就绪。如果 root 需要密码，请设置 MYSQL_ROOT_PASSWORD。"
}

function Get-Winget {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($winget) { return $winget.Source }
    return $null
}

function Install-WingetPackage([string]$Id, [string[]]$ExtraArgs = @()) {
    $winget = Get-Winget
    if (-not $winget) { return $false }
    Step "通过 winget 安装 $Id"
    Invoke-Native { & $winget install -e --id $Id --accept-package-agreements --accept-source-agreements @ExtraArgs } | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Find-MysqldExe {
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $base) { continue }
        foreach ($pattern in "$base\MariaDB*\bin\mysqld.exe", "$base\MySQL\MySQL Server*\bin\mysqld.exe") {
            $hit = Get-Item $pattern -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($hit) { return $hit.FullName }
        }
    }
    return $null
}

function Start-MysqldDirect {
    $mysqld = Find-MysqldExe
    if (-not $mysqld) { return $false }
    Step "直接启动 mysqld（不注册服务）"
    $proc = Start-Process -FilePath $mysqld -WindowStyle Hidden -PassThru
    Start-Sleep -Seconds 2
    if ($proc.HasExited) { return $false }
    return $true
}

function Ensure-DatabaseServer {
    if (Test-PortOpen ([int]$MYSQL_PORT)) {
        Step "本机 ${MYSQL_PORT} 端口已有数据库，直接使用"
        Wait-ForMysql
        return
    }

    $service = Get-Service -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match 'mysql|mariadb' } |
        Select-Object -First 1
    if ($service) {
        Step "启动数据库服务 $($service.Name)"
        try {
            Start-Service $service.Name -ErrorAction Stop
        } catch {
            Die "无法启动服务 $($service.Name)（可能需要管理员权限）: $_"
        }
        Wait-ForMysql
        return
    }

    # 已装了 MariaDB/MySQL 但没注册服务：直接后台跑 mysqld，不需要管理员
    if (Start-MysqldDirect) {
        Wait-ForMysql
        return
    }

    Step "没有找到数据库，尝试安装 MariaDB"
    if (-not (Install-WingetPackage 'MariaDB.Server')) {
        Die "未找到 MySQL/MariaDB。请安装 MariaDB（winget install MariaDB.Server），或者自行准备 MySQL 后重跑。"
    }
    for ($i = 0; $i -lt 30; $i++) {
        $service = Get-Service -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match 'mysql|mariadb' } | Select-Object -First 1
        if ($service) { break }
        Start-Sleep -Seconds 2
    }
    if ($service) {
        if ($service.Status -ne 'Running') {
            try { Start-Service $service.Name -ErrorAction Stop } catch { Die "无法启动服务 $($service.Name): $_" }
        }
    } elseif (-not (Start-MysqldDirect)) {
        Die "MariaDB 已安装但无法启动。请手动启动数据库后重跑。"
    }
    Wait-ForMysql
}

function Test-ClientBuild {
    $valid = @('5875','5464','5302','5086','4878','4695','4544','4449','4375')
    if ($valid -notcontains $CLIENT_BUILD) {
        Die "不支持的 CLIENT_BUILD=${CLIENT_BUILD}。可用: $($valid -join ' ')"
    }
}

function Cmd-Deps {
    Step "检查编译工具"

    if (-not (Find-Cmake)) {
        if (-not (Install-WingetPackage 'Kitware.CMake')) {
            Die "找不到 cmake。请安装 https://cmake.org/download/ 或 winget install Kitware.CMake"
        }
        if (-not (Find-Cmake)) {
            Die "cmake 已安装，但当前会话找不到它。请重开一个终端后再运行本脚本。"
        }
    }

    if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
        Write-Host "警告: 找不到 git，版本信息会显示为 unknown。" -ForegroundColor Yellow
    }

    if (-not (Get-VSGenerator)) {
        Step "安装 Visual Studio 2022 Build Tools（C++ 工作负载）"
        if (-not (Install-WingetPackage 'Microsoft.VisualStudio.2022.BuildTools' @(
                '--override', '--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'))) {
            Die "找不到 Visual Studio C++ 生成环境。请安装 Visual Studio Build Tools（C++ 桌面开发工作负载）后重跑。"
        }
        if (-not (Get-VSGenerator)) {
            Die "Build Tools 已安装，但 vswhere 仍找不到 C++ 工作负载。请确认安装了 “使用 C++ 的桌面开发”。"
        }
    }

    Step "检查数据库"
    Ensure-DatabaseServer
}

function Cmd-Build {
    Test-ClientBuild
    $cmake = Find-Cmake
    if (-not $cmake) { Die "找不到 cmake。请先运行 deps。" }
    $generator = Get-VSGenerator
    if (-not $generator) {
        Die "找不到 Visual Studio C++ 生成环境。请先运行 deps，或设置 CMAKE_GENERATOR。"
    }

    Step "配置 CMake（$generator，客户端版本 $CLIENT_BUILD，安装到 $PREFIX）"
    New-Item -ItemType Directory -Force $BUILD_DIR, $PREFIX | Out-Null
    $cmakeArgs = @('-S', $ROOT, '-B', $BUILD_DIR, '-G', $generator)
    if ($generator -like 'Visual Studio*') {
        $cmakeArgs += @('-A', $ARCH)
    }
    $cmakeArgs += @(
        "-DCMAKE_BUILD_TYPE=$BUILD_CONFIG",
        "-DCMAKE_INSTALL_PREFIX=$PREFIX",
        '-DBUILD_EXTRACTORS=1',
        "-DSUPPORTED_CLIENT_BUILD=$CLIENT_BUILD"
    )
    Invoke-Native { & $cmake @cmakeArgs }
    if ($LASTEXITCODE -ne 0) { Die "CMake 配置失败。" }

    Step "编译（$JOBS 个并行任务，$BUILD_CONFIG）"
    Invoke-Native { & $cmake --build $BUILD_DIR --config $BUILD_CONFIG --parallel $JOBS }
    if ($LASTEXITCODE -ne 0) { Die "编译失败。" }
    Invoke-Native { & $cmake --install $BUILD_DIR --config $BUILD_CONFIG }
    if ($LASTEXITCODE -ne 0) { Die "安装失败。" }
    Write-Host "已安装到 $PREFIX"
}

function Get-WorldDump {
    New-Item -ItemType Directory -Force $CACHE_DIR | Out-Null
    Step "查询 $DB_REPO 的 $DB_TAG 数据库快照"
    try {
        $meta = Invoke-RestMethod -Headers @{ 'User-Agent' = 'vmangos-setup' } `
            -Uri "https://api.github.com/repos/$DB_REPO/releases/tags/$DB_TAG"
    } catch {
        Die "无法获取发布信息: $_"
    }
    $asset = $meta.assets | Where-Object {
        $_.name -like 'db-*.zip' -and $_.name -notlike '*sqlite*'
    } | Select-Object -First 1
    if (-not $asset) { Die "发布信息里没有 MySQL 数据库压缩包" }

    $name = $asset.name
    $archive = Join-Path $CACHE_DIR $name
    $unpackDir = Join-Path $CACHE_DIR ($name -replace '\.zip$', '')

    if (-not (Test-Path $archive)) {
        Step "下载 $name（世界库较大，需要一些时间）"
        try {
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile "$archive.partial"
        } catch {
            Remove-Item "$archive.partial" -Force -ErrorAction SilentlyContinue
            Die "下载失败: $_"
        }
        Move-Item "$archive.partial" $archive -Force
    } else {
        Write-Host "使用已下载的 $archive"
    }

    $mangos = Get-ChildItem $unpackDir -Recurse -Filter mangos.sql -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $mangos) {
        Remove-Item $unpackDir -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force $unpackDir | Out-Null
        Step "解压 $name"
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($archive, $unpackDir)
        $mangos = Get-ChildItem $unpackDir -Recurse -Filter mangos.sql -ErrorAction SilentlyContinue |
            Select-Object -First 1
    }
    if (-not $mangos) { Die "压缩包里没有 mangos.sql。" }
    return $mangos.Directory.FullName
}

function Convert-CharacterTables([string]$Schema = 'characters') {
    $names = Invoke-MysqlScalar "SELECT table_name FROM information_schema.tables WHERE table_schema='$Schema' AND engine='MyISAM' ORDER BY table_name"
    if (-not $names) { return }
    Step "将 $Schema 的 MyISAM 表改为 InnoDB"
    foreach ($name in ($names -split "`n")) {
        $name = $name.Trim()
        if (-not $name) { continue }
        Invoke-Mysql "ALTER TABLE ``$Schema``.``$name`` ENGINE=InnoDB ROW_FORMAT=DYNAMIC" | Out-Null
    }
}

# 解析本实例使用的四个数据库名。
# 优先级: DB_PREFIX / DB_* 环境变量 > PREFIX\dbnames.conf 状态文件 > 自动探测。
# 自动探测: 默认库 mangos 里已有数据 = 被别的服务端占用 -> 用 vmangos_/vmangos2_/... 前缀。
function Get-DbNames {
    if ($env:DB_PREFIX -or $env:DB_REALMD -or $env:DB_MANGOS -or $env:DB_CHARACTERS -or $env:DB_LOGS) {
        $prefix = Env 'DB_PREFIX' ''
        return @{
            Realmd     = if ($env:DB_REALMD)     { $env:DB_REALMD }     else { "${prefix}realmd" }
            Mangos     = if ($env:DB_MANGOS)     { $env:DB_MANGOS }     else { "${prefix}mangos" }
            Characters = if ($env:DB_CHARACTERS) { $env:DB_CHARACTERS } else { "${prefix}characters" }
            Logs       = if ($env:DB_LOGS)       { $env:DB_LOGS }       else { "${prefix}logs" }
        }
    }

    $stateFile = Join-Path $PREFIX 'dbnames.conf'
    if (Test-Path $stateFile) {
        $names = @{}
        foreach ($line in (Get-Content $stateFile)) {
            if ($line -match '^\s*(\w+)\s*=\s*(\w+)\s*$') { $names[$Matches[1]] = $Matches[2] }
        }
        if ($names.Count -eq 4) { return $names }
    }

    $defaults = @{ Realmd = 'realmd'; Mangos = 'mangos'; Characters = 'characters'; Logs = 'logs' }
    if (-not $script:MysqlExe -or -not $script:MysqlArgs) { return $defaults }

    $count = Try-MysqlScalar "SELECT COUNT(*) FROM ``mangos``.creature"
    if (-not $count -or $count -eq '0') { return $defaults }

    for ($i = 1; $i -le 8; $i++) {
        $p = if ($i -eq 1) { 'vmangos_' } else { "vmangos${i}_" }
        $occupied = Try-MysqlScalar "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name='${p}mangos'"
        if (-not $occupied -or $occupied -eq '0') {
            return @{ Realmd = "${p}realmd"; Mangos = "${p}mangos"; Characters = "${p}characters"; Logs = "${p}logs" }
        }
    }
    Die "默认数据库已被其他服务端占用，且找不到空闲的库名前缀。请设置 DB_PREFIX 或 DB_* 环境变量。"
}

function Save-DbNames([hashtable]$Names) {
    New-Item -ItemType Directory -Force $PREFIX | Out-Null
    [IO.File]::WriteAllLines((Join-Path $PREFIX 'dbnames.conf'), @(
        "realmd=$($Names.Realmd)",
        "mangos=$($Names.Mangos)",
        "characters=$($Names.Characters)",
        "logs=$($Names.Logs)"))
}

function Apply-CustomSql([hashtable]$Db) {
    # m425 Haradon 自定义数据不在官方快照里；缺了 m425_class mangosd 起不来
    if (Try-MysqlScalar "SHOW TABLES IN ``$($Db.Mangos)`` LIKE 'm425_class'") { return }
    $customDir = Join-Path $ROOT 'sql\custom\m425'
    if (-not (Test-Path $customDir)) { return }
    Step "应用自定义数据补丁（sql\custom\m425 -> $($Db.Mangos)）"
    foreach ($f in (Get-ChildItem $customDir -Filter '*.sql' |
            Sort-Object Name | Where-Object { $_.Name -notmatch '^99_' })) {
        Invoke-MysqlFile $Db.Mangos $f.FullName
    }
}

function Cmd-Db {
    Ensure-DatabaseServer

    $db = Get-DbNames
    if ($db.Mangos -ne 'mangos') {
        Write-Host "检测到默认数据库已被其他服务端占用，本实例使用: $($db.Realmd), $($db.Mangos), $($db.Characters), $($db.Logs)"
    }
    Save-DbNames $db

    $existing = Invoke-MysqlScalar "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$($db.Mangos)' AND table_name='creature'"
    if ($existing -ne '0' -and $RESET_DB -ne '1') {
        Write-Host "$($db.Mangos) 库已有数据，跳过导入。要重来请加 --reset 或 RESET_DB=1。"
        Convert-CharacterTables $db.Characters
        Apply-CustomSql $db
        return
    }

    $dumpDir = Get-WorldDump
    Step "创建数据库，账号 $MYSQL_USER"
    Invoke-Mysql "SET GLOBAL max_allowed_packet=1073741824; SET GLOBAL sql_mode='NO_ENGINE_SUBSTITUTION';" | Out-Null
    # 本地开发用短密码，先放宽密码策略；不认识的变量会被 --force 跳过
    Invoke-Mysql -Force @'
SET GLOBAL validate_password.policy = 0;
SET GLOBAL validate_password.length = 4;
SET GLOBAL validate_password.mixed_case_count = 0;
SET GLOBAL validate_password.number_count = 0;
SET GLOBAL validate_password.special_char_count = 0;
SET GLOBAL validate_password.check_user_name = 0;
SET GLOBAL validate_password_policy = 0;
SET GLOBAL validate_password_length = 4;
SET GLOBAL validate_password_mixed_case_count = 0;
SET GLOBAL validate_password_number_count = 0;
SET GLOBAL validate_password_special_char_count = 0;
SET GLOBAL validate_password_check_user_name = 0;
'@ | Out-Null

    if ($RESET_DB -eq '1') {
        Invoke-Mysql "DROP DATABASE IF EXISTS ``$($db.Realmd)``; DROP DATABASE IF EXISTS ``$($db.Mangos)``; DROP DATABASE IF EXISTS ``$($db.Characters)``; DROP DATABASE IF EXISTS ``$($db.Logs)``;" | Out-Null
    }

    $u = Sql-Escape $MYSQL_USER
    $p = Sql-Escape $MYSQL_PASS
    # Windows 上 MariaDB 会把 127.0.0.1 反解成 'localhost'，两个 host 都要建
    Invoke-Mysql @"
CREATE DATABASE IF NOT EXISTS ``$($db.Realmd)`` DEFAULT CHARACTER SET utf8 COLLATE utf8_general_ci;
CREATE DATABASE IF NOT EXISTS ``$($db.Mangos)`` DEFAULT CHARACTER SET utf8 COLLATE utf8_general_ci;
CREATE DATABASE IF NOT EXISTS ``$($db.Characters)`` DEFAULT CHARACTER SET utf8 COLLATE utf8_general_ci;
CREATE DATABASE IF NOT EXISTS ``$($db.Logs)`` DEFAULT CHARACTER SET utf8 COLLATE utf8_general_ci;
CREATE USER IF NOT EXISTS '$u'@'localhost' IDENTIFIED BY '$p';
CREATE USER IF NOT EXISTS '$u'@'127.0.0.1' IDENTIFIED BY '$p';
ALTER USER '$u'@'localhost' IDENTIFIED BY '$p';
ALTER USER '$u'@'127.0.0.1' IDENTIFIED BY '$p';
GRANT ALL PRIVILEGES ON *.* TO '$u'@'localhost' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON *.* TO '$u'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
"@ | Out-Null

    foreach ($f in 'logon.sql','logs.sql','mangos.sql','characters.sql') {
        if (-not (Test-Path (Join-Path $dumpDir $f))) {
            Die "数据库快照不完整: $dumpDir（缺少 $f）"
        }
    }

    Invoke-MysqlFile $db.Realmd     (Join-Path $dumpDir 'logon.sql')
    Invoke-MysqlFile $db.Logs       (Join-Path $dumpDir 'logs.sql')
    Invoke-MysqlFile $db.Mangos     (Join-Path $dumpDir 'mangos.sql')
    Invoke-MysqlFile $db.Characters (Join-Path $dumpDir 'characters.sql')
    Convert-CharacterTables $db.Characters
    Apply-CustomSql $db
    Write-Host "数据库导入完成。"
}

function Sql-Escape([string]$s) {
    return $s -replace "'", "''"
}

function Update-Conf([string]$Path, [System.Collections.Specialized.OrderedDictionary]$Updates) {
    $lines = [IO.File]::ReadAllLines($Path)
    $seen = @{}
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($line in $lines) {
        $trim = $line.TrimStart()
        $replaced = $false
        if ($trim -and -not $trim.StartsWith('#')) {
            foreach ($key in $Updates.Keys) {
                if ($trim.StartsWith($key)) {
                    $rest = $trim.Substring($key.Length).TrimStart()
                    if ($rest.StartsWith('=')) {
                        $out.Add("$key = $($Updates[$key])")
                        $seen[$key] = $true
                        $replaced = $true
                        break
                    }
                }
            }
        }
        if (-not $replaced) { $out.Add($line) }
    }
    foreach ($key in $Updates.Keys) {
        if (-not $seen[$key]) { $out.Add("$key = $($Updates[$key])") }
    }
    [IO.File]::WriteAllLines($Path, [string[]]$out.ToArray())
}

function Get-DbInfo([string]$Database) {
    $pass = $MYSQL_PASS -replace '\\', '\\' -replace '"', '\"'
    return "`"127.0.0.1;$MYSQL_PORT;$MYSQL_USER;$pass;$Database`""
}

function Get-ConfPath([string]$p) {
    return ($p -replace '\\', '/')
}

function Ensure-Realm([hashtable]$Db) {
    $name = Sql-Escape $REALM_NAME
    $address = Sql-Escape $REALM_ADDRESS
    $builds = Sql-Escape $REALM_BUILDS
    $count = Invoke-MysqlScalar "SELECT COUNT(*) FROM ``$($Db.Realmd)``.realmlist"
    if ($count -ne '0') {
        Invoke-Mysql "UPDATE ``$($Db.Realmd)``.realmlist SET realmbuilds='$builds' WHERE id=1;" | Out-Null
        Write-Host "已将 realmlist 可用版本设为 $REALM_BUILDS。"
        return
    }
    Invoke-Mysql @"
INSERT INTO ``$($Db.Realmd)``.realmlist
  (id, name, address, localAddress, localSubnetMask, port, icon, realmflags, timezone, allowedSecurityLevel, population, flag, realmbuilds)
VALUES
  (1, '$name', '$address', '127.0.0.1', '255.255.255.0', $WORLD_PORT, 0, 0, 1, 0, 0, 0, '$builds');
"@ | Out-Null
    Write-Host "已添加服务器 $REALM_NAME ($REALM_ADDRESS`:$WORLD_PORT)，可用版本 $REALM_BUILDS。"
}

function Cmd-Config {
    $realmdDist = Join-Path $PREFIX 'realmd.conf.dist'
    $mangosdDist = Join-Path $PREFIX 'mangosd.conf.dist'
    if (-not (Test-Path $realmdDist) -or -not (Test-Path $mangosdDist)) {
        Die "找不到配置模板。请先运行 build。"
    }
    New-Item -ItemType Directory -Force $DATA_DIR, $LOG_DIR, $RUN_DIR | Out-Null

    $realmdConf = Join-Path $PREFIX 'realmd.conf'
    $mangosdConf = Join-Path $PREFIX 'mangosd.conf'
    if (-not (Test-Path $realmdConf)) { Copy-Item $realmdDist $realmdConf }
    if (-not (Test-Path $mangosdConf)) { Copy-Item $mangosdDist $mangosdConf }

    Step "写入数据库和目录配置"
    Ensure-DatabaseServer
    $db = Get-DbNames
    Write-Host "使用数据库: $($db.Realmd), $($db.Mangos), $($db.Characters), $($db.Logs)"

    $updates = New-Object System.Collections.Specialized.OrderedDictionary
    $updates['LoginDatabaseInfo'] = Get-DbInfo $db.Realmd
    $updates['RealmServerPort'] = $LOGIN_PORT
    $updates['BindIP'] = '"0.0.0.0"'
    $updates['PidFile'] = '"' + (Get-ConfPath "$RUN_DIR/realmd.pid") + '"'
    $updates['LogsDir'] = '"' + (Get-ConfPath "$LOG_DIR/") + '"'
    $updates['LogFile'] = '"realmd.log"'
    $updates['StrictVersionCheck'] = '0'
    Update-Conf $realmdConf $updates

    $updates = New-Object System.Collections.Specialized.OrderedDictionary
    $updates['RealmID'] = '1'
    $updates['DataDir'] = '"' + (Get-ConfPath "$DATA_DIR/") + '"'
    $updates['LogsDir'] = '"' + (Get-ConfPath "$LOG_DIR/") + '"'
    $updates['LoginDatabase.Info'] = Get-DbInfo $db.Realmd
    $updates['WorldDatabase.Info'] = Get-DbInfo $db.Mangos
    $updates['CharacterDatabase.Info'] = Get-DbInfo $db.Characters
    $updates['LogsDatabase.Info'] = Get-DbInfo $db.Logs
    $updates['WorldServerPort'] = $WORLD_PORT
    $updates['BindIP'] = '"0.0.0.0"'
    $updates['PidFile'] = '"' + (Get-ConfPath "$RUN_DIR/mangosd.pid") + '"'
    Update-Conf $mangosdConf $updates

    Ensure-Realm $db
}

function Test-DataReady {
    return ((Test-Path "$DATA_DIR\$CLIENT_BUILD\dbc") -and
            (Test-Path "$DATA_DIR\maps") -and
            (Test-Path "$DATA_DIR\vmaps") -and
            (Test-Path "$DATA_DIR\mmaps\.done"))
}

function Move-ClientDbc {
    $dest = "$DATA_DIR\$CLIENT_BUILD\dbc"
    if ((Test-Path $dest) -and (Get-ChildItem $dest -Filter *.dbc -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1)) {
        return
    }
    if (-not (Test-Path "$DATA_DIR\dbc")) { Die "找不到提取出的 dbc 目录。" }
    New-Item -ItemType Directory -Force "$DATA_DIR\$CLIENT_BUILD" | Out-Null
    Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue
    Move-Item "$DATA_DIR\dbc" $dest
}

function Cmd-Extract {
    # 客户端路径优先级: WOW_CLIENT 环境变量 > 上次保存的路径 > 交互式询问
    $wowClient = $env:WOW_CLIENT
    $savedClient = Join-Path $PREFIX 'wowclient.conf'
    if (-not $wowClient -and (Test-Path $savedClient)) {
        $wowClient = (Get-Content $savedClient -Raw).Trim()
    }
    if (-not $wowClient -and -not [Console]::IsInputRedirected) {
        $wowClient = (Read-Host "魔兽客户端根目录（要包含 Data\，例如 D:\Games\WoW-1.12）")
    }
    if (-not $wowClient) { Die "请设置 WOW_CLIENT 为魔兽客户端根目录（里面要有 Data 目录）。" }
    $wowClient = $wowClient.Trim('"').Trim()
    if (-not (Test-Path "$wowClient\Data")) { Die "在 $wowClient 下找不到 Data 目录。" }
    New-Item -ItemType Directory -Force $PREFIX | Out-Null
    [IO.File]::WriteAllText($savedClient, $wowClient)
    Write-Host "客户端: $wowClient"

    $extractors = Join-Path $PREFIX 'Extractors'
    if (-not (Test-Path "$extractors\MapExtractor.exe")) {
        Die "找不到提取工具。请先用 BUILD_EXTRACTORS 编译（setup.cmd build）。"
    }
    if ((Test-DataReady) -and $FORCE_EXTRACT -ne '1') {
        Write-Host "数据目录已有 dbc/maps/vmaps/mmaps，跳过提取。要重做请设 FORCE_EXTRACT=1。"
        return
    }

    New-Item -ItemType Directory -Force "$DATA_DIR\vmaps", "$DATA_DIR\mmaps" | Out-Null
    Push-Location $DATA_DIR
    try {
        if ($FORCE_EXTRACT -eq '1' -or -not (Test-Path "$DATA_DIR\$CLIENT_BUILD\dbc") -or -not (Test-Path "$DATA_DIR\maps")) {
            Step "提取地图和 DBC"
            Invoke-Native { & "$extractors\MapExtractor.exe" --silent -i $wowClient -o $DATA_DIR }
            if ($LASTEXITCODE -ne 0) { Die "MapExtractor 失败。" }
        } else {
            Write-Host "dbc 和 maps 已存在，跳过。"
        }
        Move-ClientDbc

        if ($FORCE_EXTRACT -eq '1' -or -not (Test-Path "$DATA_DIR\Buildings\dir_bin")) {
            Step "提取 vmap 原始数据"
            # VMapExtractor 拒绝写入非空目录
            Remove-Item "$DATA_DIR\Buildings" -Recurse -Force -ErrorAction SilentlyContinue
            Invoke-Native { & "$extractors\VMapExtractor.exe" --silent -d "$wowClient\Data" }
            if ($LASTEXITCODE -ne 0) { Die "VMapExtractor 失败。" }
        } else {
            Write-Host "Buildings 已存在，跳过。"
        }

        if ($FORCE_EXTRACT -eq '1' -or -not (Test-Path "$DATA_DIR\vmaps\000.vmtree")) {
            Step "组装 vmaps"
            if ($FORCE_EXTRACT -eq '1') {
                Remove-Item "$DATA_DIR\vmaps" -Recurse -Force -ErrorAction SilentlyContinue
                New-Item -ItemType Directory -Force "$DATA_DIR\vmaps" | Out-Null
            }
            Invoke-Native { & "$extractors\VMapAssembler.exe" --silent Buildings vmaps }
            if ($LASTEXITCODE -ne 0) { Die "VMapAssembler 失败。" }
        } else {
            Write-Host "vmaps 已存在，跳过。"
        }

        if ($FORCE_EXTRACT -ne '1' -and (Test-Path "$DATA_DIR\mmaps\.done")) {
            Write-Host "mmaps 已存在，跳过。"
            Write-Host "客户端数据已写入 $DATA_DIR"
            return
        }

        Step "生成 mmaps（这一步通常要数小时；中断后重跑会续上）"
        Copy-Item "$extractors\offmesh.txt" "$DATA_DIR\offmesh.txt" -Force
        Copy-Item "$extractors\config.json" "$DATA_DIR\config.json" -Force
        Invoke-Native { & "$extractors\MoveMapGenerator.exe" --silent --threads $JOBS `
            --offMeshInput "$DATA_DIR\offmesh.txt" --configInputPath "$DATA_DIR\config.json" }
        if ($LASTEXITCODE -ne 0) { Die "MoveMapGenerator 失败。" }
        New-Item -ItemType File -Force "$DATA_DIR\mmaps\.done" | Out-Null
        Write-Host "客户端数据已写入 $DATA_DIR"
    } finally {
        Pop-Location
    }
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class NativeConsole {
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool AttachConsole(uint dwProcessId);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool FreeConsole();
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool SetConsoleCtrlHandler(ConsoleCtrlDelegate handler, bool add);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool GenerateConsoleCtrlEvent(uint dwCtrlEvent, uint dwProcessGroupId);
    public delegate bool ConsoleCtrlDelegate(uint ctrlType);
}
'@ -ErrorAction SilentlyContinue

function Send-CtrlC([int]$ProcessId) {
    # 脱离本进程控制台，挂上目标进程的控制台发 CTRL_C，然后恢复
    [NativeConsole]::FreeConsole() | Out-Null
    if (-not [NativeConsole]::AttachConsole([uint32]$ProcessId)) {
        [NativeConsole]::AttachConsole([uint32]::MaxValue) | Out-Null
        return $false
    }
    [NativeConsole]::SetConsoleCtrlHandler($null, $true) | Out-Null
    # 优先只发给目标进程组；失败则广播到整个控制台
    $sent = [NativeConsole]::GenerateConsoleCtrlEvent(0, [uint32]$ProcessId)
    if (-not $sent) {
        $sent = [NativeConsole]::GenerateConsoleCtrlEvent(0, 0)
    }
    Start-Sleep -Milliseconds 500
    [NativeConsole]::FreeConsole() | Out-Null
    [NativeConsole]::AttachConsole([uint32]::MaxValue) | Out-Null
    return $sent
}

# pid 文件由服务端自己写（conf 里的 PidFile）；文件缺失/过期时按 exe 路径查进程兜底
function Get-ServerPid([string]$PidFile) {
    $name = [IO.Path]::GetFileNameWithoutExtension($PidFile)
    $raw = if (Test-Path $PidFile) { Get-Content $PidFile -Raw -ErrorAction SilentlyContinue }
    $pidNum = 0
    if ($raw -and [int]::TryParse($raw.Trim(), [ref]$pidNum)) {
        $p = Get-Process -Id $pidNum -ErrorAction SilentlyContinue
        if ($p -and $p.ProcessName -eq $name) { return $pidNum }
    }
    $exe = Join-Path $PREFIX "$name.exe"
    $p = Get-Process -Name $name -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and ($_.Path -ieq $exe) } | Select-Object -First 1
    if ($p) { return $p.Id }
    return 0
}

function Test-ServerRunning([string]$PidFile) {
    return ((Get-ServerPid $PidFile) -gt 0)
}

function Stop-Server([string]$Name, [string]$PidFile) {
    $pidNum = Get-ServerPid $PidFile
    if (-not $pidNum) {
        Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
        Write-Host "$Name 没有在运行。"
        return
    }
    Send-CtrlC $pidNum | Out-Null
    for ($i = 0; $i -lt 30; $i++) {
        if (-not (Get-Process -Id $pidNum -ErrorAction SilentlyContinue)) { break }
        Start-Sleep -Seconds 1
    }
    if (Get-Process -Id $pidNum -ErrorAction SilentlyContinue) {
        Stop-Process -Id $pidNum -Force -ErrorAction SilentlyContinue
    }
    Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
    Write-Host "已停止 $Name。"
}

function Start-ServerHidden([string]$Name, [string]$Exe, [string]$PidFile, [int]$Port) {
    if (Test-ServerRunning $PidFile) {
        Write-Host "$Name 已在运行。"
        return
    }
    New-Item -ItemType Directory -Force $LOG_DIR, $RUN_DIR | Out-Null
    Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
    Step "启动 $Name"
    $proc = Start-Process -FilePath $Exe -WorkingDirectory $PREFIX -WindowStyle Hidden -PassThru

    for ($i = 0; $i -lt 20; $i++) {
        if ($proc.HasExited) {
            Write-Host "$Name 启动失败，最近日志：" -ForegroundColor Red
            $log = Join-Path $LOG_DIR "$Name.log"
            if (Test-Path $log) { Get-Content $log -Tail 40 }
            Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
            Die "$Name 启动失败。"
        }
        if ($Port -gt 0 -and (Test-PortOpen $Port)) { return }
        if ($i -ge 2 -and $Port -eq 0) { return }
        Start-Sleep -Seconds 1
    }
    if ($Port -gt 0) {
        Write-Host "$Name 进程已启动但端口 $Port 尚未监听，可能还在加载。" -ForegroundColor Yellow
    }
}

function Show-PlayHint {
    @"

客户端 realmlist.wtf:
  set realmlist ${REALM_ADDRESS}

在 mangosd 控制台创建管理员账号:
  account create admin admin
  account set gmlevel admin 6

日志目录: ${LOG_DIR}
停止服务: setup.cmd stop
"@
    if (-not (Test-DataReady)) {
        @"

还没有地图数据。服务器可以启动，但角色进入世界会失败。
准备好 1.12 客户端后执行:
  set WOW_CLIENT=C:\Games\WoW-1.12 && setup.cmd extract
"@
    }
}

function Cmd-Run {
    if (-not (Test-Path "$PREFIX\realmd.exe") -or -not (Test-Path "$PREFIX\mangosd.exe")) {
        Die "找不到服务器程序。请先运行 build。"
    }
    if (-not (Test-Path "$PREFIX\realmd.conf") -or -not (Test-Path "$PREFIX\mangosd.conf")) {
        Die "找不到配置。请先运行 config。"
    }
    Ensure-DatabaseServer
    Start-ServerHidden 'realmd' "$PREFIX\realmd.exe" "$RUN_DIR\realmd.pid" ([int]$LOGIN_PORT)
    Show-PlayHint

    if ($DETACH -eq '1' -or [Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
        if (Test-ServerRunning "$RUN_DIR\mangosd.pid") {
            Write-Host "mangosd 已在运行。"
            return
        }
        Start-ServerHidden 'mangosd' "$PREFIX\mangosd.exe" "$RUN_DIR\mangosd.pid" 0
        Write-Host "mangosd 已在后台运行（隐藏窗口），日志目录: $LOG_DIR"
        return
    }

    if (Test-ServerRunning "$RUN_DIR\mangosd.pid") {
        Write-Host "mangosd 已在后台运行。先执行 stop，再重新 run 才能进入控制台。"
        return
    }

    Step "启动 mangosd（Ctrl-C 会同时停掉 realmd）"
    Push-Location $PREFIX
    try {
        Invoke-Native { & "$PREFIX\mangosd.exe" }
    } finally {
        Pop-Location
        Stop-Server 'realmd' "$RUN_DIR\realmd.pid"
    }
}

function Cmd-Start {
    $script:DETACH = '1'
    Cmd-Run
}

function Cmd-Stop([string]$Which = '') {
    if ($Which -in '', 'mangosd') { Stop-Server 'mangosd' "$RUN_DIR\mangosd.pid" }
    if ($Which -in '', 'realmd')  { Stop-Server 'realmd'  "$RUN_DIR\realmd.pid" }
}

function Cmd-Restart([string]$Which = '') {
    if (-not (Test-Path "$PREFIX\realmd.exe") -or -not (Test-Path "$PREFIX\mangosd.exe")) {
        Die "找不到服务器程序。请先运行 build。"
    }
    if (-not (Test-Path "$PREFIX\realmd.conf") -or -not (Test-Path "$PREFIX\mangosd.conf")) {
        Die "找不到配置。请先运行 config。"
    }
    Ensure-DatabaseServer
    if ($Which -in '', 'realmd') {
        Stop-Server 'realmd' "$RUN_DIR\realmd.pid"
        Start-ServerHidden 'realmd' "$PREFIX\realmd.exe" "$RUN_DIR\realmd.pid" ([int]$LOGIN_PORT)
    }
    if ($Which -in '', 'mangosd') {
        Stop-Server 'mangosd' "$RUN_DIR\mangosd.pid"
        Start-ServerHidden 'mangosd' "$PREFIX\mangosd.exe" "$RUN_DIR\mangosd.pid" 0
    }
}

function Cmd-Status {
    if ($p = Get-ServerPid "$RUN_DIR\realmd.pid") {
        Write-Host "realmd  运行中  pid $p"
    } else {
        Write-Host "realmd  未运行"
    }
    if ($p = Get-ServerPid "$RUN_DIR\mangosd.pid") {
        Write-Host "mangosd 运行中  pid $p"
    } else {
        Write-Host "mangosd 未运行"
    }
}

function Try-MysqlScalar([string]$Sql, [string]$Database = '') {
    $exe = $script:MysqlExe
    $callArgs = @('--protocol=TCP', '-h', '127.0.0.1', '-P', $MYSQL_PORT,
                  '--batch', '--skip-column-names') + $script:MysqlArgs
    if ($Database) { $callArgs += $Database }
    $callArgs += @('-e', $Sql)
    $output = Invoke-Native { & $exe @callArgs 2>$null }
    if ($LASTEXITCODE -ne 0) { return $null }
    return (($output | Out-String).Trim())
}

function Count-Files([string]$Path, [string]$Filter) {
    if (-not (Test-Path $Path)) { return 0 }
    return @(Get-ChildItem $Path -Filter $Filter -Recurse -File -ErrorAction SilentlyContinue).Count
}

function Report-Item([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) {
        Write-Host ("  [OK]   {0,-18} {1}" -f $Name, $Detail) -ForegroundColor Green
    } else {
        Write-Host ("  [缺]   {0,-18} {1}" -f $Name, $Detail) -ForegroundColor Yellow
    }
}

function Cmd-Check {
    Step "环境"
    Write-Host "  PowerShell : $($PSVersionTable.PSVersion)  (需要 5.1+)"
    $cmake = Find-Cmake
    $cmakeVer = ''
    if ($cmake) {
        $verOut = Invoke-Native { & $cmake --version 2>$null } | Select-Object -First 1
        $cmakeVer = "$verOut  ($cmake)"
    }
    Report-Item 'cmake' ([bool]$cmake) $cmakeVer
    $git = Get-Command git.exe -ErrorAction SilentlyContinue
    Report-Item 'git' ([bool]$git) $(if ($git) { $git.Source })
    Report-Item 'winget' ([bool](Get-Winget)) ''
    $vswhere = Find-Vswhere
    $vsInfo = ''
    if ($vswhere) {
        $vsName = Invoke-Native { & $vswhere -latest -products * -property displayName 2>$null }
        $vsVer = Invoke-Native { & $vswhere -latest -products * -property catalog_productDisplayVersion 2>$null }
        $vsInfo = "$vsName $vsVer"
    }
    Report-Item 'Visual Studio' ([bool]$vsInfo) $vsInfo
    $gen = Get-VSGenerator
    Report-Item 'CMake 生成器' ([bool]$gen) $(if ($gen) { "$gen -A $ARCH" } else { '未检测到' })
    Report-Item 'mysql 客户端' ([bool](Find-MysqlExe)) "$(Find-MysqlExe)"
    Report-Item 'mysqld 服务端' ([bool](Find-MysqldExe)) "$(Find-MysqldExe)"

    Step "数据库"
    $services = Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'mysql|mariadb' }
    if ($services) {
        foreach ($s in $services) { Write-Host "  服务     : $($s.Name) - $($s.Status)" }
    } else {
        Write-Host "  服务     : 没有 mysql/mariadb Windows 服务（mysqld 可能是脚本直启的进程）"
    }
    Report-Item "端口 $MYSQL_PORT" (Test-PortOpen ([int]$MYSQL_PORT)) ''
    if (Test-PortOpen ([int]$MYSQL_PORT)) {
        if (Find-MysqlAuth) {
            Write-Host "  登录     : OK（$($script:MysqlArgs[1])）"
            $db = Get-DbNames
            if ($db.Mangos -ne 'mangos') {
                Write-Host "  库名     : $($db.Realmd), $($db.Mangos), $($db.Characters), $($db.Logs)"
            }
            $creatures = Try-MysqlScalar "SELECT COUNT(*) FROM ``$($db.Mangos)``.creature"
            Report-Item "$($db.Mangos).creature" ($creatures -match '^\d+$' -and [int]$creatures -gt 0) "$creatures 行"
            $realm = Try-MysqlScalar "SELECT CONCAT(name,' ',address,':',port,' builds=',realmbuilds) FROM ``$($db.Realmd)``.realmlist LIMIT 1"
            Report-Item 'realmlist' ([bool]$realm) "$realm"
        } else {
            Report-Item '登录' $false '认证失败，检查 MYSQL_ROOT_PASSWORD'
        }
    }

    Step "安装产物（$PREFIX）"
    Report-Item 'realmd.exe'    (Test-Path "$PREFIX\realmd.exe")
    Report-Item 'mangosd.exe'   (Test-Path "$PREFIX\mangosd.exe")
    Report-Item 'realmd.conf'   (Test-Path "$PREFIX\realmd.conf")
    Report-Item 'mangosd.conf'  (Test-Path "$PREFIX\mangosd.conf")
    Report-Item '提取工具'      (Test-Path "$PREFIX\Extractors\MapExtractor.exe") 'Extractors\*'
    $dbcCount = Count-Files "$DATA_DIR\$CLIENT_BUILD\dbc" '*.dbc'
    Report-Item "dbc ($CLIENT_BUILD)" ($dbcCount -gt 0) "$dbcCount 个"
    $mapCount = Count-Files "$DATA_DIR\maps" '*.map'
    Report-Item 'maps' ($mapCount -gt 0) "$mapCount 个"
    $vmapCount = Count-Files "$DATA_DIR\vmaps" '*'
    Report-Item 'vmaps' ($vmapCount -gt 0) "$vmapCount 个"
    $mmapCount = Count-Files "$DATA_DIR\mmaps" '*.mmap'
    Report-Item 'mmaps' ($mmapCount -gt 0) "$mmapCount 个"

    Step "服务状态"
    $rp = Get-ServerPid "$RUN_DIR\realmd.pid"
    $mp = Get-ServerPid "$RUN_DIR\mangosd.pid"
    $realmdUp = $rp -gt 0
    $mangosdUp = $mp -gt 0
    $realmdPid = if ($realmdUp) { " pid $rp" } else { '' }
    $mangosdPid = if ($mangosdUp) { " pid $mp" } else { '' }
    Report-Item 'realmd' $realmdUp "$realmdPid  端口 $LOGIN_PORT $(if (Test-PortOpen ([int]$LOGIN_PORT)) {'监听中'} else {'未监听'})"
    Report-Item 'mangosd' $mangosdUp "$mangosdPid  端口 $WORLD_PORT $(if (Test-PortOpen ([int]$WORLD_PORT)) {'监听中'} else {'未监听'})"
}

function Cmd-All {
    Cmd-Deps
    Cmd-Build
    Cmd-Db
    Cmd-Config
    if ($env:WOW_CLIENT) {
        Cmd-Extract
    } else {
        Write-Host ""
        Write-Host "未设置 WOW_CLIENT，跳过客户端数据提取。"
    }
    Cmd-Run
}

function Test-Numeric([string]$Value, [string]$Name) {
    if ($Value -notmatch '^\d+$') { Die "$Name 必须是数字。" }
}

function Main {
    if ($PSVersionTable.PSVersion.Major -ge 6 -and -not $IsWindows) {
        Die "这个脚本只适用于 Windows。"
    }
    Test-Numeric $MYSQL_PORT 'MYSQL_PORT'
    Test-Numeric $LOGIN_PORT 'LOGIN_PORT'
    Test-Numeric $WORLD_PORT 'WORLD_PORT'

    $positional = @()
    foreach ($arg in $args) {
        switch -Regex ($arg) {
            '^--reset$'  { $script:RESET_DB = '1'; continue }
            '^--detach$' { $script:DETACH = '1'; continue }
            '^(-h|--help)$' { Show-Usage; exit 0 }
            '^-'         { Die "未知参数: $arg（用 --help 查看用法）" }
            default { $positional += $arg }
        }
    }
    if ($positional.Count -eq 0) {
        Show-Menu
        if ([Console]::IsInputRedirected) {
            Die "请传入命令或 1-9。例如: setup.cmd 1"
        }
        $line = Read-Host "请选择"
        $positional = @($line -split '\s+' | Where-Object { $_ })
    }
    if ($positional.Count -eq 0 -or -not $positional[0]) { Die "请输入命令。" }
    if ($positional.Count -gt 2) { Die "参数过多: $($positional -join ' ')（用 --help 查看用法）" }

    $command = $positional[0]
    $target = if ($positional.Count -gt 1) { $positional[1] } else { '' }
    if ($target -and $target -notin 'realmd','mangosd') {
        Die "未知服务端: $target（可用: realmd mangosd）"
    }
    if ($target -and $command -notin 'stop','restart') {
        Die "只有 stop/restart 支持指定服务端。"
    }

    switch ($command) {
        { $_ -in '1','deps' }   { Cmd-Deps }
        { $_ -in '2','build' }  { Cmd-Build }
        { $_ -in '3','db' }     { Cmd-Db }
        { $_ -in '4','config' } { Cmd-Config }
        { $_ -in '5','run' }    { Cmd-Run }
        { $_ -in '6','start' }  { Cmd-Start }
        { $_ -in '7','restart'} { Cmd-Restart $target }
        { $_ -in '8','stop' }   { Cmd-Stop $target }
        { $_ -in '9','check','doctor' } { Cmd-Check }
        'all'     { Cmd-All }
        { $_ -in 'e','extract' } { Cmd-Extract }
        'status'  { Cmd-Status }
        { $_ -in 'help','-h','--help' } { Show-Usage }
        default   { Die "未知命令: $command。请输入 1-9 或 --help 查看用法。" }
    }
}

Main @args
