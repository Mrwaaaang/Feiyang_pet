# Run as Administrator. Opens TCP 8787 for Private/Domain networks only.
param(
    [int]$Port = 8787,
    [string]$RuleName = 'Feiyang Update Server'
)
$principal = New-Object Security.Principal.WindowsPrincipal(
    [Security.Principal.WindowsIdentity]::GetCurrent()
)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'This script must be run from an Administrator PowerShell.' -ForegroundColor Red
    exit 1
}
try {
    Get-NetFirewallRule -DisplayName $RuleName -ErrorAction SilentlyContinue |
        Remove-NetFirewallRule -ErrorAction SilentlyContinue
    New-NetFirewallRule `
        -DisplayName $RuleName `
        -Direction Inbound `
        -Action Allow `
        -Protocol TCP `
        -LocalPort $Port `
        -Profile Private,Domain `
        -ErrorAction Stop | Out-Null
    Write-Host "Firewall rule ready: TCP $Port for Private/Domain networks." -ForegroundColor Green
} catch {
    Write-Host "Failed to create firewall rule: $($_.Exception.Message)" -ForegroundColor Red
    exit 2
}
