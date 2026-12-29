---
path: platform/upgrade-notes
nav_order: 202
---
# Upgrade Notes

This page lists the releases that need more from you than a new binary, and the
minimum versions that a feature needs. If you start on the versions in
[Versions](./versions.md), you need none of it.

How to upgrade is in [Operations §5](./operations.md#5-upgrades). Each
component's CHANGELOG lists every change. The other pages describe current
behaviour only.

---

## 1. Platform

**From platform v0.24.0, upgrade from v0.21.0 or later.** v0.24.0 squashes
the migrations up to v0.23.x into one baseline. A database that has not run
v0.21.0 or later is refused at startup with an error that says so. To upgrade
it, go to v0.23.x first, start it once, and then upgrade. All of 1.x upgrades
from the same floor. A major release can raise it.

**From platform v0.25.0, check the NATS roles you wrote by hand.** Its
embedded nats-server (2.15.4, and the same in Agent 0.11.1's leaf) no longer
lets a subscribe permission that ends in a `*` token admit a subscription
ending in `>` at that place: `telemetry.*` stops admitting `telemetry.>`. A
`*` in the middle, as in `acc.*.evt.>`, works as before. No role the platform
creates relies on the old behaviour, and neither does any application's
`contract/`. A client that did is refused when it subscribes. Write the `>` it
means.

**From v0.10.0 or earlier, add the leaf settings to `nats.conf`.** A file
exported by those versions has no `leafnodes` block and no JetStream domain, and
the export does not rewrite an existing file. Add `leafnodes { port: 7422 }`, and
`domain: hub` (or your `nats.jetstream_domain`) inside `jetstream { }`. Then
restart the server. Existing streams and buckets are kept.

**From v0.27.0 or earlier, check the seeded roles.** The demo seed's `device`
and `gateway` roles had no `agents.>`, and before v0.20.1 `gateway` had no
`$JS.*.API.>` on subscribe. Run the seed again, or add them to the role.

**From v0.29.0 or earlier, check the JetStream limit for new organizations.**
v0.30.0 lowers the default from 5 GiB to 1 GiB of disk. Existing organizations
keep their limit, and so does a `config.yaml` that sets
`nats.default_limits.max_jetstream_disk_storage`. If your plans count on 5 GiB,
set it to `5368709120`. NATS takes a stream's whole `max_bytes` from this limit
when the stream is created, so a stream of 1 GiB leaves no room for another
stream or bucket.

**From v0.30.0 or earlier, check scripts that delete or edit types.** v0.31.0
refuses three changes with a `400`: to delete a Thing Type or Location Type that
a record uses, to delete an operation that a Thing Type links, and to change the
`subject_suffix` of an operation that a Thing uses
([Thing Types](./thing-types.md)).

**Synadia Cloud (platform v0.32.0) is for new installs.** An existing install
cannot switch to it. The applications need helpdesk v0.5.0, services v0.8.0,
kiosk v0.7.0, access control v0.9.0 and rule-router v0.29.0
([Hosted NATS](./hosted-nats.md#stream-and-bucket-sizes)).

### Nebula certificates

**Issued before v0.19.1.** Every host certificate issued before v0.19.1 came
with a private key that does not belong to it, and Nebula refuses to start on
it with "private key is not a pair with public key in nebula cert". On v0.19.1
the nightly renewal job (03:00) re-issues every active host whose key does not
pair, and each device picks up a working `config_yaml` on its next fetch. To
fix a host at once, set `renew` on its record. An inactive host is left alone;
reactivating it issues a new pair.

**Replaced before v0.20.0.** Before v0.20.0 a re-issue kept no copy of the old
certificate, so the platform cannot put it on a blocklist. It stays valid until
it expires. If one of them matters, for example a key that leaked, rotate the
organization's Nebula CA ([Authorization
§4.3](./authorization.md#43-rolling-a-nebula-ca)). After `finish`, no
certificate from the old CA is valid.

---

## 2. Agent

**Run 0.3.1 or later.** Earlier versions let anyone who could publish to
`cmd.exec` run any command on a device with a scripts directory.

**The monitoring port moved in 0.8.0.** Before Agent 0.8.0 the default was
`127.0.0.1:9100`, which is also `node_exporter`'s port. Move each probe and
scrape target to 10063, or keep the old port with `observability.addr:
"127.0.0.1:9100"`.

---

## 3. Workspaces pulled by an older `stone`

::: danger Workspaces pulled with `stone` before 0.4.0 contain credentials
Those values are in the workspace and in its git history. Treat them as
disclosed, and replace them:

1. `stone nats-user update <username> --revoke`. This issues a new key pair and
   revokes the old one. Do not use `--regenerate`, which signs the **same** seed
   again and leaves the leaked file working.
2. `stone nebula-host update <hostname> --renew`, which mints a new key pair.
3. Delete every invitation whose token was written out.
:::

- **Before 0.7.0**, `pull` wrote `things.active`, `nebula_hosts.active` and
  `organizations.active`. Delete the `active:` line from those files.
- **Before 0.7.1**, `pull` wrote a Nebula host's `revoked_certificates` and
  `retired_certificates`. Delete both keys from each file under `nebula_hosts/`.
- **Before 0.8.0**, a file has no `updated`, so `apply` cannot see that the
  record changed on the server. Pull again to start that check.

---

## 4. Features and applications

- **Device-held keys need platform v0.21.0 and Agent 0.11.0** on each device
  that holds its own key. An older Agent finds no `creds_file` and stops. A
  Thing whose keys the platform holds works with any Agent version. Upgrade the
  Control Plane first (v0.21.0 adds the
  fields), then the Agent on each device, and only then provision a Thing with
  **Key held by device**. The `stone` flags need stone 0.11.0. The migration
  also adds a unique index on non-empty `nats_users.public_key`. If a hand edit
  gave two NATS identities the same key, pb-nats refuses to start and names the
  collection. See
  [NATS Security §4](./concepts/nats-security.md#device-held-keys).
- **The ADR 0008 subjects change the applications' wire format** in access
  control v0.3.0 and helpdesk v0.2.0. Kiosk v0.1.0, its first release, ships
  on them; a kiosk built from an earlier commit is on the old subjects.
  Upgrade every process of
  one application together, with the rule-router rules, Telegraf inputs and
  NATS roles that name its old subjects; a publisher on an old subject reaches
  nobody. Re-apply its `contract/` with stone 0.12.0 to move its Thing Types
  and roles to the new subjects. Each application's CHANGELOG has the subject
  table.
- **Kiosk v0.2.0 keeps its KV state in two buckets**, `KIOSK_CATALOG` and
  `KIOSK_STATE`, where it had six. Re-apply its `contract/` for the trimmed
  roles; a running process gets the new grants at its next connect. Then run
  one catalog reconcile (`POST /api/kiosk/catalog/reconcile`) and remove the
  old buckets. Clocked-in and open-checkout state reappear at each worker's
  next punch or checkout, and fail open until then.
- **Helpdesk v0.3.0, access control v0.4.0 and kiosk v0.2.0 can take their NATS
  credentials from the platform** (`platform.url`, ADR 0009), which is
  optional. Each process needs a Thing provisioned from its application's
  `contract/`, and keeps its credential files outside its PocketBase data
  directory. A Thing with a device-held NATS key needs platform v0.21.0.
- **The history service needs platform v0.27.0**, for
  `GET /api/me/inventory` and `things.reads_inventory` (ADR 0010). Upgrade the
  Control Plane first. Then an owner or admin ticks **Can read the inventory**
  on the service's Thing, or runs `stone thing update <code> --reads-inventory`
  ([Stone CLI](./stone-cli.md)). Services v0.6.0 also moves the watchdog's endpoints
  under its Thing code and changes its Thing Type's prefix: follow the steps in
  the services CHANGELOG. Access control v0.5.0 and kiosk v0.3.0 change wire
  fields. A rule or dashboard that reads `cred` or `user_name` from an event
  must change, and so must a client or payroll import that reads a punch's
  `occurred_at`. Upgrade every process of one application together.
- **ADR 0011 renames the central processes' Thing Types** in access control
  v0.6.0 (`access-server`), kiosk v0.4.0 (`kiosk-server`) and helpdesk v0.4.0
  (`helpdesk-server`). Nothing on the wire changes for them, but a Thing's type
  can't change: re-apply the `contract/`, deactivate and delete the process's
  old Thing and its NATS user, create a Thing with the same code under the new
  type, give it a NATS user and its process the new password, then delete the
  old type. The steps are in [ADR
  0011](./decisions/0011-application-roots-and-managed-apps.md#moving-an-existing-thing-to-a-renamed-type).
  - **Helpdesk v0.4.0** also requires `nats.org_code` and a customer row with
    that code, and its intake takes tickets from its own organization on
    `helpdesk.cmd.tickets.create`. In the operator organization, give clients
    publish `helpdesk.cmd.tickets.>` only; platform v0.28.0's demo
    `application` role shows how.
  - **Services v0.7.0** moves the history service's endpoints to
    `history.{code}.cmd.…`. Update the `history` role, every role that queries
    it, and its clients, as its CHANGELOG says.
  - **Access control v0.6.0** sends a controller's `lastSeen` in RFC 3339.
  - **Platform v0.28.0** refuses `cmd`, `evt`, `heartbeat` and `telemetry` as
    organization, Thing and Location codes, and warns at startup about any
    already stored. Upgrade it before a managed organization uses the
    helpdesk.
- **Kiosk v0.5.0 removes asset location (sightings).** The kiosk tracks custody
  only. Its first start deletes the last-seen and BLE columns, the controller's
  two location collections, and the reconciliation digest with its schedules,
  so back up first if you want that data. Upgrade the controller and every
  kiosk node together, then re-apply its `contract/` to drop the
  `sighting.raw` grants. A gateway that still publishes to
  `kiosk.{code}.sighting.raw` reaches nobody. RFID checkout is unchanged.
- **Kiosk v0.6.0 gives a worker a badge separate from their code.** Upgrade the
  controller and every kiosk node before you set a badge. An older node ignores
  it, so it refuses the new card and still accepts the lost one. Nothing else
  changes: a worker with no badge scans their code. The steps are in [Replace a
  Worker's Card](./vendor/kiosk/docs/operations.md#11-replace-a-workers-card).
- **Access control v0.7.0 checks visitors in and out.** Visitors who are on site
  when you upgrade start as not checked in, so check them in by hand if you use
  the **Here now** list. Revoking a visitor's pass now also checks them out.
  Nothing changes on the wire or at a controller.
- **If you imported a CSV over existing records, check what it changed.** The
  older importers changed more than their previews said.
  - **Kiosk before v0.6.1** reset every field that the file had no column for.
    Look for inactive workers who are active again, foremen who are now workers,
    and workers with no group.
  - **Access control before v0.8.0**, with **Update existing**, moved a card to
    the person on its row, and could give a visitor staff roles and a card with
    no end date. Its change log records each card's holder before and after.
- **Access control v0.10.0 updates KinCony F8 boards from the console.** To use
  it, apply the
  [`accessd` role](https://github.com/stone-age-io/access-control/blob/main/contract/nats_roles/accessd.yaml)
  to NATS again: it gained the `ACC_FIRMWARE` bucket. Everything else works
  without it.
- **Access control v0.9.0 corrects the Pi5R8 relay board**, which earlier
  versions drove backwards. If you set `lock_type` the wrong way round to make a
  Pi5R8 door work, set it to the real lock type when you upgrade that controller,
  or the door is unlocked at rest. Aux outputs were inverted too. Test each door.
- **Access control v0.8.0 reads access roles only from a `roles` column.**
  Rename the column in an import file that calls it `role`
  ([Importing people from a
  CSV](./vendor/access-control/docs/operators.md#importing-people-from-a-csv)).

---

## 5. The rule engine

**Before you upgrade to rule-router v0.28.0, check your rules.** It refuses some
that v0.27.0 accepted, so that text in a message can no longer change a payload,
a subject or a URL. Its
[CHANGELOG](https://github.com/skeeeon/rule-router/blob/main/CHANGELOG.md) has
the full list.

1. **Run the new `rule-cli lint` on every rule file.** For rules in KV, run
   [`rule-cli kv pull`](./vendor/rule-router/docs/08-kv-rule-store.md) first and
   lint the files it writes. Set the environment variables your rules use, or
   lint reads each `${VAR}` as empty.
2. **Quote each payload variable that the sender may leave out:**
   `"card": "{card_value}"`. A JSON payload that is not valid after its
   variables are filled in is no longer published.
3. **Check each subject built from a message or KV value.** The value must be
   one token. If it contains a dot, `*`, `>` or a space, the action fails.
   `{@subject}` still keeps its dots.
4. **Write out the scheme and host of each HTTP action.** A rule with a
   `{variable}` in either does not load. `${API_BASE_URL}` still works in a file
   rule.
5. **Use one variable for each path segment or query value in a URL.** Values
   are now percent-encoded, so remove any encoding the sender already does.

Lint finds step 4 and misspelled keys. It cannot find steps 2, 3 and 5, which
depend on the message, so run those rules through `rule-cli check` with a real
one. After the upgrade, a failed action writes a log line that names the rule.

If you host the web rule builder, build it again from the `main` branch. The build
in v0.28.0 can package an old copy of the engine, and the page then cannot check
rules.

**Before you upgrade to rule-router v0.27.0, check four things.** It has
breaking changes. Its
[CHANGELOG](https://github.com/skeeeon/rule-router/blob/main/CHANGELOG.md) has
the full list.

1. **Rename each `debounce` block to `throttle`.** The settings inside are the
   same. A rule that still has `debounce` does not load. Check the rules in KV
   as well as the files.
2. **Let the affected durable consumers drain.** A JetStream trigger whose
   subject contains `-` gets a consumer with a new name, for example
   `temp-probe.TP-001.evt.alarm`. The CHANGELOG names the other cases. With the
   default `deliverPolicy: new`, the new consumer skips messages that are still
   pending on the old one. After the upgrade, remove the old consumer with
   `nats consumer rm`.
3. **Check the `RR_*` environment variables.** Every one now takes effect.
   Earlier versions ignored a variable unless it was one of 16, or its key was
   in the config file.
4. **Remove `deliverPolicy: by_start_time` and `by_start_sequence`.** They never
   worked, and validation now rejects them.

**Review each rule that uses `not_exists` on a KV key.** Before v0.27.0, a
condition could not resolve a key built from `{@msg.*}`, `{@header.*}`,
`{@query.*}` or `{@signature.*}`. `not_exists` was then true even when the key
was there.

---

## 6. Where to Go Next

- The versions these docs describe: [Versions](./versions.md)
- The upgrade procedure and the rollback: [Operations §5](./operations.md#5-upgrades)
- What 1.0 will keep stable: [Stability](./stability.md)
