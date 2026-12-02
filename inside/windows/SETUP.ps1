# twentyy on a Windows 11 machine. Run it as yourself, from the folder that holds
# the kit (windows\) and the release; run it again any time, it only does what is
# missing. Windows PowerShell 5.1 or newer:
#
#   powershell -ExecutionPolicy Bypass -File SETUP.ps1
#
#   -Kit DIR       the windows kit (default: beside this script)
#   -Release DIR   the release folder that reassemble.sh made (default: ..\release)
#   -Ca FILE       the internal root CA (PEM); also goes into the distro
#   -User NAME     your Linux user (default: your Windows name, made plain)
#   -Only STAGE    features, ca, fonts, vscode, wezterm, distro, release
#   -WhatIf        say what would be done
#
# Only `features` and `ca` need admin; they ask for it. Nothing uses the network.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Kit,
    [string]$Release,
    [string]$Ca,
    [string]$User,
    [string]$Distro = "twentyy",
    [string]$InstallDir = "$env:SystemDrive\wsl\twentyy",
    [ValidateSet("", "features", "ca", "fonts", "vscode", "wezterm", "distro", "release")]
    [string]$Only = "",
    [string]$Log
)
$ErrorActionPreference = "Stop"
# wsl.exe prints UTF-16 unless asked; a captured line would be full of NULs.
$env:WSL_UTF8 = "1"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Kit) { $Kit = $here }
if (-not $Release) { $Release = Join-Path (Split-Path -Parent $here) "release" }
# An elevated stage starts in system32: no relative paths.
$Kit = (Resolve-Path $Kit).ProviderPath
if ($Ca) { $Ca = (Resolve-Path $Ca).ProviderPath }
$VsCodeVersion = "1.115.0"
$script:changed = 0
$script:reboot = $false
& { $WhatIfPreference = $false; Import-Module CimCmdlets } # or -WhatIf reports every alias it makes

