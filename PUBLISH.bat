@echo off
title Leafious - Publish update to GitHub
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\publish.ps1"
pause
