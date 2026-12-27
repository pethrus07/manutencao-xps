@echo off
rem Volta do modo gamer: energia, Modo de Jogo, notificacoes, servicos e reabre o que estava aberto.
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0modo-gamer.ps1" -Desligar
echo.
pause
