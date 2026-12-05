@echo off
title Leafious - Private upload (only you)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\publish-private.ps1"
pause
