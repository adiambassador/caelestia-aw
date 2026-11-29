#!/usr/bin/env bash

set -euo pipefail

# CONFIG
SHELL_REPO="https://github.com/AdiAmbassador/caelestia-shell-aw.git"
CLI_REPO="https://github.com/AdiAmbassador/caelestia-cli-aw.git"

CLI_DEST="$(python3 -c 'import site; print(site.getsitepackages()[0])')/caelestia"

LOG_FILE="$(mktemp /tmp/caelestia_patch_XXXXXX.log)"

# COLORS & STYLING
GREEN="\033[1;32m"
BLUE="\033[1;34m"
CYAN="\033[1;36m"
YELLOW="\033[1;33m"
MAGENTA="\033[1;35m"
RED="\033[1;31m"
RESET="\033[0m"
BOLD="\033[1m"
DIM="\033[2m"

# borders
BORDER="━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# HELPER FUNCTIONS
spinner() {
    local pid=$1
    local msg=$2
    local delay=0.1
    local spin='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
    
    while kill -0 $pid 2>/dev/null; do
        for i in 0 1 2 3 4 5 6 7 8 9; do
            printf "\r${CYAN}[${spin:$i:1}]${RESET} $msg"
            sleep $delay
            if ! kill -0 $pid 2>/dev/null; then break; fi
        done
    done
    
    # Safely wait for background process under set -e
    local exit_code=0
    wait $pid || exit_code=$?
    
    if [ $exit_code -eq 0 ]; then
        printf "\r${GREEN}[✓]${RESET} $msg${RESET}  \n"
    else
        printf "\n\r${RED}[✗]${RESET} $msg${RESET}  \n"
        echo -e "${RED}An error occurred. Please check the log file for details: ${BOLD}$LOG_FILE${RESET}"
        exit $exit_code
    fi
}

log() {
    echo -e "${BLUE}[INFO]${RESET} $1"
}

success() {
    echo -e "${GREEN}[✓]${RESET} $1"
}

warn() {
    echo -e "${YELLOW}[⚠]${RESET} $1"
}

error() {
    echo -e "${RED}[✗]${RESET} $1"
}

detect_aur_helper() {
    if command -v paru >/dev/null 2>&1; then
        echo "paru"
    elif command -v yay >/dev/null 2>&1; then
        echo "yay"
    else
        echo ""
    fi
}

run_step() {
    local msg=$1
    shift
    
    # Run the command, append stderr to our central log file
    if "$@" &>>"$LOG_FILE"; then
        success "$msg"
    else
        error "Failed to patch: $msg"
        echo -e "${RED}An error occurred. Please check the log file for details: ${BOLD}$LOG_FILE${RESET}"
        exit 1
    fi
}

run_compile_step() {
    local msg=$1
    shift

    printf "${CYAN}[...]${RESET} %s..." "$msg"

    local exit_code=0
    while IFS= read -r line; do
        if [[ "$line" =~ ^EXIT_CODE:([0-9]+)$ ]]; then
            exit_code="${BASH_REMATCH[1]}"
            break
        fi

        echo "$line" >> "$LOG_FILE"

        if [[ "$line" =~ \[[[:space:]]*[0-9]+(/[0-9]+|%)\] ]]; then
            local match
            match=$(echo "$line" | grep -oE '\[[[:space:]]*[0-9]+(/[0-9]+|%)\]' | head -n1)
            printf "\r${CYAN}%s${RESET} %s... \033[K" "$match" "$msg"
        fi
    done < <( "$@" 2>&1; echo "EXIT_CODE:$?" )

    if [ "$exit_code" -eq 0 ]; then
        printf "\r${GREEN}[✓]${RESET} %s \033[K\n" "$msg"
    else
        printf "\n\r${RED}[✗]${RESET} Failed: %s\n" "$msg"
        echo -e "${RED}An error occurred. Please check the log file for details: ${BOLD}$LOG_FILE${RESET}"
        exit 1
    fi
}

