---
path: platform/configuration
nav_order: 190
---
# Configuration Reference

The platform binary (`stone-age`) reads its configuration from these sources,
highest priority first:

1. **Environment variables** prefixed with `STONE_AGE_`. They override
   everything except the `--nats` and `--nats-config` flags. When you pass one
   of those flags, it wins over `STONE_AGE_NATS_EMBEDDED` or
   `STONE_AGE_NATS_EMBEDDED_CONFIG`.
2. **The `--config /path/to/config.yaml` flag**, which loads a specific file.
3. **A `config.yaml` found automatically**, in `./` first, then
   `/etc/stone-age/`.
4. **Built-in defaults**, for any key not set above.

The binary runs with no config file. Most production deployments keep a
`config.yaml` in source control and set hostnames and secrets with environment
variables.

---

## 1. The `config.yaml` File

```yaml
tenancy:
  invite_expiry_days: 7

nats:
  operator_name: "stone-age.io"
  synadia:                                  # Synadia Cloud instead of your own servers
    system_id: ""
    api_token: ""
  server_url: ""                            # where THIS PROCESS dials
  websocket_urls: []                        # where a BROWSER dials. Not the same thing.
  leaf_url: ""                              # where an EDGE box's leaf remote dials. Not the same thing either.
  jetstream_domain: ""                      # this hub's own JetStream domain
  encryption_key: ""                        # encrypts the minting keys at rest (§2.2)
  managed_export_subject: "helpdesk.>"
  log_to_console: false
  default_limits:
    max_connections: 100
    max_subscriptions: 5000
    max_payload: 1048576                    # 1 MiB, nats-server's own default
    max_jetstream_disk_storage: 1073741824  # 1 GiB
    max_jetstream_memory_storage: 67108864  # 64 MiB
  embedded: false                             # run NATS inside this process
  embedded_config: "./nats-config/nats.conf"  # the config --nats loads

nebula:
  log_to_console: false
  default_ca_validity_years: 10
  encryption_key: ""        # encrypts the CA and host private_key columns at rest

audit:
  log_to_console: false
  retention:
    max_age: ""             # Go duration string, e.g. "720h" for 30 days. "" disables.
    max_records: 0          # 0 disables record-count retention.
    interval: "0 2 * * *"   # Cron schedule for the cleanup job.

readiness:
  interval: 15s
  timeout: 5s

metrics:
  enabled: true
  token: ""   # empty = open, the default

branding:
  dir: ""     # a host directory of overrides; "" uses the embedded defaults
```

---

## 2. Section Reference

### `tenancy`

Organizations, memberships and invitations (`hooks/org_membership.go`,
`hooks/invites.go`).

| Key | Type | Default | Purpose |
|---|---|---|---|
| `invite_expiry_days` | int | `7` | How long an invite token stays valid. |

Invitation email failures go to the application logger.

### `nats`

The `pb-nats` library: NATS account, user and role provisioning, exports and
imports, and the System Account connection.

