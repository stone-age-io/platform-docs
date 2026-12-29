---
path: platform/operate/hosted-nats
nav_order: 20
---
# Hosted NATS (Synadia Cloud)

From v0.32.0, NATS can be hosted for you. The platform normally runs on your own NATS servers. It can use
[Synadia Cloud](https://cloud.synadia.com) instead, so that you run no NATS
server. The console, Things, edge sites, dashboards and API are the same. What
differs is listed below.

::: warning Choose before the first `init`
An install cannot switch later, in either direction, and refuses to start if you
try.
:::

## Set it up

1. In the Synadia console, make a **personal access token** and copy the ID of
   the **system** to use.
2. Give both to the platform:

   ```bash
   export STONE_AGE_NATS_SYNADIA_SYSTEM_ID='...'
   export STONE_AGE_NATS_SYNADIA_API_TOKEN='...'
   ```

   `nats.synadia.system_id` and `nats.synadia.api_token` in `config.yaml` do the
   same. **The token controls your whole Synadia team**, so prefer the
   environment, and keep it as safe as a root password.
3. Run `init`, then `serve` without `--nats`:

   ```bash
   ./stone-age init --email admin@example.com --operator-org "your-company"
   ./stone-age serve
   ```

In a container, pass the same two variables with `-e`, leave out
`STONE_AGE_NATS_WEBSOCKET_URLS`, and publish only port 8090. The container
looks for the token in the environment, not in a mounted `config.yaml`.

The addresses fill themselves in when they are empty. Remove these keys if you
start from an older `config.yaml`:

| Key | Hosted default |
|---|---|
| `nats.server_url` | `tls://connect.ngs.global` |
| `nats.websocket_urls` | `wss://connect.ngs.global` |
| `nats.leaf_url` | `tls://connect.ngs.global:7422` |
| `nats.jetstream_domain` | `ngs` |

## Accounts and your plan

Each organization is one account in your Synadia plan. The operator organization
is one too; leave its name blank in `init` to do without it (in a container,
`-e STONE_AGE_BOOTSTRAP_OPERATOR_ORG=`). Then create an organization and switch
to it before you add Things: "System", where you start, has no account at Synadia.

When the plan has no room, creating an organization fails with Synadia's message.
The organization itself is saved: make room, then save it again. If `init` stops
for this reason, run it again.

## What differs

| | Your own servers | Synadia Cloud |
|---|---|---|
| Account limits | set per organization | set by your plan. The limits in the console apply only at edge sites |
| Suspend an organization | account withdrawn | signing key disabled. Same effect: everyone is disconnected, and the same credentials work again afterwards |
| Delete a NATS account (admin panel) | account withdrawn | **the account and its streams are deleted at Synadia** |
| Managed organizations (`helpdesk.>`) | yes | no |
| Account exports and imports | yes | no |
| Rotate every signing key ("Rotate All") | yes | yes, from platform v0.33.0. Every `.creds` file in the organization stops working, and active users get new ones |
| Add or remove a single signing key | yes | no |
| `nats export`, `serve --nats`, `demo-seed` | yes | no |
| Stream and bucket size | optional | **required**: Synadia refuses one without a maximum size |
| `/api/ready` | `nats_trust`, `nats_jetstream_reservations` | `nats_synadia_api` |

What is not supported is refused with an error, and the console hides it.

## Stream and bucket sizes

A size counts against your plan's storage from the start, even while the stream
is empty.

- **Digital twin:** the console gives `twin` and `twin_desired` 256 MiB each.
- **Streams and buckets you make in the console:** fill in **Max Bytes**. The form
  says so when it is missing.
- **The applications** ask for a size only when Synadia requires one: 256 MiB for
  a stream, 64 MiB for a bucket. To use another size, create the stream yourself
  before the first start, or change it later. They keep the size it has. This
  needs helpdesk v0.5.0, services v0.8.0, kiosk v0.7.0, access-control v0.9.0
  or rule-router v0.29.0. Making the streams yourself does not help an older
  access-control, helpdesk or kiosk: they update the streams when they start, and
  Synadia refuses that too.
- **The `stone` CLI:** pass `--max-bytes`.

Your plan also limits how many streams an account can have, and a bucket counts
as one. The free plan allows 5:

| | Streams and buckets |
|---|---|
| Digital twin | 2 |
| access-control | 3, or 4 once you upload firmware for KinCony F8 boards |
| kiosk | 3 |
| helpdesk | 2 |
| watchdog (services) | 2 |
| rule-router, with rules in KV | 1 |

## Deleting an organization

Deleting an organization does not delete its NATS account, so the account keeps
its place in your plan. To free it, delete the account's NATS users and then the
account in the admin panel at `/_/`.

## Leaving the platform

You can stop using the platform and keep Synadia Cloud. Your accounts and their
streams are already there. What Synadia does not have yet is the NATS users, so
hand them over. This needs platform v0.34.0.

1. Back up `pb_data/` and your `nats.encryption_key`.
2. Stop the platform, and leave it stopped. A change made here afterwards would
   not reach the user at Synadia.
3. Run the command with the same configuration as the platform:

   ```bash
   ./stone-age nats handover
   ```

It asks first, because it sends the **secret key of every active NATS user** to
Synadia Cloud. Then it lists each user it handed over or left out. It changes
nothing in your database, and you can run it again: it skips the users that are
already there.

**The credentials your devices have keep working.** From then on, you manage the
users in the Synadia console.

Some things need your attention:

- **Devices that hold their own key cannot be handed over**, because Synadia asks
  for the secret key. Their credentials work until you revoke them, but Synadia
  does not list them. Make a new user for each at Synadia.
- **Suspended organizations are left out.** Reactivate one before you hand it over.
- **Taking a permission away** at Synadia does not stop the old credential at once.
  Revoke that too.
- **Edge sites** keep running with the configuration they have, but nothing updates
  it any more. A user you revoke at Synadia can still log in at a site.
- **Do not delete the NATS accounts in the platform's admin panel.** That deletes
  them at Synadia, with their streams.

This hands over NATS only. The inventory, the console and the organizations are
the platform's own, and stay in your backup.

## When Synadia's API does not answer

Devices, edge sites and the console keep working, because their credentials are
signed by the platform. No organization can be created. **A revocation or a suspension waits,
and the old credential works until the API answers.** `/api/ready` reports this as
a warning on `nats_synadia_api`
([Health & Metrics](./health-metrics.md#control-plane-checks)).
