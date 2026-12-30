# OpenEA Project 18.0.0-beta.4

Build from the tagged source at the repository root with Docker.

```sh
docker build --platform linux/amd64 -f docker/oep/Dockerfile --build-arg REVISION="$(git rev-parse HEAD)" -t ghcr.io/eaopen/openproject:18.0.0-beta.4 .
```

The image overlays eleven Ruby files and one ERB view on the pinned upstream slim image. It needs an external PostgreSQL database
and the normal OpenProject slim deployment services. Use the same version for web and workers.
Use an isolated test deployment with a separate database and volumes. Do not point it at production.
There are no additional migrations or changes to the upstream enterprise entitlement checks.
Return to the stock 18.0.3 image on the same synthetic deployment to compare behavior.

Only the 18.0 series is shared with upstream. Revision 0 and beta 4 are specific to OpenEA Project.
The upstream source commit is 9d1ffe483b2ed987d8b24d869cf4a0691314d3e8.
The image uses the linux/amd64 upstream config sha256:8e56bd7fe9fcb79facd027fd77842021bd4d7d53c6f3dcddb424f6fd0f52c4e3.
