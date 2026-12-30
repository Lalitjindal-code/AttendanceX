# Run after both Android release builds. Does not install or publish artifacts.
[CmdletBinding()]
param(
    [string]$Sdk = $env:ANDROID_HOME,
    [string]$BuildTools = '36.0.0'
)
$ErrorActionPreference = 'Stop'
if (!$Sdk) { $Sdk = $env:ANDROID_SDK_ROOT }
if (!$Sdk) { $Sdk = Join-Path $env:LOCALAPPDATA 'Android/sdk' }
$tools = Join-Path $Sdk "build-tools/$BuildTools"
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $apk = (Resolve-Path 'build/app/outputs/flutter-apk/app-release.apk').Path
    $aab = (Resolve-Path 'build/app/outputs/bundle/release/app-release.aab').Path
    $versionLine = (Select-String -Path pubspec.yaml -Pattern '^version: (\d+\.\d+\.\d+)\+(\d+)\s*$').Matches
    if (!$versionLine) { throw 'Expected a version and build number in pubspec.yaml' }
    $version = $versionLine.Groups[1].Value
    $code = $versionLine.Groups[2].Value
    $manifest = & "$tools/aapt.exe" dump badging $apk
    if ($LASTEXITCODE -ne 0 -or !$manifest -or
        !$manifest[0].Contains("name='com.lalitjindal.attendify'") -or
        !$manifest[0].Contains("versionName='$version'") -or
        !$manifest[0].Contains("versionCode='$code'") -or
        ($manifest -match '^application-debuggable')) {
        throw 'APK identity, build number or debug flag failed validation'
    }
    $manifest | Select-String '^(package:|sdkVersion:|targetSdkVersion:|native-code:)'
    $result = & java -jar "$tools/lib/apksigner.jar" verify --print-certs $apk
    if ($LASTEXITCODE -ne 0 -or !$result -or ($result -match 'CN=Android Debug')) {
        throw 'APK release signature failed'
    }
    $fingerprint = ($result | Select-String '^Signer #1 certificate SHA-256 digest: ([a-fA-F0-9]{64})$').Matches.Groups[1].Value
    if (!$fingerprint) { throw 'Could not read APK signing certificate' }
    & "$tools/zipalign.exe" -c -P 16 4 $apk
    if ($LASTEXITCODE -ne 0) { throw 'APK ZIP alignment failed' }
    & java tool/VerifyRelease.java $aab $apk $fingerprint
    if ($LASTEXITCODE -ne 0) { throw 'Bundle or native library verification failed' }
    Get-FileHash -Algorithm SHA256 -Path $apk,$aab | Format-List Path,Hash
} finally {
    Pop-Location
}
