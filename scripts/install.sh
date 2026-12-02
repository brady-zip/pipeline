#!/bin/bash
set -e

REPO="brady-zip/pipeline"
INSTALL_DIR="$HOME/.local/bin"
CONFIG_DIR="$HOME/.config/pipeline"

# Detect platform and architecture
OS="$(uname -s)"
ARCH="$(uname -m)"

case "$OS" in
  Darwin)
    case "$ARCH" in
      arm64|aarch64) ASSET_NAME="pipeline-darwin-arm64" ;;
      *)
        echo "error: unsupported macOS architecture: $ARCH (supported: arm64)" >&2
        exit 1
        ;;
    esac
    ;;
  Linux)
    case "$ARCH" in
      x86_64|amd64) ASSET_NAME="pipeline-linux-x64" ;;
      aarch64|arm64) ASSET_NAME="pipeline-linux-arm64" ;;
      *)
        echo "error: unsupported Linux architecture: $ARCH (supported: x86_64, arm64)" >&2
        exit 1
        ;;
    esac
    ;;
  *)
    echo "error: unsupported operating system: $OS (supported: macOS arm64, Linux x86_64/arm64)" >&2
    exit 1
    ;;
esac

# Require gh CLI
if ! command -v gh &>/dev/null; then
  echo "error: gh CLI is required (https://cli.github.com)" >&2
  exit 1
fi

if ! gh auth status &>/dev/null; then
  echo "error: gh CLI not authenticated — run 'gh auth login'" >&2
  exit 1
fi

# Determine version
VERSION="${1:-latest}"

mkdir -p "$INSTALL_DIR"

# Download binary
if [ "$VERSION" = "latest" ]; then
  echo "downloading latest pipeline release ($ASSET_NAME)..."
  gh release download --repo "$REPO" --pattern "$ASSET_NAME" --output "$INSTALL_DIR/pipeline" --clobber
else
  TAG="$VERSION"
  [[ "$TAG" != v* ]] && TAG="v$TAG"
  echo "downloading pipeline $TAG ($ASSET_NAME)..."
  gh release download "$TAG" --repo "$REPO" --pattern "$ASSET_NAME" --output "$INSTALL_DIR/pipeline" --clobber
fi

chmod +x "$INSTALL_DIR/pipeline"

# Remove macOS quarantine attribute
if [ "$OS" = "Darwin" ]; then
  xattr -d com.apple.quarantine "$INSTALL_DIR/pipeline" 2>/dev/null || true
fi

# Create default config
mkdir -p "$CONFIG_DIR"
if [ ! -f "$CONFIG_DIR/config.toml" ]; then
  cat > "$CONFIG_DIR/config.toml" <<'TOML'
[updates]
auto_update = true
pinned_version = ""
TOML
  echo "created config at $CONFIG_DIR/config.toml"
fi

echo "installed pipeline to $INSTALL_DIR/pipeline"

# Check PATH
if [[ ":$PATH:" != *":$INSTALL_DIR:"* ]]; then
  echo ""
  echo "warning: $INSTALL_DIR is not in your \$PATH"
  echo "add this to your shell profile:"
  echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
fi
