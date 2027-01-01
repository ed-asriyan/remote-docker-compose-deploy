# remote-docker-compose-deploy

Reusable GitHub Actions workflows that build the images of a Docker Compose project on a GitHub runner and deploy them to a server over SSH. No container registry is involved: the images travel to the server as a tarball.

- `build.yml` builds every service that has a `build:` section and uploads the images as a workflow artifact.
- `deploy.yml` downloads that artifact, copies the compose file (and a generated `.env`) to the server, loads the images and runs `docker compose up -d`.

The two are separate so that one build can be deployed to several hosts.

To publish the images in the GitHub Container Registry instead, and leave the deploy to something else, use the action [`publish`](#publish-to-a-registry).

## How it works

1. `build.yml` builds the images with `docker buildx bake`, tags them with the commit sha and saves them to `images.tar`.
2. `deploy.yml` logs in to the server with SSH, wipes `~/apps/<project>` (the `name:` of the compose file), uploads the compose file, the `.env` and the images there.
3. On the server: `docker load`, `docker compose up -d --no-build --remove-orphans`, then it prunes stopped containers and the previous images of the same project. If Docker is missing, it is installed (this needs root).

Named volumes and bind mounts outside `~/apps/<project>` survive a deploy; the directory itself does not.

## Requirements

**Compose file**

- A top-level `name:`. It names the directory on the server and the compose project.
- Every service with `build:` has an `image:` that contains `${TAG}`, for example `image: myapp/web:${TAG:-latest}`. `TAG` is the commit sha in both workflows.

**Server**

- Reachable over SSH with a key. Docker with the compose plugin (or `docker-compose`) is installed if absent, provided the user is root.

**Repository settings**

| Name | Kind | Purpose |
|------|------|---------|
| `SSH_PRIVATE_KEY` | secret | private key to log in with |
| `SSH_USERNAME` | secret | user to log in as |
| `SSH_HOST` | secret | host to deploy to, unless you pass the `host` input |

## Usage

```yaml
name: CD

on:
  push:
    branches: [master]
  workflow_dispatch:

concurrency:
  group: CD
  cancel-in-progress: true

jobs:
  build:
    uses: ed-asriyan/remote-docker-compose-deploy/.github/workflows/build.yml@v1
    with:
      compose-file: docker-compose.yml

  deploy:
    needs: build
    uses: ed-asriyan/remote-docker-compose-deploy/.github/workflows/deploy.yml@v1
    with:
      compose-file: docker-compose.yml
      host: deploy.example.com
    secrets:
      SSH_PRIVATE_KEY: ${{ secrets.SSH_PRIVATE_KEY }}
      SSH_USERNAME: ${{ secrets.SSH_USERNAME }}
```

### Runner

Both workflows take an optional `runs-on` input. It defaults to `ubuntu-latest`, so existing callers are unaffected. Pass a single label, or a JSON array of labels to target a self-hosted runner:

```yaml
  build:
    uses: ed-asriyan/remote-docker-compose-deploy/.github/workflows/build.yml@v1
    with:
      compose-file: docker-compose.yml
      runs-on: '["self-hosted", "linux"]'
```

Pass the same value to `build.yml` and `deploy.yml`. A self-hosted runner needs Docker with Buildx and the `yq`, `jq`, `ssh` and `scp` tools, which GitHub-hosted runners have preinstalled.

### Environment file

The `ENV_FILE` secret is written as `.env` next to the compose file. Build it from your own secrets in the caller:

```yaml
    secrets:
      SSH_PRIVATE_KEY: ${{ secrets.SSH_PRIVATE_KEY }}
      SSH_USERNAME: ${{ secrets.SSH_USERNAME }}
      ENV_FILE: |
        BOT_TOKEN=${{ secrets.BOT_TOKEN }}
        LOG_LEVEL=info
```

### Several hosts

```yaml
  deploy:
    needs: build
    strategy:
      matrix:
        host: [a.example.com, b.example.com]
    uses: ed-asriyan/remote-docker-compose-deploy/.github/workflows/deploy.yml@v1
    with:
      compose-file: docker-compose.yml
      host: ${{ matrix.host }}
    secrets:
      SSH_PRIVATE_KEY: ${{ secrets.SSH_PRIVATE_KEY }}
      SSH_USERNAME: ${{ secrets.SSH_USERNAME }}
```

### Several compose files

Run `build.yml` and `deploy.yml` once per file. The images artifact is named after the compose file, so the pairs do not collide.

## Reference

### `build.yml`

| Input | Required | Description |
|-------|----------|-------------|
| `compose-file` | yes | path to the compose file |

| Output | Description |
|--------|-------------|
| `artifact` | name of the uploaded images artifact |

### `deploy.yml`

| Input | Required | Default | Description |
|-------|----------|---------|-------------|
| `compose-file` | yes | | the same path that was passed to `build.yml` |
| `host` | no | `SSH_HOST` secret | host to deploy to |
| `port` | no | `22` | SSH port |

| Secret | Required | Description |
|--------|----------|-------------|
| `SSH_PRIVATE_KEY` | yes | private key to log in with |
| `SSH_USERNAME` | yes | user to log in as |
| `SSH_HOST` | no | used when the `host` input is empty |
| `ENV_FILE` | no | content of the `.env` |

## Publish to a registry

The action `publish` builds every service that has a `build:` section and pushes the images to `ghcr.io`, tagged with the commit sha and `latest`. It deploys nothing.

```yaml
jobs:
  publish:
    runs-on: ubuntu-latest # or your self-hosted runner
    permissions:
      contents: read
      packages: write
    steps:
      - uses: actions/checkout@v7
      - uses: ed-asriyan/remote-docker-compose-deploy/publish@v1
        with:
          compose-file: docker-compose.yml
          token: ${{ github.token }}
```

Every service with `build:` needs an `image:` in the registry, with `${TAG}` as its tag: `image: ghcr.io/<owner>/<repository>/web:${TAG:-latest}`. `<owner>` is the owner of the repository the workflow runs in.

It is an action and not a reusable workflow, so it runs on the runner of the calling job, also a self-hosted one that belongs to another owner than this repository.

## Secrets and security

- A called workflow runs with the permissions of your repository. It receives only the secrets you list under `secrets:`; pass them explicitly and do not use `secrets: inherit`. Pin the workflow to a release tag (`@v1`) or, for the strictest setting, to a commit sha, never to a branch.
- The secrets must be stored at the repository or organization level: the workflow runs in no GitHub environment, so environment secrets are not visible to it.
- `.env` is written with mode `600` on the runner; it is uploaded over SSH and is not printed to the log.

## Releases

Releases are git tags: `v1` moves forward with every compatible change, `v1.2.3` never moves.

## License

MIT
