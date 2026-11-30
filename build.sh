#!/usr/bin/env bash
# Build the Coolify demo for unkernel as static files in dist/:
#
#   unkernel.wasm   the kernel bundle of the pinned unkernel release (as is)
#   coolify.erofs   the root file system: unkernel's Alpine image with
#                   Coolify, PHP-FPM, nginx, PostgreSQL and Redis, and a
#                   seeded database (image/)
#   distros.json    the index that the unkernel page and SDK read: one
#                   distro, coolify
#
#   ./build.sh              all steps, in this order:
#   ./build.sh fetch        download and check the unkernel release files (build/dl/)
#   ./build.sh base         unkernel's Alpine image as the Docker image coolify-demo/base
#   ./build.sh rootfs       image/Dockerfile on that base: coolify-demo/rootfs
#   ./build.sh image        coolify-demo/rootfs as an erofs image, then dist/
#
# Needs: Docker that runs linux/arm64 images (native on Apple silicon),
# curl, shasum, python3. Inputs are pinned in pins.sh.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
. "$here/pins.sh"
build=$here/build
dl=$build/dl
dist=$here/dist
platform=linux/arm64
tools_tag=coolify-demo/tools
base_tag=coolify-demo/base:$UNKERNEL_RELEASE
rootfs_tag=coolify-demo/rootfs
name=coolify

say() { printf '\n==> %s\n' "$*" >&2; }
sha256() { shasum -a 256 "$1" | cut -d' ' -f1; }

# get FILE SHA256: an asset of the unkernel release, into build/dl/.
get() {
	local file=$1 want=$2 out=$dl/$1
	if [ ! -f "$out" ] || [ "$(sha256 "$out")" != "$want" ]; then
		curl -fL --retry 3 -o "$out.part" \
			"https://github.com/pithings/unkernel/releases/download/$UNKERNEL_RELEASE/$file"
		mv "$out.part" "$out"
	fi
	[ "$(sha256 "$out")" = "$want" ] || { echo "build: $file: SHA-256 is not $want" >&2; exit 1; }
}

fetch() {
	say "fetch: unkernel $UNKERNEL_RELEASE"
	mkdir -p "$dl"
	get unkernel.wasm "$UNKERNEL_WASM_SHA256"
	get distros.json "$UNKERNEL_DISTROS_SHA256"
	get alpine.erofs "$ALPINE_EROFS_SHA256"
}

tools() {
	docker build -q --platform "$platform" --build-arg BASE="$TOOLS_BASE_IMAGE" \
		-t "$tools_tag" "$here/tools" >/dev/null
}

# The Alpine image of the release, extracted with its owners and modes, as
# a Docker image (one layer).
base() {
	say "base: $base_tag from alpine.erofs"
	tools
	docker run --rm --platform "$platform" -v "$dl:/dl:ro" "$tools_tag" sh -euc '
		fsck.erofs --extract=/r --preserve /dl/alpine.erofs >&2
		tar --numeric-owner -C /r -cf - .' |
		docker import --platform "$platform" - "$base_tag" >/dev/null
}

rootfs() {
	say "rootfs: $rootfs_tag (Coolify $COOLIFY_VERSION)"
	docker build --platform "$platform" \
		--build-arg BASE="$base_tag" --build-arg COOLIFY_IMAGE="$COOLIFY_IMAGE" \
		-t "$rootfs_tag" "$here/image"
}

# The Docker image's file system as an erofs image, made as unkernel makes
# its images: label kwroot, zstd in 128 KiB clusters with fragments (lz4
# does not work on this kernel). Then the distro header and distros.json.
image() {
	local id cid
	id="$name-$COOLIFY_VERSION-$(docker image inspect -f '{{.Id}}' "$rootfs_tag" | cut -c8-19)"
	say "image: $name.erofs ($id)"
	tools
	mkdir -p "$build"
	rm -f "$build/$name.erofs"
	cid=$(docker create --platform "$platform" "$rootfs_tag" /bin/true)
	docker export "$cid" |
		docker run -i --rm --platform "$platform" -v "$build:/out" -e ID="$id" -e NAME="$name" -e OWNER="$(id -u):$(id -g)" "$tools_tag" sh -euc '
		mkdir /r
		tar --numeric-owner -xpf - -C /r
		# Files that Docker adds or replaces in every container.
		rm -f /r/.dockerenv
		echo "$NAME" > /r/etc/hostname
		printf "127.0.0.1\tlocalhost\n127.0.1.1\t%s\n::1\tlocalhost ip6-localhost ip6-loopback\n" "$NAME" > /r/etc/hosts
		: > /r/etc/resolv.conf
		# The distro name (its changes live in /data/distros/NAME/) and the image id.
		echo "$NAME" > /r/usr/lib/kw-distro
		echo "$ID" > /r/usr/lib/kw-image
		mkfs.erofs --quiet -L kwroot -zzstd,level=15 -C131072 -Efragments /out/$NAME.erofs.tmp /r
		fsck.erofs /out/$NAME.erofs.tmp >/dev/null
		# The container runs as root: give the file to the user who runs build.sh.
		chown "$OWNER" /out/$NAME.erofs.tmp'
	docker rm "$cid" >/dev/null
	mv "$build/$name.erofs.tmp" "$build/$name.erofs"
	python3 "$here/tools/kwdistro.py" "$build/$name.erofs" "$name" "$id" "$dl/distros.json" "$build/distros.json"

	say "dist: $dist"
	rm -rf "$dist"
	mkdir -p "$dist"
	cp "$dl/unkernel.wasm" "$build/$name.erofs" "$build/distros.json" "$dist/"
	ls -l "$dist" >&2
}

case ${1:-all} in
all) fetch; base; rootfs; image ;;
fetch | base | rootfs | image) "$1" ;;
*) echo "usage: $0 [fetch|base|rootfs|image]" >&2; exit 2 ;;
esac
