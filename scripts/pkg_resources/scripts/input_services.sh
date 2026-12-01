# Shared by scripts/install.sh, scripts/uninstall.sh and the .pkg
# postinstall. Source it; it only defines functions. It lives here because
# pkgbuild ships just this directory alongside postinstall.

# Stop the previously-installed instance, if any, so the new binary is
# used on next activation instead of the old one lingering until logout.
stop_sajilo() {
    local executable="${HOME:-}/Library/Input Methods/Sajilo.app/Contents/MacOS/Sajilo"
    # pkill -f takes a regex over the whole command line. Escape the path and
    # anchor it, so processes that merely mention the bundle don't match.
    local pattern
    pattern="^$(printf '%s' "$executable" | sed 's/[][\.*^$+?(){}|]/\\&/g')( |$)"
    # pkill returns non-zero when nothing matched; that's fine.
    pkill -f "$pattern" >/dev/null 2>&1 || true
}

# Re-register input sources. These daemons cache the input-method
# list; killing them forces a rescan. They auto-respawn.
# TextInputSwitcher (the Ctrl+Space switcher) ignores SIGTERM, so it
# needs SIGKILL.
restart_input_agents() {
    killall "TextInputMenuAgent"      >/dev/null 2>&1 || true
    killall -KILL "TextInputSwitcher" >/dev/null 2>&1 || true
    killall "ControlCenter"           >/dev/null 2>&1 || true
}
