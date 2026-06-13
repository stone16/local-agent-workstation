param(
  [switch]$DryRun,
  [string]$CatalogPath = "scripts/atoms/catalog.json",
  [string]$StatePath = "install-state.json",
  [string]$DecisionsPath
)

$InstallPriority = @("winget", "official installer", "PowerShell installer", "npm fallback")
$SafeLinkPriority = @("junction", "copy", "no symlink by default")
$WingetIds = @{
  git = "Git.Git"
  github_cli = "GitHub.cli"
  node_lts = "OpenJS.NodeJS.LTS"
  python3 = "Python.Python.3"
  ripgrep = "BurntSushi.ripgrep.MSVC"
  fd = "sharkdp.fd"
  jq = "jqlang.jq"
  pandoc = "JohnMacFarlane.Pandoc"
  vscode = "Microsoft.VisualStudioCode"
}

function Get-Decision {
  param([object]$Decisions, [string]$AtomId)
  if ($null -ne $Decisions.PSObject.Properties[$AtomId]) {
    return [string]$Decisions.PSObject.Properties[$AtomId].Value
  }
  return "later"
}

function Get-WindowsInstallCommand {
  param([object]$Atom)
  if ($Atom.windows_strategy -match "manual-step") {
    return "manual-step $($Atom.windows_strategy)"
  }
  if (($Atom.windows_strategy -match "winget") -and $WingetIds.ContainsKey($Atom.id)) {
    return "winget install --id $($WingetIds[$Atom.id])"
  }
  if ($Atom.windows_strategy -match "PowerShell") {
    return "manual-step PowerShell installer for $($Atom.id)"
  }
  if ($Atom.windows_strategy -match "npm") {
    return "manual-step npm fallback for $($Atom.id)"
  }
  return "manual-step official installer for $($Atom.id)"
}

function New-StateRecord {
  param([object]$Atom, [string]$Status, [string]$Decision, [string]$Evidence)
  [pscustomobject][ordered]@{
    id = $Atom.id
    label = $Atom.label
    required = $Atom.required
    category = $Atom.category
    status = $Status
    decision = $Decision
    detected_version = $null
    evidence = $Evidence
    error = $null
    updated_at = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
  }
}

if (-not $DecisionsPath) {
  Write-Error "--decisions is required"
  exit 1
}

$Catalog = Get-Content -LiteralPath $CatalogPath -Raw | ConvertFrom-Json
$Decisions = Get-Content -LiteralPath $DecisionsPath -Raw | ConvertFrom-Json
$State = @()

Write-Output "Windows bootstrap priority: $($InstallPriority -join ' -> ')"
Write-Output "Safe link stance: $($SafeLinkPriority -join ' -> ')"

foreach ($Atom in $Catalog) {
  $Decision = Get-Decision -Decisions $Decisions -AtomId $Atom.id
  $Command = Get-WindowsInstallCommand -Atom $Atom
  Write-Output "Atom: $($Atom.id)"
  Write-Output "Decision: $Decision"

  switch ($Decision) {
    "keep" { $State += New-StateRecord -Atom $Atom -Status "already-present" -Decision "keep" -Evidence "where.exe / detected-only" }
    "install" {
      Write-Output "PLAN: $Command"
      if ($DryRun) {
        $State += New-StateRecord -Atom $Atom -Status "decide-later" -Decision "install" -Evidence "dry-run plan: $Command"
      } else {
        $State += New-StateRecord -Atom $Atom -Status "explained" -Decision "install" -Evidence "manual execution required: $Command"
      }
    }
    "decline" { $State += New-StateRecord -Atom $Atom -Status "declined" -Decision "decline" -Evidence "user choice" }
    "later" { $State += New-StateRecord -Atom $Atom -Status "decide-later" -Decision "later" -Evidence "user choice" }
    "manual-step" { $State += New-StateRecord -Atom $Atom -Status "explained" -Decision "manual-step" -Evidence $Command }
    "explain" { $State += New-StateRecord -Atom $Atom -Status "explained" -Decision "explain" -Evidence $Command }
    default {
      Write-Error "unknown decision for $($Atom.id): $Decision"
      exit 1
    }
  }
}

$State | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $StatePath -Encoding UTF8
exit 0
