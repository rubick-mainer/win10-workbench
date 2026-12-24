#Requires -Version 5.1
# Tests only use temporary files and simulated desktop/WinGet operations.
param([string]$ScriptPath = (Join-Path $PSScriptRoot 'Install-Win10Workbench.ps1'))
$ErrorActionPreference = 'Stop'
function Assert-True($ok, $description) { if (-not $ok) { throw "FAILED: $description" } }
$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $ScriptPath), [ref]$tokens, [ref]$errors)
Assert-True (-not $errors) "$errors"
Assert-True ((& $ScriptPath -Mode Preview -Profile Aurora) -match 'Wallpaper Manager') 'preview'
Assert-True (-not ((& $ScriptPath -Mode Preview -ThemeOnly) -match 'WinGet')) 'theme only'
. $ScriptPath -Mode Preview | Out-Null
$root = Join-Path ([IO.Path]::GetTempPath()) "aurora test $([guid]::NewGuid())"
$stateDirectory = Join-Path $root 'backups'
$seelenRoot = Join-Path $root 'Seelen'
$settingsFile = Join-Path $seelenRoot 'settings.json'
$themeId = '@win10-workbench/aurora-glass'
$barPath = 'data/seelen-fancy-toolbar/state.yml'
$uiPaths = @('settings.json', $barPath) + @((Get-ProfileFiles).Keys | Where-Object { $_ -like 'themes/*' })
$uiBackup = Join-Path $stateDirectory 'seelen-original'
$toolbar = Join-Path $seelenRoot $barPath
$script:live = $false
$script:failedStart = $false
$script:stuck = $false
function Start-Sleep {}
function Get-SeelenProcess { if ($script:live) { return 'live' } }
function Get-SeelenBinary { return 'mock-cli' }
function Start-Seelen { $script:live = -not $script:failedStart }
function Start-Process($FilePath, $ArgumentList, [switch]$PassThru, [switch]$NoNewWindow) {
    if ($ArgumentList -eq 'quit' -and -not $script:stuck) { $script:live = $false }
    $p = [pscustomobject]@{ExitCode=0}
    Add-Member -InputObject $p -MemberType ScriptMethod -Name WaitForExit -Value { return $true }
    return $p
}
try {
    $old = '{"language":"ru","activeThemes":["@default/theme","@custom/old"],"byWidget":{"@seelen/wallpaper-manager":{"enabled":true,"interval":196},"@other/custom":{"enabled":true}},"untouched":["xyz"]}'
    Write-TextFile $settingsFile $old
    Write-TextFile $toolbar 'old bar'
    $script:live = $true
    $script:stuck = $true
    try { Install-AuroraTheme; throw 'unexpected success' } catch { Assert-True ($_.Exception.Message -like '*still running*') 'busy process refusal' }
    Assert-True ([IO.File]::ReadAllText($settingsFile) -ceq $old) 'no write when busy'
    $script:stuck = $false
    Install-AuroraTheme
    $config = Get-CurrentSeelenSettings
    Assert-True ($config.byWidget.'@seelen/wallpaper-manager'.enabled -eq $false) 'wallpaper'
    Assert-True ($config.byWidget.'@seelen/wallpaper-manager'.interval -eq 196) 'keep options'
    Assert-True ($config.byWidget.'@other/custom'.enabled -and $config.untouched[0] -eq 'xyz') 'preserve keys'
    Assert-True ($config.byWidget.'@seelen/weg'.mode -eq 'MinContent') 'dock'
    Assert-True (([IO.File]::ReadAllText($toolbar)) -match 'tb-calendar-popup') 'toolbar'
    Assert-True (([IO.File]::ReadAllBytes($settingsFile))[0] -eq 123) 'UTF8 no BOM'
    Install-AuroraTheme
    $script:failedStart = $true
    Write-TextFile $toolbar 'my change'
    try { Install-AuroraTheme; throw 'unexpected success' } catch { Assert-True ($_.Exception.Message -like '*Previous files restored*') 'restore failed activation' }
    Assert-True ([IO.File]::ReadAllText($toolbar) -ceq 'my change') 'latest per-run backup'
    $script:failedStart = $false
    Undo-SeelenProfile -Exact
    Assert-True ([IO.File]::ReadAllText($settingsFile) -ceq $old) 'byte exact settings restore'
    Assert-True ([IO.File]::ReadAllText($toolbar) -ceq 'old bar') 'first backup'
    Assert-True (-not (Test-Path (Join-Path $seelenRoot 'themes/aurora-glass/metadata.yml'))) 'new theme files removed'
    Write-TextFile $settingsFile '{bad json'
    try { Install-AuroraTheme } catch {}
    Assert-True ([IO.File]::ReadAllText($settingsFile) -ceq '{bad json') 'corrupt file unchanged'
    [IO.File]::Delete($settingsFile)
    [IO.File]::Delete($toolbar)
    Install-AuroraTheme
    Undo-SeelenProfile
    Assert-True (-not [IO.File]::Exists($settingsFile)) 'clean profile'
    Write-TextFile $settingsFile '{"activeThemes":["@default/theme","@win10-workbench/aurora-glass"],"language":"ru"}'
    Undo-SeelenProfile
    $restored = Get-CurrentSeelenSettings
    Assert-True ($themeId -notin $restored.activeThemes -and $restored.language -eq 'ru') 'legacy'
    $script:client = $null
    function Find-WorkingWinGet { return $script:client }
    function Add-AppxPackage { $script:client = 'working.exe' }
    Assert-True ((Resolve-WinGet) -eq 'working.exe') 'registration'
    $script:client = $null
    $NoWinGetRepair = $true
    try { Resolve-WinGet; throw 'unexpected success' } catch { Assert-True ($_.Exception.Message -like '*disabled*') 'opt out' }
    $receipts = Join-Path $stateDirectory 'packages'
    $trackedIds = @('Seelen.SeelenUI','7zip.7zip')
    $Profile = 'Aurora'
    $script:hasSeelen = $false
    function Get-PackageStatus($Client,$Id) {
        if ($Id -eq 'Seelen.SeelenUI' -and -not $script:hasSeelen) { return 'Absent' }
        return 'Present'
    }
    function Mock-Client {
        $script:LASTEXITCODE = 0
        if ($args[0] -eq 'install') { $script:hasSeelen = $true }
        elseif ($args[0] -eq 'uninstall') { $script:removed += @($args[2]) }
    }
    $script:client = 'Mock-Client'
    $script:removed = @()
    foreach ($id in $trackedIds) { Install-WorkbenchPackage $script:client $id }
    Remove-RecordedPackages
    Assert-True ($script:removed.Count -eq 1 -and $script:removed[0] -eq 'Seelen.SeelenUI') 'only added package'
    # Exercise rollback coordination without invoking Windows, Explorer or real programs.
    $backupFile = Join-Path $stateDirectory 'appearance-backup.clixml'
    Write-TextFile $backupFile 'mock-backup'
    $script:restored = $false
    $script:blurOff = $false
    $script:widgetsHidden = $false
    $skinPaths = @('WorkbenchAurora/Clock/Clock.ini')
    $skinRoot = Join-Path $root 'skin root'
    $ini = Join-Path $skinRoot $skinPaths[0]
    Write-TextFile $ini 'old skin'
    $snapshot = Join-Path $stateDirectory 'skins-original'
    Save-Files $skinRoot $skinPaths $snapshot
    Write-TextFile (Join-Path $snapshot 'root.txt') $skinRoot
    Write-TextFile $ini 'workbench skin'
    function Find-Rainmeter { return 'mock-rainmeter' }
    function Set-AuroraWidgets([switch]$Hide) { $script:widgetsHidden = [bool]$Hide }
    function Invoke-ExplorerBlur($Action) { $script:blurOff = $Action -eq 'RemoveBlur' }
    function Restore-WorkbenchSettings { $script:restored = $true }
    Undo-Aurora
    Assert-True ($script:widgetsHidden -and $script:blurOff -and $script:restored) 'rollback components'
    Assert-True ([IO.File]::ReadAllText($ini) -ceq 'old skin') 'restored original skin'
    # Exercise the official repair branch with a temporary local mock module.
    $mockModule = Join-Path $root 'Microsoft.WinGet.Client.psm1'
    Write-TextFile $mockModule 'function Repair-WinGetPackageManager { $global:AuroraTestClientReady = $true }'
    $NoWinGetRepair = $false
    function Find-WorkingWinGet { if ($global:AuroraTestClientReady) { return 'repaired.exe' } }
    function Add-AppxPackage { throw 'not staged' }
    function Get-Module { return 'Microsoft.WinGet.Client' }
    function Import-Module { Microsoft.PowerShell.Core\Import-Module -Name $mockModule -Scope Global -Force }
    try {
        $global:AuroraTestClientReady = $false
        Assert-True ((Resolve-WinGet) -eq 'repaired.exe') 'module repair path'
    } finally {
        Remove-Variable -Name AuroraTestClientReady -Scope Global -ErrorAction SilentlyContinue
        Remove-Module -Name Microsoft.WinGet.Client -ErrorAction SilentlyContinue
    }
    Write-Output "PASS $ScriptPath"
} finally {
    if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
