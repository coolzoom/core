@echo off
rem Copyright (C) 2026-present  VMaNGOS  https://github.com/vmangos
rem
rem Windows one-shot setup wrapper. Usage:
rem   contrib\windows\setup.cmd              interactive menu
rem   contrib\windows\setup.cmd 1|2|3|4|5
rem   contrib\windows\setup.cmd deps|build|db|config|extract|run|start|stop|status
rem
rem Example (with client data extraction):
rem   set WOW_CLIENT=D:\baidudownload\wow112 && contrib\windows\setup.cmd extract

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
exit /b %ERRORLEVEL%
