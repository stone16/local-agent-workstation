param(
  [string]$StatePath = "install-state.json"
)

$FinalStatuses = @("installed", "already-present", "declined", "decide-later", "failed", "explained")
$BlockingStatuses = @("unseen", "detected-only", "installing")

function Get-AtomField {
  param(
    [object]$Atom,
    [string]$Name,
    [object]$Default = $null
  )

  if ($null -eq $Atom.PSObject.Properties[$Name]) {
    return $Default
  }
  return $Atom.PSObject.Properties[$Name].Value
}

if (-not (Test-Path -LiteralPath $StatePath)) {
  Write-Error "state file not found: $StatePath"
  exit 1
}

try {
  $State = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
} catch {
  Write-Error "state file must contain valid JSON array: $StatePath"
  exit 1
}

if ($null -eq $State -or -not ($State -is [System.Array])) {
  Write-Error "state file must contain valid JSON array: $StatePath"
  exit 1
}

$Blockers = @()
foreach ($Atom in $State) {
  $AtomId = Get-AtomField -Atom $Atom -Name "id" -Default "<unknown>"
  $HasStatus = $null -ne $Atom.PSObject.Properties["status"]
  $Status = Get-AtomField -Atom $Atom -Name "status" -Default $null

  if (-not $HasStatus -or [string]::IsNullOrWhiteSpace([string]$Status)) {
    $Blockers += "$AtomId missing status"
    continue
  }

  if ($BlockingStatuses -contains $Status) {
    $Blockers += "$AtomId status=$Status"
    continue
  }

  if (-not ($FinalStatuses -contains $Status)) {
    $Blockers += "$AtomId unknown status=$Status"
  }
}

if ($Blockers.Count -gt 0) {
  Write-Output "blocking atoms:"
  $Blockers | ForEach-Object { Write-Output $_ }
  exit 1
}

Write-Output "Atom | Required | User saw it | Decision | Evidence"
Write-Output "--- | --- | --- | --- | ---"
foreach ($Atom in $State) {
  $AtomId = Get-AtomField -Atom $Atom -Name "id" -Default "<unknown>"
  $RequiredValue = Get-AtomField -Atom $Atom -Name "required" -Default $false
  $Required = if ($RequiredValue -eq $true) { "yes" } else { "no" }
  $Status = Get-AtomField -Atom $Atom -Name "status" -Default ""
  $Decision = Get-AtomField -Atom $Atom -Name "decision" -Default $Status
  if ([string]::IsNullOrWhiteSpace([string]$Decision)) {
    $Decision = $Status
  }
  $Evidence = Get-AtomField -Atom $Atom -Name "evidence" -Default ""
  if ([string]::IsNullOrWhiteSpace([string]$Evidence)) {
    $Evidence = Get-AtomField -Atom $Atom -Name "detected_version" -Default ""
  }
  if ([string]::IsNullOrWhiteSpace([string]$Evidence)) {
    $Evidence = Get-AtomField -Atom $Atom -Name "error" -Default ""
  }

  Write-Output "$AtomId | $Required | yes | $Decision | $Evidence"
}

exit 0
