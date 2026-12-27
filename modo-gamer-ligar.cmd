@echo off
rem Modo gamer completo: fecha segundo plano, navegadores, VS Code e app do Claude, pausa servicos (pede UAC), encerra orfaos.
rem Rode por este atalho, FORA do VS Code. Para voltar: modo-gamer-desligar.cmd
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0modo-gamer.ps1" -Ligar -Tudo -Admin -Orfaos
echo.
pause
