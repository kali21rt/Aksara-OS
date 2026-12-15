# Aksara OS: optional fish defaults. bash remains the system and login shell.
# Try it with `fish`; make it your login shell with `chsh -s /usr/bin/fish`.
if status is-interactive
    set -g fish_greeting
    set -g fish_color_autosuggestion 8a6a4a
    set -g fish_color_command d6be50
    set -g fish_color_param d6761e
    set -g fish_color_quote c4a03e
    set -g fish_color_error ff6b5a
    # lavat in the wallpaper's colors (pakem's aksara-lavat)
    if command -q aksara-lavat
        alias lavat aksara-lavat
    end
end
