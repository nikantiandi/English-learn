param(
  [Parameter(Mandatory = $true)]
  [string]$Path,
  [Parameter(Mandatory = $true)]
  [string]$CertificatePath,
  [Parameter(Mandatory = $true)]
  [string]$CertificatePassword,
  [string]$TimestampUrl = 'http://timestamp.digicert.com'
)

$ErrorActionPreference = 'Stop'
$signtool = Get-Command signtool.exe -ErrorAction SilentlyContinue
if (-not $signtool) {
  $candidates = @(
    'C:\Program Files (x86)\Windows Kits\10\bin\x64\signtool.exe',
    'C:\Program Files\Windows Kits\10\bin\x64\signtool.exe'
  )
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