function Say([string]$m) { Write-Host "==> $m" -ForegroundColor Cyan }
function Ok([string]$m) { Write-Host "  ok   $m" -ForegroundColor Green }
function Did([string]$m) { Write-Host "  did  $m" -ForegroundColor Yellow; $script:changed++ }
function Want([string]$stage) { return (-not $Only) -or ($Only -eq $stage) }
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Find-Kit([string]$pattern) {
    $f = Get-ChildItem -Path $Kit -Filter $pattern -File -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
    if ($f) { return $f.FullName }
    return $null
}
function Need-Kit([string]$pattern) {
    $f = Find-Kit $pattern
    if (-not $f) { throw "$pattern is not in $Kit" }
    return $f
}
# Run this script's stage elevated, as the same person when they are an admin.
function Invoke-Elevated([string]$stage) {
    $a = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"", "-Only", $stage, "-Kit", "`"$Kit`"")
    if ($Ca) { $a += @("-Ca", "`"$Ca`"") }
    Say "$stage needs an administrator: confirm the prompt"
    $p = Start-Process powershell.exe -Verb RunAs -ArgumentList $a -Wait -PassThru
    if ($p.ExitCode -eq 3010) { $script:reboot = $true }
    elseif ($p.ExitCode -ne 0) { throw "$stage failed in the administrator window (exit $($p.ExitCode))" }
}
# A file of ours never replaces one of yours: it goes beside it.
function Copy-Config([string]$from, [string]$to) {
    if (-not (Test-Path $to)) {
        if ($PSCmdlet.ShouldProcess($to, "write")) {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
            Copy-Item $from $to
            Did $to
        }
    } elseif ((Get-FileHash $from).Hash -eq (Get-FileHash $to).Hash) {
        Ok $to
    } else {
        Copy-Item $from "$to.twentyy"
        Ok "$to is yours; ours is $to.twentyy"
    }
}
# /mnt/c/... without wslpath: that needs a booted distro, and the first boot prints.
function To-Wsl([string]$path) {
    $p = (Resolve-Path $path).ProviderPath
    if ($p -notmatch '^[A-Za-z]:\\') { throw "$p is not on a drive letter" }
    return "/mnt/" + $p.Substring(0, 1).ToLowerInvariant() + $p.Substring(2).Replace('\', '/')
}
# A program's stdout. In 5.1, stderr redirected under "Stop" is an exception.
function Get-Output([scriptblock]$cmd) {
    $ErrorActionPreference = "Continue"
    return @(& $cmd 2>$null)
}
# `--exec`, not `--`: that one hands the line to a shell, which expands it again.
function Get-Distros {
    $l = Get-Output { wsl.exe --list --quiet }
    if ($LASTEXITCODE -ne 0 -or -not $l) { return @() }
    return @($l | ForEach-Object { ($_ -replace "`0", "").Trim() } | Where-Object { $_ })
}

# ---- features: WSL2 itself -------------------------------------------------
function Test-Wsl { # the engine from the MSI, new enough to import
    if (-not (Test-Path "$env:ProgramFiles\WSL\wsl.exe")) { return $false }
    $s = Get-Service -Name LxssManager, WSLService -ErrorAction SilentlyContinue
    return [bool]$s
}
function Stage-Features {
    Say "Windows features and the WSL engine"
    $missing = @()
    foreach ($f in "Microsoft-Windows-Subsystem-Linux", "VirtualMachinePlatform") {
        # No admin needed to look.
        $s = Get-CimInstance -ClassName Win32_OptionalFeature -Filter "Name='$f'" -ErrorAction SilentlyContinue
        if ($s -and $s.InstallState -eq 1) { Ok $f } else { $missing += $f }
    }
    $engine = Test-Wsl
    if ($engine) { Ok "WSL engine" }
    $vc = Test-Path "$env:SystemRoot\System32\vcruntime140_1.dll"
    if ($vc) { Ok "Visual C++ runtime" }
    if (-not $missing -and $engine -and $vc) { return }
    if (-not $PSCmdlet.ShouldProcess("WSL and the Visual C++ runtime", "install what is missing")) { return }
    if (-not (Test-Admin)) { Invoke-Elevated "features"; return }
    if (-not $vc) {
        # WezTerm needs it and does not bring it.
        $p = Start-Process (Need-Kit "VC_redist.x64.exe") -ArgumentList "/install", "/quiet", "/norestart" -Wait -PassThru
        if ($p.ExitCode -eq 3010) { $script:reboot = $true }
        elseif ($p.ExitCode -notin 0, 1638) { throw "VC_redist failed (exit $($p.ExitCode))" }
        Did "Visual C++ runtime"
    }
    foreach ($f in $missing) {
        & dism.exe /online /enable-feature /featurename:$f /all /norestart | Out-Null
        if ($LASTEXITCODE -eq 3010) { $script:reboot = $true }
        elseif ($LASTEXITCODE -ne 0) { throw "dism could not enable $f (exit $LASTEXITCODE)" }
        Did "enabled $f"
    }
    if (-not $engine) {
        $msi = Need-Kit "wsl.*.x64.msi"
        $p = Start-Process msiexec.exe -ArgumentList "/i", "`"$msi`"", "/qn", "/norestart" -Wait -PassThru
        if ($p.ExitCode -eq 3010) { $script:reboot = $true }
        elseif ($p.ExitCode -ne 0) { throw "the WSL MSI failed (exit $($p.ExitCode))" }
        Did "installed $(Split-Path -Leaf $msi)"
    }
}

# ---- ca: the internal root, for Windows programs ----------------------------
function Stage-Ca {
    if (-not $Ca) { if ($Only -eq "ca") { throw "-Ca FILE" }; return }
    Say "internal CA"
    # A bundle holds many: Windows takes one at a time.
    $text = Get-Content -Raw $Ca
    $certs = @([regex]::Matches($text, '(?s)-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----') | ForEach-Object {
            New-Object Security.Cryptography.X509Certificates.X509Certificate2 -ArgumentList (, [Convert]::FromBase64String(($_.Groups[1].Value -replace '\s', '')))
        })
    if (-not $certs) { throw "no certificate in $Ca" }
    $todo = @()
    foreach ($c in $certs) {
        $store = if ($c.Subject -eq $c.Issuer) { "Root" } else { "CA" }
        if (Test-Path "Cert:\LocalMachine\$store\$($c.Thumbprint)") { continue }
        $todo += , @($c, $store)
        if ($c.NotAfter -lt (Get-Date).AddDays(30)) { Write-Warning "$($c.Subject) expires $($c.NotAfter.ToString('yyyy-MM-dd'))" }
    }
    if (-not $todo) { Ok "$($certs.Count) certificates are there"; return }
    if (-not $PSCmdlet.ShouldProcess("LocalMachine", "import $($todo.Count) certificates")) { return }
    if (-not (Test-Admin)) { Invoke-Elevated "ca"; return }
    foreach ($t in $todo) {
        $s = New-Object Security.Cryptography.X509Certificates.X509Store($t[1], "LocalMachine")
        $s.Open("ReadWrite"); $s.Add($t[0]); $s.Close()
    }
    Did "imported $($todo.Count) certificates"
}

# ---- fonts: for WezTerm, VS Code and the browser (code-server) ---------------
function Stage-Fonts {
    Say "fonts (for you only, no admin)"
    $dir = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts"
    $key = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts"
    $files = @(Get-ChildItem -Path (Join-Path $Kit "fonts") -Filter *.ttf -File -ErrorAction SilentlyContinue)
    if (-not $files) { throw "no fonts in $(Join-Path $Kit 'fonts')" }
    Add-Type -AssemblyName PresentationCore
    if (-not ("Twentyy.Gdi" -as [type])) {
        Add-Type -Namespace Twentyy -Name Gdi -MemberDefinition @'
[DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern int AddFontResourceW(string file);
[DllImport("user32.dll", CharSet = CharSet.Auto)] public static extern IntPtr SendMessageTimeout(IntPtr w, uint m, IntPtr a, IntPtr b, uint f, uint t, out IntPtr r);
'@
    }
    $new = 0
    foreach ($f in $files) {
        $g = New-Object Windows.Media.GlyphTypeface -ArgumentList (New-Object Uri $f.FullName)
        $face = @($g.Win32FamilyNames.Values)[0] + " " + @($g.Win32FaceNames.Values)[0]
        $name = ($face -replace ' Regular$', '') + " (TrueType)"
        $to = Join-Path $dir $f.Name
        $have = (Get-ItemProperty -Path $key -Name $name -ErrorAction SilentlyContinue).$name
        if ((Test-Path $to) -and $have -eq $to -and (Get-FileHash $to).Hash -eq (Get-FileHash $f.FullName).Hash) { continue }
        if (-not $PSCmdlet.ShouldProcess($name, "install")) { continue }
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        if (-not (Test-Path $key)) { New-Item -Force -Path $key | Out-Null }
        # In use by a running program: the copy that is there is the same font.
        try { Copy-Item -Force $f.FullName $to } catch { if (-not (Test-Path $to)) { throw } }
        New-ItemProperty -Path $key -Name $name -Value $to -PropertyType String -Force | Out-Null
        [void][Twentyy.Gdi]::AddFontResourceW($to)
        $new++
    }
    if ($new) {
        $r = [IntPtr]::Zero
        [void][Twentyy.Gdi]::SendMessageTimeout([IntPtr]0xffff, 0x1D, [IntPtr]::Zero, [IntPtr]::Zero, 2, 2000, [ref]$r) # WM_FONTCHANGE
        Did "$new fonts; restart the browser to see them"
    } elseif (-not $WhatIfPreference) { Ok "$($files.Count) fonts" }
}

# ---- vscode: the one version the servers match ------------------------------
function Find-Code {
    foreach ($d in "$env:LOCALAPPDATA\Programs\Microsoft VS Code", "$env:ProgramFiles\Microsoft VS Code") {
        $c = Join-Path $d "bin\code.cmd"
        if (Test-Path $c) { return $c }
    }
    return $null
}
function Stage-VSCode {
    Say "VS Code $VsCodeVersion"
    $code = Find-Code
    $have = if ($code) { @(Get-Output { & $code --version })[0] } else { "" }
    if ($have -eq $VsCodeVersion) { Ok "VS Code $have" }
    elseif ($have -and ([version]$have -gt [version]$VsCodeVersion)) {
        Write-Warning "VS Code $have is newer than the servers' ${VsCodeVersion}: Remote-WSL will not connect. Uninstall it and run this again."
    } elseif ($PSCmdlet.ShouldProcess("VS Code $VsCodeVersion", "install")) {
        $exe = Need-Kit "VSCodeUserSetup-x64-$VsCodeVersion.exe"
        $p = Start-Process $exe -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/MERGETASKS=!runcode,addtopath" -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "VS Code setup failed (exit $($p.ExitCode))" }
        $code = Find-Code
        if (-not $code) { throw "VS Code was installed, but code.cmd is not where it should be" }
        Did "installed VS Code"
    }
    Copy-Config (Join-Path $Kit "vscode-settings.json") "$env:APPDATA\Code\User\settings.json"
    if ($code) {
        $ext = @(Get-Output { & $code --list-extensions })
        foreach ($v in @(Get-ChildItem -Path (Join-Path $Kit "vsix") -Filter *.vsix -File -ErrorAction SilentlyContinue)) {
            $id = $v.BaseName -replace '-\d+(\.\d+)+$', ''
            if ($ext -contains $id) { Ok $id; continue }
            if ($PSCmdlet.ShouldProcess($id, "install")) {
                & $code --install-extension $v.FullName --force | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "could not install $id" }
                Did $id
            }
        }
    }
}

# ---- wezterm ----------------------------------------------------------------
function Stage-WezTerm {
    Say "WezTerm"
    $exe = @("$env:ProgramFiles\WezTerm\wezterm-gui.exe", "$env:LOCALAPPDATA\Programs\WezTerm\wezterm-gui.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($exe) { Ok $exe }
    elseif ($PSCmdlet.ShouldProcess("WezTerm", "install")) {
        $setup = Need-Kit "WezTerm-*-setup.exe"
        $p = Start-Process $setup -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART" -Wait -PassThru
        if ($p.ExitCode -ne 0) { throw "WezTerm setup failed (exit $($p.ExitCode))" }
        Did "installed WezTerm"
    }
    Copy-Config (Join-Path $Kit "wezterm.lua") "$env:USERPROFILE\.wezterm.lua"
}

# ---- distro: a new one, next to twentyx --------------------------------------
function Stage-Distro {
    Say "the $Distro distro"
    if (-not $script:User) {
        $script:User = ($env:USERNAME.ToLowerInvariant() -replace '[^a-z0-9_-]', '')
        if ($script:User -notmatch '^[a-z_]') { $script:User = "u" + $script:User }
    }
    if ($script:User -notmatch '^[a-z_][a-z0-9_-]{0,31}$') { throw "'$script:User' cannot be a Linux user: use -User" }
    if ((Get-Distros) -contains $Distro) { Ok "$Distro is there" }
    elseif ($PSCmdlet.ShouldProcess($Distro, "import into $InstallDir")) {
        $rootfs = Need-Kit "ubuntu-*-wsl-*"
        New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
        & wsl.exe --import $Distro $InstallDir $rootfs --version 2
        if ($LASTEXITCODE -ne 0) {
            throw "wsl --import failed (exit $LASTEXITCODE). With 0x80070569, run this script from an administrator window of this same account."
        }
        Did "imported $Distro"
    }
    if (-not $PSCmdlet.ShouldProcess($Distro, "first boot")) { return }
    # The first start after a boot can time out on a slow machine.
    foreach ($try in 1..3) {
        & wsl.exe -d $Distro -u root --exec /bin/true
        if ($LASTEXITCODE -eq 0) { break }
        if ($try -eq 3) { throw "$Distro does not start (exit $LASTEXITCODE)" }
        Start-Sleep 10
    }
    $fb = To-Wsl (Join-Path $Kit "first-boot.sh")
    $cargs = @()
    if ($Ca) { $cargs = @(To-Wsl $Ca) }
    & wsl.exe -d $Distro -u root --exec bash $fb $script:User @cargs
    if ($LASTEXITCODE -ne 0) { throw "first-boot.sh failed (exit $LASTEXITCODE)" }
    # wsl.conf is read at start, and only this distro may be stopped for it.
    & wsl.exe --terminate $Distro | Out-Null
    $who = (& wsl.exe -d $Distro --exec id -un)
    if ("$who".Trim() -ne $script:User) { throw "$Distro starts as '$who', not $script:User" }
    Ok "$Distro starts as $($script:User)"
}

# ---- release: twentyy itself --------------------------------------------------
function Stage-Release {
    Say "the release"
    if (-not (Test-Path (Join-Path $Release "MANIFEST"))) { throw "$Release is not a release folder (reassemble.sh makes it)" }
    if (-not $PSCmdlet.ShouldProcess($Distro, "install $Release")) { return }
    $rel = To-Wsl $Release
    & wsl.exe -d $Distro -u root --exec bash "$rel/install.sh" --from $rel
    if ($LASTEXITCODE -ne 0) { throw "install.sh failed (exit $LASTEXITCODE)" }
    & wsl.exe -d $Distro --exec bash (To-Wsl (Join-Path $Kit "user-setup.sh")) $rel
    if ($LASTEXITCODE -ne 0) { throw "user-setup.sh failed (exit $LASTEXITCODE)" }
    Ok "release installed and linked"
}

if ($Log) { Start-Transcript -Path $Log -Append | Out-Null }
try {
    if (Want "features") { Stage-Features }
    if ($script:reboot) {
        Say "restart Windows, then run this again"
        exit 3010
    }
    if (Want "ca") { Stage-Ca }
    if (Want "fonts") { Stage-Fonts }
    if (Want "vscode") { Stage-VSCode }
    if (Want "wezterm") { Stage-WezTerm }
    if (Want "distro") { Stage-Distro }
    if (Want "release") { Stage-Release }
    Say "done, $script:changed changes"
} finally {
    if ($Log) { Stop-Transcript | Out-Null }
}
exit 0