header() {
    clear 2>/dev/null || true
    echo -e "${MAGENTA}"
    cat << "EOF"
		                ┏━╸┏━┓┏━╸╻  ┏━╸┏━┓╺┳╸╻┏━┓   ┏━┓╻ ╻
                        	┃  ┣━┫┣╸ ┃  ┣╸ ┗━┓ ┃ ┃┣━┫╺━╸┣━┫┃╻┃
            		        ┗━╸╹ ╹┗━╸┗━╸┗━╸┗━┛ ╹ ╹╹ ╹   ╹ ╹┗┻┛
EOF
    echo -e "${RESET}${BOLD}		            Caelestia Animated Wallpaper Patch Installer${RESET}"
    echo -e "${DIM}                                A feature addition fork of Caelestia${RESET}"
    echo -e "${DIM}                                           Version: 1.1.4${RESET}"
    echo -e "${DIM}                                      Patches: Caelestia 2.5.0${RESET}"
    echo
    echo -e "${CYAN}$BORDER${RESET}"
    echo
}

cleanup() {
    rm -rf /tmp/caelestia-shell-fork
    rm -rf /tmp/caelestia-cli-fork
}

trap cleanup EXIT

# main
header

echo -e "${MAGENTA}Starting installation of Caelestia Animated Wallpaper patches...${RESET}"
echo

# Clone repo
rm -rf /tmp/caelestia-shell-fork /tmp/caelestia-cli-fork

log "Cloning online shell fork..."
git clone --depth 1 "$SHELL_REPO" /tmp/caelestia-shell-fork >/dev/null 2>>"$LOG_FILE" &
spinner $! "Cloning shell repo"
echo

log "Cloning online CLI fork..."
git clone --depth 1 "$CLI_REPO" /tmp/caelestia-cli-fork >/dev/null 2>>"$LOG_FILE" &
spinner $! "Cloning CLI repo"
echo

# Dependencies
log "Installing system dependencies..."
if command -v pacman &>/dev/null; then
    run_step "Dependencies checked" bash -c '
        MISSING=$(pacman -T ffmpeg qt6-multimedia qt6-multimedia-ffmpeg cmake ninja || true)
        if [ -n "$MISSING" ]; then
            sudo pacman -S --noconfirm --overwrite "*" $MISSING
        fi
    '
fi

AUR_HELPER=$(detect_aur_helper)

# Check if Caelestia CLI is installed
if ! command -v caelestia &>/dev/null; then
    log "Caelestia CLI not found. Installing base caelestia-cli from AUR..."
    if [ -n "$AUR_HELPER" ]; then
        run_step "Base caelestia-cli installed" "$AUR_HELPER" -S --noconfirm --overwrite "*" caelestia-cli
    else
        error "caelestia command is missing and no AUR helper (yay/paru) was found to install it."
    fi
fi

# Check for broken libcava shared library links (e.g., following system library upgrades like sndio)
if [ -f /usr/lib/libcava.so ] && ldd /usr/lib/libcava.so 2>/dev/null | grep -q "not found"; then
    warn "libcava has broken shared library links. Rebuilding from AUR..."
    if [ -n "$AUR_HELPER" ]; then
        run_step "libcava rebuilt" "$AUR_HELPER" -S --rebuild --noconfirm libcava
    else
        warn "Could not rebuild libcava: no AUR helper found."
    fi
fi

# Check asusctl
if ! command -v asusctl &>/dev/null; then
    echo
    echo -ne "${YELLOW}asusctl is not present in your system. If you have an asus laptop with RGB keyboard, you will need to install asusctl for keyboard sync to work. If not, ignore. Proceed with patching? [y/n]${RESET} "
    read -r response
    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        error "Installation aborted by user."
        exit 1
    fi
    echo
fi

# AMD GPU & VA-API Hardware Acceleration Check
has_amd_gpu() {
    if grep -qs "0x1002" /sys/class/drm/card*/device/vendor 2>/dev/null; then
        return 0
    fi
    if command -v lspci &>/dev/null; then
        if lspci 2>/dev/null | grep -iE 'vga|3d|display' | grep -qiE 'amd|ati|advanced micro devices'; then
            return 0
        fi
    fi
    return 1
}

check_amd_vaapi() {
    if pacman -Q libva &>/dev/null && [ -f /usr/lib/dri/radeonsi_drv_video.so ]; then
        return 0
    fi
    return 1
}

