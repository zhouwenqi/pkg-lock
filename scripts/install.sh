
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

for cmd in curl tar uname; do
    command -v "$cmd" >/dev/null 2>&1 || {
        error "Required command not found: $cmd"
        exit 1
    }
done

OS="$(uname -s)"
ARCH="$(uname -m)"

case "$OS" in
    Linux)
        case "$ARCH" in
            x86_64|amd64) TARGET="x86_64-unknown-linux-gnu" ;;
            aarch64|arm64) TARGET="aarch64-unknown-linux-gnu" ;;
            *)
                error "Unsupported architecture: $ARCH"
                exit 1
                ;;
        esac
        ;;
    Darwin)
        case "$ARCH" in
            x86_64|amd64) TARGET="x86_64-apple-darwin" ;;
            arm64|aarch64) TARGET="aarch64-apple-darwin" ;;
            *)
                error "Unsupported architecture: $ARCH"
                exit 1
                ;;
        esac
        ;;
    *)
        error "Unsupported operating system: $OS"
        exit 1
        ;;
esac

if [ -z "$VERSION" ]; then
    info "Getting latest release..."
    VERSION="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
        | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)"
fi

if [ -z "$VERSION" ]; then
    error "Unable to determine release version."
    exit 1
fi

VERSION="${VERSION#v}"

ASSET="pkg-lock-${TARGET}.tar.gz"
URL="https://github.com/$REPO/releases/download/v$VERSION/$ASSET"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

info "Downloading pkg-lock v$VERSION..."
curl -fL "$URL" -o "$TMP_DIR/pkg-lock.tar.gz"

info "Extracting archive..."
tar -xzf "$TMP_DIR/pkg-lock.tar.gz" -C "$TMP_DIR"

mkdir -p "$INSTALL_DIR"
install -m 755 "$TMP_DIR/pkg-lock" "$INSTALL_DIR/pkg-lock"

success "pkg-lock v$VERSION installed successfully!"

printf '\nInstallation directory: %s\n' "$INSTALL_DIR"

case ":${PATH}:" in
    *":${INSTALL_DIR}:"*)
        ;;
    *)
        printf '\n'
        info "Add this directory to your PATH:"
        printf '  export PATH="%s:$PATH"\n' "$INSTALL_DIR"
        ;;
esac

printf '\nRun: pkg-lock --help\n'
