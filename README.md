# apkg-ee-test

An example Ansible execution environment (EE) to try
[apkg](https://github.com/cidrblock/apkg) with. It holds ansible-core 2.18
and the `cisco.ios` collection, which brings in `ansible.netcommon` and
`ansible.utils`, on CentOS Stream 9 with Python 3.11.

| File | What it is |
|---|---|
| `execution-environment.yml` | The EE definition, read by `ansible-builder` |
| `apkg.toml` | apkg settings: image name, version, registry path |

## Quick start

You need Linux with rootless `podman`. On macOS, run a `podman machine`
first. You don't need Python, `ansible-builder` or Rust: apkg pulls its
own toolchain image.

```sh
# 1. Install apkg (Linux x86_64 shown; use aarch64-unknown-linux-musl,
#    x86_64-apple-darwin or aarch64-apple-darwin for other machines)
wget https://github.com/cidrblock/apkg/releases/download/v0.12.0/apkg-0.12.0-x86_64-unknown-linux-musl.tar.gz
tar xzf apkg-0.12.0-x86_64-unknown-linux-musl.tar.gz
chmod +x apkg-0.12.0-x86_64-unknown-linux-musl/apkg
sudo mv apkg-0.12.0-x86_64-unknown-linux-musl/apkg /usr/local/bin/   # or anywhere on your PATH

# 2. Get this EE
git clone https://github.com/cidrblock/apkg-ee-test
cd apkg-ee-test

# 3. Log in to your registry (apkg reads podman's credentials)
podman login quay.io

# 4. Check everything is ready (replace YOUR_USER with your quay.io user or org)
apkg doctor --registry quay.io/YOUR_USER

# 5. Build the image locally and list what's in it
apkg build
apkg inspect localhost/apkg-ee-test:0.1.0

# 6. Build and push the image with its contents list
apkg publish --registry quay.io/YOUR_USER
```

The image ends up at `quay.io/YOUR_USER/apkg-ee-test:0.1.0`. quay.io makes
a new repository private, so make it public in its settings if others need
to pull it.

To check the published contents list:

```sh
apkg inspect quay.io/YOUR_USER/apkg-ee-test:0.1.0 --pull
```

## Next steps

- **Different registry:** pass `--registry registry.example.com/team`.
- **amd64 and arm64:** add `--platform linux/amd64,linux/arm64` to
  `publish`. Building a non-native architecture needs QEMU; `apkg doctor
  --platform linux/arm64` checks for it.
- **Change the EE:** edit `execution-environment.yml` (collections, Python
  packages, base image) and bump `version` in `apkg.toml`.

The CI workflow in `.github/workflows/ci.yml` runs these same steps
against a local registry on every push.
