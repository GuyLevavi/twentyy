@echo off
rem twentyy on this Windows machine, from this clone. Safe to run again.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0windows\SETUP.ps1" %*
exit /b %ERRORLEVEL%
