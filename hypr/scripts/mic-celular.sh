#!/usr/bin/env bash
# Microfone do celular (Android 11+) como microfone do PC, via scrcpy + PipeWire.
#   mic-celular.sh ligar | desligar | alternar | estado
# Requisitos: depuração USB ligada no celular e o PC autorizado (cabo ou "adb connect IP:5555").
# Cria uma saída virtual ("celular") onde o scrcpy toca o áudio do microfone e uma entrada virtual
# ("Microfone-Celular") que lê essa saída; a entrada vira a padrão do sistema enquanto estiver ligado.
# O scrcpy roda como unidade transitória do systemd ("mic-celular"); nada fica instalado.

UNIDADE=mic-celular
SINK=mic_celular_sink
FONTE=mic_celular
ESTADO="${XDG_RUNTIME_DIR:-/tmp}/mic-celular"   # guarda os módulos carregados e a entrada anterior

avisar() { notify-send -a "Microfone do celular" -i audio-input-microphone "$1" "$2"; }
erro()   { notify-send -a "Microfone do celular" -u critical -i microphone-sensitivity-muted "$1" "$2"; }

ativo() { systemctl --user is-active --quiet "$UNIDADE"; }

remover_dispositivos() {
    [[ -f $ESTADO/modulos ]] && while read -r m; do pactl unload-module "$m" 2>/dev/null; done < "$ESTADO/modulos"
    if [[ -f $ESTADO/fonte-anterior ]]; then
        pactl set-default-source "$(cat "$ESTADO/fonte-anterior")" 2>/dev/null
    fi
    rm -rf "$ESTADO"
}

ligar() {
    if ativo; then avisar "Microfone do celular" "Já está ligado."; return 0; fi
    if ! adb get-state >/dev/null 2>&1; then
        erro "Celular não encontrado" "Conecte o cabo (ou adb connect IP:5555), ligue a depuração USB e aceite o aviso no celular."
        return 1
    fi
    systemctl --user reset-failed "$UNIDADE" 2>/dev/null
    remover_dispositivos   # sobras de uma sessão que caiu
    mkdir -p "$ESTADO"
    pactl get-default-source > "$ESTADO/fonte-anterior"
    {
        pactl load-module module-null-sink sink_name=$SINK \
            sink_properties=device.description=Celular-Saida-Virtual
        pactl load-module module-remap-source master=$SINK.monitor source_name=$FONTE \
            source_properties=device.description=Microfone-Celular
    } > "$ESTADO/modulos"
    # o PipeWire leva um instante para registrar a entrada nova; insiste até a troca pegar (máx. 5 s)
    for _ in {1..25}; do
        pactl set-default-source $FONTE 2>/dev/null
        [[ $(pactl get-default-source) == "$FONTE" ]] && break
        sleep 0.2
    done

    systemd-run --user --quiet --unit="$UNIDADE" --collect \
        --setenv=SDL_AUDIO_DRIVER=pulseaudio --setenv=PULSE_SINK=$SINK \
        scrcpy --audio-source=mic --no-video --no-window --require-audio
    sleep 3
    # o PipeWire (module-stream-restore) pode lembrar de outra saída para o "scrcpy" e ignorar o
    # PULSE_SINK; aí o áudio do microfone tocaria no fone/alto-falante. Move o stream à força.
    for _ in {1..10}; do
        ids=$(pactl -f json list sink-inputs | python3 -Ic 'import json,sys
print(*[i["index"] for i in json.load(sys.stdin) if i["properties"].get("application.name")=="scrcpy"])')
        [[ -n $ids ]] && { for i in $ids; do pactl move-sink-input "$i" $SINK; done; break; }
        sleep 0.5
    done
    if ativo; then
        avisar "Microfone do celular ligado" "Entrada padrão: Microfone-Celular."
    else
        remover_dispositivos
        erro "Não foi possível ligar" "Veja: journalctl --user -u $UNIDADE -n 30"
        return 1
    fi
}

desligar() {
    systemctl --user stop "$UNIDADE" 2>/dev/null
    remover_dispositivos
    avisar "Microfone do celular desligado" "A entrada anterior voltou a ser a padrão."
}

case "$1" in
    ligar)    ligar ;;
    desligar) desligar ;;
    alternar) if ativo; then desligar; else ligar; fi ;;
    estado)   if ativo; then echo ligado; else echo desligado; fi ;;
    *) echo "uso: $0 ligar|desligar|alternar|estado" >&2; exit 2 ;;
esac
