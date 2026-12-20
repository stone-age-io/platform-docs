---
path: platform/health-metrics
nav_order: 180
---
# Health & Metrics

Every Stone-Age.io binary reports on **itself**, with no login and no NATS
connection:

- `GET /api/ready`: a readiness report in JSON, `200` or `503`.
- `GET /metrics`: a Prometheus exposition.

Three processes differ:

- **The Agent** serves `/ready` with no `/api` prefix, on its own
  `observability.addr` ([§5](#5-the-edge-agent)).
- **`rule-router`** serves `/health` and `/ready` on its metrics port
  (`:2112`), only when `metrics.enabled` is true
  ([Rule Router observability](./vendor/rule-router/docs/12-observability.md)).
- **An access controller** has no `/api/ready`. It serves `/metrics` when
  `metrics.enabled` is true and a local status page when `diagnostics.enabled`
  is true, and it answers a health request over NATS
  ([Access Control controller](./vendor/access-control/docs/controller.md)).

[Observability](./observability.md) covers the history of your *telemetry*.
This page covers the *processes*: can the Control Plane do its job, and is the
edge agent still syncing?

---

## 1. Why This Exists At All

PocketBase's `/api/health` says the HTTP server is listening, and it is
listening through every serious failure of this platform: a NATS server that
does not trust its operator, a schema that was never imported, an unset
`nats.websocket_urls`, an expired Nebula CA. These checks look for **things
that are silently wrong**. Readiness is a separate endpoint from liveness
because a failing readiness probe should stop traffic, not restart the process:
one endpoint for both would restart-loop on every short NATS outage.

### The rule that shapes the list

**A process checks only what it can see itself.** The Control Plane holds the
NATS operator and `$SYS`, and no credential inside any organization's
account, so it has no per-gateway or per-tenant check. Those live on the edge
([§5](#5-the-edge-agent)) and in the console, which connects as the signed-in
user ([Leaf Nodes §7](./leaf-nodes.md#7-is-the-gateway-up)).

---

## 2. `GET /api/ready`

Unauthenticated, with one body for everyone. Its callers are container
orchestrators, load balancers and uptime checkers, and none has a PocketBase
session. To restrict it, use a reverse proxy.

```
$ curl -s http://localhost:8090/api/ready | jq
```

```json
{
  "ready": false,
  "state": "fail",
  "version": "v0.25.0",
  "uptime": "3m12s",
  "took": "14ms",
  "checked": "2026-09-07T05:37:18Z",
  "checks": [
    {
      "name": "bootstrap",
      "state": "fail",
      "detail": "no user has is_operator set",
      "fix": "Run: ./stone-age bootstrap --email <you> --org \"System\" --operator-org \"<your company>\"  (after `migrate up`)",
      "took": "10ms"
    },
    {
      "name": "database",
      "state": "ok",
      "detail": "responding",
      "took": "11ms"
    },
    {
      "name": "encryption_at_rest",
      "state": "warn",
      "detail": "disabled: NATS seeds and Nebula private keys are stored in plaintext",
      "fix": "Set nats.encryption_key and nebula.encryption_key to exactly 32 characters (via STONE_AGE_*_ENCRYPTION_KEY). Back the keys up — losing one loses the encrypted records.",
      "took": "0s"
    },
    {
      "name": "nebula_cert_expiry",
      "state": "skipped",
      "detail": "no Nebula certificates issued",
      "took": "10ms"
    }
  ]
}
```

Checks are sorted by name, so you can diff two probes.

**`fix` gives the command** to run, or the text to act on.

### The four states

| State | Ready? | HTTP | Means |
|---|:-:|:-:|---|
| `ok` | yes | 200 | Checked, nothing to report. |
| `warn` | **yes** | **200** | Running but misconfigured. It works now, but a person should fix it. |
| `fail` | no | 503 | Stop sending this process traffic. |
| `skipped` | yes | 200 | The check did not apply, or could not run. |

**`warn` returns 200 on purpose:** a probe can only restart or remove the
process, and neither fixes a misconfiguration.

**`skipped` ranks *below* `ok`.** It means there is no answer. The top-level
`state` is the worst state of all checks, computed from the results, not
starting from `ok`. So an all-skipped report does not look healthy.

`ready` is `false` only if a check **failed**. `state` tells a caller "ready,
but look at this" apart from "ready, nothing to report".

### Control Plane checks

| Check | Fails when | Notes |
|---|---|---|
| `database` | SQLite does not answer `SELECT 1` | `pb_data/` is not writable, or another running instance holds it. |
| `schema` | `schema.json` was never imported | Catches a build whose `//go:embed` did not work: the libraries' collections exist, none of the platform's fields do, and the migrations table says everything ran. |
| `schema_version` | the database has migrations **this binary does not know** | A *downgrade*. See below. |
| `bootstrap` | no user has `is_operator`, or no org has `is_system_org` | Nobody can create an organization. |
| `nats_operator` | no NATS operator record, or it has no JWT | Nothing can sign an account or user JWT. |
| `nats_reachable` | nothing listens on `nats.server_url` | Warns if JetStream is disabled. |
| `nats_trust` | the server **rejects this database's `$SYS` credential** | See below. |
| `nats_jetstream_reservations` | never, warns only | The accounts reserve more JetStream than the server has. See below. |
| `nebula_cert_expiry` | never, warns only | Certificates the platform signed. See [§4](#4-certificate-expiry). |
| `nats_websocket_urls` | never, warns only | Empty means the console uses `ws://localhost:9222`. |
| `encryption_at_rest` | never, warns only | `nats.encryption_key` or `nebula.encryption_key` is unset. When both are set, it says `ok` and what that covers: the minting keys, not issued credentials ([Configuration §2.2](./configuration.md#22-the-encryption-keys)). |

**`nats_trust`** connects to `nats.server_url` with the `$SYS` credential from
the database. A server whose `nats.conf` has an *old operator JWT* rejects it.
Otherwise you would not see this failure: every account claim is refused, no
organization's account reaches the bus, devices cannot connect, and every
console screen looks correct.

Reachability is a **separate** check, because "nothing is listening" and
"listening but does not trust us" have different fixes.

**`nats_jetstream_reservations`** catches an organization that has no JetStream.
A standalone nats-server reserves the whole JetStream limit of each account
when it loads the account. It takes the reservation out of its own maximum, which is 75% of the free disk when `nats.conf` sets no
`max_file_store`. An account that does not fit gets no JetStream. The server
logs `insufficient storage resources available (10047)`, and the
organization's clients get "no responders" for every KV and stream request:
its twins stop, and so does anything with a stream. With the 5 GiB default per
organization, a disk with 22 GB free has room for three.

The check adds up the JetStream limits in the JWT of every active NATS account
in the database. It asks the server for its maximum with the same `$SYS`
credential that `nats_trust` uses, and warns when the total is more than the
maximum. It counts accounts the server has not loaded yet, so it warns before
the one that does not fit is loaded. Which organization is refused depends on
load order, so the detail gives totals, not names. With no `max_file_store`,
the server enforces no maximum while it recovers stored streams at startup. An
account with streams on disk is enabled then, and the one refused is an account
loaded later, when its first client connects, such as a new organization. To fix it, lower
`max_jetstream_disk_storage` on the accounts (`nats.default_limits` sets it
for new organizations), set it to `-1`, which reserves nothing, or raise
`max_file_store`. Then restart the NATS server: a refused account tries again
only then, or when its own claim is pushed again. Memory works the same way,
with `max_jetstream_memory_storage` and `max_memory_store`. The check is skipped
on a JetStream cluster, which reserves nothing up front.

**`schema_version` looks for a downgrade, not pending migrations.** `serve`
runs every migration before it listens, so migrations are never pending when a
probe can run. The check looks for the database being *ahead* of the binary.
Migrations do not roll back, so an older binary on newer `pb_data` runs against
columns and rules it does not know, with unpredictable results.

**`nats_reachable` dials `nats.server_url`, never the browser's address.** See
[Configuration §2.1](./configuration.md#21-server_url-and-websocket_urls-are-different-addresses).

### The prober caches; the endpoint never runs checks

A background prober runs the checks every `readiness.interval`, and the endpoint
returns the last result, so a probe never opens a NATS connection or waits on a
slow check. The response has `Cache-Control: no-store`, and `checked` shows the
age of the answer. Before the first probe completes, you get a `503` with
`"readiness has not been probed yet"`. A check that panics is reported as a
failure.

---

## 3. `GET /metrics`

Prometheus text format, from the standard client library. It is open by
default. Set `metrics.token` to require a credential, or `metrics.enabled: false`
to remove the route.

> **`/api/ready` is always on.** Only `/metrics` follows `metrics.enabled`. Readiness is a contract with your orchestrator, so you cannot disable it.

### Authentication

`/metrics` does **not** use PocketBase auth. PocketBase tokens are JWTs that
expire, and scrapers cannot refresh them.

`metrics.token` works in two forms, which cover every common scraper:

```
Authorization: Bearer <token>          # Prometheus bearer_token
Authorization: Basic <any>:<token>     # basic_auth — the username is ignored
```

A `401` has `WWW-Authenticate: Basic realm="metrics"`, so a browser shows a
prompt and a misconfigured scrape fails clearly.

### Readiness, as metrics

The checks are exported as a **state set**: one series per check per state, with
`1` on the current state:

```
stone_age_ready 0
stone_age_check_state{name="database",state="ok"} 1
stone_age_check_state{name="database",state="fail"} 0
stone_age_check_state{name="database",state="warn"} 0
stone_age_check_state{name="database",state="skipped"} 0
stone_age_check_timestamp_seconds 1.7573e+09
stone_age_build_info{version="v0.25.0"} 1
```

**Alert when `stone_age_check_timestamp_seconds` goes stale.** That means the
prober itself is stuck. No other series shows this, because they all keep their
last values.

### Platform metrics

| Metric | Type | Labels | What it is |
|---|---|---|---|
| `stone_age_records` | gauge | `collection` | Rows in a platform collection. |
| `stone_age_inactive_records` | gauge | `collection` | Things with `active = false`: decommissioned devices, gateways included. Counts `things` only. |
| `stone_age_nats_users_revoked` | gauge | | Users whose key is on their account's revocation list. |
| `stone_age_database_size_bytes` | gauge | | `data.db` plus its WAL and shared-memory files. **Not** uploaded files, which are in `pb_data/storage`. |
| `stone_age_certificates_expired` | gauge | `kind` | Certificates already expired. Hosts count only `active = true` rows. |
| `stone_age_certificate_expiry_seconds` | gauge | `kind` | **Unix timestamp** of the soonest expiry of that kind. |
| `stone_age_http_requests_total` | counter | `route`, `method`, `status` | Requests served. |
| `stone_age_http_request_duration_seconds` | histogram | `route`, `method` | Request latency. |
| `stone_age_collector_errors` | gauge | | Collectors that failed **during this scrape**. |

Before you build a dashboard on these:

**`stone_age_records{collection="things"}` counts configured devices.** It does
not measure availability, and an alert on it never fires. Per-gateway liveness is
in `agent_*` on the edge box ([§5](#5-the-edge-agent)). Whether a gateway's leaf
node is *connected* comes from asking the hub over a tenant's own NATS
connection ([Leaf Nodes §7](./leaf-nodes.md#7-is-the-gateway-up)).

**`stone_age_database_size_bytes` is the database only.** Uploaded files
(photos, floor plans, logos) are in `pb_data/storage` and in every backup, but no
series here measures them. Watch that directory with your host's disk metrics.

**No metric has a per-organization label.** `/metrics` is open by default, so a
tenant label would put a customer name next to an inventory count. For the same
reason, `stone_age_certificate*` reports the *soonest expiry per kind*, not one
series per certificate. A per-host series would need an identifying label.

**A collector that fails emits nothing, not zero.** Zero is a valid value, such
as "no Nebula hosts configured". Zero on failure would give a wrong answer, and
an alert on `== 0` would fire for the wrong reason. When the database collector
fails, `stone_age_collector_errors` is non-zero. The certificate collector does
not raise that counter. Its series are just absent, so pair any certificate alert
with `absent(stone_age_certificates_expired)` if a gap matters to you.

### The `route` label is a pattern, never a path

Request paths have record ids (`/api/collections/things/records/abc123def456789`).
A path label would create a new series for each record, which on this platform
is one series per device per method. The label is the *matched route pattern*,
or `other`.

`status` is a class (`2xx`, `4xx`, `5xx`, or `unknown` for the rare request
that ends with neither a status nor an error), not an exact code. PocketBase
returns `404` when an update rule rejects and `400` on a denied create, so a
count of 404s would mix authorization, traffic and missing records. An alert
needs the class. The [audit log](./authorization.md#5-two-histories-the-audit-log-and-the-activity-feed)
has the details.

### NATS server metrics

The platform does not export the NATS server's counters, whether the bus is
embedded (`serve --nats`) or a separate process. Add `http: 8222` to
`nats.conf` and scrape that monitoring port with `prometheus-nats-exporter`.
It works the same way for both, and it reports much more.

> Leaf-node counts from the server cover **every account**. They are a capacity number, not a per-tenant availability signal. A tenant checks its own gateways with `$SYS.REQ.ACCOUNT.PING.CONNZ`, which is scoped to its account. See [Leaf Nodes §7](./leaf-nodes.md#7-is-the-gateway-up).

---

## 4. Certificate Expiry

The check and the metric below cover the **Nebula** certificates the Control
Plane signed and stores. They always expire, silently and all at once, and an
expired CA takes every host in the mesh with it. A NATS user JWT expires only
if it was given an expiry; those show on the console's NATS Users list.

**Alert relative to `time()`, and give the CA a longer horizon:**

```promql
stone_age_certificate_expiry_seconds{kind="nebula_host"} - time() < 30 * 86400
stone_age_certificate_expiry_seconds{kind="nebula_ca"}   - time() < 90 * 86400
```

`kind` is `nebula_ca` or `nebula_host`. **The CA gets 90 days**, because it
cannot be reissued, only rotated in stages with a wait in the middle. The
readiness check and the console use the same 30 and 90 days. Host counts include
only `active = true` rows, so a decommissioned device's expired certificate
pages nobody. The check **warns and never fails**: an expired device certificate
is no reason to take the console out of a load balancer.

---

## 5. The Edge Agent

The [Agent](./agent.md) serves the same two endpoints from its own registry,
under the `agent` namespace. **You see per-gateway health in detail here.** The
Control Plane cannot see it ([§1](#1-why-this-exists-at-all)), and the Agent
keeps answering locally when the WAN, and with it `cmd.health`, is down.

It is **on by default, on loopback**: `observability.addr` defaults to
`127.0.0.1:10063`. Set it empty to serve neither endpoint:

```yaml
observability:
  addr: "127.0.0.1:10063"   # the default; "" = no listener at all
  metrics_token: ""         # set this before moving addr off loopback
  interval: 15s
```

The paths are `/ready` and `/metrics`, with no `/api` prefix. With an empty
`addr`, the checks still run and log. A bind failure is logged, not fatal, so
the agent keeps working if the monitoring port cannot bind.

::: warning Agents before 0.8.0 used port 9100
Before Agent 0.8.0 the default was `127.0.0.1:9100`, which is also
`node_exporter`'s port. Move each probe and scrape target to 10063, or keep the
old port with `observability.addr: "127.0.0.1:9100"`.
:::

Every Agent has these checks, gateway or not:

| Check | State when it trips | Notes |
|---|---|---|
| `nats` | **fail** | The agent's own NATS connection is down. This is the only check whose failure means the agent is not doing its job. |
| `jetstream` | **warn** | JetStream is not usable on the connected server, so telemetry goes nowhere. Heartbeats and commands still work. |
| `nats_permissions` | **warn** | The server refused a subject that the agent's credential does not allow, since the agent last connected. The detail quotes the server's message. Everything else still works. Add the subject to the agent's NATS role. |
| `task_metrics` | **warn** | More than half the system-metrics collections failed. Skipped when metrics are disabled. |
| `nebula` | **warn** | The overlay is enabled but not running, is using its cached config, or has no tunnels. Skipped when the overlay is off. |
| `platform_sync` | **warn** | No recent successful credential sync with the platform. The session token expires after seven days without one. Skipped when the agent does not get its credentials from the platform. |

A gateway (an Agent that runs a leaf) has these as well:

| Check | State when it trips | Notes |
|---|---|---|
| `nats_local` | **fail** | The agent is not connected to the local leaf, the bus that this site's devices use. |
| `hub_uplink` | **warn** | No outbound leaf connection to the hub. The gateway is *cut off*. |
| `sync` | **warn** | A declared KV bucket could not be brought up and is not syncing. A relay backlog alone does not trip it ([Leaf Nodes §6](./leaf-nodes.md#6-offline-autonomy-and-kv-bucket-sync)). |
| `leaf_preload` | **warn** | The leaf's loaded account JWT differs from the latest one. The leaf is behind, and can still accept a credential the hub refuses ([Leaf Nodes §8.1](./leaf-nodes.md#81-what-reaches-a-site-and-when)). |

`nats_local`, `hub_uplink` and `sync` exist only where the Agent runs the leaf
edge. `leaf_preload` is registered on every Agent and reports *skipped* when
there is no generated `nats-leaf.conf` beside the creds file, so it also covers
a leaf you supervise separately.

**A cut-off edge warns. It does not fail.** Local NATS still works and devices
keep running, which is why a leaf node exists. A `503` would make an
orchestrator restart a gateway that is working correctly. A relay backlog on a
cut-off gateway is expected, and no check trips on it.

Metrics: every Agent exports `agent_ready`, `_check_state`,
`_check_timestamp_seconds` and `_build_info`. A gateway adds
`agent_edge_nats_connected`, `agent_edge_nats_connections`,
`agent_edge_hub_uplink_connected` and `agent_edge_jetstream_bytes`.

**Watch `agent_edge_sync_up{bucket,direction}` when you declare buckets by
hand.** It has one series per declared bucket per direction. A skipped entry
would otherwise look like a healthy agent. The usual cause is a mirror whose
hub-side bucket was never created. `agent_edge_relay_pending{bucket}` is the
backlog depth. If it rises while `hub_uplink` warns, an outage is draining
normally. If it rises while the uplink is fine, investigate.

The server-derived rows come from the leaf's own loopback monitoring port. If
it is unreachable, they are left out rather than reported as zero. See
[Leaf Nodes](./leaf-nodes.md).

---

## 6. Scraping It

```yaml
scrape_configs:
  - job_name: stone-age-control-plane
    static_configs:
      - targets: ["control-plane:8090"]
    # only if metrics.token is set
    authorization:
      credentials: "<metrics.token>"

  - job_name: stone-age-edge
    static_configs:
      - targets: ["site-01:10063", "site-02:10063"]
```

A scrapeable edge target means that `addr` is already off loopback. Set
`metrics_token` when you do that. These endpoints have no per-organization
labels, but they show a named device's health, and `/metrics` is open when the
token is empty.

The default `metrics_path` is `/metrics`, where both binaries serve.
VictoriaMetrics, the store that [Layer 3](./observability.md) uses for
numbers, speaks the Prometheus API, so this is one `scrape_config`. Each
organization's VictoriaMetrics holds that organization's history. On a
platform that several organizations share, scrape the platform into a
VictoriaMetrics of the operator's own.

Suggested alerts:

| Alert | Expression |
|---|---|
| Not ready | `stone_age_ready == 0` |
| A specific check failing | `stone_age_check_state{state="fail"} == 1` |
| Prober stuck | `time() - stone_age_check_timestamp_seconds > 120` |
| Host certificate expiring | `stone_age_certificate_expiry_seconds{kind="nebula_host"} - time() < 30 * 86400` |
| CA expiring | `stone_age_certificate_expiry_seconds{kind="nebula_ca"} - time() < 90 * 86400` |
| Database growth | `predict_linear(stone_age_database_size_bytes[6h], 7 * 86400) > <your disk>` |
| Edge prober stuck | `time() - agent_check_timestamp_seconds > 120` |
| Gateway cut off | `agent_edge_hub_uplink_connected == 0` |
| Gateway bus down | `agent_edge_nats_connected == 0` |

A **warning** raises no alert here, and `stone_age_ready` stays `1`. Warnings are
for a person who reads `/api/ready` after a deploy, or for a dashboard panel,
not for a pager.

---

## 7. Configuration

The Control Plane's keys (`readiness.interval`, `readiness.timeout`,
`metrics.enabled`, `metrics.token`) are in
[Configuration §2](./configuration.md#2-section-reference). The Agent's
`observability` block is in [§5](#5-the-edge-agent).

---

## 8. Where to Go Next

- Telemetry history: [Observability](./observability.md)
- The production checklist: [Operations §7](./operations.md#7-production-checklist)
