#!/bin/bash
# Modo avião (custom/aviao): aparece só quando Wi-Fi e Bluetooth estão ambos bloqueados no rfkill
# (é o que a tecla de modo avião faz). Reage a eventos do rfkill, sem polling.
# Com argumento "alternar": desliga o modo avião (desbloqueia tudo) ou liga (bloqueia tudo).

# Quantos rádios (wlan/bluetooth) ainda estão liberados
liberados() {
    rfkill -n -o TYPE,SOFT,HARD | awk '$1 ~ /^(wlan|bluetooth)$/ && $2 == "unblocked" && $3 == "unblocked"' | wc -l
}

if [[ "$1" == alternar ]]; then
    if (($(liberados) == 0)); then
        rfkill unblock wifi bluetooth
        nmcli radio wifi on
        sleep 1
        bluetoothctl power on >/dev/null
    else
        rfkill block wifi bluetooth
    fi
    exit 0
fi

imprimir() {
    if (($(liberados) == 0)); then
        printf '{"text": "󰀝", "class": "ativo", "tooltip": "Modo avião ativo · Wi-Fi e Bluetooth bloqueados\\nClique: desativar · Dá para ligar só um pelo ícone dele"}\n'
    else
        echo '{"text": ""}'
    fi
}

imprimir
rfkill event | while read -r _; do
    imprimir
done
