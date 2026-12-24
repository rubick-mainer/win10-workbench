# PowerShell 5.1. The release builder embeds this file and the five data files.
function Get-ProfileFiles {
    $files = [ordered]@{}
    foreach ($path in @('Aurora.settings.json', 'Aurora.toolbar.yml',
        'themes/aurora-glass/metadata.yml', 'themes/aurora-glass/styles/toolbar.css',
        'themes/aurora-glass/styles/dock.css')) {
        $files[$path] = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $path))
    }
    return $files
}

function Write-AtomicBytes([string]$Path, [byte[]]$Bytes) {
    $dir = [IO.Path]::GetDirectoryName($Path)
    [void][IO.Directory]::CreateDirectory($dir)
    $tmp = Join-Path $dir ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllBytes($tmp, $Bytes)
        if ([IO.File]::Exists($Path)) {
            # Same-volume rename. Do not silently drop ACLs if Replace fails.
            $swap = "$tmp.old"
            [IO.File]::Replace($tmp, $Path, $swap)
            [IO.File]::Delete($swap)
        } else { [IO.File]::Move($tmp, $Path) }
    } finally { [IO.File]::Delete($tmp) }
}
function Write-TextFile([string]$Path, [string]$Value) {
    Write-AtomicBytes $Path ([Text.Encoding]::UTF8.GetBytes($Value))
}
function Get-JsonObject([string]$Text) {
    $options = @{ ErrorAction = 'Stop' }
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $options.DateKind = 'String' }
    if ($Text -notmatch '^\s*\{') { throw 'Expected a JSON settings object. No changes written.' }
    $value = ConvertFrom-Json -InputObject $Text @options
    if ($value -isnot [pscustomobject]) { throw 'Invalid settings object.' }
    return $value
}
function Merge-Profile($Object, $Patch) {
    foreach ($field in $Patch.PSObject.Properties) {
        $name = $field.Name
        if ($field.Value -is [pscustomobject]) {
            if ($null -eq $Object.$name) {
                Add-Member -InputObject $Object -NotePropertyName $name -NotePropertyValue ([pscustomobject]@{}) -Force
            }
            if ($Object.$name -isnot [pscustomobject]) { throw "Unexpected value in Seelen settings: $name" }
            Merge-Profile $Object.$name $field.Value
        } else {
            Add-Member -InputObject $Object -NotePropertyName $name -NotePropertyValue $field.Value -Force
        }
    }
}
function Get-SeelenProcess([string]$Name = 'seelen-ui') {
    $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
    Get-Process -Name $Name -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session }
}
function Get-SeelenBinary([string]$Name) {
    $running = Get-SeelenProcess | Select-Object -First 1
    $dirs = @()
    if ($running.Path -and $running.Path -notmatch '[\\/]WindowsApps[\\/]') {
        $dirs += Split-Path -Parent $running.Path
    }
    foreach ($base in @($env:ProgramW6432, $env:ProgramFiles, $env:LOCALAPPDATA)) {
        if ($base) { $dirs += Join-Path $base 'Seelen/Seelen UI' }
    }
    foreach ($dir in $dirs) {
        $path = Join-Path $dir $Name
        if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    }
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    if ($env:LOCALAPPDATA) {
        $alias = Join-Path $env:LOCALAPPDATA "Microsoft/WindowsApps/$Name"
        if (Test-Path -LiteralPath $alias -PathType Leaf) { return $alias }
    }
}
function Request-SeelenExit([string]$Tool, [string]$Action) {
    $bin = Get-SeelenBinary $Tool
    if (-not $bin) { throw "Cannot find $Tool. Exit Seelen UI from its menu and retry." }
    $proc = Start-Process -FilePath $bin -ArgumentList $Action -NoNewWindow -PassThru
    if (-not $proc.WaitForExit(10000) -or $proc.ExitCode -ne 0) {
        throw "$Tool $Action failed. Use Seelen UI 2.8.11+ or exit from its menu. No force kill performed."
    }
}
function Stop-Seelen {
    # Never kill the GUI: the watchdog sees that as a crash. Allow the service to
    # restore the native taskbar and wallpaper before touching any profile file.
    $asked = $false
    $serviceAsked = $false
    for ($i=0; $i -lt 40; $i++) {
        $ui = Get-SeelenProcess
        $service = Get-SeelenProcess 'slu-service'
        if (-not $ui -and -not $service) {
            Start-Sleep -Milliseconds 1200
            if (-not (Get-SeelenProcess) -and -not (Get-SeelenProcess 'slu-service')) { return }
        } elseif ($ui -and -not $asked) {
            Request-SeelenExit 'slu.exe' 'quit'
            $asked = $true
        } elseif ($service -and $i -ge 18 -and -not $serviceAsked) {
            Request-SeelenExit 'slu-service.exe' 'stop'
            $serviceAsked = $true
            $asked = $false
        }
        Start-Sleep -Milliseconds 350
    }
    throw 'Seelen UI or its service is still running. No live configuration files will be overwritten.'
}
function Start-Seelen {
    $app = Get-SeelenBinary 'seelen-ui.exe'
    if ($app -and $app -notmatch '[\\/]WindowsApps[\\/]') {
        Start-Process -FilePath $app
    } else {
        $entry = Get-StartApps | Where-Object { $_.AppID -like 'Seelen.SeelenUI_*!*' -and $_.Name -eq 'Seelen UI' } | Select-Object -First 1
        if (-not $entry) { throw 'Seelen UI is not installed. Run Apply with the Aurora profile.' }
        Start-Process explorer.exe -ArgumentList "shell:AppsFolder\$($entry.AppID)"
    }
}

