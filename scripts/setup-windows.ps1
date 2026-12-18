[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Write-Output "PowerShell=$($PSVersionTable.PSVersion) Architecture=$([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture)"
foreach ($name in @('swift','clang','ssh','xcodebuild')) {
    $tool = Get-Command $name -ErrorAction SilentlyContinue
    if ($tool) { Write-Output "$name=$($tool.Source)" } else { Write-Output "$name=MISSING" }
}
Write-Output 'Audit only: nothing installed or configured. iOS requires an approved hosted Mac.'
