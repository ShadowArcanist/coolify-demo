# syntax=docker/dockerfile:1
# The root file system of the Coolify demo: unkernel's Alpine image (BASE,
# made by build.sh) plus Coolify's app tree, PHP-FPM, nginx, PostgreSQL and
# Redis, with a database that is migrated and seeded at build time.
# No Docker in the guest: Coolify runs on the guest's own Alpine.
# busybox init starts the services (respawn lines that setup.sh adds to
# /etc/inittab; /usr/lib/coolify-demo/service runs each in the foreground).
ARG BASE
ARG COOLIFY_IMAGE

FROM ${COOLIFY_IMAGE} AS coolify

FROM ${BASE}
# The PHP extensions are the ones that Coolify's own image has (without uv,
# which only Reverb uses). The www-data user (uid 82, as in Alpine's PHP
# images) owns the app; the group is in the base already.
RUN /etc/kw-apk-enable && \
    apk add --no-cache \
        nginx nginx-mod-http-js postgresql17 redis su-exec openssh-client-default \
        php84 php84-fpm php84-opcache php84-ctype php84-curl php84-dom php84-fileinfo \
        php84-iconv php84-mbstring php84-openssl php84-pcntl php84-pdo php84-pdo_pgsql \
        php84-posix php84-session php84-simplexml php84-sodium php84-tokenizer php84-xml \
        php84-xmlreader php84-xmlwriter php84-zip php84-pecl-redis && \
    adduser -S -D -H -h /var/www -s /sbin/nologin -u 82 -G www-data www-data && \
    ln -s php84 /usr/bin/php

COPY --from=coolify --chown=www-data:www-data /var/www/html /var/www/html
COPY rootfs/ /

RUN --mount=type=bind,source=setup.sh,target=/tmp/setup.sh sh /tmp/setup.sh