set_vaapi_default() {
    local target_home="${HOME}"
    if [ -n "${SUDO_USER:-}" ]; then
        target_home="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
    fi

    mkdir -p "$target_home/.cache/caelestia"
    echo "vaapi" > "$target_home/.cache/caelestia/hwDecoder.txt"
    if [ -n "${SUDO_USER:-}" ]; then
        chown "$SUDO_USER:" "$target_home/.cache/caelestia/hwDecoder.txt" 2>/dev/null || true
    fi

    local conf="$target_home/.config/Unknown Organization/quickshell.conf"
    if [ -f "$conf" ]; then
        if grep -q "^hwDecoder=" "$conf"; then
            sed -i 's/^hwDecoder=.*/hwDecoder=vaapi/' "$conf"
        elif grep -q "\[WallpaperPauser\]" "$conf"; then
            sed -i '/\[WallpaperPauser\]/a hwDecoder=vaapi' "$conf"
        fi
    fi
}

if has_amd_gpu; then
    log "Checking hardware video decoding for AMD GPU..."
    if check_amd_vaapi; then
        success "AMD GPU detected with VA-API acceleration drivers (radeonsi) installed."
        set_vaapi_default
        success "VA-API configured as default video hardware decoder."
    else
        echo
        echo -ne "${YELLOW}AMD GPU detected, but VA-API hardware decoding drivers (mesa, libva) are missing.\nHardware acceleration significantly reduces CPU usage and temperature during video playback.\nWould you like to install VA-API drivers now? [y/n]${RESET} "
        read -r va_resp
        if [[ "$va_resp" =~ ^[Yy]$ ]]; then
            log "Installing VA-API drivers..."
            sudo pacman -S --needed --noconfirm mesa libva libva-utils
            set_vaapi_default
            success "VA-API drivers installed and configured as default hardware decoder."
        else
            warn "Skipping VA-API drivers installation. Hardware decoding will remain disabled."
        fi
        echo
    fi
fi

# Patching
log "Building and installing shell modules and services..."
run_step "CMake configuration" cmake -B /tmp/caelestia-shell-fork/build \
    -S /tmp/caelestia-shell-fork \
    -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_INSTALL_SYSCONFDIR=/etc \
    -DCMAKE_BUILD_TYPE=Release \
    -DVERSION="2.5.0"

run_compile_step "Compiling C++ plugins" cmake --build /tmp/caelestia-shell-fork/build
run_step "Shell files patched" sudo cmake --install /tmp/caelestia-shell-fork/build

log "Patching CLI files..."
run_step "CLI patched successfully" bash -c "sudo cp -a /tmp/caelestia-cli-fork/src/caelestia/. \"$CLI_DEST/\""
echo



# Restart
log "Restarting Caelestia service..."
(
    caelestia shell -k || true
    sleep 1.5
) >/dev/null 2>>"$LOG_FILE" &
spinner $! "Stopping Caelestia"

nohup caelestia shell -d >>"$LOG_FILE" 2>&1 &
success "Caelestia restarted in background"
echo
echo -e "${GREEN}$BORDER${RESET}"
echo -e "${BOLD}${GREEN}                                      Installation Complete! ${RESET}"
echo -e "${GREEN}$BORDER${RESET}"
echo
echo -e " ${CYAN}Add your videos to:${RESET} ${BOLD}~/Pictures/Wallpapers/Animated${RESET}"
echo -e " Open the launcher and ${YELLOW}refresh thumbnails${RESET} to see your videos."
echo -e " ${DIM}Full log available at:${RESET} ${BOLD}$LOG_FILE${RESET}"
echo
echo
echo -ne "${YELLOW}Would you like to check out the wallpapers repo[1] or clone it locally[2] ? [1/2/n]${RESET} "
read -r wp_resp
if [[ "$wp_resp" == "1" ]]; then
    if command -v xdg-open &>/dev/null; then
        xdg-open "https://github.com/adiambassador/wallpapers" &>/dev/null || true
    fi
    echo -e "${GREEN}Opening in browser...${RESET}"
elif [[ "$wp_resp" == "2" ]]; then
    log "Cloning wallpapers repo..."

    DOTFILES_PARENT="$(dirname "$(dirname "$(realpath "$0")")")"
    TARGET_DIR="$(dirname "$DOTFILES_PARENT")/wallpapers"

    if [ ! -d "$TARGET_DIR" ]; then
        git clone https://github.com/adiambassador/wallpapers.git "$TARGET_DIR"
        success "Cloned wallpapers to $TARGET_DIR"
    else
        warn "Directory $TARGET_DIR already exists."
    fi
fi
echo
