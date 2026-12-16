# Finalization (YubiKey required)

One-time steps that need the YubiKey (serial **20472382**) plugged into this
machine. Run all `agenix` commands from `~/src/dotfiles/secrets/` so the CLI
finds `secrets.nix`, and pass the identity:

```bash
cd ~/src/dotfiles/secrets
agenix -e -i identities/me.txt <file>
```

## 1. Immich restic secrets (stubbed)

The Immich restic backup is fully wired — `aa.services.restic.jobs.immich` in
`modules/nixos/services/immich/default.nix` generates a
`restic-backups-immich` unit that backs up `/tank/immich` (including a nightly
plain-SQL `pg_dump` of the `immich` database written by `backupPrepareCommand`)
to a **separate Backblaze B2 repository**, staggered at 01:05 + 5h random
against nextcloud's 00:05 job.

Its three agenix secrets are currently stubs encrypted only to node's host key
(so the flake evaluates and node can decrypt them), containing placeholders:

| age secret | file | stub contents |
|---|---|---|
| `restic/immich-repo` | `secrets/immich_restic_repo.age` | `b2:REPLACE-WITH-YOUR-B2-BUCKET:immich` |
| `restic/immich-env` | `secrets/immich_restic_env.age` | comment-only placeholder |
| `restic/immich-password` | `secrets/immich_restic_password.age` | generated random password |

Until finalized, the nightly job **fails harmlessly** at B2 auth — it cannot
touch Backblaze with the placeholder values.

Finish them with the YubiKey plugged in:

```bash
# 1. Repository — different repo than nextcloud's. A new prefix in the
#    existing bucket is enough (bucket + prefix = one restic repo):
#      b2:<existing-bucket>:immich
#    Or a brand-new bucket: create it in the B2 console first. Note that
#    bucket-scoped application keys only work within their bucket, so a new
#    bucket needs a new (or account-wide) application key.
agenix -e -i identities/me.txt immich_restic_repo.age

# 2. Environment — same shape as nextcloud's env file. Inspect it if needed:
#      agenix -d -i identities/me.txt nextcloud_restic_env.age
#    then write the equivalent B2 credentials for immich (typically
#    B2_ACCOUNT_ID / B2_ACCOUNT_KEY).
agenix -e -i identities/me.txt immich_restic_env.age

# 3. Password — the generated one is usable as-is. Retrieve it after deploying
#    (it is only readable on node, the stub is encrypted to node's host key):
#      ssh node sudo cat /run/agenix/restic/immich-password
#    Or simply overwrite it with a password of your choice — but do this
#    BEFORE the first successful backup run: `restic init` (initialize = true)
#    locks the repo to whatever password the file holds at that moment.
agenix -e -i identities/me.txt immich_restic_password.age
```

Editing with `agenix -e` re-encrypts each file to every recipient in its
`secrets.nix` rule (`users.me` + `machines.node`), so after this step both you
and node can read them.

## 2. Deploy and verify

```bash
cd ~/src/dotfiles
nix run github:serokell/deploy-rs -- .#node

# Timer exists and is scheduled:
ssh node systemctl list-timers 'restic-backups-*'

# Watch the first run (expect: pg_dump → restic backup → restic init on first
# success → forget --prune):
ssh node journalctl -u restic-backups-immich -f
```

Spot-check after the first successful run: `ssh node sudo cat
/run/agenix/restic/immich-repo` still matches your repo, and the snapshot
contains `/tank/immich/…` plus `.immich-db-backup.sql`.

## Notes

- **Shared restic module**: jobs now live in `aa.services.restic.jobs`
  (`modules/nixos/services/restic/`); nextcloud was migrated onto it with
  unchanged behavior (same timer, same prune policy, secret paths renamed to
  `restic/nextcloud-*`). Add future services by declaring their age secrets
  and one `aa.services.restic.jobs.<name>` entry.
- **Restore drill**: the DB dump is plain SQL — restore by creating an empty
  `immich` database and `psql -d immich -f .immich-db-backup.sql` (or extract
  a snapshot's copy with `restic restore latest --include .immich-db-backup.sql`).
- **B2 cost**: `encoded-video/` and `thumbs/` are backed up too, but both are
  regenerable by Immich jobs. If B2 storage cost matters, add excludes to the
  job (an `exclude` option can be added to `aa.services.restic.jobs`) rather
  than dropping the originals.