| Key | Type | Default | Purpose |
|---|---|---|---|
| `operator_name` | string | `"stone-age.io"` | The NATS Operator name, written into the NATS Operator JWT on first run. |
| `synadia.system_id`, `synadia.api_token` | string | `""` | Set both, before the first `init`, to use Synadia Cloud instead of your own NATS servers. Setting only one stops the platform from starting. The token controls your whole Synadia team, so set it with `STONE_AGE_NATS_SYNADIA_API_TOKEN`. It changes the defaults of the four addresses below, and which other keys apply: see [Hosted NATS](./hosted-nats.md). |
| `server_url` | string | `""`, which means `nats://localhost:4222` | Where the Control Plane connects to NATS as a System Account client. **Not** the browser address (§2.1). |
| `websocket_urls` | string list | `[]` | The WebSocket addresses a **browser** connects to. `GET /api/client-config` gives them to the console at runtime (§2.1). |
| `leaf_url` | string | `""` | Where an **edge box's** leaf remote connects to this hub, usually port 7422 and often another hostname. [`GET /api/me/leaf-config`](./leaf-nodes.md) gives it to gateways as `hub_leaf_url`. Empty means no edge box can bootstrap: that route answers `503` and names this key. Must start with `nats-leaf://` or `tls://`, or the platform does not start. |
| `jetstream_domain` | string | `""`, which means `hub` | This hub's JetStream domain, which an edge uses to address the hub across the link (`$JS.<domain>.API`). Given to gateways as `hub_domain`. `nats export` writes it into `jetstream { domain }` in the hub's `nats.conf`, which must keep matching it: the export does not rewrite an existing file, so a later change needs a hand edit there too. Agents cache it, so a later change reaches a gateway only when that gateway runs `agent -leaf-config` again. |
| `encryption_key` | string | `""` | 32-character key that encrypts the NATS **minting keys** at rest: NATS Operator, account and user seeds and private keys, and signing keys. **Not** issued credentials (§2.2). Empty means plaintext in SQLite. |
| `managed_export_subject` | string | `"helpdesk.>"` | The subject subtree a **managed** organization exports into the provider's hub account. The hub-side import remaps it to `<subtree>.<organization code>.>`, so the tenant token is in the account JWT that the NATS Operator signs, and nobody can forge it. So a managed organization needs a [code](./platform-ui-entities.md#organizations) before its export goes anywhere. Must end in `.>`, or the platform does not start. See [ADR 0002](./decisions/0002-organization-code-namespace.md). |
| `log_to_console` | bool | `false` | Verbose NATS-library logging. |
| `default_limits.max_connections` | int | `100` | Max connections for new Org accounts. Set it with headroom (see below). |
| `default_limits.max_subscriptions` | int | `5000` | Max subscriptions for new Org accounts. |
| `default_limits.max_payload` | int | `1048576` | Max payload bytes for new Org accounts (1 MiB, nats-server's own default). |
| `default_limits.max_jetstream_disk_storage` | int | `1073741824` | JetStream file storage for new Org accounts (1 GiB). This is what a plan sells. A stream or bucket with a `max_bytes` takes all of it from this limit when it is created. |
| `default_limits.max_jetstream_memory_storage` | int | `67108864` | JetStream memory storage for new Org accounts (64 MiB). A safety limit: keep it small and the same for all plans. |
| `embedded` | bool | `false` | Run a NATS server inside the Control Plane process. Only `serve` uses it. Same as `--nats`. |
| `embedded_config` | string | `"./nats-config/nats.conf"` | The `nats.conf` that `embedded` loads, which `nats export` writes. Same as `--nats-config`. |

> **The limits go into each new organization's signed account JWT, at provisioning only.** A change here does not reach an existing account. To change one, edit its `nats_accounts` record. Only a Platform Operator can, because the limits are what the tenant bought.
>
> **`-1` means unlimited. `0` on either JetStream field turns off JetStream for the account**, and with it the [digital twin](./architecture.md#4-the-digital-twin-concept-live-state), which is two KV buckets. Never use `0` for "no limit".
>
> **`0` is refused on the other three.** These values go into the account JWT, where `0` means none, not "use the server default" as it does in `nats.conf`. So `stone-age` refuses to start with `0` for `max_connections`, `max_subscriptions` or `max_payload`, and a write that sets an account's connection, subscription, payload or data limit to `0` gets a `400`. A role's limits follow the same rule ([Connectivity §1](./connectivity.md#core-pubsub--subject-namespacing)).
>
> **The two storage limits do different jobs.** Disk is what a plan sells. Memory is shared: a memory-backed stream uses RAM that every other tenant on the box needs, so a breach affects other accounts too. **Connections and subscriptions need headroom.** A breach means a device cannot connect or a subscription fails quietly, so set them well above expected load and alert as you get close. Clients behind an edge leaf node do **not** count toward `max_connections`: the hub sees one leaf connection per gateway. The count is browsers, the `stone` CLI, services and devices that connect to the hub directly.

> **`embedded` does not configure the NATS server.** The `nats.conf` does: ports, JetStream, WebSockets, clustering, TLS. `embedded` only decides whether the Control Plane runs that config or a separate `nats-server` does. Both give the same server, so moving between them is a config change, not a migration. See [Operations §2.1](./operations.md#21-where-the-nats-server-runs).
>
> The **port** must agree across the two files. `server_url` is where the Control Plane connects, and `port` in `nats.conf` is where the server listens. `--nats` refuses to start when they differ, because the process could not reach the server it started.
>
> **An edit to `nats.conf` applies on `SIGHUP`** under `--nats`, without a restart, except for the few settings nats-server cannot change live, such as the port. See [Operations §2.2](./operations.md#22-reloading-natsconf).

### 2.1 `server_url` and `websocket_urls` are different addresses

Mixing these up gives the least helpful symptom of any configuration mistake.

| | Who connects to it | Typical value |
| :--- | :--- | :--- |
| `nats.server_url` | **this process**, to publish account claims | `nats://nats:4222` inside a container |
| `nats.websocket_urls` | **a browser**, for a live console session | `wss://bus.example.com:9222` |

They have different ports and often different hosts. **Never compute one from
the other.** A Control Plane that publishes to `nats://nats:4222` inside a
container tells you nothing about what a browser on a laptop can reach.

`GET /api/client-config` gives `websocket_urls` to the console at runtime. The
console is embedded in the binary, so a build-time value would mean one frontend
build per provider (the same reason `branding.dir` exists). The endpoint needs
auth, because nothing needs the bus address before login.

The console picks the address in this order: a per-device override in
localStorage, then this key, then the built-in `ws://localhost:9222`.

- **The device override replaces this list. The two are never merged.** The
  NATS client shuffles its server list, so a merged list is a random pool, not a
  priority order. A device overrides the list to reach its *local leaf node*
  instead of the hub. The two are different JetStream domains with different
  data under the same bucket names, so a merged list would show a random dataset
  after each reconnect.
- **Several entries mean one cluster.** They are peers, not a failover order. Do
  not list a hub URL and a leaf URL together.
- **There is no JetStream domain setting.** The console passes no domain, so
  `$JS.API` goes to the JetStream of the server it connected to: the hub URL
  gives the hub, and a leaf URL gives that leaf's domain (its Thing's code). A
  separate setting could only disagree with the URL, and would fail as an empty
  bucket list with no explanation.
- **An HTTPS page cannot open `ws://`.** Browsers block it, so the settings form
  rejects a plaintext URL.

In an environment variable, separate URLs with **spaces**, not commas. viper
splits the value on whitespace, and the platform rejects a comma-joined entry at
startup:

```bash
STONE_AGE_NATS_WEBSOCKET_URLS="wss://a.example.com:9222 wss://b.example.com:9222"
```

### 2.2 The encryption keys

`nats.encryption_key` and `nebula.encryption_key` encrypt the **secret columns**
at rest: NATS operator, account and user seeds and private keys, account
signing keys, and the Nebula CA and host `private_key` columns. Both default to
empty, which means these values are plaintext in the SQLite file.

::: warning What these keys do not cover: issued credentials
The keys protect the material that **mints** identities. They do not and cannot
protect credentials already issued:

- `nats_users.creds_file` contains the user seed, and the browser reads it from
  the API to open its NATS connection.
- `nebula_hosts.config_yaml` contains the host key inline, because Nebula needs
  it there.

So if someone steals the database but not the key, they cannot mint new
identities, but they have **every credential already issued**. Protect against
that with disk encryption, encrypted backups and host access control. A Thing
with a [device-held key](./concepts/nats-security.md#device-held-keys) is the
exception: the database holds only its public keys, so it gives no working
credential for that device. The
platform repository's
[`SECURITY.md`](https://github.com/stone-age-io/platform/blob/main/SECURITY.md) explains
what a stolen database does and does not give an attacker.
:::

::: danger Set these before you create real data, and back up the keys separately
A row written with a key cannot be read without that key. There is no recovery.
If you lose a key, you lose every seed and private key it protected, and you
must provision every NATS identity and reissue every Nebula certificate again
in every affected organization. Set the keys with
`STONE_AGE_NATS_ENCRYPTION_KEY` and `STONE_AGE_NEBULA_ENCRYPTION_KEY`, not in
`config.yaml`.

Turning encryption **on** does not encrypt existing rows, and turning it **off**
does not decrypt them. Decide at install time.
:::

Generate 32 characters, and store them somewhere other than the backup of the
database they protect:

```bash
openssl rand -hex 16    # 32 characters
```

::: warning This is not `--encryptionEnv`
PocketBase's `--encryptionEnv` flag encrypts **app settings**: SMTP passwords,
S3 credentials, OAuth2 secrets. It does **not** encrypt the NATS and Nebula
columns above, which belong to this platform, not PocketBase.

You need both: `--encryptionEnv` is a CLI flag, and these are `config.yaml` keys.
:::

### `nebula`

The `pb-nebula` library: CA, network and host certificate management.

| Key | Type | Default | Purpose |
|---|---|---|---|
| `log_to_console` | bool | `false` | Verbose Nebula-library logging. |
| `default_ca_validity_years` | int | `10` | Default validity for new org CAs. |
| `encryption_key` | string | `""` | 32-character key that encrypts the Nebula **CA and host `private_key` columns** at rest. Empty means plaintext in SQLite. The generated `config_yaml` still contains the host key in plaintext (§2.2). |

### `audit`

The `pb-audit` library: logs create, update, delete and auth events.

| Key | Type | Default | Purpose |
|---|---|---|---|
| `log_to_console` | bool | `false` | Also write audit events to stdout. `audit.log_console` also works. |
| `retention.max_age` | string | `""` | Go duration string (for example `"720h"` = 30 days). Empty turns off age-based pruning. |
| `retention.max_records` | int | `0` | Max records to keep. `0` turns off count-based pruning. |
| `retention.interval` | string | `"0 2 * * *"` | Cron expression for the retention job. |

> **What the audit log holds:** every create, update, delete and auth event records `changed_fields`, the *names* of the changed fields. It keeps old and new *values* only for an allowlist of collections (`auditSnapshotCollections` in the platform's `main.go`: organizations, memberships, users, the inventory and type collections, NATS roles, Nebula networks and email templates). Collections with credentials (NATS users and accounts, Nebula hosts and CAs, invites, exports and imports) record field names only.
>
> **Who can read it:** `audit_logs` list and view are `@request.auth.is_operator = true`. Only Platform Operators and SuperUsers can read it. **No tenant role, `owner` included, can**, and the console's `/audit` route uses the same check. A tenant admin must ask a Platform Operator for an audit export. A tenant can read its own `activity` feed (actor, action, record, time, no values), which is a separate collection with no retention setting here. See [Authorization §5](./authorization.md#5-two-histories-the-audit-log-and-the-activity-feed).

### `branding`

| Key | Type | Default | Purpose |
|---|---|---|---|
| `dir` | string | `""` | A host directory whose `branding.json`, `logo.svg` and `theme.css` override the embedded defaults, served at `/branding/*`. Empty turns off the overlay. |

With the overlay, you can re-skin the console with no frontend rebuild. Each
missing file falls back to its default. A starting template is in
`branding.example/` in the repository.
[Stability §2](./stability.md#branding) lists the parts that stay stable
across releases: in `theme.css`, the twenty color variables, not the shape
variables or anything else.

**Put nothing private in `branding.dir`.** `/branding/{path}` serves every file
in the directory to anyone, with no login.

**This is the provider's brand, and an Organization's logo does not replace
it.** The sidebar mark and the login screen always use `branding`. The sidebar
brand is also the link to `/`, and it must not change when a user switches
organization. A tenant's logo shows in the **org switcher**. The
[QR label](./platform-ui-entities.md#5-codes-and-qr-labels) shows neither. A label
belongs to one organization, so it has that organization's code and the
record's code and name.

### `readiness`

The background prober behind `GET /api/ready`.

| Key | Type | Default | Purpose |
|---|---|---|---|
| `interval` | string | `"15s"` | How often the checks run. The endpoint returns the last result, so this is also the maximum age of an answer. |
| `timeout` | string | `"5s"` | Deadline for one full probe. Checks run at the same time, so this limits the slowest one, not their total. |

The endpoint is always on, and no key turns it off. To restrict it, use a proxy.

### `metrics`

The Prometheus exposition at `GET /metrics`.

| Key | Type | Default | Purpose |
|---|---|---|---|
| `enabled` | bool | `true` | Register the route. |
| `token` | string | `""` | Shared secret. Empty means **open**, the default. |

`token` works as `Authorization: Bearer <token>` or HTTP Basic with any
username. No metric has a per-organization label. See
[Health & Metrics](./health-metrics.md) for the checks, metric names and alert
expressions.

The Agent's own `/ready` and `/metrics` are set in the **Agent's** config, not
this file: see [Health & Metrics §5](./health-metrics.md#5-the-edge-agent).

---

## 3. Environment Variable Overrides

Every key in `config.yaml` has a `STONE_AGE_*` environment variable. To get the
name:

- Add the prefix `STONE_AGE_`.
- Replace each `.` in the YAML path with `_`.
- Make it all uppercase.

Examples:

```bash
# Override NATS server URL (highest-priority source)
export STONE_AGE_NATS_SERVER_URL="nats://nats.internal:4222"

# Mirror audit events to stdout (useful in development)
export STONE_AGE_AUDIT_LOG_TO_CONSOLE=true

# Give new orgs a bigger JetStream disk allowance (10 GiB)
export STONE_AGE_NATS_DEFAULT_LIMITS_MAX_JETSTREAM_DISK_STORAGE=10737418240

# Keep the encryption keys out of config.yaml
export STONE_AGE_NATS_ENCRYPTION_KEY="$(cat /run/secrets/nats_key)"

# Tighten the invite window
export STONE_AGE_TENANCY_INVITE_EXPIRY_DAYS=2
```

Use environment variables for secrets and per-environment values (dev, staging,
prod), so you keep one YAML file.

### 3.1 Container variables

The container image reads every `STONE_AGE_*` variable above. Its entrypoint
script also reads the variables in this table. `stone-age` does not read them,
so they do nothing outside the container. The one exception is
`STONE_AGE_BOOTSTRAP_PASSWORD`, which `stone-age init` also reads.

| Variable | Default | Purpose |
| :--- | :--- | :--- |
| `STONE_AGE_BOOTSTRAP_PASSWORD` | none (**required on first boot**) | Password for the SuperUser and the Platform Operator user. If it is missing, the container stops and says why. |
| `STONE_AGE_BOOTSTRAP_EMAIL` | `admin@example.com` | Email for both accounts. |
| `STONE_AGE_BOOTSTRAP_ORG` | `System` | Name of the `$SYS` organization. |
| `STONE_AGE_BOOTSTRAP_OPERATOR_ORG` | `Operator` | Name of your own organization. Its NATS account is the hub for shared services. |
| `STONE_AGE_DATA_DIR` | `/data` | Where the database and NATS config are inside the container. |
| `STONE_AGE_HTTP_PORT` | `8090` | The HTTP listen port. |

On first boot the entrypoint runs `stone-age init` (§4.1) and then
`stone-age serve --nats`. It runs `init` only when `nats-config/nats.conf` is
missing from the data directory. So a restart never seeds again, and your edits
to `nats.conf` stay. The image has a Docker `HEALTHCHECK` on `GET /api/ready`
([Health & Metrics](./health-metrics.md)).

---

## 4. CLI Flags

### Platform flags

| Flag | Default | Purpose |
|---|---|---|
| `--config <path>` | none | Load a specific `config.yaml`. |
| `--nats` | `false` | `serve` only: run a NATS server in this process. Sets `nats.embedded`. |
| `--nats-config <path>` | `./nats-config/nats.conf` | `serve` and `init`: the `nats.conf` that `--nats` loads, and where `init` exports it. Sets `nats.embedded_config`. |

`--nats` and `--nats-config` are on the root command, so every subcommand accepts
them. `serve` uses both. `init` uses `--nats-config` (or
`STONE_AGE_NATS_EMBEDDED_CONFIG`) to choose where `nats export` writes, and treats
an existing file there as "already initialized". Give `init` and `serve` the same
value, or `serve --nats` looks for a `nats.conf` that `init` wrote elsewhere. The
other subcommands open the database directly and have no bus.

### PocketBase flags

The binary embeds PocketBase, so the standard PocketBase flags also work. The
most useful:

- `--dir <path>`: the data directory (default `./pb_data`).
- `--dev`: verbose logging and SQL statement printing.
- `--encryptionEnv <name>`: the name of an env var with a 32-character key that
  encrypts app settings at rest.
- `--queryTimeout <seconds>`: default SELECT query timeout.

They apply to all subcommands (`serve`, `init`, `migrate`, `bootstrap`, `nats export`,
`superuser upsert`).

### 4.1 What `init` runs

`stone-age init` prepares a new data directory. It does not need a running
server or a NATS server, because it opens the database directly:

```bash
./stone-age init --email admin@example.com --operator-org "Acme MSP"
```

`init` asks for the password, or reads `STONE_AGE_BOOTSTRAP_PASSWORD`. If you
omit `--operator-org`, it asks for that too. It writes the NATS config where
`--nats-config` points (`./nats-config/nats.conf` by default). That file is its
marker: when the file exists, `init` does nothing. A run that fails part of the
way writes no marker, so run `init` again after you fix the cause. You can
safely repeat each step.

`init` warns when an encryption key (§2.2) is not set, and carries on. For real
data, stop there and set both keys first.

`init` runs these four commands, in this order. You can also run them yourself.

1. **`./stone-age superuser upsert EMAIL PASS`** creates the **SuperUser**, a
   service account with full database access that ignores API rules. The first
   run also seeds the NATS Operator, System Account and System User, and starts
   audit logging. If you run this command yourself, the password goes into your
   shell history and the process list. `init` runs it in-process and prevents
   that.
2. **`./stone-age migrate up`** applies the embedded migrations. They import
   `schema.json`: the collections, and the API rules that are the platform's
   authorization ([Authorization](./authorization.md)).
3. **`./stone-age bootstrap --email admin@example.com --org "System"
   --operator-org "Acme MSP"`** does four things:
   - It creates the first **Platform Operator** user (`is_operator = true`).
   - It creates the `System` organization (`--org`, default `System`), and
     links the seeded NATS System Account, User and Role to it.
   - It creates your own organization (`--operator-org`). Its NATS account is
     the hub for shared provider services.
   - It gives the user an Owner membership in both organizations, and makes the
     operator organization the user's active organization.

   If you omit `--email` or `--operator-org`, the command asks for them. If you
   omit `--password`, it reads `STONE_AGE_BOOTSTRAP_PASSWORD`, and asks only if
   that is also empty. Do not use `--password`, because it goes into your shell
   history and the process list.
4. **`./stone-age nats export --output ./nats-config/`** writes the NATS server
   config that matches the seeded NATS Operator. Its paths are absolute, so it
   works from any directory. The `nats.conf` has a WebSocket listener on port
   9222 for browsers, a leaf node listener on port 7422 for
   [gateways](./leaf-nodes.md), and the hub's JetStream domain from
   `nats.jetstream_domain`. For TLS (`wss://`), edit its `websocket { }` block,
   or pass `--websocket-port` to the export.

**The order is necessary.** `bootstrap` writes `is_operator`,
`is_system_org` and `is_operator_org`, and these fields exist only after step 2.
PocketBase drops a write to a field that does not exist and gives no error, so
`bootstrap` refuses to run before the migrations. `nats export` needs the
NATS Operator that `bootstrap` links, so it is last.

**`bootstrap` and the admin panel are the only ways to make a Platform
Operator.** No API rule allows a write to `is_operator`, so no REST caller can
grant it. Use the Platform Operator user for daily work. Keep the SuperUser for
infrastructure work: schema imports, NATS Operator key custody, and
troubleshooting in the admin UI at `/_/`.

**`serve` without NATS queues the NATS work.** If `serve` starts and cannot
reach a NATS server, it logs *"Publisher will continue operating"* and puts
credential work into the `nats_publish_queue` collection. The queue drains when
the first connection succeeds. This is how `bootstrap` can create organizations
before a NATS server exists. Do not run like this for long: the queue grows, and
the account claims on the NATS server fall behind the database.

---

## 5. Operational Notes

- **Do not change `operator_name` after the first run.** The NATS Operator JWT
  is generated once, on the binary's first run against a new database. That is
  usually `init` (§4.1). A rename would orphan the existing identity hierarchy. Set
  the encryption keys (§2.2) before that first run too.
- **API rules are the platform's authorization.** Nothing in `config.yaml`
  grants or limits access. The rules in the embedded schema do all of it, with
  one hook that refuses a relation into another organization. See
  [Authorization & Roles](./authorization.md).

---

## 6. Where to Go Next

- Initial setup: [Getting Started](./getting-started.md)
- Roles, API rules and the audit log: [Authorization & Roles](./authorization.md)
- What the NATS section provisions: [Architecture](./architecture.md)
- Cross-account imports and exports: [Connectivity](./connectivity.md)
