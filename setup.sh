#!/bin/bash
# Steam on the Omarchy desktop: Steam, the desktop Gaming Mode, Decky, PartyDeck. Run by dotfiles setup.sh (it asks
# first), or alone. Safe to re-run. x86_64 only. Run as you; it sudo's what needs it.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> steam: Steam, gamescope, KWin (PartyDeck's nested session)"
# Omarchy's installer picks the GPU's lib32 drivers first; it starts Steam once when done
command -v steam >/dev/null || omarchy install gaming steam
sudo pacman -S --needed --noconfirm gamescope kwin bubblewrap python-evdev jq

echo "==> steam: /usr/bin/steam with GDK_SCALE=1 and extest for Steam alone (etc/steam)"
sudo install -m755 "$REPO/etc/steam" /usr/bin/steam
# keep it through Steam package updates (a changed upstream one lands as /usr/bin/steam.pacnew)
grep -q '^NoUpgrade.*usr/bin/steam' /etc/pacman.conf || sudo sed -i '/^\[options\]/a NoUpgrade = usr/bin/steam' /etc/pacman.conf

echo "==> steam: scripts and launchers (links into ~/.local/bin, ~/.local/share/applications)"
mkdir -p ~/.local/bin ~/.local/share/applications ~/.config/systemd/user
ln -sfn "$REPO"/bin/* ~/.local/bin/
ln -sfn "$REPO"/applications/* ~/.local/share/applications/
# links to files this repo no longer has (steam-launch, its steam.desktop copy)
find ~/.local/bin ~/.local/share/applications -maxdepth 1 -xtype l -lname "$REPO/*" -delete
# Steam shortcuts made while these lived in dotfiles point at ~/bin. Steam rewrites shortcuts.vdf on exit, so only
# while it's closed. ponytail: one-off migration, delete once no machine has the old paths.
if ! pgrep -x steam >/dev/null; then
  for f in ~/.local/share/Steam/userdata/*/config/shortcuts.vdf; do
    [ -f "$f" ] && sed -i "s#$HOME/bin/\(partydeck-launch\|gaming-mode\)#$HOME/.local/bin/\1#g" "$f"
  done
elif grep -qs "$HOME/bin/\(partydeck-launch\|gaming-mode\)" ~/.local/share/Steam/userdata/*/config/shortcuts.vdf; then
  echo "    a Steam shortcut still runs ~/bin/...: quit Steam and re-run ~/steam/setup.sh"
fi

echo "==> steam: extest (Steam Controller cursor on Hyprland, preloaded by /usr/bin/steam (etc/steam) and gaming-mode)"
# x86_64 build: the Steam client is 64-bit, and AUR lib32-extest is 32-bit only; the repo pins i686 in .cargo/config.toml
if [ ! -f ~/.local/lib/libextest64.so ]; then
  command -v cargo >/dev/null || sudo pacman -S --needed --noconfirm rust
  tmp=$(mktemp -d)
  git clone -q --depth 1 https://github.com/Supreeeme/extest "$tmp" &&
    git -C "$tmp" apply "$REPO/patches/extest-size.patch" &&  # EXTEST_SIZE for Gaming Mode (bin/gaming-mode)
    cargo build -q --release --manifest-path "$tmp/Cargo.toml" --target x86_64-unknown-linux-gnu &&
    install -Dm755 "$tmp/target/x86_64-unknown-linux-gnu/release/libextest.so" ~/.local/lib/libextest64.so
  rm -rf "$tmp"
fi

echo "==> steam: PartyDeck (newest RyanAHayden/partydeck-patched build)"
mkdir -p ~/Applications
~/.local/bin/partydeck-launch --update

echo "==> steam: Decky Loader (as you, systemd/decky.service)"
hb=~/homebrew
mkdir -p "$hb"/{services,plugins,settings,data,themes,logs}
# installed once; Decky updates itself after that
if [ ! -x "$hb/services/PluginLoader" ]; then
  curl -fsSL -o "$hb/services/PluginLoader.new" \
    https://github.com/SteamDeckHomebrew/decky-loader/releases/latest/download/PluginLoader
  chmod +x "$hb/services/PluginLoader.new" && mv "$hb/services/PluginLoader.new" "$hb/services/PluginLoader"
fi
# plugins in decky-plugins.txt that aren't installed yet, from the store's newest version
python3 -I - "$REPO/decky-plugins.txt" "$hb/plugins" <<'EOF'
import glob, hashlib, io, json, sys, urllib.request, zipfile
want = [l.strip() for l in open(sys.argv[1]) if l.strip() and not l.startswith("#")]
have = {json.load(open(p)).get("name") for p in glob.glob(sys.argv[2] + "/*/plugin.json")}
# the store's CDN refuses Python's default User-Agent (403)
get = lambda url: urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "decky-setup"}), timeout=60).read()
store = {p["name"]: p for p in json.loads(get("https://plugins.deckbrew.xyz/plugins"))}
for name in want:
    if name in have:
        continue
    if name not in store:
        print(f"    {name}: not in the Decky store"); continue
    v = store[name]["versions"][0]
    data = get(f"https://cdn.tzatzikiweeb.moe/file/steam-deck-homebrew/versions/{v['hash']}.zip")
    if hashlib.sha256(data).hexdigest() != v["hash"]:
        print(f"    {name}: download doesn't match the store's hash, skipped"); continue
    zipfile.ZipFile(io.BytesIO(data)).extractall(sys.argv[2])
    print(f"    {name} {v['name']}")
EOF
# Steam opens CEF remote debugging (localhost only) when this file exists; Decky injects through it. Takes effect on
# Steam's next start (gaming-mode restarts Steam anyway).
touch ~/.steam/steam/.cef-enable-remote-debugging 2>/dev/null || echo "    no ~/.steam/steam yet: start Steam once, re-run"
ln -sfn "$REPO/systemd/decky.service" ~/.config/systemd/user/decky.service
systemctl --user daemon-reload
systemctl --user enable --now decky.service


echo "==> steam: Remote Play: remove the iGPU (etc/99-remove-igpu.rules)"
sudo install -m644 "$REPO/etc/99-remove-igpu.rules" /etc/udev/rules.d/
sudo rm -f /etc/udev/rules.d/99-hide-igpu-render.rules  # the old chmod rule
echo "    takes effect on the next boot"

# Remote Play from desktop Steam (etc/steam adds -pipewire): bin/screen-share-picker answers Steam's screen request
# (~/.config/hypr/xdph.conf custom_picker_binary, an Omarchy file). The old Gaming Mode switch on a stream is gone.
x=~/.config/hypr/xdph.conf
if [ -f "$x" ] && ! grep -q screen-share-picker "$x"; then
  sed -i "s|custom_picker_binary = .*|custom_picker_binary = $HOME/.local/bin/screen-share-picker|" "$x"
  grep -q custom_picker_binary "$x" || printf 'screencopy {\n    allow_token_by_default = true\n    custom_picker_binary = %s\n}\n' "$HOME/.local/bin/screen-share-picker" >> "$x"
fi
systemctl --user disable --now remote-play-gaming-mode.service 2>/dev/null; rm -f ~/.config/systemd/user/remote-play-gaming-mode.service
