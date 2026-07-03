param(
    [Parameter(Mandatory = $true)]
    [string]$InstanceName,

    [string]$LogPath = ""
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

function Remove-RegistryPathIfExists {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        Write-SetupLog "Skip missing registry path: $Path"
        return
    }

    Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
    Write-SetupLog "Removed registry path: $Path"
}

function Remove-RegistryValueIfExists {
    param(
        [string]$Path,
        [string]$Name
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        Write-SetupLog "Skip missing registry key: $Path"
        return
    }

    $item = Get-ItemProperty -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($null -eq $item -or $null -eq $item.PSObject.Properties[$Name]) {
        Write-SetupLog "Skip missing registry value: $Path :: $Name"
        return
    }

    Remove-ItemProperty -LiteralPath $Path -Name $Name -Force -ErrorAction Stop
    Write-SetupLog "Removed registry value: $Path :: $Name"
}

$sqlServiceName = if ($InstanceName -eq "MSSQLSERVER") { "MSSQLSERVER" } else { "MSSQL`$$InstanceName" }
$agentServiceName = if ($InstanceName -eq "MSSQLSERVER") { "SQLSERVERAGENT" } else { "SQLAgent`$$InstanceName" }
$instanceNamesPath = "HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL"
$instanceMap = Get-ItemProperty -LiteralPath $instanceNamesPath -ErrorAction SilentlyContinue
$instanceId = if ($instanceMap) { $instanceMap.$InstanceName } else { $null }

Write-SetupLog "Cleanup SQL residue for instance: $InstanceName"
Write-SetupLog "Resolved instance id: $instanceId"

Remove-RegistryPathIfExists -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$sqlServiceName"
Remove-RegistryPathIfExists -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$agentServiceName"

if (-not [string]::IsNullOrWhiteSpace($instanceId)) {
    Remove-RegistryPathIfExists -Path "HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server\$instanceId"
}

Remove-RegistryValueIfExists -Path $instanceNamesPath -Name $InstanceName

Write-SetupLog "SQL residue cleanup completed."
