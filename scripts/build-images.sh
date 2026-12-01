#!/bin/sh
# Build images from upstream tag v0.9.8 and push them.
# The upstream tree is cloned into a temp directory. It is not vendored here.
# SWITCHBOARD_ONLY=voice builds the voice server. SWITCHBOARD_ONLY=console builds the console.
# SWITCHBOARD_TAG_SUFFIX=-amd64 pushes arch tags. GitHub Actions adds the multi-arch tag.
# SWITCHBOARD_PYPI=1 installs Python packages from PyPI. GitHub-hosted runners use this.
set -eu

pin_tag="v0.9.8"
version="0.9.8"
owner="${SWITCHBOARD_OWNER:-beeman}"
registry="${SWITCHBOARD_REGISTRY:-ghcr.io}"
tag="${version}${SWITCHBOARD_TAG_SUFFIX:-}"
base_image="${registry}/${owner}/switchboard-voice-server-base:${tag}"
app_image="${registry}/${owner}/switchboard-voice-server:${tag}"
console_image="${registry}/${owner}/switchboard-console:${tag}"
platforms="${SWITCHBOARD_PLATFORMS:-linux/amd64,linux/arm64}"
only="${SWITCHBOARD_ONLY:-all}"
src="$(mktemp -d)"
trap 'rm -rf "$src"' EXIT INT TERM

git clone --depth 1 --branch "$pin_tag" \
  https://github.com/xinnan-tech/xiaozhi-esp32-server.git "$src"

python3 - "$src" "$base_image" <<'PY'
import os, pathlib, sys
root, base = sys.argv[1:]
dockerfile = pathlib.Path(root, "Dockerfile-server")
text = dockerfile.read_text()
old = "FROM ghcr.io/xinnan-tech/xiaozhi-esp32-server:server-base"
if old not in text:
    raise SystemExit("upstream Dockerfile-server no longer uses the expected base image")
text = text.replace(old, f"FROM {base}", 1)
if "UPSTREAM-LICENSE" not in text:
    text = text.replace(
        "COPY main/xiaozhi-server .",
        "COPY main/xiaozhi-server .\nCOPY LICENSE /opt/xiaozhi-esp32-server/UPSTREAM-LICENSE",
        1,
    )
dockerfile.write_text(text)
web = pathlib.Path(root, "Dockerfile-web")
web_text = web.read_text()
marker = "COPY docs/docker/start.sh /start.sh"
if "UPSTREAM-LICENSE" not in web_text:
    if marker not in web_text:
        raise SystemExit("upstream Dockerfile-web no longer copies start.sh where expected")
    web.write_text(web_text.replace(marker, "COPY LICENSE /app/UPSTREAM-LICENSE\n" + marker, 1))
if os.environ.get("SWITCHBOARD_PYPI") == "1":
    base_df = pathlib.Path(root, "Dockerfile-server-base")
    base_text = base_df.read_text()
    old_index = "https://mirrors.aliyun.com/pypi/simple/"
    if old_index not in base_text:
        raise SystemExit("upstream Dockerfile-server-base no longer sets the Aliyun pip index")
    base_df.write_text(base_text.replace(old_index, "https://pypi.org/simple/").replace("mirrors.aliyun.com", "pypi.org"))
PY

output="--push"
if [ "${SWITCHBOARD_PUSH:-1}" = "0" ]; then
  echo "SWITCHBOARD_PUSH=0 writes a local image. Multi-arch --load is not supported." >&2
  output="--load"
  platforms="$(uname -m | sed -e 's/aarch64/linux\/arm64/' -e 's/arm64/linux\/arm64/' -e 's/x86_64/linux\/amd64/' -e 's/amd64/linux\/amd64/')"
fi

if [ "$only" = "all" ] || [ "$only" = "voice" ]; then
  docker buildx build \
    --platform "$platforms" \
    --provenance=false \
    -f "$src/Dockerfile-server-base" \
    -t "$base_image" \
    $output \
    "$src"

  docker buildx build \
    --platform "$platforms" \
    --provenance=false \
    -f "$src/Dockerfile-server" \
    -t "$app_image" \
    $output \
    "$src"
  echo "base $base_image"
  echo "app  $app_image"
fi

if [ "$only" = "all" ] || [ "$only" = "console" ]; then
  docker buildx build \
    --platform "$platforms" \
    --provenance=false \
    -f "$src/Dockerfile-web" \
    -t "$console_image" \
    $output \
    "$src"
  echo "console $console_image"
fi
