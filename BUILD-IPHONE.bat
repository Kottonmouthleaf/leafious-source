@echo off
title Leafious - Build the iPhone app (on GitHub's Mac)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build-iphone.ps1"
pause
