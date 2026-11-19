#!/bin/bash
# Liga/desliga o monitor (DPMS) sem suspender: o sistema segue rodando em segundo plano.
#
#   tela.sh toggle  -> alterna (Fn+F7)
#   tela.sh off     -> desliga a luz da tela
#   tela.sh on      -> liga a tela
#
# Ignora chamadas com menos de 0,4 s da anterior (tecla repetida/apertada várias vezes seguidas).

TRAVA="${XDG_RUNTIME_DIR:-/tmp}/tela-sh-ultimo"
agora=$(date +%s%N)
ultimo=$(cat "$TRAVA" 2>/dev/null || echo 0)
if ((agora - ultimo < 400000000)); then exit 0; fi
echo "$agora" >"$TRAVA"

ligada() { hyprctl monitors -j | grep -q '"dpmsStatus": true'; }

case "${1:-toggle}" in
    off) acao=off ;;
    on) acao=on ;;
    toggle) ligada && acao=off || acao=on ;;
    *) echo "uso: $0 [toggle|on|off]" >&2; exit 1 ;;
esac

hyprctl dispatch "hl.dsp.dpms({action = \"$acao\"})"
