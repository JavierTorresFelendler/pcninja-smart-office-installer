param([string]$ReleaseTag)

$ErrorActionPreference = 'Stop'
$api = 'https://api.github.com/repos/JavierTorresFelendler/pcninja-smart-office-installer'
if (-not $ReleaseTag) {
    $ReleaseTag = (Invoke-RestMethod -Uri "$api/releases/latest").tag_name
}

# Read the live stable manifest through the same endpoint as the updater.
$manifest = Invoke-RestMethod -Uri "$api/contents/public-release/update-manifest.json?ref=main" -Headers @{
    Accept = 'application/vnd.github.raw+json'
}
if ($manifest -is [string]) { $manifest = $manifest | ConvertFrom-Json }
if ($manifest.channel -cne 'stable' -or $manifest.publicLabel -cne $ReleaseTag) {
    throw "Stable manifest label '$($manifest.publicLabel)' does not match release '$ReleaseTag'."
}
if ($manifest.version -notmatch '^\d+\.\d+\.\d+\.\d+$' -or $manifest.portable.sha256 -notmatch '^[a-fA-F0-9]{64}$') {
    throw 'The manifest must specify a four-part version and a SHA-256 digest.'
}
$downloadUrl = [uri]$manifest.portable.url
if ($downloadUrl.Scheme -ne 'https' -or $downloadUrl.Host -ne 'github.com') {
    throw "Expected an HTTPS GitHub release asset URL."
}
$tempFile = [IO.Path]::GetTempFileName()
try {
    Invoke-WebRequest -Uri $downloadUrl -OutFile $tempFile -UseBasicParsing
    $digest = (Get-FileHash -LiteralPath $tempFile -Algorithm SHA256).Hash
    if ($digest -ne $manifest.portable.sha256) {
        throw "SHA-256 mismatch. Expected $($manifest.portable.sha256), downloaded $digest."
    }
    $info = [Diagnostics.FileVersionInfo]::GetVersionInfo($tempFile)
    if ($info.FileVersion -cne $manifest.version -or $info.ProductVersion -cne $manifest.version) {
        throw "Version mismatch. Expected $($manifest.version), file $($info.FileVersion), product $($info.ProductVersion)."
    }
    Write-Output "Verified $ReleaseTag | FileVersion $($info.FileVersion) | ProductVersion $($info.ProductVersion) | SHA-256 $digest"
}
finally {
    Remove-Item -LiteralPath $tempFile -Force
}
