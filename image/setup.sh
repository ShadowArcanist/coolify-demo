#!/bin/sh
# Runs once in the Docker build (image/Dockerfile), as root: configures the
# services, then starts PostgreSQL and Redis to migrate and seed Coolify's
# database, caches Laravel's config, routes and views, and stops them again.
# The data directory goes into the image as it is left here.
set -eu

app=/var/www/html
pgdata=/var/lib/postgresql/data
lib=/usr/lib/coolify-demo

# --- configuration --------------------------------------------------------------
# nginx: only Coolify's site (http.d/coolify-demo.conf, port 8000).
rm -f /etc/nginx/http.d/default.conf

# PHP: opcache's file cache (conf.d/90-coolify-demo.ini).
install -d -m 700 -o www-data -g www-data /var/cache/php-opcache

# The services, started and restarted by busybox init.
cat >> /etc/inittab <<'EOF'

# Coolify demo: the services (/usr/lib/coolify-demo/service), restarted when they stop.
::respawn:/usr/lib/coolify-demo/service postgres
::respawn:/usr/lib/coolify-demo/service redis
::respawn:/usr/lib/coolify-demo/service php-fpm
::respawn:/usr/lib/coolify-demo/service nginx
::respawn:/usr/lib/coolify-demo/service horizon
EOF

# Laravel: a new APP_KEY for this image. The key encrypts values in the
# seeded database, so it must stay with this database.
key=$(php -r 'echo "base64:".base64_encode(random_bytes(32));')
sed -i "s|^APP_KEY=.*|APP_KEY=$key|" "$app/.env"
chown www-data:www-data "$app/.env"
chmod 640 "$app/.env"

# The login form comes filled in with the demo's login, as in Coolify's dev
# mode (its @env('local') block, made unconditional, with the .env values).
login=$app/resources/views/auth/login.blade.php
email=$(sed -n 's/^ROOT_USER_EMAIL=//p' "$app/.env")
password=$(sed -n 's/^ROOT_USER_PASSWORD=//p' "$app/.env")
[ "$(grep -c "@env('local')" "$login")" = 1 ] && [ "$(grep -c '@endenv' "$login")" = 1 ] &&
	[ "$(grep -c 'value="test@example.com"' "$login")" = 1 ] && [ "$(grep -c 'value="password"' "$login")" = 1 ] ||
	{ echo "setup: $login is not as expected (changed upstream?)" >&2; exit 1; }
sed -i -e "s/@env('local')/@if (true)/" -e 's/@endenv/@endif/' \
	-e "s/value=\"test@example.com\"/value=\"$email\"/" -e "s/value=\"password\"/value=\"$password\"/" "$login"

# No CSRF check: only the visitor's own page reaches this guest (through its
# service worker), so no other site can send it requests. The check would
# only fail when two first requests make two sessions at once (the nginx
# cookie jar keeps one of them).
csrf=$app/app/Http/Middleware/VerifyCsrfToken.php
[ "$(grep -c "        'webhooks/\*',$" "$csrf")" = 1 ] ||
	{ echo "setup: $csrf is not as expected (changed upstream?)" >&2; exit 1; }
sed -i "s|^        'webhooks/\*',$|        'webhooks/*',\n        '*', // Coolify demo: no CSRF check (image/setup.sh)|" "$csrf"

# --- database -------------------------------------------------------------------
# 1 MiB WAL segments (default 16 MiB): the data directory is part of the image.
install -d -m 700 -o postgres -g postgres "$pgdata"
su-exec postgres initdb -D "$pgdata" -E UTF8 --locale=C --wal-segsize=1 \
	--auth-local=trust --auth-host=scram-sha-256 >/dev/null
cat "$lib/postgresql.conf" >> "$pgdata/postgresql.conf"
install -d -m 2775 -o postgres -g postgres /run/postgresql
su-exec postgres pg_ctl -D "$pgdata" -w -l /tmp/postgres.log start >/dev/null
su-exec redis redis-server --bind 127.0.0.1 --save '' --appendonly no --daemonize yes

su-exec postgres psql -q -v ON_ERROR_STOP=1 <<'EOF'
CREATE ROLE coolify LOGIN PASSWORD 'coolify';
CREATE DATABASE coolify OWNER coolify;
EOF

artisan() { (cd "$app" && su-exec www-data php artisan "$@"); }
artisan migrate --force
artisan db:seed --class=ProductionSeeder --force
# No passkeys: their relying party is the page's domain, which the guest
# does not know (the browser rejects "localhost" there).
su-exec postgres psql -q -v ON_ERROR_STOP=1 -d coolify -c 'UPDATE instance_settings SET is_passkey_enabled = false'
artisan optimize

# PHP-FPM's compiled code in the image: opcache's file cache has one
# directory per SAPI (the build's artisan runs filled the CLI's), so PHP-FPM
# serves the visitor's first pages here, and the guest loads their compiled
# scripts instead of compiling them (the slowest part of a first page on
# the emulated CPU). Then no sessions of these requests stay behind.
php-fpm84 -D
nginx
n=0
until curl -s -o /dev/null http://127.0.0.1:8000/login; do
	n=$((n + 1)); [ $n -lt 60 ] || { echo "setup: Coolify does not answer for the warm-up" >&2; exit 1; }
	sleep 1
done
get() { curl -s -o /dev/null -w "warm-up: %{http_code} $1\n" "http://127.0.0.1:8000$1"; }
get /login
curl -s -o /dev/null -w "warm-up: %{http_code} POST /login\n" --data-urlencode "email=$email" \
	--data-urlencode "password=$password" http://127.0.0.1:8000/login
for page in / /onboarding /profile /projects /servers /settings; do get "$page"; done
nginx -s quit
pkill -o php-fpm84
while pgrep php-fpm84 >/dev/null || pgrep nginx >/dev/null; do sleep 0.2; done
su-exec postgres psql -q -v ON_ERROR_STOP=1 -d coolify -c 'DELETE FROM sessions'

redis-cli shutdown nosave
su-exec postgres psql -q -c 'CHECKPOINT'
su-exec postgres pg_ctl -D "$pgdata" -w -m fast stop >/dev/null

# --- cleanup ----------------------------------------------------------------------
rm -f "$app"/storage/logs/*.log /tmp/postgres.log
