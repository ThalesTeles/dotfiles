#!/usr/bin/env bash
# VPN da UEPB (IPsec/IKEv1 agressivo + XAuth, o mesmo do VPN-UEPB.sh oficial), sem tocar em /etc.
#   vpn-uepb.sh ligar | desligar | alternar | estado
# Usa o libreswan: o daemon "pluto" roda como unidade transitória do systemd ("vpn-uepb"), com
# configuração, segredos e banco NSS próprios (ver abaixo). Nada é gravado em /etc; a unidade some
# ao desligar/reiniciar. O DNS do sistema não é alterado (ver ~/.config/vpn-uepb/updown.sh).
# CPF fica em ~/.local/share/vpn-uepb/cpf; a senha do SUAP é pedida a cada vez e nunca vai para o disco
# (só existe por segundos em tmpfs, no $XDG_RUNTIME_DIR, e é apagada logo depois da conexão).

UNIDADE=vpn-uepb
SERVIDOR=200.129.73.145
DADOS="$HOME/.local/share/vpn-uepb"
NSS="$DADOS/nss"
RUNDIR=/run/vpn-uepb
CTL=$RUNDIR/pluto.ctl
UPDOWN="$HOME/.config/vpn-uepb/updown.sh"

# --- modo "askpass": o sudo -A chama este mesmo arquivo para pedir a senha do computador no rofi
if [[ -n $VPN_UEPB_ASKPASS ]]; then
    exec rofi -dmenu -password -p "Senha do computador (VPN UEPB)" -theme-str 'listview { enabled: false; }' </dev/null
fi

avisar() { notify-send -a "VPN" -i network-vpn "$1" "$2"; }
erro()   { notify-send -a "VPN" -u critical -i network-vpn-disconnected "$1" "$2"; }
atualizar_waybar() { pkill -RTMIN+12 waybar; }
hex() { printf %s "$1" | od -An -tx1 | tr -d ' \n'; }

# Estado real: unidade rodando E ao menos um túnel (IPv4/IPv6) estabelecido. O updown.sh cria/remove
# /run/vpn-uepb/ativa4 e ativa6 a cada subida/queda de túnel (inclui queda por DPD); não precisa de root
ativa() { systemctl is-active --quiet "$UNIDADE" && [[ -e $RUNDIR/ativa4 || -e $RUNDIR/ativa6 ]]; }

# Roda comandos como root com UM pedido de senha (rofi), via sudo -A
como_root() { VPN_UEPB_ASKPASS=1 SUDO_ASKPASS="$(readlink -f "$0")" sudo -A "$@"; }

desligar() {
    if ! systemctl is-active --quiet "$UNIDADE"; then
        avisar "VPN da UEPB" "Já estava desligada."; atualizar_waybar; return 0
    fi
    # parar o pluto desfaz o túnel, as políticas e as rotas
    if como_root systemctl stop "$UNIDADE"; then
        avisar "VPN da UEPB desligada" "O tráfego voltou a sair pela sua rede normal."
    else
        erro "VPN da UEPB" "Não consegui desligar (senha errada?). Tente de novo."
    fi
    atualizar_waybar
}

