#!/usr/bin/env bash
# Geliştirme kurulumu (kullanıcı dizinine)
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p ~/.local/bin ~/.config/systemd/user ~/.config/ai-sysdoc
ln -sf "$PWD/bin/ai-sysdoc" ~/.local/bin/ai-sysdoc
cp systemd/*.service ~/.config/systemd/user/
[[ -f ~/.config/ai-sysdoc/config ]] || printf 'AGENT=claude\nTERMINAL=auto\nMODE=readonly\n' > ~/.config/ai-sysdoc/config
for d in ~/.claude/skills ~/.codex/skills ~/.agents/skills; do
  mkdir -p "$d"; ln -sfn "$PWD/skills/sysdoc-diagnose" "$d/sysdoc-diagnose"
done
systemctl --user daemon-reload
echo "Kuruldu. Etkinleştir: systemctl --user enable --now ai-sysdoc-watch.service"
