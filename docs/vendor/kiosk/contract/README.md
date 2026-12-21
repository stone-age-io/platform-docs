---
path: kiosk/contract
nav_order: 140
title: The Kiosk Contract
---
# The kiosk contract

What an organization needs on the platform to run kiosks: the Thing Types,
their operations and the NATS roles. It is a `stone` template, so onboarding
an organization is one command, run as an owner or admin of it:

```sh
stone org switch <org>
stone apply --template contract/ --dry-run
stone apply --template contract/
```

Applying it again updates an organization to this version and changes
nothing that already matches. It never deletes, and it leaves alone anything
it does not name. See `stone apply --help` (TEMPLATES).

| Thing Type | Process | NATS role |
|---|---|---|
| `tool-kiosk` | each kiosk node (`cmd/kiosk`) | `kiosk-node` |
| `timeclock-terminal` | each timeclock terminal (`cmd/timeclock`) | `kiosk-timeclock` |
| `kiosk-server` | the controller (`cmd/controller`) | `kiosk-controller` |

The controller's Thing Type was `kiosk-controller` before ADR 0011 in
platform-docs named every central process `{app}-server`: "controller" means
door hardware in access control. The binary and its role keep their names. A
Thing's type can't change, and a type's prefix can't change while a Thing uses
it, so an organization that already runs the controller recreates its Thing
under `kiosk-server`:

1. Apply this folder. It creates `kiosk-server` beside the old type.
2. Deactivate the old Thing, which revokes its NATS credential. Then delete the
   Thing and its NATS user. The platform refuses to delete a Thing whose NATS
   user is still active, and a NATS user left behind keeps the username that
   the new Thing needs.
3. Create a Thing with the same code under `kiosk-server`, with a NATS user on
   the `kiosk-controller` role.
4. Start the controller once with the new Thing's password in
   `KIOSK_PLATFORM_PASSWORD`. If it has no `platform:` settings, give it the new
   Thing's creds file instead.
5. Delete the `kiosk-controller` type.

The process is off the bus from step 2 to step 4. The reasons are in
[ADR 0011](https://github.com/stone-age-io/platform-docs/blob/main/docs/decisions/0011-application-roots-and-managed-apps.md#moving-an-existing-thing-to-a-renamed-type).

Give each process's NATS user the role in its row. The role is shared by every
Thing of that kind, so its subjects use `*` for the kiosk code; pb-nats has no
per-Thing subject. Only the controller writes a bucket: nodes and terminals
read the catalogue and state.

The roles assume the default names: the subject prefix `kiosk`, the stream
`KIOSK_EVENTS` and the bucket `KIOSK_CATALOG`. A process can change them with
`nats.subject_prefix`, `nats.stream_name` and `controller.catalog_bucket`. If
you change one, edit the roles to match, or the server refuses what the
process does.

Keep this folder in step with `internal/events/subjects.go` and the bucket
names in the controller. The platform's demo seed carries the same Thing
Types (`platform/internal/demoseed/contract.go`).
