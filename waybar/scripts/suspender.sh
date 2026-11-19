#!/bin/bash
# Suspende; se a sincronização do Drive estiver segurando o sleep, avisa no dunst com o progresso.
if systemd-inhibit --list --what=sleep 2>/dev/null | grep -q sincronizar-drive; then
    dunstify -a Suspender -u critical -r 9102 "Suspensão bloqueada" "A sincronização com o Drive está em andamento." 
    ~/.local/bin/drive-status --notificar
    exit 0
fi
exec systemctl suspend