# Only fixed relative paths are restored, never arbitrary paths from a manifest.
function Save-Files($Root, $Paths, $Destination) {
    if ([IO.Directory]::Exists($Destination)) { return }
    $pending = "$Destination-$([guid]::NewGuid()).tmp"
    [void][IO.Directory]::CreateDirectory($pending)
    foreach ($relative in $Paths) {
        $path = Join-Path $Root $relative
        $saved = Join-Path $pending $relative
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            Write-AtomicBytes $saved ([IO.File]::ReadAllBytes($path))
        } else { Write-TextFile "$saved.absent" 'absent' }
    }
    [IO.Directory]::Move($pending, $Destination)
}
function Restore-Files($Root, $Paths, $Source) {
    foreach ($relative in $Paths) {
        $saved = Join-Path $Source $relative
        if (-not [IO.File]::Exists($saved) -and -not [IO.File]::Exists("$saved.absent")) {
            throw "Incomplete backup: $saved"
        }
    }
    foreach ($relative in $Paths) {
        $path = Join-Path $Root $relative
        $saved = Join-Path $Source $relative
        if ([IO.File]::Exists($saved)) { Write-AtomicBytes $path ([IO.File]::ReadAllBytes($saved)) }
        elseif ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
    }
}
function Get-CurrentSeelenSettings {
    if ([IO.File]::Exists($settingsFile)) { return Get-JsonObject ([IO.File]::ReadAllText($settingsFile)) }
    return [pscustomobject]@{}
}
function Install-AuroraTheme {
    $files = Get-ProfileFiles
    $patch = Get-JsonObject $files['Aurora.settings.json']
    $cli = Get-SeelenBinary 'slu.exe'
    if (Test-Path -LiteralPath (Join-Path $seelenRoot 'toolbar_items.yml')) {
        throw 'Start the updated Seelen UI once to migrate its old toolbar file, then retry.'
    }
    if (-not $cli) { throw 'Seelen CLI missing. Install Seelen UI 2.8.11 or newer.' }
    [void](Get-CurrentSeelenSettings)
    Stop-Seelen
    $current = Get-CurrentSeelenSettings
    Merge-Profile $current $patch
    $json = ConvertTo-Json -InputObject $current -Depth 100 -WarningAction Stop
    [void](Get-JsonObject $json)
    # First snapshot survives retries. A per-run snapshot also protects later customizations.
    Save-Files $seelenRoot $uiPaths $uiBackup
    $previous = Join-Path $stateDirectory "before-update-$([guid]::NewGuid())"
    Save-Files $seelenRoot $uiPaths $previous
    try {
        foreach ($key in $files.Keys) {
            if ($key -like 'themes/*') { Write-TextFile (Join-Path $seelenRoot $key) $files[$key] }
        }
        Write-TextFile (Join-Path $seelenRoot $barPath) $files['Aurora.toolbar.yml']
        Write-TextFile $settingsFile $json
        Start-Seelen
        $theme = Join-Path $seelenRoot 'themes/aurora-glass'
        for ($i=0; $i -lt 25; $i++) {
            Start-Sleep -Seconds 1
            if (-not (Get-SeelenProcess)) { continue }
            $cmd = Start-Process -FilePath $cli -ArgumentList ('resource load theme "{0}"' -f $theme) -NoNewWindow -PassThru
            if (-not $cmd.WaitForExit(8000)) { throw 'Seelen CLI did not respond.' }
            if ($cmd.ExitCode -eq 0) {
                Start-Sleep -Seconds 2
                $check = Get-CurrentSeelenSettings
                $widgets = $check.byWidget
                if ((Get-SeelenProcess) -and $themeId -in $check.activeThemes -and
                    $widgets.'@seelen/wallpaper-manager'.enabled -eq $false -and
                    $widgets.'@seelen/fancy-toolbar'.enabled -and $widgets.'@seelen/weg'.enabled -and
                    $widgets.'@seelen/weg'.mode -eq 'MinContent') {
                    Write-Output "Aurora active. Windows manages the wallpaper. Backup: $uiBackup"
                    return
                }
                throw 'Seelen UI did not retain the Aurora profile.'
            }
        }
        throw 'Seelen UI did not respond to theme activation.'
    } catch {
        $reason = $_.Exception.Message
        try {
            Stop-Seelen
            Restore-Files $seelenRoot $uiPaths $previous
        } catch { throw "$reason Recovery incomplete: $($_.Exception.Message) Backup: $previous" }
        throw "$reason Previous files restored. Seelen UI left closed."
    }
}
function Undo-SeelenProfile([switch]$Exact) {
    if ($Exact -and -not [IO.Directory]::Exists($uiBackup)) { throw 'No saved Seelen UI profile.' }
    $hadProfile = [IO.Directory]::Exists($uiBackup)
    if (-not $hadProfile -and -not (Test-Path -LiteralPath (Join-Path $seelenRoot 'themes/aurora-glass'))) {
        if ($themeId -notin (Get-CurrentSeelenSettings).activeThemes) { return }
    }
    Stop-Seelen
    $rescue = Join-Path $stateDirectory "before-restore-$([guid]::NewGuid())"
    Save-Files $seelenRoot $uiPaths $rescue
    if ($hadProfile) { Restore-Files $seelenRoot $uiPaths $uiBackup }
    if (-not $Exact) { $current = Get-CurrentSeelenSettings }
    if (-not $Exact -and $themeId -in $current.activeThemes) {
        # Pre-0.2 installations had no Seelen backup. Keep unrelated themes and files.
        $current.activeThemes = @($current.activeThemes | Where-Object { $_ -ne $themeId })
        Merge-Profile $current (Get-JsonObject '{"byWidget":{"@seelen/wallpaper-manager":{"enabled":false}}}')
        Write-TextFile $settingsFile (ConvertTo-Json -InputObject $current -Depth 100 -WarningAction Stop)
        Write-Warning 'Legacy Aurora deactivated. Pre-0.2 Seelen settings were never backed up.'
    }
    if ($hadProfile) { [IO.Directory]::Move($uiBackup, "$rescue-original") }
    Write-Output "Seelen UI closed. Files from before this restore: $rescue"
}

