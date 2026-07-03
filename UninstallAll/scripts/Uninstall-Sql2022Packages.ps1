param(
    [string]$LogPath = "",
    [switch]$IncludeDrivers,
    [switch]$ListOnly
)

$ErrorActionPreference = "Stop"

function Write-SetupLog {
    param([string]$Message)

    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message"
    Write-Host $line

    if (-not [string]::IsNullOrWhiteSpace($LogPath)) {
        Add-Content -LiteralPath $LogPath -Value $line
    }
}

function Get-UninstallEntries {
    $roots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )

    Get-ItemProperty -Path $roots -ErrorAction SilentlyContinue |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_.DisplayName) } |
        ForEach-Object {
            $productCode = $null
            if ($_.PSChildName -match "^\{[0-9A-Fa-f-]{36}\}$") {
                $productCode = $_.PSChildName
            }
            elseif ($_.UninstallString -match "\{[0-9A-Fa-f-]{36}\}") {
                $productCode = $Matches[0]
            }

            [pscustomobject]@{
                DisplayName = $_.DisplayName
                DisplayVersion = $_.DisplayVersion
                ProductCode = $productCode
                UninstallString = $_.UninstallString
                QuietUninstallString = $_.QuietUninstallString
                RegistryPath = $_.PSPath
            }
        }
}

function Test-IsSql2022RemovalTarget {
    param([object]$Entry)

    $name = $Entry.DisplayName
    if ($name -notmatch "SQL Server 2022") {
        return $false
    }

    if (-not $IncludeDrivers -and $name -match "ODBC Driver|OLE DB Driver") {
        return $false
    }

    return $true
}

function Get-RemovalPriority {
    param([string]$DisplayName)

    switch -Regex ($DisplayName) {
        "Database Engine Services" { return 10 }
        "Microsoft SQL Server 2022 \(64-bit\)" { return 20 }
        "Browser for SQL Server 2022" { return 30 }
        "VSS Writer for SQL Server 2022" { return 40 }
        "Database Engine Shared" { return 50 }
        "XEvent|Shared Management Objects|Connection Info|Common Files|DMF|SQL Diagnostics|Batch Parser|Repository" { return 60 }
        "Setup \(English\)" { return 90 }
        default { return 70 }
    }
}

