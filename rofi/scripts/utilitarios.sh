#!/usr/bin/env bash
# Aba "Scripts" do launcher (modo script do rofi; registrada no style-5.rasi).
# Menu em dois níveis: grupos (Google Drive, VPN da UEPB, Faculdade) → ações do grupo.
# O grupo aberto fica guardado em ROFI_DATA (protocolo de script do rofi).
# Para adicionar uma ação: uma linha no array do grupo e um caso no "case" abaixo.

VOLTAR="← Voltar"
GRUPOS=("Google Drive" "VPN da UEPB" "Faculdade" "Sistema")

DRIVE=(
    "Montar Google Drive (~/drive)"
    "Desmontar Google Drive"
    "Estado do Google Drive"
    "Reconectar Google Drive (token expirado)"
    "Sincronizar agora (bisync)"
    "Estado da sincronização (bisync)"
    "Suspender mesmo sincronizando"
)
VPN=(
    "Ligar VPN da UEPB"
    "Desligar VPN da UEPB"
)
FACULDADE=(
    "Organizar livros da faculdade agora"
)
SISTEMA=(
    "Atualizar pastas vazias ocultas (Dolphin)"
    "Abrir guia da organização de arquivos"
    "Ligar microfone do celular"
    "Desligar microfone do celular"
)

avisar() { notify-send -a "Scripts" "$1" "$2"; }
# roda desligado do rofi (senão ele fica aberto esperando a saída)
solto() { setsid -f "$@" >/dev/null 2>&1; }

menu() {  # $1 = id do grupo, $2 = prompt, demais = itens
    local id=$1 prompt=$2; shift 2
    printf '\0prompt\x1f%s\n\0data\x1f%s\n' "$prompt" "$id"
    [[ $id != raiz ]] && printf '%s\n' "$VOLTAR"
    printf '%s\n' "$@"
}
raiz() { menu raiz "Scripts" "${GRUPOS[@]}"; }

if [[ -z "$1" ]]; then raiz; exit 0; fi

if [[ "$1" == "$VOLTAR" ]]; then raiz; exit 0; fi
if [[ "${ROFI_DATA:-raiz}" == raiz ]]; then
    case "$1" in
        "Google Drive") menu drive "Drive" "${DRIVE[@]}" ;;
        "VPN da UEPB")  menu vpn "VPN" "${VPN[@]}" ;;
        "Faculdade")    menu faculdade "Faculdade" "${FACULDADE[@]}" ;;
        "Sistema")      menu sistema "Sistema" "${SISTEMA[@]}" ;;
        *) raiz ;;
    esac
    exit 0
fi

case "$1" in
    "Montar Google Drive"*)
        if mountpoint -q "$HOME/drive"; then
            avisar "Google Drive" "Já está montado em ~/drive."
        else
            avisar "Google Drive" "Montando ~/drive…"
            solto "$HOME/.config/hypr/scripts/montar-drive.sh"
        fi ;;
    "Desmontar Google Drive")
        if fusermount3 -u "$HOME/drive" 2>/dev/null; then
            avisar "Google Drive" "Desmontado."
        else
            avisar "Google Drive" "Não estava montado (ou há arquivos abertos nele)."
        fi ;;
    "Estado do Google Drive")
        if mountpoint -q "$HOME/drive"; then estado="Montado em ~/drive."; else estado="Não montado."; fi
        if timeout 20 rclone lsf gdrive: --max-depth 1 --dirs-only >/dev/null 2>&1; then
            token="Acesso ao Drive OK."
        else
            token="Sem acesso: token expirado ou sem internet."
        fi
        avisar "Google Drive" "$estado\n$token" ;;
    "Sincronizar agora"*)
        avisar "Drive" "Sincronizando… (aviso ao terminar)"
        solto bash -c 'systemctl --user start sincronizar-drive.service &&
            notify-send -a Scripts "Drive" "Sincronização concluída." ||
            notify-send -u critical -a Scripts "Drive" "A sincronização falhou. Veja ~/.local/state/sincronizar-drive.log"' ;;
    "Atualizar pastas vazias"*)
        avisar "Dolphin" "$(python3 -I "$HOME/documents/sistema/plano-organizacao/scripts/ocultar_vazias.py" atualizar 2>&1 | tail -n 1) — F5 no Dolphin"  ;;
    "Estado da sincronização"*)
        avisar "Sincronização (bisync)" "$("$HOME/.local/bin/drive-status")"; ;;
    "Suspender mesmo sincronizando")
        # -i ignora o bloqueio do systemd-inhibit do sincronizar.sh; o rclone retoma na próxima rodada
        solto bash -c 'sleep 1; systemctl suspend -i ||
            notify-send -u critical -a Scripts "Suspender" "Não foi possível suspender (permissão negada?)."' ;;
    "Reconectar Google Drive"*)
        solto kitty --title "Reconectar Google Drive" bash -c \
            'echo "Em \"Token already configured - replace it?\" responda y; nas outras, Enter (padrão)."; echo
             rclone config reconnect gdrive: && ~/.config/hypr/scripts/montar-drive.sh; echo; read -rp "Enter para fechar"' ;;
    "Ligar VPN da UEPB")
        solto "$HOME/.config/hypr/scripts/vpn-uepb.sh" ligar ;;
    "Desligar VPN da UEPB")
        solto "$HOME/.config/hypr/scripts/vpn-uepb.sh" desligar ;;
    "Organizar livros"*)
        # o serviço identifica os livros novos de faculdade/livros (IA), classifica pelo PPC, cria os links
        # nas disciplinas e envia ao gdrive:faculdade-livros; ao terminar ele mesmo avisa o resumo
        avisar "Livros" "Organizando os livros novos…"
        solto bash -c 'systemctl --user start livros-organizar.service ||
            notify-send -u critical -a Livros "Livros" "A organização falhou. Veja: journalctl --user -u livros-organizar -n 50"' ;;
    "Ligar microfone do celular")
        solto "$HOME/.config/hypr/scripts/mic-celular.sh" ligar ;;
    "Desligar microfone do celular")
        solto "$HOME/.config/hypr/scripts/mic-celular.sh" desligar ;;
    "Abrir guia da organização"*)
        solto xdg-open "$HOME/documents/sistema/organizacao-de-arquivos.md" ;;
esac
