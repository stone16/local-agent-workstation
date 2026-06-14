param(
  [string]$CatalogPath = "scripts/atoms/catalog.json",
  [string]$StatePath = "install-state.json"
)

$OS = if ($IsWindows) { "windows" } elseif ($IsMacOS) { "macos" } else { "unknown" }
$Architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
$InstallPrefix = if ($OS -eq "windows") { "winget" } elseif ($Architecture -match "arm") { "/opt/homebrew" } else { "/usr/local" }

function Test-AtomPresent {
  param(
    [string]$AtomId,
    [string]$VerifyCommand
  )

  if ($OS -eq "windows") {
    $CommandName = ($VerifyCommand -split "\s+")[0]
    if ($CommandName -eq "python3") {
      $CommandName = "py"
    }
    $Resolved = where.exe $CommandName 2>$null
    if ($LASTEXITCODE -eq 0 -and $Resolved) {
      return @{ Present = $true; Version = "$CommandName present via where.exe"; Evidence = $VerifyCommand }
    }
    return @{ Present = $false; Version = $null; Evidence = $VerifyCommand }
  }

  try {
    $Output = bash -lc $VerifyCommand 2>$null
    if ($LASTEXITCODE -eq 0) {
      $FirstLine = ($Output | Select-Object -First 1)
      if ([string]::IsNullOrWhiteSpace([string]$FirstLine)) {
        $FirstLine = "present"
      }
      return @{ Present = $true; Version = [string]$FirstLine; Evidence = $VerifyCommand }
    }
  } catch {
  }

  return @{ Present = $false; Version = $null; Evidence = $VerifyCommand }
}

if (-not (Test-Path -LiteralPath $CatalogPath)) {
  Write-Error "catalog not found: $CatalogPath"
  exit 1
}

$Catalog = Get-Content -LiteralPath $CatalogPath -Raw | ConvertFrom-Json
$State = @()
$Installed = @()
$Missing = @()

foreach ($Atom in $Catalog) {
  $Probe = Test-AtomPresent -AtomId $Atom.id -VerifyCommand $Atom.verify_cmd
  $Status = if ($Probe.Present) { "detected-only" } else { "unseen" }
  $Record = [ordered]@{
    id = $Atom.id
    label = $Atom.label
    required = $Atom.required
    category = $Atom.category
    status = $Status
    decision = $null
    detected_version = $Probe.Version
    evidence = $Probe.Evidence
    error = $null
    updated_at = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
  }
  $State += [pscustomobject]$Record

  if ($Probe.Present) {
    $Installed += "$($Atom.id): $($Probe.Version)"
  } else {
    $Missing += "$($Atom.id): unseen"
  }
}

$State | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $StatePath -Encoding UTF8

Write-Output "OS: $OS"
Write-Output "Architecture: $Architecture"
Write-Output "Install prefix: $InstallPrefix"
Write-Output "Installed versions:"
$Installed | ForEach-Object { Write-Output "- $_" }
Write-Output "Missing:"
$Missing | ForEach-Object { Write-Output "- $_" }
Write-Output "Suggested install order:"
$Catalog | ForEach-Object { Write-Output "- $($_.id): $InstallPrefix" }

exit 0
