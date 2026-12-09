@echo off
rem CalcFlow: makes a master workbook. A master is a CalcFlow.xlsx with no model: the templates and the connections
rem are set up in it once, and every project is made from it with the Setup.cmd written beside it.
rem Double-click this file. It asks for two folders and runs  CalcFlow.ps1 master  with them.
title CalcFlow - New master
echo Makes a master workbook: CalcFlow.xlsx with no model, set up once for every project, with Setup.cmd beside it.
echo A master that is already in the folder is kept as it is.
echo.
set "CF_TEMPLATES="
set "CF_OUT="
set /p "CF_TEMPLATES=The folder that holds your calc templates (paste its path, then Enter): "
set /p "CF_OUT=The folder to make the master in (it is made if it is not there): "
if not defined CF_TEMPLATES echo No templates folder was given: nothing was made.
if not defined CF_OUT echo No folder for the master was given: nothing was made.
if defined CF_TEMPLATES if defined CF_OUT "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0CalcFlow.ps1" master -Out "%CF_OUT:"=%" -Templates "%CF_TEMPLATES:"=%"
echo.
pause