function Find-WorkingWinGet {
    $candidate = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    foreach ($file in @($candidate.Source, (Join-Path $env:LOCALAPPDATA 'Microsoft/WindowsApps/winget.exe'))) {
        if (-not $file -or -not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
        try {
            $version = & $file --version 2>$null
            if ($LASTEXITCODE -eq 0 -and $version) { return $file }
        } catch { continue }
    }
}
function Resolve-WinGet {
    $file = Find-WorkingWinGet
    if ($file) { return $file }
    if ($NoWinGetRepair) { throw 'WinGet missing and repair disabled.' }
    Write-Host 'Registering Microsoft App Installer for this user...'
    try {
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop | Out-Null
    } catch { Write-Verbose $_.Exception.Message }
    $file = Find-WorkingWinGet
    if ($file) { return $file }
    $tls = [Net.ServicePointManager]::SecurityProtocol
    try {
        [Net.ServicePointManager]::SecurityProtocol = $tls -bor [Net.SecurityProtocolType]::Tls12
        Write-Host 'Repairing WinGet via Microsoft.WinGet.Client for this user...'
        if (-not (Get-Module -ListAvailable -Name Microsoft.WinGet.Client)) {
            if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue)) {
                Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope CurrentUser | Out-Null
            }
            $gallery = Get-PSRepository -Name PSGallery
            if ($gallery.SourceLocation.TrimEnd('/') -ne 'https://www.powershellgallery.com/api/v2') { throw 'Unexpected PSGallery source.' }
            Install-Module -Name Microsoft.WinGet.Client -Repository PSGallery -Scope CurrentUser -Force | Out-Null
        }
        Import-Module Microsoft.WinGet.Client -ErrorAction Stop
        Microsoft.WinGet.Client\Repair-WinGetPackageManager -ErrorAction Stop | Out-Host
    } catch { throw "WinGet repair failed: $($_.Exception.Message) See https://aka.ms/getwinget" }
    finally { [Net.ServicePointManager]::SecurityProtocol = $tls }
    for ($i=0; $i -lt 10; $i++) {
        $file = Find-WorkingWinGet
        if ($file) { return $file }
        Start-Sleep -Seconds 1
    }
    throw 'WinGet still unavailable. Check App Installer and app execution aliases, then retry. https://aka.ms/getwinget'
}

