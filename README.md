# steam

Steam on the Omarchy (Hyprland) desktop. [dotfiles](https://github.com/RyanAHayden/dotfiles) `setup.sh` asks
whether to set it up, clones this to `~/steam` and runs `~/steam/setup.sh`. Safe to re-run on its own.
x86_64 only. The Steam Deck is set up by [deck-config](https://github.com/RyanAHayden/deck-config) instead.

## What setup.sh does

- installs Steam (`omarchy install gaming steam`), gamescope, KWin and python-evdev
- installs `etc/steam` as `/usr/bin/steam`
- links `bin/*` into `~/.local/bin` and `applications/*` into `~/.local/share/applications`
- builds [extest](https://github.com/Supreeeme/extest) (x86_64, with `patches/extest-size.patch`) to
  `~/.local/lib/libextest64.so`
- installs or updates PartyDeck (`partydeck-launch --update`)
- installs Decky Loader to `~/homebrew` and runs it as a user service (`systemd/decky.service`). It also installs
  the plugins in `decky-plugins.txt` from the Decky store. Then it creates `~/.steam/steam/.cef-enable-remote-debugging`.
  Themes and plugin settings are the desktop's own, set up in Decky here (separate from the Deck's).
- installs `etc/99-remove-igpu.rules`: removes the Radeon 610M iGPU at boot, else Steam's Remote Play captures
  on it instead of gamescope's GPU and streams audio only

## Pieces

- `etc/steam`: replaces the package's `/usr/bin/steam` (a 2-line script), with `NoUpgrade` in `/etc/pacman.conf` so
  package updates keep it. Every way Steam starts ends there (launchers, `steam://` links, apps that run
  `/usr/bin/steam`), so it gives Steam alone `GDK_SCALE=1`, which keeps its UI at its own Interface scale (1.25, picked
  for both LG dual modes) whatever the session's `GDK_SCALE` is. It also preloads extest, because Hyprland ignores the
  XTEST input Steam uses for the Steam Controller's trackpad mouse and chords.
- `bin/gaming-mode`: "Gaming Mode", Steam's Deck UI (`-gamepadui -steamos3 -steampal`) in fullscreen gamescope.
  It closes desktop Steam first and brings it back afterwards, tray-only (`-silent`) so no window pops up. The Steam button opens it: dotfiles
  `.config/hypr/hyprland.lua` turns a Big Picture window into Gaming Mode, and `gamepad-stay-awake` catches the
  button press. Its log is `~/.local/state/gaming-mode.log`. `applications/gaming-mode.desktop` is its launcher entry.
- Remote Play: desktop Steam streams on its own. `etc/steam` adds `-pipewire` (Wayland capture) and
  `bin/screen-share-picker` (`setup.sh` points the portal's `~/.config/hypr/xdph.conf` at it) picks the focused screen for Steam's
  request without a dialog. A Proton/umu shortcut must keep Steam's `SteamGameId` (umu's `GAMEID`), or Steam never
  ties its window to the game and sends audio only.
- `bin/steamos-session-select`: Steam's "Switch to Desktop" calls this. Here it just closes Steam, which ends
  Gaming Mode.
- `bin/gamepad-stay-awake` (started by dotfiles `.config/hypr/autostart.lua`): keeps Omarchy's stay-awake on while
  a gamepad is in use, and opens Gaming Mode when a pad's Guide/Steam button is held for 2 s and released outside games. Taps, the power-on press and chords do nothing: another button (Steam + Y
  power-off) or a stick moved (Steam's volume chord) while Guide is held. Guide + right stick up/down sets display
  brightness (the Steam Controller puck is read from hidraw).
  `gamepad-stay-awake --test` runs its self-check.
- `bin/partydeck-launch`: starts PartyDeck (splitscreen). It first updates PartyDeck to the newest
  [partydeck-patched](https://github.com/RyanAHayden/partydeck-patched) release, and pins the settings these machines
  need. The Deck has the same script (deck-config `partydeck/`); keep the two identical. PartyDeck's game handlers
  (`~/.local/share/partydeck/handlers`) are game data, so they aren't in this repo.
- `systemd/decky.service`: Decky runs as you, not root, so plugins flagged `_root` (EmuDecky, Lossless Scaling)
  don't work. Steam's debugging port (localhost:8080) is open while Decky is set up: any program on this machine can
  drive Steam through it, the same as on the Deck. To undo: `systemctl --user disable --now decky` and delete
  `~/.steam/steam/.cef-enable-remote-debugging`.

## Gotchas

- Steam rewrites its config files when it exits (`shortcuts.vdf`, controller configs), so edit them only while
  Steam is closed.
- Bash reads a script while running it, so a `gaming-mode` started before an edit runs old or mixed code.
  Restart Gaming Mode before testing a change.
- Don't add `gamescope --expose-wayland` to gaming-mode: it broke PartyDeck's nested KWin.
