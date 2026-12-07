param(
  [Parameter(Mandatory = $true)]
  [string]$Version,
  [Parameter(Mandatory = $true)]
  [string]$DownloadUrl,
  [Parameter(Mandatory = $true)]
  [string]$InstallerPath,
  [Parameter(Mandatory = $true)]
  [string]$OutputPath,
  [string]$Notes = ''
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $InstallerPath)) {
  throw "Installer not found: $InstallerPath"
}
$hash = (Get-FileHash -Algorithm SHA256 -Path $InstallerPath).Hash.ToLowerInvariant()
$manifest = [ordered]@{
  version = $Version
  downloadUrl = $DownloadUrl
  sha256 = $hash
  notes = $Notes
}
$resolvedOutput = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$parent = Split-Path -Parent $resolvedOutput
if ($parent) {
  New-Item -ItemType Directory -Force -Path $parent | Out-Null
}
$json = ($manifest | ConvertTo-Json -Depth 4) + "`n"
[System.IO.File]::WriteAllText(
  $resolvedOutput,
  $json,
  [System.Text.UTF8Encoding]::new($false)
)
