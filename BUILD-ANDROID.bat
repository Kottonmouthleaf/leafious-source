@echo off
title Leafious - Build Android app
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build-android.ps1"