function Invoke-MsiexecUninstall {
    param(
        [string]$ProductCode,
        [string]$DisplayName,
        [string]$MsiLogPath = ""
    )

    if ([string]::IsNullOrWhiteSpace($ProductCode)) {
        Write-SetupLog "[WARN] Skip MSI uninstall because ProductCode is missing: $DisplayName"
        return 999
    }

    $arguments = "/x $ProductCode /qn /norestart"
    if (-not [string]::IsNullOrWhiteSpace($MsiLogPath)) {
        $arguments = "$arguments /l*v `"$MsiLogPath`""
    }

    Write-SetupLog "[INFO] Uninstall MSI: $DisplayName"
    Write-SetupLog "[INFO] msiexec.exe $arguments"

    $process = Start-Process -FilePath "msiexec.exe" -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
    Write-SetupLog "[INFO] ExitCode=$($process.ExitCode): $DisplayName"
    return $process.ExitCode
}

function Split-UninstallCommand {
    param([string]$CommandLine)

    if ([string]::IsNullOrWhiteSpace($CommandLine)) {
        return $null
    }

    $command = $CommandLine.Trim()
    if ($command.StartsWith('"')) {
        $endQuote = $command.IndexOf('"', 1)
        if ($endQuote -lt 1) {
            return $null
        }

        return [pscustomobject]@{
            FilePath = $command.Substring(1, $endQuote - 1)
            Arguments = $command.Substring($endQuote + 1).Trim()
        }
    }

    $firstSpace = $command.IndexOf(" ")
    if ($firstSpace -lt 0) {
        return [pscustomobject]@{
            FilePath = $command
            Arguments = ""
        }
    }

    return [pscustomobject]@{
        FilePath = $command.Substring(0, $firstSpace)
        Arguments = $command.Substring($firstSpace + 1).Trim()
    }
}

function Invoke-UninstallString {
    param(
        [string]$CommandLine,
        [string]$DisplayName
    )

    $command = Split-UninstallCommand -CommandLine $CommandLine
    if ($null -eq $command -or [string]::IsNullOrWhiteSpace($command.FilePath)) {
        Write-SetupLog "[WARN] Skip uninstall string because command is empty: $DisplayName"
        return 0
    }

    $filePath = $command.FilePath
    $arguments = $command.Arguments

    if ($filePath -match "(?i)msiexec(\.exe)?$") {
        $arguments = $arguments -replace "(?i)/I\s*", "/x "
        $arguments = $arguments -replace "(?i)/X\s*", "/x "
        if ($arguments -notmatch "(?i)(/q|/quiet|/qn)") {
            $arguments = "$arguments /qn"
        }
        if ($arguments -notmatch "(?i)/norestart") {
            $arguments = "$arguments /norestart"
        }
    }
    elseif ($arguments -notmatch "(?i)(/quiet|/q|/qn|--quiet)") {
        $arguments = "$arguments /quiet /norestart"
    }

    Write-SetupLog "[INFO] Run uninstall string: $DisplayName"
    Write-SetupLog "[INFO] $filePath $arguments"

    $process = Start-Process -FilePath $filePath -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
    Write-SetupLog "[INFO] ExitCode=$($process.ExitCode): $DisplayName"
    return $process.ExitCode
}

$knownProductCodes = @(
    [pscustomobject]@{
        DisplayName = "SQL Server 2022 Database Engine Services"
        ProductCode = "{6621C765-569C-4D46-A8E9-C69A47971357}"
    },
    [pscustomobject]@{
        DisplayName = "SQL Server 2022 Database Engine Shared"
        ProductCode = "{D6E82158-05B9-4A18-A624-EA135BC77766}"
    }
)

Write-SetupLog "Start deep uninstall for SQL Server 2022 packages"

$entries = @(Get-UninstallEntries | Where-Object { Test-IsSql2022RemovalTarget -Entry $_ })
$targets = @()

foreach ($entry in $entries) {
    $targets += [pscustomobject]@{
        DisplayName = $entry.DisplayName
        DisplayVersion = $entry.DisplayVersion
        ProductCode = $entry.ProductCode
        QuietUninstallString = $entry.QuietUninstallString
        UninstallString = $entry.UninstallString
        Priority = Get-RemovalPriority -DisplayName $entry.DisplayName
        Source = "Registry"
    }
}

foreach ($known in $knownProductCodes) {
    if (-not ($targets | Where-Object { $_.ProductCode -eq $known.ProductCode })) {
        $targets += [pscustomobject]@{
            DisplayName = $known.DisplayName
            DisplayVersion = ""
            ProductCode = $known.ProductCode
            QuietUninstallString = ""
            UninstallString = ""
            Priority = Get-RemovalPriority -DisplayName $known.DisplayName
            Source = "KnownProductCode"
        }
    }
}

$targets = @($targets | Sort-Object Priority, DisplayName -Unique)
if ($targets.Count -eq 0) {
    Write-SetupLog "[SKIP] No SQL Server 2022 uninstall packages found"
    exit 0
}

if ($ListOnly) {
    Write-SetupLog "SQL Server 2022 uninstall targets:"
    foreach ($target in $targets) {
        Write-SetupLog ("TARGET Priority={0} ProductCode={1} Name={2} Version={3} Source={4}" -f $target.Priority, $target.ProductCode, $target.DisplayName, $target.DisplayVersion, $target.Source)
    }
    exit 0
}

$needRestart = $false
$hadWarning = $false

foreach ($target in $targets) {
    $safeLogName = ($target.DisplayName -replace '[\\/:*?"<>|]', "_").Trim()
    $msiLogPath = if (-not [string]::IsNullOrWhiteSpace($LogPath)) {
        Join-Path (Split-Path -Parent $LogPath) ("msi_uninstall_{0}.log" -f $safeLogName)
    } else {
        ""
    }

    $targetLabel = "$($target.DisplayName) $($target.DisplayVersion) [$($target.Source)]"
    $exitCode = Invoke-MsiexecUninstall -ProductCode $target.ProductCode -DisplayName $targetLabel -MsiLogPath $msiLogPath

    if ($exitCode -notin @(0, 3010, 1605)) {
        $fallbackCommand = if (-not [string]::IsNullOrWhiteSpace($target.QuietUninstallString)) {
            $target.QuietUninstallString
        } else {
            $target.UninstallString
        }

        if (-not [string]::IsNullOrWhiteSpace($fallbackCommand)) {
            Write-SetupLog "[INFO] MSI uninstall failed; trying registry uninstall command for $($target.DisplayName)"
            $exitCode = Invoke-UninstallString -CommandLine $fallbackCommand -DisplayName $targetLabel
        }
    }

    switch ($exitCode) {
        0 { }
        3010 { $needRestart = $true }
        1605 { Write-SetupLog "[SKIP] Product not installed anymore: $($target.DisplayName)" }
        default {
            $hadWarning = $true
            Write-SetupLog "[WARN] Uninstall may have failed. ExitCode=$exitCode Target=$($target.DisplayName)"
        }
    }
}

if ($needRestart) {
    Write-SetupLog "SQL Server 2022 package uninstall completed; restart is required."
    exit 3010
}

if ($hadWarning) {
    Write-SetupLog "SQL Server 2022 package uninstall completed with warnings."
    exit 2
}

Write-SetupLog "SQL Server 2022 package uninstall completed."
exit 0
