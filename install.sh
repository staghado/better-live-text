#!/bin/bash
set -e

REPO="staghado/better-live-text"
INSTALL_DIR="$HOME/.local/share/better-live-text"

info()  { printf "  \033[1;32m->\033[0m %s\n" "$1"; }
warn()  { printf "  \033[1;33m->\033[0m %s\n" "$1"; }
error() { printf "  \033[1;31m->\033[0m %s\n" "$1"; }

echo ""
echo "  better-live-text - Modern OCR for macOS"
echo ""

[[ "$(uname)" != "Darwin" ]] && error "macOS only" && exit 1

if ! command -v brew &>/dev/null; then
    error "homebrew not found"
    echo '    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
    exit 1
fi

info "checking dependencies..."
for pkg in llama.cpp hammerspoon jq; do
    if brew list "$pkg" &>/dev/null; then
        info "$pkg already installed"
    else
        info "installing $pkg..."
        brew install "$pkg" </dev/null
    fi
done

if [ -d "$INSTALL_DIR" ]; then
    info "updating better-live-text..."
    cd "$INSTALL_DIR"
    git fetch origin </dev/null 2>&1
    git reset --hard origin/main >/dev/null
else
    info "downloading better-live-text..."
    git clone -q "https://github.com/$REPO.git" "$INSTALL_DIR" </dev/null
    cd "$INSTALL_DIR"
fi

chmod +x src/better-live-text/run.sh

HAMMERSPOON_CONFIG="$HOME/.hammerspoon/init.lua"
mkdir -p "$HOME/.hammerspoon"

if grep -q "better-live-text" "$HAMMERSPOON_CONFIG" 2>/dev/null; then
    warn "hammerspoon config already exists, skipping"
else
    [ -f "$HAMMERSPOON_CONFIG" ] && cp "$HAMMERSPOON_CONFIG" "$HAMMERSPOON_CONFIG.backup.$(date +%s)"

    cat >> "$HAMMERSPOON_CONFIG" << 'LUAEOF'

-- better-live-text (https://github.com/staghado/better-live-text)
local bltDir = os.getenv("HOME") .. "/.local/share/better-live-text"
local alertStyle = {
    strokeWidth = 2,
    strokeColor = { white = 1, alpha = 0.25 },
    fillColor = { white = 0.1, alpha = 0.85 },
    textColor = { white = 1, alpha = 1 },
    textFont = ".AppleSystemUIFont",
    textSize = 24,
    radius = 12,
    atScreenEdge = 0,
    fadeInDuration = 0.1,
    fadeOutDuration = 0.2,
    padding = 20,
}

hs.hotkey.bind({"cmd", "shift"}, "o", function()
    local tmpfile = "/tmp/blt_capture.png"
    os.remove(tmpfile)

    hs.task.new("/usr/sbin/screencapture", function(code)
        if code ~= 0 then return end
        local f = io.open(tmpfile, "r")
        if not f then return end
        if f:seek("end") == 0 then f:close(); os.remove(tmpfile); return end
        f:close()

        local alert = hs.alert.show("⏳ Reading text...", alertStyle, 999)

        hs.task.new(bltDir .. "/src/better-live-text/run.sh", function(ocrCode)
            hs.alert.closeSpecific(alert)
            if ocrCode == 0 then
                hs.alert.show("✓ Text copied", alertStyle, 2)
                hs.sound.getByName("Pop"):play()
            else
                local s = hs.fnutils.copy(alertStyle)
                s.fillColor = { red = 0.3, green = 0.1, blue = 0.1, alpha = 0.85 }
                hs.alert.show("✗ Could not read text", s, 2)
                hs.sound.getByName("Basso"):play()
            end
        end, {tmpfile}):start()
    end, {"-i", tmpfile}):start()
end)
LUAEOF
    info "hammerspoon config added"
fi

pgrep -q "Hammerspoon" || open -a Hammerspoon 2>/dev/null || warn "start Hammerspoon manually"

echo ""
info "better-live-text installed successfully"
echo ""
echo "  next steps:"
echo "    1. grant Hammerspoon accessibility access"
echo "       System Settings → Privacy & Security → Accessibility"
echo "    2. click Hammerspoon menu bar icon → Reload Config"
echo "    3. Cmd+Shift+O → select region → paste"
echo ""
echo "  first run downloads the model (~846 MB). Subsequent runs are fast depending on text size in screenshots."
echo ""