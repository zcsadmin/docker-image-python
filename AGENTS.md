# AGENTS.md

This repo builds and publishes `zcscompany/python` Docker images to Docker Hub (multi-arch: `linux/amd64` + `linux/arm64`). There is no application code, tests, or lint — the "build system" is one `Dockerfile` plus shell scripts. Verification = a successful `docker buildx build` (optionally followed by `docker run --rm <tag> python --version`).

## Image variants

Single `Dockerfile` with four targets:

- `base` — base image
- `dev` — `base` + `/fix-perm.sh` (host UID/GID remapping), entrypoint `sleep infinity`
- `dist` — currently identical to `base`; the separate tag exists purely for naming consistency in downstream pipelines. Do not "simplify" it away.
- `torch-cpu` — `base` + PyTorch installed from `https://download.pytorch.org/whl/cpu`

Build args: `PYTHON_VERSION` (default 3.11), `DEBIAN_VERSION` (default `bookworm`), `TORCH_VERSION` (required for `torch-cpu`), `DOCKER_USER`/`DOCKER_GROUP` (default `bob`, uid/gid 1000).

Tag scheme: `zcscompany/python:<python>-<variant>` and `zcscompany/python:<python>-torch-cpu-<torch>`.

## Build / push commands

- `bash build-and-push.sh` — 3.11 + 3.12 (bookworm)
- `bash build-and-push-3_13.sh` — 3.13 (trixie)
- `bash build-and-push-3_14.sh` — 3.14 (trixie)

**These scripts hardcode `PUSH="--push"`: running them as-is pushes every tag to Docker Hub.** For local test builds, remove `--push` from the commands (or drop the flag in a copy) instead of running the scripts unchanged.

Single-target local build:

```bash
docker buildx build --target dist -t zcscompany/python:3.11-dist .
docker buildx build --target torch-cpu --build-arg TORCH_VERSION=2.9.1 -t zcscompany/python:3.11-torch-cpu-2.9.1 .
```

Multi-arch builds need a buildx builder with the `docker-container` driver; the scripts create one named `container` and stop it at the end.

## Base image matrix (do not guess)

- 3.11, 3.12 → `bookworm`; 3.13, 3.14 → `trixie` (no upstream `slim-bookworm` tags for 3.13/3.14).
- Torch versions per Python are fixed by the build scripts — they are the source of truth. The README's torch list is broader and includes combinations with no published image.

## CI

Scheduled workflows check the upstream base digest (via `skopeo`) every day and rebuild when it changes:

- `rebuild-3_11-3_12-on-upstream-update.yml.disabled` (switched off: 3.11 and 3.12 are no longer rebuilt) watches **both** `python:3.11-slim-bookworm` and `python:3.12-slim-bookworm`; a change to either digest triggers one run of `build-and-push.sh`, and both digests get committed.
- `rebuild-3_13/3_14-on-upstream-update.yml` each watch `python:3.1X-slim-trixie` (daily at 02:00 / 00:00 UTC) and run their own script. They also **rebuild every Monday** (02:30 / 00:30 UTC) even when the digest is unchanged, because the `base` stage runs `apt-get upgrade` and Debian security fixes land between upstream rebuilds (AP-5698). A manual dispatch rebuilds only on a digest change, unless `force` is ticked.

On a build the workflow logs into Docker Hub (secrets) and runs the build script; on a digest change it also commits the new digest(s) to `.github/state/*.digest`.

**Every rebuild overwrites the shared `zcscompany/python:<version>-*` tags**: all downstream services pick up the new image at their next build.

## Downstream usage quirks

- Runtime user is non-root `bob` (uid/gid 1000), `WORKDIR /app`, and `/home/bob/.local/bin` is on `PATH`. Downstream images should `pip install --user` (torch-cpu already installs torch with `--prefix /home/bob/.local`).
- `dev` images: downstream Dockerfiles pass `--build-arg FIX_UID=$(id -u) --build-arg FIX_GID=$(id -g)`, then `USER 0; RUN /fix-perm.sh` to remap container ownership to the host user (example in README).
