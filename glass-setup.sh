#!/usr/bin/env bash
# Aplica o efeito glassmorphism no Zed de acordo com o ambiente.
# Uso: bash ~/.config/zed/glass-setup.sh [--off]
set -euo pipefail

SETTINGS="${XDG_CONFIG_HOME:-$HOME/.config}/zed/settings.json"
EXT_UUID="blur-my-shell@aunetx"
ZED_CLASS="dev.zed.Zed"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }

# Troca o valor de "background.appearance" no settings.json (transparent | blurred | opaque)
set_appearance() {
  [[ -f "$SETTINGS" ]] || { warn "settings.json não encontrado em $SETTINGS"; return; }
  sed -i -E "s/(\"background\.appearance\"[[:space:]]*:[[:space:]]*)\"[a-z]+\"/\1\"$1\"/" "$SETTINGS"
  info "Zed: background.appearance = \"$1\""
}

# ---------- GNOME + Blur my Shell ----------
bms() {
  local dir="$HOME/.local/share/gnome-shell/extensions/$EXT_UUID/schemas"
  if [[ -d "$dir" ]]; then
    gsettings --schemadir "$dir" "$@"
  else
    gsettings "$@"
  fi
}

gnome_setup() {
  set_appearance transparent

  if ! gnome-extensions list 2>/dev/null | grep -qx "$EXT_UUID"; then
    info "Blur my Shell não está instalado; pedindo instalação ao GNOME Shell (confirme na janela que abrir)..."
    gdbus call --session --dest org.gnome.Shell.Extensions \
      --object-path /org/gnome/Shell/Extensions \
      --method org.gnome.Shell.Extensions.InstallRemoteExtension "$EXT_UUID" >/dev/null \
      || { warn "Falhou. Instale manualmente: https://extensions.gnome.org/extension/3193/blur-my-shell/"; return 1; }
  fi
  gnome-extensions enable "$EXT_UUID" 2>/dev/null || true

  local K=org.gnome.shell.extensions.blur-my-shell.applications
  bms set $K whitelist "['$ZED_CLASS']"
  bms set $K opacity 255
  bms set $K dynamic-opacity false
  bms set $K sigma 50
  bms set $K brightness 0.8
  bms set $K blur true
  info "Blur my Shell: blur ativado só para o Zed. Reabra a janela do Zed."
}

gnome_off() {
  set_appearance opaque
  bms set org.gnome.shell.extensions.blur-my-shell.applications blur false 2>/dev/null || true
  info "Blur do Zed desativado."
}

# ---------- Hyprland ----------
hypr_setup() {
  set_appearance transparent
  local conf="$HOME/.config/hypr/hyprland.conf"
  if [[ -f "$conf" ]] && ! grep -q "$ZED_CLASS" "$conf"; then
    cat >> "$conf" <<EOF

# Zed glassmorphism (glass-setup.sh)
windowrulev2 = opacity 1.0 override 1.0 override, class:^($ZED_CLASS)\$
EOF
    info "Regra do Zed adicionada em $conf"
  fi
  warn "Confirme que 'decoration { blur { enabled = true } }' está ativo no hyprland.conf."
}

# ---------- Detecção ----------
OFF=false; [[ "${1:-}" == "--off" ]] && OFF=true
OS="$(uname -s)"
DE="${XDG_CURRENT_DESKTOP:-}"

if [[ "$OS" == "Darwin" ]]; then
  $OFF && set_appearance opaque || set_appearance blurred
elif [[ "$DE" == *Hyprland* ]]; then
  $OFF && set_appearance opaque || hypr_setup
elif [[ "$DE" == *KDE* ]]; then
  if $OFF; then set_appearance opaque
  elif [[ "${XDG_SESSION_TYPE:-}" == "wayland" ]]; then set_appearance blurred
  else
    set_appearance transparent
    warn "KDE em X11: ative 'Desfoque' em Configurações → Efeitos da área de trabalho."
  fi
elif [[ "$DE" == *GNOME* ]]; then
  $OFF && gnome_off || gnome_setup
else
  set_appearance transparent
  warn "Ambiente '$DE' não reconhecido: janela ficou transparente, mas o blur depende do seu compositor."
fi
