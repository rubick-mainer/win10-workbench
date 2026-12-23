#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Preview', 'Apply', 'Restore', 'Audit', 'Repair', 'InstallBlur', 'RemoveBlur')]
    [string]$Mode = 'Preview',
    [ValidateSet('Midnight', 'Workshop', 'Classic', 'Aurora')]
    [string]$Profile = 'Workshop',
    [switch]$ThemeOnly,
    [switch]$SkipExplorerBlur
)

$ErrorActionPreference = 'Stop'

$packages = @{
    Midnight = @('Microsoft.WindowsTerminal', '7zip.7zip')
    Workshop = @('Microsoft.WindowsTerminal', 'Microsoft.PowerToys', '7zip.7zip', 'voidtools.Everything', 'Notepad++.Notepad++')
    Aurora   = @('Seelen.SeelenUI', 'Microsoft.WindowsTerminal', '7zip.7zip')
    Classic  = @('OpenShell.OpenShell', '7zip.7zip', 'Notepad++.Notepad++')
}
$personalize = 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$explorer = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$settings = @(
    @{ Path = $personalize; Name = 'AppsUseLightTheme'; Value = 0 },
    @{ Path = $personalize; Name = 'SystemUsesLightTheme'; Value = 0 },
    @{ Path = $personalize; Name = 'EnableTransparency'; Value = 1 },
    @{ Path = $explorer; Name = 'HideFileExt'; Value = 0 },
    @{ Path = $explorer; Name = 'LaunchTo'; Value = 1 }
)
if ($Profile -eq 'Classic') {
    $settings[0].Value = 1
    $settings[1].Value = 1
    $settings[2].Value = 0
}

