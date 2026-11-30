# Coolify demo

A Coolify demo that runs in the visitor's browser. It uses
[unkernel](https://github.com/pithings/unkernel) (Linux compiled to
WebAssembly, with an emulated AArch64 CPU) to boot an Alpine image that runs
Coolify, PHP-FPM, nginx, PostgreSQL and Redis. No server runs Coolify, and
no Docker runs in the guest.

## Build the image

```sh
./build.sh
```

Needs Docker that runs `linux/arm64` images (native on Apple silicon),
`curl`, `shasum` and `python3`. All inputs are pinned in `pins.sh`.

The output is `dist/`:

| File | What |
| --- | --- |
| `unkernel.wasm` | The kernel bundle of the pinned unkernel release, unchanged |
| `coolify.erofs` | The root file system (read-only erofs image, label `kwroot`, about 81 MiB). Its header tells the page to fetch it whole, in one GET that the browser caches |
| `distros.json` | The index of the images. It has one distro: `coolify` |

| Step | What it does |
| --- | --- |
| `fetch` | Downloads `unkernel.wasm`, `distros.json` and `alpine.erofs` of the unkernel release, and checks their SHA-256 |
| `base` | Extracts `alpine.erofs` (with owners and modes) into the Docker image `coolify-demo/base` |
| `rootfs` | Builds `image/Dockerfile` on that base: installs the packages, copies Coolify's app tree from the official image, and runs `image/setup.sh` (database, migrations, `ProductionSeeder`, `artisan optimize`, then a warm-up of the first pages through PHP-FPM, so the image ships their compiled code in opcache's file cache) |
| `image` | Exports the container file system, writes `coolify.erofs` with `mkfs.erofs`, adds unkernel's distro header and writes `distros.json` (`tools/kwdistro.py`) |

Run one step with `./build.sh STEP`.

In the guest, busybox init starts `postgres`, `redis`, `php-fpm`, `nginx`
(port 8000) and `horizon` (the queue worker, 90 s after the others, so that
the first page gets the CPU) through `/usr/lib/coolify-demo/service`, and
starts them again when they stop. Their
logs are in `/var/log/coolify-demo/`.

Demo login: `demo@example.com` / `Coolify-Demo-1` (`image/rootfs/var/www/html/.env`).

## Open Coolify on the page

The page opens Coolify's login by itself once the guest's port 8000 answers
(`page/patches/open-coolify.patch`). To open it again, press **⌘J** then **p**
(Ctrl-A then p on other systems). The page's Browser window
shows the guest's port 8000 under `/vm/<id>/8000/`, through a service worker.
Passkeys are off in the seeded database: their relying party would be the
page's domain, which the guest does not know.

Three things in the guest's nginx (`image/rootfs/etc/nginx/`) make Coolify
work there:

- PHP always gets the Host `localhost:8000`, and `sub_filter` makes Coolify's
  absolute URLs root-relative, which the service worker relays to the guest.
- The service worker cannot set browser cookies, so nginx keeps Coolify's
  cookies itself (`coolify-demo/jar.js`, njs). Each guest serves one visitor,
  so one cookie jar is correct. A response changes a cookie only if the jar
  still has the value its request was sent with, so a slow response cannot
  log the visitor out. Coolify's CSRF check is off (`image/setup.sh`): only
  the visitor's own page reaches the guest.
- Root-relative links and forms (`action="/login"`) would leave the
  `/vm/<id>/8000/` prefix and reach the page's server (a form's POST body is
  lost). nginx adds `/usr/share/coolify-demo/preview.js` to each HTML page,
  which keeps link clicks, form submits and history entries under the prefix.

The login form comes filled in with the demo login (`image/setup.sh`).

## Test with the unkernel CLI

Needs the unkernel source in `./unkernel` (see below):

```sh
node unkernel/js/cli.ts --kernel dist/unkernel.wasm --distro dist/coolify.erofs \
  --mem 2048 --forward 18000:8000
curl -I http://localhost:18000/login
```

## The web server

`page/Dockerfile` builds unkernel's page (`web/` of `UNKERNEL_COMMIT`) with
the files in `dist/`, and runs the page's own Node server on port 3000. It
applies `page/patches/*.patch` to the page first:

- `open-coolify.patch`: when the guest's port 8000 answers, the page opens
  Coolify's login in its Browser window (and loads it again when a window
  restored from the last visit is on it already).
- `no-data-disk.patch`: no data disk unless `?data=1`. The root's changes stay
  in memory, so each visit starts from the seeded image. With a data disk, the
  changes of an older image (PostgreSQL's files among them) would stay on top
  of a newer one and break its database. The
server sends the cross-origin isolation headers that the page needs and
answers Range requests: the guest reads `coolify.erofs` on demand, not all at
once.

```sh
git clone https://github.com/pithings/unkernel.git unkernel
git -C unkernel checkout "$(. ./pins.sh; echo "$UNKERNEL_COMMIT")"
./build.sh
docker build -f page/Dockerfile -t coolify-demo .
docker run --rm -p 3000:3000 coolify-demo
```

Open `http://localhost:3000`. The page needs a secure context (HTTPS, or
`localhost`).

## CI and deployment

`.github/workflows/image.yml` runs on each push to `main` (and by hand) and
pushes `ghcr.io/OWNER/REPO:latest` for `linux/amd64` and `linux/arm64`:

| Job | What it does |
| --- | --- |
| `dist` | Runs `build.sh` on an arm64 runner. `dist/` is cached by the hash of `pins.sh`, `build.sh`, `image/` and `tools/`: when they do not change, the job only restores it |
| `image` | Builds `page/Dockerfile` on a native runner per platform (`ubuntu-24.04`, `ubuntu-24.04-arm`), with a BuildKit cache per platform, and pushes it by digest |
| `merge` | Joins the two digests into one manifest list, tagged `:latest` |

To deploy with Coolify: add a Docker image resource with that image, set the
port to `3000` and the domain (HTTPS). If the GHCR package is private, give
Coolify registry credentials or make the package public.

## Repository

- `unkernel/` is a checkout of the unkernel source. It is in `.gitignore`.
  CI checks out `UNKERNEL_COMMIT` there.
- `build/` and `dist/` are build outputs, also in `.gitignore`.
