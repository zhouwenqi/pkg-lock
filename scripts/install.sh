
#!/usr/bin/env sh

set -eu

REPO="zhouwenqi/pkg-lock"
INSTALL_DIR="${PKG_LOCK_INSTALL_DIR:-$HOME/.local/bin}"
VERSION="${PKG_LOCK_VERSION:-}"

info() {
    printf '\033[1;36m[INFO]\033[0m %s\n' "$1"
}

success() {
    printf '\033[1;32m[SUCCESS]\033[0m %s\n' "$1"
}

error() {
    printf '\033[1;31m[ERROR]\033[0m %s\n' "$1" >&2
}

# Check required commands
for cmd in curl tar install uname mktemp grep awk sed head basename; do
    command -v "$cmd" >/dev/null 2>&1 || {
        error "Required command not found: $cmd"
        exit 1
    }
done

# Detect operating system and architecture
OS="$(uname -s)"
ARCH="$(uname -m)"

case "$OS" in
    Linux)
        case "$ARCH" in
            x86_64|amd64)
                TARGET="x86_64-unknown-linux-gnu"
                ;;
            aarch64|arm64)
                TARGET="aarch64-unknown-linux-gnu"
                ;;
            *)
                error "Unsupported Linux architecture: $ARCH"
                exit 1
                ;;
        esac
        ;;
    Darwin)
        if command -v sysctl >/dev/null 2>&1 &&
            [ "$(sysctl -in hw.optional.arm64 2>/dev/null || true)" = "1" ]; then
            TARGET="aarch64-apple-darwin"
        else
            error "Only Apple Silicon Macs are supported."
            exit 1
        fi
        ;;
    *)
        error "Unsupported operating system: $OS"
        exit 1
        ;;
esac

# Prepare temporary directory
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT HUP INT TERM

# Get release information
if [ -z "$VERSION" ]; then
    info "Getting latest release..."

    curl -fsSL \
        "https://api.github.com/repos/$REPO/releases/latest" \
        -o "$TMP_DIR/release.json"

    VERSION="$(sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' \
        "$TMP_DIR/release.json" | head -n 1)"
fi

if [ -z "$VERSION" ]; then
    error "Unable to determine release version."
    exit 1
fi

VERSION="${VERSION#v}"
TAG="v$VERSION"
TARGET_ASSET="pkg-lock-$TARGET.tar.gz"
BASE_URL="https://github.com/$REPO/releases/download/$TAG"

# Download archive
info "Downloading pkg-lock $TAG..."

curl -fsSL "$BASE_URL/$TARGET_ASSET" \
    -o "$TMP_DIR/$TARGET_ASSET"

# Download and verify SHA256
info "Verifying SHA256 checksum..."

curl -fsSL "$BASE_URL/SHA256SUMS" \
    -o "$TMP_DIR/SHA256SUMS"

CHECKSUM="$(awk -v asset="$TARGET_ASSET" \
    '$2 == asset { print $1; exit }' "$TMP_DIR/SHA256SUMS")"

if [ -z "$CHECKSUM" ]; then
    error "Checksum not found for $TARGET_ASSET."
    exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
    printf '%s  %s\n' "$CHECKSUM" "$TARGET_ASSET" \
        > "$TMP_DIR/checksum.txt"

    (
        cd "$TMP_DIR"
        sha256sum -c checksum.txt
    )
elif command -v shasum >/dev/null 2>&1; then
    printf '%s  %s\n' "$CHECKSUM" "$TARGET_ASSET" \
        > "$TMP_DIR/checksum.txt"

    (
        cd "$TMP_DIR"
        shasum -a 256 -c checksum.txt
    )
else
    error "Neither sha256sum nor shasum is available."
    exit 1
fi

# Extract archive
info "Extracting archive..."

mkdir -p "$TMP_DIR/extract"
tar -xzf "$TMP_DIR/$TARGET_ASSET" -C "$TMP_DIR/extract"

if [ ! -f "$TMP_DIR/extract/pkg-lock" ]; then
    error "Executable pkg-lock not found in archive."
    exit 1
fi

# Install executable
info "Installing to $INSTALL_DIR..."

mkdir -p "$INSTALL_DIR"
install -m 755 "$TMP_DIR/extract/pkg-lock" "$INSTALL_DIR/pkg-lock"

if [ ! -x "$INSTALL_DIR/pkg-lock" ]; then
    error "Installation verification failed."
    exit 1
fi

# Add PATH entry to a shell configuration file
add_export_path() {
    CONFIG_FILE="$1"
    PATH_LINE="export PATH=\"$INSTALL_DIR:\$PATH\""

    if ! grep -Fqx "$PATH_LINE" "$CONFIG_FILE" 2>/dev/null; then
        printf '\n%s\n' "$PATH_LINE" >> "$CONFIG_FILE"
        info "Added installation directory to $CONFIG_FILE."
    else
        info "PATH configuration already exists in $CONFIG_FILE."
    fi
}

# Configure shell PATH
configure_path() {
    SHELL_NAME="$(basename "${SHELL:-sh}")"

    case "$SHELL_NAME" in
        bash)
            # Interactive Bash
            add_export_path "$HOME/.bashrc"

            # Login Bash
            if [ -f "$HOME/.bash_profile" ]; then
                add_export_path "$HOME/.bash_profile"
            elif [ -f "$HOME/.bash_login" ]; then
                add_export_path "$HOME/.bash_login"
            else
                add_export_path "$HOME/.profile"
            fi

            SOURCE_COMMAND='. "$HOME/.bashrc"'
            ;;

        zsh)
            # Interactive Zsh
            add_export_path "$HOME/.zshrc"

            # Login Zsh
            add_export_path "$HOME/.zprofile"

            SOURCE_COMMAND='. "$HOME/.zshrc"'
            ;;

        fish)
            FISH_CONFIG="$HOME/.config/fish/config.fish"
            FISH_LINE="fish_add_path \"$INSTALL_DIR\""

            mkdir -p "$HOME/.config/fish"

            if ! grep -Fqx "$FISH_LINE" "$FISH_CONFIG" 2>/dev/null; then
                printf '\n%s\n' "$FISH_LINE" >> "$FISH_CONFIG"
                info "Added installation directory to $FISH_CONFIG."
            else
                info "PATH configuration already exists in $FISH_CONFIG."
            fi

            SOURCE_COMMAND="fish_add_path \"$INSTALL_DIR\""
            ;;

        *)
            add_export_path "$HOME/.profile"
            SOURCE_COMMAND='. "$HOME/.profile"'
            ;;
    esac

    printf '\n'
    info "To use pkg-lock in the current terminal, run:"
    printf '  %s\n' "$SOURCE_COMMAND"
}

configure_path

printf '\n'
success "pkg-lock $TAG installed successfully!"
printf '\n'
printf 'Installation directory: %s\n' "$INSTALL_DIR"
printf 'Platform: %s\n' "$TARGET"
printf '\n'
printf 'Run: pkg-lock --help\n'
printf '\n'