function Invoke-ExplorerBlur {
    [CmdletBinding(SupportsShouldProcess)]
    param([ValidateSet('InstallBlur', 'RemoveBlur')][string]$Action)

    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
        if ($env:PROCESSOR_ARCHITEW6432 -eq 'AMD64') {
            throw 'Open 64-bit Windows PowerShell for ExplorerBlurMica.'
        }
        Write-Warning 'ExplorerBlurMica 2.1.0 is x64 only. Skipping this extension.'
        return
    }

    $folder = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Win10Workbench\ExplorerBlurMica-2.1.0'
    $dll = Join-Path $folder 'ExplorerBlurMica.dll'
    $config = Join-Path $folder 'config.ini'
    $server = 'HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID\{887D3A6A-502E-4AF5-9CE6-D515E12AFE89}\InProcServer32'
    $registered = [Microsoft.Win32.Registry]::GetValue($server, '', $null)
    $remove = $Action -eq 'RemoveBlur'
    if ($registered -and $registered -ne $dll) {
        Write-Warning "Another ExplorerBlurMica installation is registered at $registered. Skipping."
        return
    }
    if ($remove -and -not $registered) {
        Write-Output 'Workbench ExplorerBlurMica is already disabled.'
        return
    }
    if (-not $PSCmdlet.ShouldProcess($folder, "$Action for all users")) { return }

    $dllHash = '36b44444fc8ae1c4fdc3a80cdc6b0c0a04cc843984189c17dadf964bcaa9f052'
    if (Test-Path -LiteralPath $dll -PathType Leaf) {
        if ((Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash -ne $dllHash) {
            throw "Unexpected ExplorerBlurMica DLL at $dll. Check the existing installation."
        }
        if ($registered -and -not $remove -and (Test-Path -LiteralPath $config -PathType Leaf)) {
            Write-Output 'ExplorerBlurMica 2.1.0 is already registered.'
            return
        }
    }

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        $arguments = '-NoProfile -File "{0}" -Mode {1}' -f $PSCommandPath, $Action
        $hostName = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
        $shell = Join-Path $PSHOME $hostName
        $child = Start-Process -FilePath $shell -ArgumentList $arguments -Verb RunAs -Wait -PassThru
        if ($child.ExitCode -ne 0) { throw "ExplorerBlurMica failed. Run this script as administrator with -Mode $Action for details." }
        Write-Output 'Reopen File Explorer windows to refresh the effect.'
        return
    }

    [IO.Directory]::CreateDirectory($folder) | Out-Null
    $lock = [IO.File]::Open((Join-Path $folder 'install.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $current = [Microsoft.Win32.Registry]::GetValue($server, '', $null)
        if ($current -ne $registered) { throw 'ExplorerBlurMica registration changed during setup. Retry.' }
        if (-not $remove) {
            if (-not (Test-Path -LiteralPath $dll -PathType Leaf)) {
                $url = 'https://github.com/Maplespe/ExplorerBlurMica/releases/download/2.1.0/Release_x64.zip'
                $archiveHash = '71f678c2356a11a18f9b1e3935d64e035c4f3db71ecf76ff3d27878694f358d5'
                $archive = Join-Path $folder 'Release_x64.zip'
                try {
                    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $archive -TimeoutSec 120
                    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $archiveHash) {
                        throw 'ExplorerBlurMica archive SHA-256 mismatch.'
                    }
                    Add-Type -AssemblyName System.IO.Compression.FileSystem
                    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
                    try {
                        $entry = $zip.GetEntry('Release/ExplorerBlurMica.dll')
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, "$dll.tmp", $true)
                    }
                    finally { $zip.Dispose() }
                    [IO.File]::Move("$dll.tmp", $dll)
                }
                finally {
                    Remove-Item -LiteralPath $archive, "$dll.tmp" -ErrorAction SilentlyContinue
                }
            }

            if (-not (Test-Path -LiteralPath $config)) {
                $ini = @'
[config]
effect=1
clearAddress=true
clearBarBg=true
clearWinUIBg=false
showLine=true
[light]
r=222
g=222
b=222
a=200
[dark]
r=16
g=18
b=22
a=185
'@
                [IO.File]::WriteAllText("$config.tmp", $ini, [Text.Encoding]::ASCII)
                [IO.File]::Move("$config.tmp", $config)
            }
        }

        if ((Get-FileHash -LiteralPath $dll -Algorithm SHA256).Hash -ne $dllHash) {
            throw 'ExplorerBlurMica DLL SHA-256 mismatch.'
        }
        $flags = if ($remove) { '/s /u' } else { '/s' }
        $process = Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'regsvr32.exe') -ArgumentList "$flags `"$dll`"" -Wait -PassThru
        $current = [Microsoft.Win32.Registry]::GetValue($server, '', $null)
        if ($process.ExitCode -ne 0 -or ($remove -and $current) -or (-not $remove -and $current -ne $dll)) {
            throw "ExplorerBlurMica registration check failed (exit $($process.ExitCode))."
        }
        Write-Output 'Reopen File Explorer windows to refresh the effect.'
    }
    finally { $lock.Dispose() }
}

function Install-AuroraTheme {
    $source = Join-Path $PSScriptRoot 'themes/aurora-glass'
    $themeDirectory = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'com.seelen.seelen-ui/themes/aurora-glass'
    foreach ($relativePath in @('metadata.yml', 'styles/toolbar.css', 'styles/dock.css')) {
        $destination = Join-Path $themeDirectory $relativePath
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination)) | Out-Null
        Copy-Item -LiteralPath (Join-Path $source $relativePath) -Destination $destination -Force
    }

    $slu = (Get-Command slu.exe -CommandType Application -ErrorAction SilentlyContinue).Source
    if (-not $slu) {
        $installPath = Join-Path $env:ProgramFiles 'Seelen/Seelen UI'
        $slu = Join-Path $installPath 'slu.exe'
        if (-not (Test-Path -LiteralPath $slu -PathType Leaf)) {
            throw 'Seelen CLI (slu.exe) is unavailable. Update Seelen UI and rerun Aurora.'
        }
    }

    if (-not (Get-Process -Name 'seelen-ui' -ErrorAction SilentlyContinue)) {
        $exe = Join-Path (Split-Path -Parent $slu) 'seelen-ui.exe'
        if (Test-Path -LiteralPath $exe -PathType Leaf) {
            Start-Process -FilePath $exe
        }
        else {
            $app = Get-StartApps | Where-Object { $_.AppID -like 'Seelen.SeelenUI_*!*' -and $_.Name -eq 'Seelen UI' } | Select-Object -First 1
            if (-not $app) { throw 'Seelen UI was not found in Start. Repair its installation and retry.' }
            Start-Process explorer.exe -ArgumentList "shell:AppsFolder\$($app.AppID)"
        }
    }

    # The app can take a few seconds to initialize IPC on first launch.
    for ($attempt = 0; $attempt -lt 15; $attempt++) {
        $result = & $slu resource load theme $themeDirectory
        if ($LASTEXITCODE -eq 0) {
            $settingsPath = Join-Path (Split-Path -Parent (Split-Path -Parent $themeDirectory)) 'settings.json'
            for ($check = 0; $check -lt 10; $check++) {
                if (Test-Path -LiteralPath $settingsPath -PathType Leaf) {
                    try { $seelenSettings = Get-Content -LiteralPath $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json }
                    catch { $seelenSettings = $null }
                    if ('@win10-workbench/aurora-glass' -in $seelenSettings.activeThemes) {
                        Write-Output 'Aurora Glass is active in Seelen UI.'
                        return
                    }
                }
                Start-Sleep -Seconds 1
            }
            break
        }
        Start-Sleep -Seconds 1
    }
    throw "Seelen UI did not confirm Aurora Glass activation. $($result -join ' ')"
}

if ($Mode -eq 'Preview') {
    Write-Output "Profile: $Profile"
    $settings | ForEach-Object { Write-Output ("HKCU\{0}\{1} => {2}" -f $_.Path, $_.Name, $_.Value) }
    if (-not $ThemeOnly) {
        $packages[$Profile] | ForEach-Object { Write-Output "WinGet: $_" }
        if ($Profile -eq 'Aurora') {
            Write-Output 'Seelen: install and activate Aurora Glass.'
            if (-not $SkipExplorerBlur) { Write-Output 'ExplorerBlurMica 2.1.0: Acrylic for Explorer (x64 only, all users, UAC).' }
        }
    }
    return
}

if ($env:OS -ne 'Windows_NT') { throw 'Windows 10 22H2 is required.' }
$os = Get-CimInstance -ClassName Win32_OperatingSystem
if ($os.ProductType -ne 1 -or $os.BuildNumber -ne '19045') {
    throw "Windows 10 22H2 client build 19045 is required. Detected: $($os.Caption) / $($os.BuildNumber)"
}

if ($Mode -in @('InstallBlur', 'RemoveBlur')) {
    Invoke-ExplorerBlur -Action $Mode
    return
}

if ($Mode -eq 'Audit') {
    Write-Output 'Fixed drives (GiB)'
    Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' |
        Select-Object DeviceID, @{Name='Free'; Expression={[math]::Round($_.FreeSpace / 1GB, 1)}},
            @{Name='Size'; Expression={[math]::Round($_.Size / 1GB, 1)}} |
        Format-Table -AutoSize
    Write-Output 'Startup entries (names and locations)'
    Get-CimInstance Win32_StartupCommand |
        Sort-Object Name |
        Format-Table Name, Location -AutoSize
    return
}

if ($Mode -eq 'Repair') {
    if (-not $PSCmdlet.ShouldProcess('Windows component store and protected files', 'Run DISM RestoreHealth and SFC')) { return }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Open Windows PowerShell as Administrator for Repair.'
    }

    $systemDirectory = Join-Path $env:SystemRoot 'System32'
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        $systemDirectory = Join-Path $env:SystemRoot 'Sysnative'
    }
    & (Join-Path $systemDirectory 'dism.exe') /Online /Cleanup-Image /RestoreHealth
    if ($LASTEXITCODE -eq 3010) {
        throw 'DISM requires a restart. Restart Windows, then run Repair again.'
    }
    if ($LASTEXITCODE -ne 0) { throw "DISM failed (exit $LASTEXITCODE). See Windows\Logs\DISM\dism.log." }

    & (Join-Path $systemDirectory 'sfc.exe') /scannow
    if ($LASTEXITCODE -ne 0) { throw "SFC returned exit $LASTEXITCODE. See Windows\Logs\CBS\CBS.log." }
    return
}

$stateDirectory = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Win10Workbench'
$backupFile = Join-Path $stateDirectory 'appearance-backup.clixml'
if (-not $PSCmdlet.ShouldProcess('Current Windows user', "$Mode $Profile settings")) { return }

$winget = $null
if ($Mode -eq 'Apply' -and -not $ThemeOnly) {
    if ($Profile -eq 'Aurora' -and -not [Environment]::Is64BitOperatingSystem) {
        throw 'Aurora requires 64-bit Windows for Seelen UI.'
    }
    $winget = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue
    if (-not $winget) { throw 'Install or repair Microsoft App Installer, or rerun Apply with -ThemeOnly.' }
}

[IO.Directory]::CreateDirectory($stateDirectory) | Out-Null
try {
    $stateLock = [IO.File]::Open((Join-Path $stateDirectory 'run.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
}
catch [IO.IOException] {
    throw 'The state directory is busy. Close other Workbench runs and retry.'
}

try {
    if ($Mode -eq 'Restore') {
        if (-not (Test-Path -LiteralPath $backupFile -PathType Leaf)) { throw "No settings backup: $backupFile" }
        $backup = @(Import-Clixml -LiteralPath $backupFile)
        if ($backup.Count -ne $settings.Count) { throw "Invalid settings backup: $backupFile" }
        foreach ($setting in $settings) {
            $saved = @($backup | Where-Object { $_.Path -eq $setting.Path -and $_.Name -eq $setting.Name })
            if ($saved.Count -ne 1) { throw "Invalid settings backup: $backupFile" }
        }

        foreach ($saved in $backup) {
            $path = "HKCU:\$($saved.Path)"
            if ($saved.Present) {
                if (-not (Test-Path -LiteralPath $path)) { New-Item -Path $path | Out-Null }
                New-ItemProperty -LiteralPath $path -Name $saved.Name -Value $saved.Value -PropertyType $saved.Kind -Force | Out-Null
                continue
            }
            $key = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
            if ($key -and $key.GetValueNames() -contains $saved.Name) {
                Remove-ItemProperty -LiteralPath $path -Name $saved.Name
            }
        }
        Remove-Item -LiteralPath $backupFile
        Write-Output 'Settings restored. Sign out and sign in to refresh the desktop.'
        return
    }

    if (-not (Test-Path -LiteralPath $backupFile -PathType Leaf)) {
        $backup = foreach ($setting in $settings) {
            $key = Get-Item -LiteralPath "HKCU:\$($setting.Path)" -ErrorAction SilentlyContinue
            $present = $null -ne $key -and $key.GetValueNames() -contains $setting.Name
            $entry = [ordered]@{ Path = $setting.Path; Name = $setting.Name; Present = $present; Kind = $null; Value = $null }
            if ($present) {
                $entry.Kind = $key.GetValueKind($setting.Name).ToString()
                $entry.Value = $key.GetValue($setting.Name, $null, 'DoNotExpandEnvironmentNames')
            }
            [pscustomobject]$entry
        }
        $pending = "$backupFile.tmp"
        Export-Clixml -InputObject @($backup) -LiteralPath $pending
        Move-Item -LiteralPath $pending -Destination $backupFile
    }

    foreach ($setting in $settings) {
        $path = "HKCU:\$($setting.Path)"
        if (-not (Test-Path -LiteralPath $path)) { New-Item -Path $path | Out-Null }
        New-ItemProperty -LiteralPath $path -Name $setting.Name -Value $setting.Value -PropertyType DWord -Force | Out-Null
    }
    Write-Output "Settings applied. Backup: $backupFile"
    Write-Output 'Sign out and sign in to refresh the desktop.'

    if ($ThemeOnly) { return }
    $failed = [System.Collections.Generic.List[string]]::new()
    foreach ($package in $packages[$Profile]) {
        Write-Host "WinGet: $package"
        & $winget.Source install --id $package --exact --source winget --no-upgrade
        if ($LASTEXITCODE -ne 0) {
            $exitCode = '0x{0:X8}' -f $LASTEXITCODE
            # WinGet may report an installed-package status instead of exit 0.
            if ($exitCode -notin @('0x8A15002B', '0x8A150061', '0x8A15010D')) { $failed.Add("$package ($exitCode)") }
        }
    }
    if ($failed) { throw "WinGet packages to check: $($failed -join ', '). Rerun Apply after resolving installer errors." }
    if ($Profile -eq 'Aurora') {
        $componentErrors = [System.Collections.Generic.List[string]]::new()
        if (-not $SkipExplorerBlur) {
            try { Invoke-ExplorerBlur -Action InstallBlur }
            catch { $componentErrors.Add("ExplorerBlurMica: $($_.Exception.Message)") }
        }
        try { Install-AuroraTheme }
        catch { $componentErrors.Add("Seelen: $($_.Exception.Message)") }
        if ($componentErrors.Count) { throw ($componentErrors -join [Environment]::NewLine) }
    }
}
finally {
    $stateLock.Dispose()
}