# A receipt requires an unambiguous absent -> installed transition.
function Get-PackageStatus($Client, $Id) {
    & $Client list --id $Id --exact --source winget --disable-interactivity | Out-Null
    if ($LASTEXITCODE -eq 0) { return 'Present' }
    if (('0x{0:X8}' -f $LASTEXITCODE) -eq '0x8A150014') { return 'Absent' }
    return 'Unknown'
}
function Install-WorkbenchPackage($Client, $Id, [string[]]$Extra = @()) {
    $track = $Id -in $trackedIds -and ($Profile -eq 'Aurora' -or $Mode -eq 'InstallWidgets')
    $absent = $track -and (Get-PackageStatus $Client $Id) -eq 'Absent'
    & $Client install --id $Id --exact --source winget --no-upgrade @Extra | Out-Host
    $code = '0x{0:X8}' -f $LASTEXITCODE
    if ($code -in @('0x8A15002B','0x8A150061','0x8A15010D')) { return }
    if ($code -ne '0x00000000') { throw "$Id ($code)" }
    if ($absent -and (Get-PackageStatus $Client $Id) -eq 'Present') {
        Write-TextFile (Join-Path $receipts "$Id.added") $Id
    }
}
function Remove-RecordedPackages {
    foreach ($id in $trackedIds) {
        $receipt = Join-Path $receipts "$id.added"
        if (-not [IO.File]::Exists($receipt)) { continue }
        $client = Find-WorkingWinGet
        if (-not $client) { throw 'WinGet missing. App receipts retained for retry.' }
        $status = Get-PackageStatus $client $id
        if ($status -eq 'Unknown') { throw "Cannot verify package $id. Skipping removal." }
        if ($status -eq 'Present') {
            & $client uninstall --id $id --exact --source winget
            if ($LASTEXITCODE -ne 0) { throw "Uninstall failed: $id" }
        }
        [IO.File]::Delete($receipt)
    }
}
function Undo-Widgets {
    $snapshot = Join-Path $stateDirectory 'skins-original'
    if (-not (Test-Path -LiteralPath $snapshot)) {
        Set-AuroraWidgets -Hide
        return
    }
    $exe = Find-Rainmeter
    if (-not $exe) { throw 'Start the original Rainmeter installation and retry. Skin backup retained.' }
    $root = [IO.File]::ReadAllText((Join-Path $snapshot 'root.txt'))
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw "Rainmeter folder missing: $root" }
    $rescue = Join-Path $stateDirectory "skins-before-restore-$([guid]::NewGuid())"
    Save-Files $root $skinPaths $rescue
    Set-AuroraWidgets -Hide
    # Retain changes made by the user after installation in the rescue snapshot.
    Restore-Files $root $skinPaths $snapshot
    if (Test-Path -LiteralPath (Join-Path $snapshot 'first-run')) {
        $demo = '[!ActivateConfig "illustro\Clock" "Clock.ini"][!ActivateConfig "illustro\Disk" "2 Disks.ini"][!ActivateConfig "illustro\System" "System.ini"][!ActivateConfig "illustro\Welcome" "Welcome.ini"]'
        Start-Process -FilePath $exe -ArgumentList $demo -Wait
    }
    [IO.Directory]::Move($snapshot, "$rescue-original")
}
function Undo-Aurora {
    $issues = [System.Collections.Generic.List[string]]::new()
    $uiOK = $true
    $skinsOK = $true
    try { Undo-SeelenProfile }
    catch { $uiOK = $false; $issues.Add("Seelen: $($_.Exception.Message)") }
    try { Undo-Widgets }
    catch { $skinsOK = $false; $issues.Add("Rainmeter: $($_.Exception.Message)") }
    try { Invoke-ExplorerBlur -Action RemoveBlur }
    catch { $issues.Add("ExplorerBlurMica: $($_.Exception.Message)") }
    try {
        if (Test-Path -LiteralPath $backupFile -PathType Leaf) { Restore-WorkbenchSettings }
        else { Write-Output 'No remaining HKCU backup.' }
    } catch { $issues.Add("Windows: $($_.Exception.Message)") }
    if ($RemoveAddedApps -and $uiOK -and $skinsOK) {
        try { Remove-RecordedPackages } catch { $issues.Add("Packages: $($_.Exception.Message)") }
    }
    if ($issues.Count) { throw ($issues -join [Environment]::NewLine) }
    Write-Output 'Aurora rollback complete. Reopen Explorer windows. Sign out and back in to refresh Windows.'
}
