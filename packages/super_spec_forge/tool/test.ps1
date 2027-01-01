<#
.SYNOPSIS
  Lance les tests de super_spec_forge de façon ciblée, une seule exécution à la fois sur la machine.

.DESCRIPTION
  Sans argument : tests modifiés (git) et tests portant le nom des fichiers lib/ modifiés.
  Attend la fin de tout autre `flutter test` avant de démarrer.

.EXAMPLE
  .\tool\test.ps1 existing_change_tracker,storage_save_failure
.EXAMPLE
  .\tool\test.ps1 -Zone ux,qa
.EXAMPLE
  .\tool\test.ps1 -All
#>
[CmdletBinding(DefaultParameterSetName = 'Changed')]
param(
  # Noms de tests, avec ou sans « test/ » et « _test.dart ».
  [Parameter(ParameterSetName = 'Name', Mandatory, Position = 0)][string[]]$Name,
  # Préfixes de noms de tests : ux, qa, cost, reverse, context_map...
  [Parameter(ParameterSetName = 'Zone', Mandatory)][string[]]$Zone,
  # Suite complète (une fois, avant le commit).
  [Parameter(ParameterSetName = 'All', Mandatory)][switch]$All,
  # Affiche la sélection sans rien lancer.
  [switch]$List,
  # Durée maximale d'attente si d'autres tests tournent (0 = échec immédiat).
  [int]$WaitMinutes = 30
)

$ErrorActionPreference = 'Stop'

function Find-Test([string]$Pattern) {
  @(Get-ChildItem -Path 'test' -Filter '*_test.dart' -Recurse -File |
      Where-Object { $_.Name -like $Pattern } |
      ForEach-Object { (Resolve-Path -Relative $_.FullName) -replace '\\', '/' -replace '^\./', '' })
}

function Get-OtherTestRun {
  @(Get-CimInstance Win32_Process -Filter "Name='dart.exe' OR Name='dartvm.exe'" |
      Where-Object { $_.CommandLine -match 'flutter_tools\.snapshot"?\s+test(\s|$)' })
}

$mutex = $null
$owned = $false
$exitCode = 1
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
  $selected = @()
  switch ($PSCmdlet.ParameterSetName) {
    'Name' {
      foreach ($n in $Name -split ',') {
        $stem = ($n -replace '\\', '/' -split '/')[-1] -replace '(_test)?\.dart$', '' -replace '_test$', ''
        $found = Find-Test "${stem}_test.dart"
        if (-not $found) { throw "Aucun test nommé « $n »." }
        $selected += $found
      }
    }
    'Zone' {
      foreach ($z in $Zone -split ',') {
        $found = Find-Test "${z}*_test.dart"
        if (-not $found) { throw "Aucun test ne commence par « $z »." }
        $selected += $found
      }
    }
    'Changed' {
      $changed = @(git -c core.safecrlf=false diff --name-only --relative HEAD -- lib test) +
        @(git ls-files --others --exclude-standard -- lib test)
      if ($LASTEXITCODE -ne 0) { throw 'Lecture des modifications git impossible.' }
      $unmatched = @()
      foreach ($f in $changed | Where-Object { $_ -like '*.dart' -and (Test-Path $_) }) {
        if ($f -like 'test/*') {
          if ($f -like '*_test.dart') { $selected += $f } else { $unmatched += $f }
          continue
        }
        $stem = [IO.Path]::GetFileNameWithoutExtension($f)
        $found = @(Find-Test "${stem}_test.dart") + @(Find-Test "${stem}_*_test.dart")
        if ($found) { $selected += $found } else { $unmatched += $f }
      }
      if ($unmatched) {
        Write-Warning ("Aucun test du même nom pour ces fichiers ; choisissez-en avec -Name ou -Zone :`n  " +
          ($unmatched -join "`n  "))
      }
    }
  }
  $selected = @($selected | Sort-Object -Unique)

  if (-not $All) {
    if (-not $selected) { throw 'Aucun test sélectionné. Précisez des noms, -Zone ou -All.' }
    Write-Host "$($selected.Count) fichier(s) de test :"
    $selected | ForEach-Object { Write-Host "  $_" }
  } else {
    Write-Host "Suite complète : $((Find-Test '*_test.dart').Count) fichiers de test."
  }
  if ($List) { $exitCode = 0; return }

  # Le mutex sérialise les appels à ce script ; Windows le libère si le processus meurt.
  $mutex = New-Object System.Threading.Mutex($false, 'Local\SurfFile.FlutterTest')
  $deadline = (Get-Date).AddMinutes($WaitMinutes)
  $announced = $false
  while ($true) {
    if (-not $owned) {
      try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
    }
    if ($owned -and -not (Get-OtherTestRun)) { break }
    if ((Get-Date) -ge $deadline) {
      throw "D'autres tests Flutter tournent encore : rien n'a été lancé."
    }
    if (-not $announced) {
      Write-Host "D'autres tests Flutter tournent : attente ($WaitMinutes min au plus)..."
      $announced = $true
    }
    Start-Sleep -Seconds 5
  }

  $flutterArgs = @('test')
  $config = Get-Item '.dart_tool/package_config.json' -ErrorAction SilentlyContinue
  if ($config -and $config.LastWriteTime -ge (Get-Item 'pubspec.yaml').LastWriteTime) {
    $flutterArgs += '--no-pub'
  }
  $watch = [Diagnostics.Stopwatch]::StartNew()
  & flutter @flutterArgs @selected
  $exitCode = $LASTEXITCODE
  Write-Host ('Durée : {0:mm\:ss}' -f $watch.Elapsed)
} catch {
  Write-Host "ERREUR : $($_.Exception.Message)" -ForegroundColor Red
  $exitCode = 1
} finally {
  if ($owned) { $mutex.ReleaseMutex() }
  if ($mutex) { $mutex.Dispose() }
  Pop-Location
}
exit $exitCode
