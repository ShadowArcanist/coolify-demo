# Build tools for build.sh: erofs-utils, to read unkernel's Alpine image
# and to write the Coolify image.
ARG BASE
FROM ${BASE}
RUN apt-get update -q && \
    apt-get install -y -q --no-install-recommends erofs-utils && \
    rm -rf /var/lib/apt/lists/*
