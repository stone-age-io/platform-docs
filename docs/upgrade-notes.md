---
path: platform/operate/upgrade-notes
nav_order: 60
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

### Try the 1.0 release candidate

v1.0.0-rc.1 of the platform, `stone` and the Agent upgrades from the versions in
[Versions](./versions.md) with no manual step, and v1.0.0 will upgrade from it.

**`rule-router` v1.0.0-rc.2 needs a check first.** It refuses a rule with a
misspelled key, which earlier versions ignored. Run `rule-cli lint` on your
rules. If they are in the KV rule store, run `rule-cli kv pull rules/` first.

Try a release candidate on a test system, or on a copy of your data
([Operations §5.3](./operations.md#53-rehearse-on-staging-with-real-data)).

You must ask for it by name. The `latest` image and the install commands stay on
the final release:

- **Binaries:** the newest release marked **Pre-release** on each Releases page.
- **Platform image:** `ghcr.io/stone-age-io/platform:v1.0.0-rc.1`.
- **Rule engine images:** the tag `1.0.0-rc.2`, without the `v`.

Report what breaks as an issue in that component's repository.

### From an earlier version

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

**From v0.35.0 or earlier, check for a NATS role that was too large.** Search the
server log for `Must be no more than 5000 character(s)`. If it is there, an edit
to a role was shown as saved, but its users kept their old permissions. Save the
role again after the upgrade to v0.36.0. Its devices get the new permissions the
next time they fetch their credentials and connect.

**From v0.36.0 or earlier, set the proxy header.** If the platform is behind a
reverse proxy, open the PocketBase dashboard, go to Settings → Application →
User IP proxy headers, and add the header your proxy sets: `X-Forwarded-For` for
Caddy or nginx. Without it, the audit log records the proxy's address for every
request. Before v0.37.0 it recorded `unknown`. Set it only if clients cannot
reach the platform except through the proxy, because a client can send any
header.

**From v0.36.0 or earlier, with more than about 600 revoked Nebula
certificates under one CA:** some hosts can have an old config that still accepts
a deactivated host. After the upgrade, set `renew` on one active Nebula host
under that CA. This renders every config under it again. Then redeploy the
configs, starting with the renewed host, whose old certificate is revoked.

**From v0.37.0 or earlier:** if your config has `audit.log_console`, rename it to
`audit.log_to_console`. The old name is ignored.

**Skip v0.38.0 and v0.38.1.** In the console, an owner or admin cannot attach a
NATS or Nebula identity on the Thing form, or add a Nebula host. The API and the
CLI work. v0.39.0 fixes it.

**Agent 0.12.3 or earlier on Windows: lock down its directory.** Any local user
could read the Agent's credentials and add a script to its `Scripts` folder.
Upgrade to Agent 0.13.0, then run the commands in
[Lock down an existing installation](./vendor/agent/docs/windows.md#lock-down-an-existing-installation).

**From v0.10.0 or earlier, add the leaf settings to `nats.conf`.** A file
exported by those versions has no `leafnodes` block and no JetStream domain, and
the export does not rewrite an existing file. Add `leafnodes { port: 7422 }`, and
`domain: hub` (or your `nats.jetstream_domain`) inside `jetstream { }`. Then
restart the server. Existing streams and buckets are kept.

**From v0.27.0 or earlier, check the seeded roles.** The demo seed's `device`
and `gateway` roles had no `agents.>`, and before v0.20.1 `gateway` had no
`$JS.*.API.>` on subscribe. Run the seed again, or add them to the role.

**From v0.34.0 or earlier, check the role of each gateway.** The demo seed's
`gateway` role had too few JetStream subjects for the Agent's `sync:` buckets,
the digital twin included, to cross the leaf. Run the seed again, or add the
subjects in [Leaf Nodes §6.1](./leaf-nodes.md#61-before-you-declare-a-bucket) and
[§6.3](./leaf-nodes.md#63-example-keep-telemetry-through-an-outage) to the role.
Then run `agent -leaf-config` on each gateway and restart its leaf, because a
connected leaf keeps its old permissions.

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

**From v0.27.0 or earlier, check your codes.** v0.28.0 refuses `cmd`, `evt`,
`heartbeat` and `telemetry` as Organization, Thing and Location codes, and warns
at startup about any already stored. Upgrade the platform before a managed
organization uses the helpdesk.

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

**From Agent 0.13.0 or earlier:** if the config has `device_id`, rename it to
`code` before you upgrade. The new Agent does not start with the old name.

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
- **Before 0.15.0**, `pull` wrote `nebula_networks.active`. Delete the `active:`
  line from each file under `nebula_networks/`.
- **Before 0.8.0**, a file has no `updated`, so `apply` cannot see that the
  record changed on the server. Pull again to start that check.

---

## 4. Device-held keys and the history service

Both need the Control Plane upgraded first.

- **Device-held keys need platform v0.21.0, Agent 0.11.0** on each device that
  holds its own key, and stone 0.11.0 for the `stone` flags. An older Agent finds
  no `creds_file` and stops. Provision a Thing with **Key held by device** only
  after its Agent is upgraded. A Thing whose keys the platform holds works with
  any Agent version. The migration also adds a unique index on non-empty
  `nats_users.public_key`. If a hand edit gave two NATS identities the same key,
  pb-nats refuses to start and names the collection.
- **The history service needs platform v0.27.0** and `reads_inventory` on its
  Thing ([Stone CLI §4](./stone-cli.md#provisioning-a-real-device)).

---

## 5. Applications

Each application's CHANGELOG has the steps. Three rules apply to all of them:

- **Upgrade every process of one application together,** with the rules, Telegraf
  inputs and NATS roles that name its subjects. A publisher on an old subject
  reaches nobody.
- **Apply its `contract/` again** after a release that changes roles or Thing
  Types. A running process gets the new grants at its next connect.
- **A Thing's type cannot change.** When a release renames a process's Thing
  Type, follow [ADR 0011](./decisions/0011-application-roots-and-managed-apps.md#moving-an-existing-thing-to-a-renamed-type).

These releases need a manual step. Read the CHANGELOG entry before you upgrade
across one:

| Application | Release | Why |
| :--- | :--- | :--- |
| **[Access Control](https://github.com/stone-age-io/access-control/blob/main/CHANGELOG.md)** | v0.3.0 | New subjects ([ADR 0008](./decisions/0008-application-namespace.md)). |
| | v0.5.0 | The tap event names the cardholder by `user` and has no `cred`. |
| | v0.6.0 | The Thing Type is `access-server`. `lastSeen` is RFC 3339. |
| | v0.7.0 | Visitors already on site start as not checked in. |
| | v0.8.0 | An import reads access roles only from `roles`. Check what earlier **Update existing** imports changed. |
| | v0.9.0 | **Pi5R8 relays were driven backwards.** If you set `lock_type` the wrong way round to make a door work, correct it when you upgrade, or the door is unlocked at rest. Test each door. |
| | v0.10.0 | The `accessd` role gains a bucket, for KinCony F8 updates only. |
| | v0.11.0 | **New field names in every message, bucket and webhook** ([ADR 0013](./decisions/0013-user-codes-and-field-names.md)). A controller of another version opens no door, so upgrade them all together. Update a KinCony F8 to v0.11.1, not v0.11.0. |
| **[Helpdesk](https://github.com/stone-age-io/helpdesk/blob/main/CHANGELOG.md)** | v0.2.0 | New subjects. |
| | v0.4.0 | `nats.org_code` is required. The Thing Type is `helpdesk-server`. |
| | v0.6.0 | In a ticket, `thing` and `location` are now `thing_note` and `location_note`. A sender of the old names gets no error, and the ticket has no note. Events are version 3. |
| **[Kiosk](https://github.com/stone-age-io/kiosk/blob/main/CHANGELOG.md)** | v0.2.0 | Six KV buckets become two. Run one catalog reconcile. |
| | v0.3.0 | `occurred_at` is `punched_at`, in the payroll CSV too. Events have no `user_name`. |
| | v0.4.0 | The Thing Type is `kiosk-server`. |
| | v0.5.0 | Asset location is removed. **The first start deletes its data**, so back up first if you want it. |
| | v0.6.0 | Worker badges. Upgrade every node before you set one, or an older node still accepts the lost card. |
| | v0.6.1 | Earlier CSV imports reset every field with no column. Check for reactivated workers and lost roles or groups. |
| | v0.8.0 | **A worker's code no longer scans as their badge.** Give every worker a badge before you upgrade. Events lose `user_id` and `item_id`. |
| **[Services](https://github.com/stone-age-io/services/blob/main/CHANGELOG.md)** | v0.6.0 | The Watchdog's subjects and Thing Type prefix change. |
| | v0.7.0 | The history endpoints are `history.{code}.cmd.…`. |

---

## 6. The rule engine

The [CHANGELOG](https://github.com/skeeeon/rule-router/blob/main/CHANGELOG.md)
lists the breaking changes of v0.28.0 and v0.27.0. Before you upgrade across
either one:

1. **Run the new `rule-cli lint` on every rule file.** For rules in KV, run
   [`rule-cli kv pull`](./vendor/rule-router/docs/08-kv-rule-store.md) first and
   lint the files it writes. Set the environment variables your rules use, or
   lint reads each `${VAR}` as empty.
2. **Run your rules through `rule-cli check` with a real message.** From v0.28.0,
   an action fails when a JSON payload is not valid after its variables are
   filled in, or when a value in a subject is not one token. URL values are
   percent-encoded. These depend on the message, so lint cannot find them.
3. **From before v0.27.0, let the affected durable consumers drain.** Some get a
   new name, for example for a trigger subject that contains `-`. With the
   default `deliverPolicy: new`, the new consumer skips messages still pending
   on the old one. Remove the old one afterwards with `nats consumer rm`.
4. **From before v0.27.0, review `RR_*` variables and `not_exists`.** Every
   `RR_*` variable now takes effect. A `not_exists` on a KV key built from
   `{@msg.*}`, `{@header.*}`, `{@query.*}` or `{@signature.*}` was true even when
   the key was there.

If you host the web rule builder, build it from the `main` branch. The build in
v0.28.0 can package an old copy of the engine, and the page then cannot check
rules.

---

## 7. Where to Go Next

- What 1.0 will keep stable: [Stability](./stability.md)
