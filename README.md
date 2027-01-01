# remote-docker-compose-deploy

A GitHub Action that builds the images of a Docker Compose project and pushes them to the GitHub Container Registry. It builds every service that has a `build:` section and pushes its image as `latest`.

**Only `latest` is kept.** After the push every other version of these images is deleted from the registry, whoever published it. To return to an older one, revert the commit and let the action build it again.

It deploys nothing: a server takes the images with `docker compose up -d --pull always --no-build`.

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
  publish:
    runs-on: ubuntu-latest # or your self-hosted runner
    permissions:
      contents: read
      packages: write
    steps:
      - uses: actions/checkout@v7
      - uses: ed-asriyan/remote-docker-compose-deploy@v2
        with:
          compose-file: docker-compose.yml
          token: ${{ github.token }}
```

| Input | Required | Description |
|-------|----------|-------------|
| `compose-file` | yes | path to the compose file |
| `token` | yes | `GITHUB_TOKEN` of the job, which needs `packages: write` |

## Requirements

**Compose file.** Every service with `build:` has an `image:` in the registry, with the tag `latest`, or `${TAG:-latest}`:

```yaml
services:
  web:
    build: .
    image: ghcr.io/<owner>/<repository>/web:latest
```

`<owner>` is the owner of the repository the workflow runs in: its `GITHUB_TOKEN` can push nowhere else.

**Runner.** GitHub-hosted runners have everything. A self-hosted one needs Docker with Buildx and Compose, `yq` and `jq`. The action runs in the job that calls it, so it works on any runner that job can use.

The build cache is the GitHub Actions cache of the calling repository.

## Releases

Releases are git tags: `v2` moves forward with every compatible change, and a change that is not compatible gets a new major tag.

## License

MIT
