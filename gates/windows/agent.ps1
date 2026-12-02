# Runs in the test VM at logon: takes base64 PowerShell from COM1, one script a
# line, runs it in a fresh powershell.exe (no stdin) and sends the output back.
$port = New-Object IO.Ports.SerialPort "COM1", 115200
$port.ReadBufferSize = 1048576
$port.NewLine = "`n"
$port.Open()
$port.WriteLine("@READY")
while ($true) {
    $line = $port.ReadLine().Trim()
    if ($line -eq "" -or $line -eq "@KILL") { continue }
    if ($line -eq "@PING") { $port.WriteLine("@READY"); continue }
    try {
        $src = "$env:TEMP\agent-run.ps1"
        [IO.File]::WriteAllText($src, [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line)))
        $si = New-Object Diagnostics.ProcessStartInfo "cmd.exe", "/c powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$src`" 2>&1 <NUL"
        $si.UseShellExecute = $false
        $si.RedirectStandardOutput = $true
        $si.StandardOutputEncoding = [Text.Encoding]::UTF8
        $p = [Diagnostics.Process]::Start($si)
        $t = $p.StandardOutput.ReadLineAsync()
        while ($true) {
            if ($t.Wait(200)) {
                if ($null -eq $t.Result) { break }
                $port.WriteLine($t.Result)
                $t = $p.StandardOutput.ReadLineAsync()
            } elseif ($port.BytesToRead -and $port.ReadLine().Trim() -eq "@KILL") {
                & taskkill.exe /T /F /PID $p.Id | Out-Null
                break
            }
        }
        [void]$p.WaitForExit(5000)
        $port.WriteLine("@DONE $($p.ExitCode)")
    } catch { $port.WriteLine("$_"); $port.WriteLine("@DONE 99") }
}
