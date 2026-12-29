#!/usr/bin/env bash
# Сборка для Steam: build/windows, build/linux и сценарий загрузки build/steam/app.vdf.
# Номера берутся из Steamworks:  STEAM_APP=123450 tools/build.sh   (депо по умолчанию — APP+1 и APP+2)
set -euo pipefail
cd "$(dirname "$0")/.."
ver=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
tpl="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$(godot --version | grep -oE '^[0-9.]+\.(stable|rc[0-9]+|beta[0-9]+)')"
[ -f "$tpl/linux_release.x86_64" ] && [ -f "$tpl/windows_release_x86_64.exe" ] || { echo "Нет шаблонов экспорта в $tpl"; exit 1; }
mkdir -p build/windows build/linux build/steam
godot --headless --path . --import
for q in "Windows build/windows/SkiRush.exe" "Linux build/linux/SkiRush.x86_64"; do
	set -- $q
	rm -f "$2" "${2%.*}.pck"
	godot --headless --path . --export-release "$1" "$2"
	[ -s "$2" ] && [ -s "${2%.*}.pck" ] || { echo "Сборка $1 не получилась"; exit 1; }
	cp tools/steam/LICENSES.txt "$(dirname "$2")/"
done
chmod +x build/linux/SkiRush.x86_64
if [ -n "${STEAM_APP:-}" ]; then
	sed -e "s/@APP@/$STEAM_APP/; s/@VERSION@/$ver/; s/@WIN@/${STEAM_WIN:-$((STEAM_APP + 1))}/; s/@LIN@/${STEAM_LIN:-$((STEAM_APP + 2))}/" tools/steam/app.vdf.in > build/steam/app.vdf
	echo "Загрузка: steamcmd +login ЛОГИН +run_app_build \"$PWD/build/steam/app.vdf\" +quit"
fi
du -sh build/windows build/linux
