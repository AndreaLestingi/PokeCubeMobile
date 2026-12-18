[CmdletBinding()]
param([switch]$Execute)
$ErrorActionPreference = 'Stop'
if ($Execute) { throw 'BLOCKED: no verified build or simulator. Follow docs/DEVELOPMENT.md; this script never connects.' }
Write-Output 'PLAN ONLY: select an available simulator UUID on the approved Mac:'
Write-Output 'xcrun simctl list devices available'
Write-Output 'xcodebuild -project HelloP0.xcodeproj -scheme HelloP0 -destination "platform=iOS Simulator,id=UUID" -derivedDataPath evidence/build -resultBundlePath evidence/TestResults.xcresult CODE_SIGNING_ALLOWED=NO test'
Write-Output 'Launch/log/screenshot commands and prerequisites: docs/DEVELOPMENT.md'
