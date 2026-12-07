# snapraid-builds

Container images and Debian packages for [SnapRAID](https://www.snapraid.it) and
[SnapRAID Daemon](https://github.com/amadvance/snapraid-daemon), built for amd64 and arm64 from the upstream
release tarballs. This is not an upstream project. Both programs are GPL-3.0-or-later.

## How updates flow

1. Renovate bumps a version and checksum in `Dockerfile`.
2. CI builds both architectures and runs `test/smoke.sh` natively on each.
3. On `main`, CI pushes `ghcr.io/czechbol/snapraid:<snapraid>-d<daemon>-r<run>` and creates a release with the `.deb` files, after installing them on Debian.

Binaries are cross-compiled with zig against musl and linked statically.

## Build locally

```sh
docker build -t snapraid:test .
docker run --rm --network none -v "$PWD/test/smoke.sh:/smoke.sh:ro" --entrypoint /smoke.sh snapraid:test
```

An emulated arm64 build works, but its smoke test fails at the daemon step under qemu-user. Test arm64 on arm64.

## Running

See `examples/`. Put `snapraidd.conf` and `snapraid.conf` in the mounted `/config` directory.

- Mount disks at the same paths as on the host.
- Filesystem UUIDs are only found with the host's `/dev` mounted; `/dev/disk` alone is not enough.
- Mount content file directories, not single files.
- Do not redeploy during maintenance. A stop interrupts the sync and may leave paused containers paused.
- The Docker socket is equivalent to root on the host. Omit it if you do not pause containers.
- The web UI is plain HTTP. Set `net_auth_credential` and restrict `net_acl`.

## Moving from a distribution SnapRAID

1. Stop the existing scheduler (cron, snapraid-runner).
2. Back up `snapraid.conf` and the content files.
3. Move a content file that sits directly in `/var` into `/var/lib/snapraid/` and update `snapraid.conf`.
4. Start the container and check the status before the first sync.

Going back from SnapRAID 15 to an older version with the same content files has not been verified.

## Deploying with Renovate

Renovate needs this in the consuming repository to order the tags, and to keep updates manual:

```json
{
  "matchPackageNames": ["ghcr.io/czechbol/snapraid"],
  "versioning": "regex:^(?<major>\\d+)\\.(?<minor>\\d+)-d(?<patch>\\d+)\\.(?<build>\\d+)-r(?<revision>\\d+)$",
  "automerge": false
}
```

Put it after any rule that enables automerge.
