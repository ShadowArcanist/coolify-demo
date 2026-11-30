# Pinned inputs of build.sh. Change a version together with its digest.

# unkernel release: the kernel bundle (unkernel.wasm), its index
# (distros.json: ABI and base id) and the Alpine image that the Coolify
# image builds on. UNKERNEL_COMMIT is the release's commit: CI builds
# unkernel's page (web/) from it.
UNKERNEL_RELEASE=v0.3.0-261130-3ef745b
UNKERNEL_COMMIT=3ef745b6d1bbe3c0af1f96cb0ed5591bf7ea2d56
UNKERNEL_WASM_SHA256=a0a4efd7c0d321fab7fb1d287659550586fc7aad0cd41c645fe0e3f090ba12ab
UNKERNEL_DISTROS_SHA256=b2c4be1444ec95d1ea2c96be332d5ed1a27118bac41f6c7cb45e389ea88b267d
ALPINE_EROFS_SHA256=b7f5c84d35dbcb999a8b59e57928fc3411e5f153d7cbf8422dd8efee60da15af

# Coolify: the official arm64 image. The build uses only its app tree
# (/var/www/html: PHP code, composer vendor/, built frontend assets).
COOLIFY_VERSION=4.7.10
COOLIFY_IMAGE=ghcr.io/coollabsio/coolify:4.7.10@sha256:1ea10f2fe34627c1ca06346d86d89a5e33362b581ef697d6e04378416eb49fd4

# Build tools image (erofs-utils), linux/arm64.
TOOLS_BASE_IMAGE=debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
