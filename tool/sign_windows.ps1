param(
  [Parameter(Mandatory = $true)]
  [string]$Path,
  [Parameter(Mandatory = $true)]
  [string]$CertificatePath,
  [Parameter(Mandatory = $true)]
  [string]$CertificatePassword,
  [string]$TimestampUrl = 'https://timestamp.digicert.com'
)

$ErrorActionPreference = 'Stop'
$signtool = Get-Command signtool.exe -ErrorAction SilentlyContinue
if (-not $signtool) {
  $candidates = @()
  foreach ($kitsRoot in @(
    'C:\Program Files (x86)\Windows Kits\10\bin',
    'C:\Program Files\Windows Kits\10\bin'
  )) {
    if (Test-Path $kitsRoot) {
      $versioned = Get-ChildItem -Path $kitsRoot -Directory -Filter '10.0.*' -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending |
        ForEach-Object { Join-Path $_.FullName 'x64\signtool.exe' }
      $candidates += $versioned
      $candidates += (Join-Path $kitsRoot 'x64\signtool.exe')
    }
  }
  $signtool = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $signtool) {
  throw 'signtool.exe was not found.'
}

$signArgs = @('sign', '/fd', 'SHA256', '/a', '/f', $CertificatePath, '/p', $CertificatePassword)
if ($TimestampUrl.Trim()) {
  $signArgs += @('/tr', $TimestampUrl.Trim(), '/td', 'SHA256')
}
$signArgs += $Path

& $signtool @signArgs
if ($LASTEXITCODE -ne 0) {
  throw "signtool failed with exit code $LASTEXITCODE"
}

& $signtool verify /pa $Path
if ($LASTEXITCODE -ne 0) {
  throw "Signature verification failed with exit code $LASTEXITCODE"
}
