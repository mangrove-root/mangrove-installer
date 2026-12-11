# Which distro this is and how to handle its packages, for install-mangrove and uninstall-mangrove.
# Sourced, not run. Families:
#   arch    Arch and what's built on it (CachyOS, EndeavourOS, Manjaro, Garuda): pacman and the AUR
#   fedora  Fedora: dnf; mango comes from the Terra repository, Quickshell from Fedora or its COPR
#   suse    openSUSE Tumbleweed and Slowroll: zypper; mango and Quickshell from the openSUSE Build Service
# Debian and Ubuntu are refused: neither packages mango, and building it there means building
# wlroots and scenefx too.

distro_detect() {
    local id like
    # shellcheck source=/dev/null
    id=$(. "${MANGROVE_OS_RELEASE:-/etc/os-release}" 2>/dev/null && printf '%s' "${ID:-}")
    like=$(. "${MANGROVE_OS_RELEASE:-/etc/os-release}" 2>/dev/null && printf '%s' "${ID_LIKE:-}")
    distro_id=$id
    distro_name=$(. "${MANGROVE_OS_RELEASE:-/etc/os-release}" 2>/dev/null && printf '%s' "${PRETTY_NAME:-${NAME:-$id}}")
    family=
    case " $id $like " in
        *" arch "* | *" archlinux "*) family=arch ;;
        *" fedora "*) family=fedora ;;
        *" opensuse-tumbleweed "* | *" opensuse-slowroll "*) family=suse ;;
        *" suse "* | *" opensuse "*) family=suse-leap ;;
        *" debian "* | *" ubuntu "*) family=debian ;;
    esac
    # an Arch system without os-release still has pacman
    [[ -n $family ]] || { command -v pacman >/dev/null && family=arch; }
    return 0
}

# why this distro can't have Mangrove, or nothing when it can
distro_unsupported() {
    case $family in
        arch | fedora | suse) ;;
        suse-leap) echo "openSUSE Leap is too old for mango: use Tumbleweed or Slowroll" ;;
        debian) echo "$distro_name doesn't package mango, and building it here means building wlroots and scenefx as well. Mangrove runs on Arch-based systems, Fedora and openSUSE Tumbleweed" ;;
        *) echo "$distro_name isn't supported: Mangrove runs on Arch-based systems, Fedora and openSUSE Tumbleweed" ;;
    esac
}

pkg_has() {
    case $family in
        arch) pacman -Q "$1" >/dev/null 2>&1 ;;
        *) rpm -q --whatprovides "$1" >/dev/null 2>&1 ;;
    esac
}

# all of them or fail: what Mangrove can't run without
pkg_install() {
    (($#)) || return 0
    case $family in
        # a whole upgrade: Arch doesn't support installing against a partly upgraded system
        arch) sudo pacman -Syu --needed --noconfirm "$@" ;;
        fedora) sudo dnf install -y "$@" ;;
        suse) sudo zypper --non-interactive install --auto-agree-with-licenses "$@" ;;
    esac
}

# each on its own, so one that's missing or clashes is a warning, not a stop
pkg_try() {
    local package
    for package in "$@"; do
        pkg_has "$package" && continue
        case $family in
            arch) sudo pacman -S --needed --noconfirm "$package" ;;
            fedora) sudo dnf install -y "$package" ;;
            suse) sudo zypper --non-interactive install --auto-agree-with-licenses "$package" ;;
        esac >/dev/null 2>&1 || warn "skipped $package: it clashes with something here, or isn't available on $distro_name"
    done
}

pkg_remove() {
    (($#)) || return 0
    case $family in
        arch) sudo pacman -Rns --noconfirm "$@" ;;
        fedora) sudo dnf remove -y "$@" ;;
        suse) sudo zypper --non-interactive remove --clean-deps "$@" ;;
    esac
}

