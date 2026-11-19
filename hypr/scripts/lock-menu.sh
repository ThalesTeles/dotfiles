#!/bin/bash
# Menu de energia da tela de bloqueio (hyprlock): botão power no canto inferior esquerdo.
# Passando o mouse no botão abre a lista; clicar numa opção pede confirmação (2º clique em até 5 s).
#
#   lock-menu.sh power         -> texto do botão power (sempre visível)
#   lock-menu.sh item <nome>   -> texto de uma opção (vazio se o menu estiver fechado)
#   lock-menu.sh clique <nome> -> ação do clique (arma a confirmação ou executa)
#
# Itens: suspender hibernar reiniciar desligar. Cores vêm do colors.conf (Matugen).

DIR="${XDG_RUNTIME_DIR:-/tmp}"
ABERTO="$DIR/lockmenu-aberto"
ARMADO="$DIR/lockmenu-armado"
BASE=77    # distância (px) da borda inferior onde começa a 1ª opção
ALTURA=44  # altura de cada linha do menu
LARGURA=260
declare -A ROT=([suspender]=Suspender [hibernar]=Hibernar [reiniciar]=Reiniciar [desligar]=Desligar)
declare -A ICO=([suspender]=$'\uf186' [hibernar]=$'\uf2dc' [reiniciar]=$'\uf021' [desligar]=$'\uf011')
declare -A CMD=([suspender]="systemctl suspend" [hibernar]="systemctl hibernate" [reiniciar]="systemctl reboot" [desligar]="systemctl poweroff")
ORDEM=(suspender hibernar reiniciar desligar) # de baixo para cima

cor() { sed -n "s/^\\\$$1 = rgba(\\(......\\)..)/#\\1/p" "$HOME/.config/hypr/colors.conf"; }

altura_tela() {
    [[ -s "$DIR/lockmenu-h" ]] || hyprctl monitors -j | grep -m1 '"height"' | tr -dc 0-9 >"$DIR/lockmenu-h"
    cat "$DIR/lockmenu-h"
}

# define X e D (distância da borda inferior) do cursor
cursor() {
    local pos; pos=$(hyprctl cursorpos) || return 1
    X=${pos%%,*}; local y=${pos##*, }
    D=$(($(altura_tela) - y))
}

# 0 = menu aberto; mantém o estado em arquivo para o menu não fechar ao descer o mouse até as opções
menu_aberto() {
    cursor || return 1
    if ((X >= 0 && X < 74 && D >= 0 && D < BASE)); then : >"$ABERTO"; return 0; fi
    if [[ -e "$ABERTO" ]] && ((X >= 0 && X < LARGURA && D >= 0 && D < BASE + ALTURA * 4 + 6)); then return 0; fi
    rm -f "$ABERTO"; return 1
}

item_sob_cursor() { # imprime o nome do item sob o cursor (ou nada)
    ((X < LARGURA && D >= BASE)) || return
    local k=$(((D - BASE) / ALTURA))
    ((k >= 0 && k < 4)) && echo "${ORDEM[$k]}"
}

case "$1" in
power)
    if menu_aberto; then c=$(cor primary); else c=$(cor on_surface_variant); fi
    echo "<span foreground=\"$c\">  $(printf '\uf011')  </span>"
    ;;
item)
    n="$2"
    menu_aberto || exit 0
    sob=$(item_sob_cursor)
    quem=; quando=; [[ -r "$ARMADO" ]] && read -r quem quando <"$ARMADO"
    if [[ "$quem" == "$n" ]] && (($(date +%s) - ${quando:-0} < 5)); then
        echo "<span foreground=\"$(cor error)\">${ICO[$n]}  Confirmar ${ROT[$n],,}? clique de novo</span>"
    elif [[ "$sob" == "$n" ]]; then
        echo "<span foreground=\"$(cor primary)\">${ICO[$n]}  ${ROT[$n]}</span>"
    else
        echo "<span foreground=\"$(cor on_surface)\">${ICO[$n]}  ${ROT[$n]}</span>"
    fi
    ;;
clique)
    n="$2"
    menu_aberto || exit 0
    quem=; quando=; [[ -r "$ARMADO" ]] && read -r quem quando <"$ARMADO"
    if [[ "$quem" == "$n" ]] && (($(date +%s) - ${quando:-0} < 5)); then
        rm -f "$ARMADO"
        exec ${CMD[$n]}
    else
        echo "$n $(date +%s)" >"$ARMADO"
    fi
    ;;
esac
