[CmdletBinding()]
param([switch]$Execute)
$ErrorActionPreference = 'Stop'
if ($Execute) { throw 'BLOCKED: no approved hosted Mac/project/toolchain. Follow docs/DEVELOPMENT.md; this script never connects.' }
Write-Output 'PLAN ONLY: on approved macOS, from the HelloP0 project directory:'
Write-Output 'xcodebuild -version'
Write-Output 'xcrun --sdk iphonesimulator --show-sdk-version'
Write-Output 'xcodebuild -project HelloP0.xcodeproj -scheme HelloP0 -sdk iphonesimulator -configuration Debug -derivedDataPath evidence/build CODE_SIGNING_ALLOWED=NO build'
