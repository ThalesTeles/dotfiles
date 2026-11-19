#!/bin/bash
# Monta a conta "arquivosprofia" (remote gdrive-arquivosprofia) em ~/drive-arquivosprofia, somente leitura.
# Chamado pelo autostart do Hyprland; roda em segundo plano, então não atrasa o boot.

PONTO="$HOME/drive-arquivosprofia"
LOG="$HOME/.cache/rclone/montar-drive-arquivosprofia.log"

mkdir -p "$PONTO" "$(dirname "$LOG")"

if mountpoint -q "$PONTO"; then
    exit 0
fi

# Espera a rede até 2 minutos
for _ in $(seq 1 60); do
    if rclone lsf gdrive-arquivosprofia: --max-depth 1 --dirs-only >/dev/null 2>&1; then
        break
    fi
    sleep 2
done

rclone mount gdrive-arquivosprofia: "$PONTO" \
    --daemon \
    --read-only \
    --vfs-cache-mode minimal \
    --dir-cache-time 1000h \
    --poll-interval 1m \
    --umask 022 \
    --log-file "$LOG" \
    --log-level NOTICE

if ! mountpoint -q "$PONTO"; then
    notify-send -u critical "Google Drive (arquivosprofia)" "Falha ao montar ~/drive-arquivosprofia. Veja $LOG"
fi