ligar() {
    if ativa; then avisar "VPN da UEPB" "Já está ativa."; atualizar_waybar; return 0; fi
    command -v ipsec >/dev/null || { erro "VPN da UEPB" "Falta o libreswan (yay -S libreswan)."; return 1; }

    # banco NSS próprio do pluto (vazio, sem senha; só criado uma vez)
    if [[ ! -f $NSS/cert9.db ]]; then
        mkdir -p "$NSS" && certutil -N -d "sql:$NSS" --empty-password || { erro "VPN da UEPB" "Não consegui criar o banco NSS."; return 1; }
    fi

    local cpf senha psk
    cpf=$(cat "$DADOS/cpf" 2>/dev/null)
    if [[ -z $cpf ]]; then
        cpf=$(rofi -dmenu -p "CPF (login da VPN)" -theme-str 'listview { enabled: false; }' </dev/null) || return 1
        [[ -n $cpf ]] || return 1
    fi
    # uso por automação/teste: senha em arquivo tmpfs (apagado após a leitura)
    if [[ -n $VPN_UEPB_SENHA_ARQ && -r $VPN_UEPB_SENHA_ARQ ]]; then
        senha=$(<"$VPN_UEPB_SENHA_ARQ"); rm -f "$VPN_UEPB_SENHA_ARQ"
    else
        senha=$(rofi -dmenu -password -p "Senha do SUAP" -theme-str 'listview { enabled: false; }' </dev/null) || return 1
    fi
    # -theme-str 'listview { enabled: false; }' </dev/null) || return 1
    [[ -n $senha ]] || return 1
    if [[ $senha == *\"* || $senha == *\\* ]]; then
        erro "VPN da UEPB" "Senha com aspas ou barra invertida ainda não é suportada pelo script."; return 1
    fi
    psk=$(cat "$DADOS/psk") || { erro "VPN da UEPB" "Falta $DADOS/psk"; return 1; }

    # Configuração e segredos temporários (tmpfs, 0700): apagados ao final
    local tmp; tmp=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/vpn-uepb.XXXXXX") || return 1
    trap 'rm -rf "$tmp"' RETURN
    local conf="$tmp/ipsec.conf" sec="$tmp/ipsec.secrets"
    cat > "$conf" <<CONF
config setup
    ikev1-policy=accept
    logappend=no

conn uepb4
    type=tunnel
    ikev2=no
    authby=secret
    aggrmode=yes
    left=%defaultroute
    leftmodecfgclient=yes
    leftxauthclient=yes
    leftusername=$cpf
    modecfgpull=yes
    dpddelay=20
    dpdtimeout=60
    dpdaction=clear
    leftupdown=$UPDOWN
    right=$SERVIDOR
    rightid=%any
    rightsubnet=0.0.0.0/0
    ike=aes256-sha2_512-dh20
    esp=aes256-sha2_512-dh20
    auto=add
CONF
    cat > "$sec" <<SEC
%any %any : PSK 0x$(hex "$psk")
$cpf : XAUTH "$senha"
SEC
    chmod 600 "$conf" "$sec"
    unset senha psk

    avisar "VPN da UEPB" "Conectando…"
    # Bloco único como root (uma senha): sobe o pluto isolado, carrega a conexão e inicia o túnel
    if ! como_root bash -c '
        unid=$1; conf=$2; sec=$3; nss=$4; run=$5; ctl=$6; dados=$7
        mkdir -p "$run" "$dados/ipsec.d"; chmod 755 "$run"; rm -f "$run"/ativa4 "$run"/ativa6
        systemd-run --quiet --unit="$unid" --collect --service-type=exec             /usr/bin/ipsec pluto --nofork --stderrlog --config "$conf" --rundir "$run"             --secretsfile "$sec" --ipsecdir "$dados/ipsec.d" --nssdir "$nss" || exit 1
        for _ in $(seq 50); do [ -S "$ctl" ] && break; sleep 0.1; done
        /usr/bin/ipsec addconn --config "$conf" --ctlsocket "$ctl" uepb4 || exit 1
        /usr/bin/ipsec whack --ctlsocket "$ctl" --name uepb4 --initiate || exit 1
    ' _ "$UNIDADE" "$conf" "$sec" "$NSS" "$RUNDIR" "$CTL" "$DADOS"; then
        como_root systemctl stop "$UNIDADE" 2>/dev/null
        erro "VPN da UEPB: falha ao conectar" "Confira CPF/senha do SUAP. Detalhes: journalctl -u $UNIDADE"
        atualizar_waybar; return 1
    fi

    # o whack pode voltar antes do fim da negociação: espera o updown registrar o túnel (até 30 s)
    for _ in $(seq 150); do
        [[ -e $RUNDIR/ativa4 || -e $RUNDIR/ativa6 ]] && break
        systemctl is-active --quiet "$UNIDADE" || break
        sleep 0.2
    done
    if ! ativa; then
        como_root systemctl stop "$UNIDADE" 2>/dev/null
        erro "VPN da UEPB: túnel não subiu" "Detalhes: journalctl -u $UNIDADE"
        atualizar_waybar; return 1
    fi
    printf %s "$cpf" > "$DADOS/cpf"; chmod 600 "$DADOS/cpf"
    avisar "VPN da UEPB ativa" "Todo o tráfego passa pela UEPB. Clique no ícone da barra para desligar."
    atualizar_waybar
}

case "$1" in
    ligar)    ligar ;;
    desligar) desligar ;;
    alternar) if ativa; then desligar; else ligar; fi ;;
    estado)   ativa && echo ativa || echo desligada ;;
    *) echo "uso: ${0##*/} ligar|desligar|alternar|estado" >&2; exit 2 ;;
esac
