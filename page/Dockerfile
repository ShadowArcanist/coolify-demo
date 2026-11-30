# syntax=docker/dockerfile:1
# The demo's web server: unkernel's page (web/ of the pinned unkernel commit,
# checked out at ./unkernel), built with this repository's kernel bundle and
# Coolify image (dist/, from build.sh), and run by the page's own Node
# server (Nitro). That server sends the cross-origin isolation headers the
# page needs (COOP and COEP) and answers Range requests for the image.
#
#   docker build -f page/Dockerfile -t coolify-demo .     (after ./build.sh)
#   docker run --rm -p 3000:3000 coolify-demo
#
# The page build is JavaScript only, so it runs on the build platform; the
# result runs on any platform that node:24-alpine has.

FROM --platform=$BUILDPLATFORM airoflare/aube:2.6.1-alpine@sha256:e6c0768548a83d646f96437b17a9852a796bd0067adbf4d18f985d731bcee14a AS page
WORKDIR /src
COPY unkernel/ ./
# The demo's changes to the page (page/patches/*.patch, from unkernel's root).
COPY page/patches/ /patches/
RUN apk add --no-cache patch && for p in /patches/*.patch; do patch -p1 --no-backup-if-mismatch < "$p"; done
RUN aube install --frozen-lockfile
COPY dist/ /dist/
# KW_KERNEL and KW_DISTROS: build the page with these files (copied into
# the output with content-hashed names). KW_GL and KW_VK: no guest GL or
# Vulkan renderer (Coolify needs neither).
ENV KW_KERNEL=/dist/unkernel.wasm KW_DISTROS=/dist KW_GL=0 KW_VK=0
RUN cd web && aube run build

FROM node:24-alpine@sha256:116b800c3754b440ee0aa3ed2f20f5bf3d99a554bfd9adeea09ea8017f6e85f5
WORKDIR /app
COPY --from=page /src/web/.output ./
ENV PORT=3000
EXPOSE 3000
USER node
CMD ["node", "server/index.mjs"]
