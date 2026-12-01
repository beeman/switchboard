# Publish images from GitHub Actions

An Instance on another machine, including a Synology NAS, pulls the published images. It does not build them. GitHub Actions on `main` builds `linux/amd64` and `linux/arm64` from the same `v0.9.8` pin and pushes public packages to `ghcr.io`. The voice server base stays large because it installs the upstream Python dependencies, including PyTorch, so the build runs on GitHub-hosted runners instead of the NAS. Speech stays the upstream Kokoro image. The local build script remains the same build, for a machine that can push.
