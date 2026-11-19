#!/bin/bash
# VPN da UEPB (custom/vpn): o ícone só aparece com a unidade vpn-uepb viva E ao menos um túnel
# estabelecido. O estado vem de /run/vpn-uepb/ativa4|ativa6, que o updown.sh do libreswan cria/remove
# a cada subida/queda de túnel (DPD incluso). O tooltip mostra IPv4 e IPv6 separadamente.
if [[ "$1" == alternar ]]; then
    exec setsid -f ~/.config/hypr/scripts/vpn-uepb.sh alternar >/dev/null 2>&1
fi
d=/run/vpn-uepb
if systemctl is-active --quiet vpn-uepb; then
    t4=inativo; t6=inativo
    [[ -e $d/ativa4 ]] && t4="ativo ($(cat $d/ativa4 2>/dev/null))"
    [[ -e $d/ativa6 ]] && t6="ativo ($(cat $d/ativa6 2>/dev/null))"
    if [[ $t4 != inativo || $t6 != inativo ]]; then
        classe=ativo; [[ $t4 == inativo || $t6 == inativo ]] && classe=parcial
        printf '{"text": "%s", "class": "%s", "tooltip": "VPN da UEPB ativa\\nIPv4: %s\\nIPv6: %s\\nClique: desligar"}\n' \
            "$(printf '\U000F0582')" "$classe" "$t4" "$t6"
        exit 0
    fi
fi
echo '{"text": ""}'
