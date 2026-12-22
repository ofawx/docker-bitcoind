# docker-bitcoind
Lightweight, statically-linked bitcoind on Alpine, built from GPG-verified Bitcoin Core source, with signed and attested images.

## Source verification

The build downloads the release source tarball from bitcoincore.org and uses it only if at least 3 of the 8 Guix builder keys in [`keys/`](keys/) signed the release's `SHA256SUMS`, and the tarball matches its hash there. Bitcoin Core's `depends` system then checks every dependency it downloads against a hash in that verified source.

## Verifying an image

Each `:X.Y` image is built on its `vX.Y` branch (`:28.1` on `master`, before release branches) and signed keylessly with [cosign](https://github.com/sigstore/cosign) by this repository's GitHub Actions workflow, and carries SLSA provenance and an SBOM. Moving tags (`:latest`, `:32`, ...) are the same image (same digest) as the `:X.Y` they point at, so they carry its signature. To check that an image was built by that workflow (with cosign 3 or later; cosign 2 doesn't find these signatures):

```sh
cosign verify docker.io/ofawx/bitcoind:32 \
  --certificate-identity-regexp '^https://github.com/ofawx/docker-bitcoind/.github/workflows/on-push.yml@refs/heads/(master|v[0-9]+[.][0-9]+)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

To read the provenance (the source commit and the build details) and the SBOM:

```sh
docker buildx imagetools inspect docker.io/ofawx/bitcoind:32 --format '{{ json .Provenance }}'
docker buildx imagetools inspect docker.io/ofawx/bitcoind:32 --format '{{ json .SBOM }}'
```

A signature shows which workflow run and commit built an image. It does not make the build reproducible: the image is compiled with Alpine's toolchain, not upstream's Guix build, so rebuilding it won't give bit-identical binaries.

## Tags

| Tag | Points at |
| --- | --- |
| `:latest` | Moving up from 28.1, one major version at a time (see below) |
| `:32` | The newest 32.x release published here |
| `:32.1`, `:28.1`, ... | Exactly that release; never rebuilt |

Point releases carry backported fixes only. Breaking changes come with a new major version, so a major tag gets fixes without moving you to a new major version.

The newest release of each older major version is being added, with a major tag (`:28`, `:29`, ...) for each. As each is published, `:latest` moves up to it, until it reaches the newest release. On the way it will pass 30.0, which removed legacy wallets: if you use `:latest` with a wallet, read the next section now. To choose when you move, use a major or exact version tag instead.

## Upgrading from 28.x or 29.x to 30.0 or later

Changes in 30.0 that can affect an existing node:

- **Legacy wallets are no longer loaded.** 30.0 removed legacy (Berkeley DB) wallets. A legacy wallet isn't changed or deleted: the node starts without it and logs `The wallet appears to be a Legacy wallet, please use the wallet migration tool`. Migrate it to a descriptor wallet as described below.
- **Legacy-only RPCs are removed:** `addmultisigaddress`, `dumpprivkey`, `dumpwallet`, `importaddress`, `importmulti`, `importprivkey`, `importpubkey`, `importwallet`, `newkeypool`, `sethdseed` and `upgradewallet`.
- **OP_RETURN policy:** the `-datacarriersize` default rose from 83 bytes to 100,000, and a transaction may have more than one OP_RETURN output. This is relay and mining policy, not consensus. To keep the old limit, set `datacarriersize=83` in `bitcoin.conf`.
- **coinstatsindex:** if enabled, it is rebuilt from scratch on the first start.

To migrate legacy wallets:

1. Stop the node, and back up the `wallets` folder in its data directory. Older data directories may have no `wallets` folder: back up `wallet.dat` in the data directory itself.
2. Run the command below, replacing `/mnt/user/bitcoin/core` with the folder you mount at `/root/.bitcoin` (in the Unraid template, "Data"). It starts bitcoind with networking off, runs `migratewallet` on every wallet in the data directory, and stops.

   ```sh
   docker run --rm -v /mnt/user/bitcoin/core:/root/.bitcoin --entrypoint sh ofawx/bitcoind:32 -c 'bitcoind -connect=0 -listen=0 -printtoconsole=0 & bitcoin-cli -rpcwait -rpcwaittimeout=900 listwalletdir | sed -n "s/.*\"name\": \"\(.*\)\".*/\1/p" | while read -r w; do echo "Wallet \"$w\":"; bitcoin-cli -named migratewallet wallet_name="$w"; done; bitcoin-cli stop; wait'
   ```

   For each wallet migrated, it prints the wallet's name and the path of the backup `migratewallet` made of it (`*.legacy.bak`). `This wallet is already a descriptor wallet` means that wallet needed nothing. An encrypted wallet can't be migrated this way: start the node and run `bitcoin-cli -named migratewallet wallet_name=NAME passphrase=PASSPHRASE`.
3. Start the node on `:32`.

Don't migrate with an image older than 28.4, 29.3 or 30.2: those releases fixed migration of unnamed legacy wallets.

Bitcoin Core fixes only its recent major versions; see its [lifecycle page](https://bitcoincore.org/en/lifecycle/) for which still get fixes.

## Releases

- Each release published here has a `vX.Y` branch whose `VERSION` file says `X.Y`. Pushing it builds, tests and publishes `:X.Y`, once: a tag that is already published is never rebuilt, so its digest never changes under anyone who pinned or verified it.
- After each publish, the workflow points every major tag at the newest signed `X.Y` of that major. It recomputes them from what is published, so they never go backwards.
- For now, publishing a release moves `:latest` up to that release, never backwards. Push one release at a time and let it finish. Running the workflow by hand on `master` moves `:latest` to the highest signed release.
- `master` holds the build that new release branches start from and publishes nothing. Cut a release branch from `master` and bump `VERSION`, so build fixes and base image bumps reach every line's next release. If a line needs a different build, cut from that line's previous branch instead.
