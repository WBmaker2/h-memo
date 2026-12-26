[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [string]$ApplicationBinary,

  [Parameter(Mandatory = $true)]
  [string]$BundleDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$targets = [System.Collections.Generic.List[string]]::new()
$applicationPath = (Resolve-Path -LiteralPath $ApplicationBinary -ErrorAction Stop).Path
$targets.Add($applicationPath)

$bundleFiles = @(Get-ChildItem -LiteralPath $BundleDir -File -Recurse |
  Where-Object { $_.Extension.ToLowerInvariant() -in @(".exe", ".msi") }
)

foreach ($file in $bundleFiles) {
  $targets.Add($file.FullName)
}

$uniqueTargets = @($targets | Sort-Object -Unique)
$msiTargets = @($bundleFiles | Where-Object { $_.Extension.ToLowerInvariant() -eq ".msi" })
$nsisTargets = @(
  $bundleFiles |
    Where-Object {
      $_.Extension.ToLowerInvariant() -eq ".exe" -and
      $_.FullName -match "[\\/]nsis[\\/]"
    }
)

if ($msiTargets.Count -eq 0 -or $nsisTargets.Count -eq 0) {
  throw "Expected at least one MSI and one NSIS installer in $BundleDir."
}

$invalidTargets = [System.Collections.Generic.List[string]]::new()
foreach ($target in $uniqueTargets) {
  $signature = Get-AuthenticodeSignature -FilePath $target
  $fileName = Split-Path -Path $target -Leaf

  if ($signature.Status -ne "Valid") {
    $statusMessage = "No signature status message."
    if ($signature.StatusMessage) {
      $statusMessage = $signature.StatusMessage
    }
    $invalidTargets.Add("$($fileName): $($signature.Status) - $statusMessage")
    continue
  }

  $signer = "unknown signer"
  if ($signature.SignerCertificate) {
    $signer = $signature.SignerCertificate.Subject
  }
  Write-Host "[valid] $fileName - $signer"
}

if ($invalidTargets.Count -gt 0) {
  Write-Error "Windows Authenticode verification failed:"
  $invalidTargets | ForEach-Object { Write-Error "  $_" }
  throw "One or more Windows release targets are not validly signed."
}

Write-Host "Verified $($uniqueTargets.Count) Windows release targets with valid Authenticode signatures."
