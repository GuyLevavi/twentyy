# Runs in the test VM at logon: takes base64 PowerShell from COM1, one script a
# line, runs it in a fresh powershell.exe and sends the output back.
$port = New-Object IO.Ports.SerialPort "COM1", 115200
$port.ReadBufferSize = 1048576
$port.NewLine = "`n"
$port.Open()
$port.WriteLine("@READY")
while ($true) {
    $line = $port.ReadLine().Trim()
    if ($line -eq "") { continue }
    if ($line -eq "@PING") { $port.WriteLine("@READY"); continue }
    try {
        [IO.File]::WriteAllText("$env:TEMP\agent-run.ps1", [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line)))
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:TEMP\agent-run.ps1" 2>&1 | ForEach-Object { $port.WriteLine("$_") }
        $port.WriteLine("@DONE $LASTEXITCODE")
    } catch { $port.WriteLine("$_"); $port.WriteLine("@DONE 99") }
}