# --- what each family installs ---
# needed: Mangrove doesn't work without these. wanted: one by one, a missing one is only a warning.
# live_packages: what moving wallpapers need, if they're picked (--live-wallpapers): video
# through Qt Multimedia's FFmpeg backend, stills through ffmpeg, web pages through WebKitGTK on
# gtk-layer-shell (scripts/html-wallpaper).
distro_packages() {
    case $family in
        arch)
            needed=(
                # the desktop
                mangowm quickshell awww kitty fastfetch greetd xdg-desktop-portal-wlr xdg-desktop-portal-gtk
                # what the shell and its scripts run
                python imagemagick wl-clipboard cliphist grim slurp wlr-randr brightnessctl playerctl libnotify
                libqalculate fd xdg-utils polkit glib2 fontconfig btop pacman-contrib curl
                # the services behind the menus
                networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber upower
                # what the shell's file picker and Helium's dialogs use
                xdg-desktop-portal
                # app theming and fonts
                qt6ct kvantum adw-gtk-theme gsettings-desktop-schemas otf-monaspace ttf-nerd-fonts-symbols-mono
                noto-fonts noto-fonts-emoji
                # building Mangrove's patches into mango
                base-devel git meson ninja
                # default apps
                thunar
            )
            wanted=(power-profiles-daemon cava)
            live_packages=(qt6-multimedia qt6-multimedia-ffmpeg ffmpeg webkit2gtk-4.1 gtk-layer-shell python-gobject)
            ;;
        fedora)
            needed=(mangowm quickshell kitty greetd NetworkManager pipewire wireplumber python3 polkit curl)
            wanted=(
                awww fastfetch xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk
                ImageMagick wl-clipboard cliphist grim slurp wlr-randr brightnessctl playerctl libnotify
                qalculate fd-find xdg-utils glib2 fontconfig btop
                bluez pipewire-pulseaudio upower
                qt6ct kvantum adw-gtk3-theme gsettings-desktop-schemas google-noto-sans-fonts google-noto-color-emoji-fonts
                git meson ninja-build gcc
                Thunar power-profiles-daemon pciutils firefox cava
            )
            live_packages=(qt6-qtmultimedia ffmpeg-free webkit2gtk4.1 gtk-layer-shell python3-gobject)
            ;;
        suse)
            needed=(mangowm quickshell kitty greetd NetworkManager pipewire wireplumber python3 polkit curl)
            wanted=(
                awww fastfetch xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk
                ImageMagick wl-clipboard cliphist grim slurp wlr-randr brightnessctl playerctl libnotify-tools
                qalculate fd xdg-utils glib2-tools fontconfig btop
                bluez pipewire-pulseaudio upower
                qt6ct kvantum-qt6 adw-gtk3 gsettings-desktop-schemas google-noto-sans-fonts noto-coloremoji-fonts
                git meson ninja gcc
                thunar power-profiles-daemon pciutils MozillaFirefox cava
            )
            live_packages=(qt6-multimedia qt6-multimedia-imports ffmpeg-7 typelib-1_0-WebKit2-4_1 typelib-1_0-GtkLayerShell-0_1 python3-gobject)
            ;;
    esac
}

# --- repositories mango and Quickshell come from, outside Arch ---
distro_repos() {
    case $family in
        fedora)
            if ! dnf repolist 2>/dev/null | grep -q '^terra\b'; then
                say "Adding the Terra repository, for mango"
                # shellcheck disable=SC2016 # $releasever is dnf's, not the shell's
                sudo dnf install -y --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
                    --setopt='terra.gpgkey=https://repos.fyralabs.com/terra$releasever/key.asc' terra-release ||
                    die "couldn't add the Terra repository, where Fedora's mango comes from"
            fi
            if ! dnf -q info quickshell >/dev/null 2>&1; then
                say "Adding the Quickshell COPR"
                sudo dnf copr enable -y errornointernet/quickshell || die "couldn't add the Quickshell COPR"
            fi
            ;;
        suse)
            sudo zypper --non-interactive refresh >/dev/null || true
            local missing=() package
            for package in mangowm quickshell; do
                zypper -q --no-refresh info "$package" 2>/dev/null | grep -q '^Name' || missing+=("$package")
            done
            if ((${#missing[@]})); then
                say "Getting ${missing[*]} from the openSUSE Build Service"
                pkg_has opi || sudo zypper --non-interactive install opi || die "couldn't install opi"
                for package in "${missing[@]}"; do
                    # opi adds the build service project that has it; -n takes the first one it finds
                    opi -n "$package" || die "couldn't find $package on the openSUSE Build Service"
                done
            fi
            ;;
    esac
}

# The fonts Mangrove is drawn in, when the distro has no package for them: into ~/.local/share/fonts.
distro_fonts() {
    local fonts=$HOME/.local/share/fonts/mangrove
    [[ $family = arch ]] && return 0
    # noted, so the uninstaller takes these out again
    [[ -d $fonts ]] || echo ".local/share/fonts/mangrove" >>"$state/added-paths"
    if ! fc-list 2>/dev/null | grep -q 'Monaspace Neon'; then
        say "Getting the Monaspace font"
        mkdir -p "$fonts"
        python3 - "$fonts" <<'EOF' || warn "Monaspace didn't download: the shell falls back to another font"
import io, json, sys, urllib.request, zipfile
out = sys.argv[1]
release = json.load(urllib.request.urlopen("https://api.github.com/repos/githubnext/monaspace/releases/latest"))
asset = next(a for a in release["assets"] if a["name"].startswith("monaspace-static-") and a["name"].endswith(".zip"))
data = zipfile.ZipFile(io.BytesIO(urllib.request.urlopen(asset["browser_download_url"]).read()))
for name in data.namelist():
    if "Neon" in name and name.endswith(".otf"):
        with open(f"{out}/{name.rsplit('/', 1)[-1]}", "wb") as f:
            f.write(data.read(name))
EOF
    fi
    if ! fc-list 2>/dev/null | grep -q 'Symbols Nerd Font'; then
        say "Getting the Nerd Font symbols"
        mkdir -p "$fonts"
        curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/NerdFontsSymbolsOnly.tar.xz |
            tar -xJ -C "$fonts" --wildcards '*.ttf' || warn "the Nerd Font symbols didn't download: icons will be missing"
    fi
    fc-cache -f "$fonts" >/dev/null 2>&1 || true
}
