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
$layout = Join-Path $seelenRoot $dockPath
$style = Join-Path $seelenRoot $dockStyle
$link = Join-Path $root 'browser.lnk'
$other = Join-Path $root 'second.lnk'
$gear = Join-Path $root 'settings.lnk'
function Read-PinShortcut($Path) {
    $target = 'C:\Program Files\Browser.exe'
    if ($Path -eq $gear) { $target = 'C:\Seelen\seelen-ui.exe' }
    $arguments = '--profile="Default"'
    if ($Path -eq $other) { $arguments = '--profile="Other"' }
    return @{Target=$target; Arguments=$arguments; Directory='C:\Program Files'}
}
$store = @{Name='Calculator'; AppId='Microsoft.WindowsCalculator_8wekyb3d8bbwe!App'}
$script:pins = @(@{Name='Browser'; Path=$link},$store,@{Name='Duplicate'; Path=$link},
    @{Name='Other'; Path=$other},@{Name='Settings'; Path=$gear},@{Name='UI';AppId='Seelen.SeelenUI_123!App'})
function Get-TaskbarPins { return $script:pins }
try {
    Initialize-TaskbarReader
    foreach ($path in @($link,$other,$gear)) { Write-TextFile $path 'mock link' }
    $dock = Get-JsonObject (Get-WindowsDock)
    Assert-True (($dock.center.displayName -join ',') -ceq 'Browser,Calculator,Other') 'pin order, duplicate, profiles, Seelen exclusion'
    Assert-True ($dock.center[2].relaunch.args -ceq '--profile="Other"') 'shortcut arguments'
    Assert-True ($dock.center[1].path -ceq "shell:AppsFolder\$($store.AppId)") 'store launch path'
    Assert-True ($dock.left.Count -eq 0 -and $dock.right.Count -eq 0) 'no default extras'
    Assert-True ($dock.center[0].pinned -and ([guid]$dock.center[0].id).ToString().StartsWith('a0a021aa-')) 'pinned UUID'
    Write-TextFile $layout 'original dock'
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
    Assert-True (([IO.File]::ReadAllText($toolbar)) -notmatch 'tb-quick-settings') 'toolbar gear removed'
    Assert-True (([IO.File]::ReadAllText($style)).Contains('a0a021aa-')) 'filter installed'
    $script:pins = @()
    $prior = [IO.File]::ReadAllText($layout)
    try { Install-AuroraTheme -PinsOnly; throw 'unexpected success' }
    catch { Assert-True ($_.Exception.Message -like '*No usable*') 'empty pin list refused' }
    Assert-True ($script:live -and [IO.File]::ReadAllText($layout) -ceq $prior) 'empty list leaves dock running'
    $script:pins = @($store)
    $keep = [IO.File]::ReadAllText($settingsFile)
    Write-TextFile $toolbar "right:`n- '@custom/foo'`n- '@seelen/tb-quick-settings'`n"
    Install-AuroraTheme -PinsOnly
    Assert-True ([IO.File]::ReadAllText($settingsFile) -ceq $keep) 'sync preserves settings'
    Assert-True ([IO.File]::ReadAllText($toolbar) -ceq "right:`n- '@custom/foo'`n") 'remove only quick settings'
    $currentDock = Get-JsonObject ([IO.File]::ReadAllText($layout))
    Assert-True ($currentDock.center -is [array] -and $currentDock.center.Count -eq 1) 'single item array'
    Assert-True (([regex]::Matches([IO.File]::ReadAllText($style),'Aurora Windows pins')).Count -eq 1) 'idempotent filter'
    Undo-DockPins
    Assert-True ([IO.File]::ReadAllText($layout) -ceq 'original dock') 'standalone dock undo'
    $SkipPins = $true
    Install-AuroraTheme
    Assert-True ([IO.File]::ReadAllText($layout) -ceq 'original dock') 'skip pins'
    $SkipPins = $false
    Install-AuroraTheme -PinsOnly
    $script:failedStart = $true
    Write-TextFile $layout 'per-run dock'
    Write-TextFile $toolbar 'my change'
    try { Install-AuroraTheme; throw 'unexpected success' } catch { Assert-True ($_.Exception.Message -like '*Previous files restored*') 'restore failed activation' }
    Assert-True ([IO.File]::ReadAllText($toolbar) -ceq 'my change') 'latest per-run backup'
    Assert-True ([IO.File]::ReadAllText($layout) -ceq 'per-run dock') 'failure restores dock'
    $script:failedStart = $false
    Undo-SeelenProfile -Exact
    Assert-True ([IO.File]::ReadAllText($layout) -ceq 'original dock') 'full undo includes dock'
    [IO.File]::Delete($layout)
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
    Assert-True (-not [IO.File]::Exists($layout)) 'absent layout restored'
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
