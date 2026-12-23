#!/bin/sh
# Installs the POSH Wayland/XDG desktop entry and icon into ~/.local/share
# so GNOME/KDE/Wayland docks, taskbars, and Alt+Tab show the POSH icon.
set -e
repo_dir="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
apps_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
svg_dir="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps"
mkdir -p "$apps_dir" "$svg_dir"
cp -f "$repo_dir/assets/posh.svg" "$svg_dir/posh.svg"
sed "s|/home/sk/Code/posh-blood|$repo_dir|g" "$repo_dir/assets/posh.desktop" > "$apps_dir/posh.desktop"
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor" 2>/dev/null || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$apps_dir" 2>/dev/null || true
fi
echo "Installed POSH desktop entry ($apps_dir/posh.desktop) and icon ($svg_dir/posh.svg)"
