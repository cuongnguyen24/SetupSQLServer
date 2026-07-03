param(
    [Parameter(Mandatory = $true)]
    [string]$MediaRoot
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $MediaRoot)) {
    exit 1
}

function Test-Sql2022Setup {
    param([System.IO.FileInfo]$File)

    $text = @(
        $File.FullName,
        $File.VersionInfo.ProductName,
        $File.VersionInfo.FileDescription,
        $File.VersionInfo.ProductVersion,
        $File.VersionInfo.FileVersion
    ) -join " "

    if ($text -match "SQL\s*Server\s*2025|SQLServer2025|MSSQL17|(^|\D)17\.") {
        return $false
    }

    return ($text -match "SQL\s*Server\s*2022|SQLServer2022|MSSQL16|(^|\D)16\.")
}

$setup = Get-ChildItem -LiteralPath $MediaRoot -Recurse -Filter setup.exe -File -ErrorAction SilentlyContinue |
    Where-Object { Test-Sql2022Setup -File $_ } |
    Select-Object -First 1

if ($setup) {
    Write-Output $setup.FullName
    exit 0
}

$iso = Get-ChildItem -LiteralPath $MediaRoot -Recurse -Filter *.iso -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch "2025|SQLServer2025|MSSQL17" } |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if (-not $iso) {
    exit 2
}

$image = Mount-DiskImage -ImagePath $iso.FullName -PassThru
Start-Sleep -Seconds 2

$volume = $image | Get-Volume | Select-Object -First 1
if (-not $volume -or -not $volume.DriveLetter) {
    exit 3
}

$mountedSetup = Join-Path ($volume.DriveLetter + ":\") "setup.exe"
if (-not (Test-Path -LiteralPath $mountedSetup)) {
    exit 4
}

$mountedSetupFile = Get-Item -LiteralPath $mountedSetup
if (-not (Test-Sql2022Setup -File $mountedSetupFile)) {
    exit 5
}

Write-Output $mountedSetup
exit 0
