---
path: platform/decisions/0010-history-service
nav_order: 100
---
# ADR 0010: One History Service per Organization

**Status:** Accepted, 2026-12-17. Not implemented. Step 1 of the [implementation order](#implementation-order) is a check that every later step depends on.
**Date:** 2026-12-17

> This ADR is ecosystem-scoped, like [ADR 0008](./0008-application-namespace.md). It decides how each organization keeps its telemetry and events for months, how the console and Grafana read them, and how stored data gets its place and name from the inventory. It adds one platform route, one service in [`stone-age-io/services`](https://github.com/stone-age-io/services), and rules for what an event may hold.
>
> It replaces rule 4 of [ADR 0004](./0004-long-term-data-and-location-path.md) and all of [ADR 0006](../vendor/services/docs/decisions/0006-history-services.md), and it reverses the demo's choice to leave the twin out of the TSDB. [What this changes](#what-this-changes) lists each part.

---

## Context

The console shows the present. A stream's replay covers minutes to days ([Dashboards §3](../dashboards.md#3-data-sources)). Anything older is in a TSDB that each organization brings itself ([Observability](../observability.md)). Five things are wrong with how that works today.

**Telegraf keeps numbers, not events.** It turns a payload into metrics, and it drops a text field unless the config lists it. So an access decision arrives without who or why. The demo's two configs also show what each organization would maintain: a hand-written list of subjects, one input per payload shape, a connection budget to stay inside, a time key that fails every message without `ts`, a regex mode that is easy to get wrong, and an InfluxDB output that adds a useless `db` label. Each of those needed a comment block.

**The inventory feed has five parts and three sharp edges.** ADR 0004 gets the inventory into the TSDB with a viewer login, nats-auth-manager, a token in KV, a rule-router poll and fan-out, and two Telegraf inputs. Any role with `$JS.API.>` can read the token. A poll stops at 1,000 records, and `forEach` stops at 100 unless someone raises it. The info series are pushed, so a moved Thing has two of them for a few minutes and the join fails. And the viewer login gives a machine a person's login, which ADR 0008 rejects.

**Twin values have no history.** A [`stone-esp32`](../vendor/stone-esp32/README.md) device reports its readings with `report()`, which writes only the twin. A KV bucket keeps at most 64 values per key. The demo leaves `$KV.twin.>` out of the TSDB on purpose, so an ESPHome sensor's temperature has no past.

**Events hold data that must not be kept for months.** An access decision event carries `cred`, the raw card value ([access control protocol](../vendor/access-control/docs/protocol.md)). For a 26-bit prox card, that number is enough to clone the card. Kiosk transaction and timeclock events carry `user_name` ([kiosk protocol](../vendor/kiosk/docs/protocol.md)). A long-term store would keep both and make them searchable.

**ADR 0006 is designed and not built.** It defers the read side as two services, and nothing writes events anywhere that can search them.

The location join itself has never run on VictoriaMetrics ([ADR 0004, As implemented](./0004-long-term-data-and-location-path.md#as-implemented)).

---

## Decision

Seven rules.

### 1. Inventory stays in the platform, and stored data carries codes

ADR 0004 rules 1, 2, 3, 5 and 6 stand. A stored reading carries codes that never change, a location stores its path, the inventory reaches the TSDB as two info series, and a dashboard joins against the inventory as it is now. This rule decides who does the joining.

| Reader | Where its context comes from |
|---|---|
| The console | PocketBase, which it already reads. "Everything under BD-3" is the filter `location.path ~ '/BD-3/'`. That gives a list of codes, the history query filters by them, and names come from the same records. The console needs no feed. |
| Grafana, vmalert | `stone_thing_info` and `stone_location_info`, which the history service serves for VictoriaMetrics to scrape (rule 3). |
| rule-router | The subject or the payload. Fixed equipment may carry its location in its subject, as ADR 0003 allows. A Thing that moves reports its location in its payload. |

There is no copy of the inventory in KV. Build one when a rule needs a fact that is in neither the subject nor the payload, and not before.

### 2. The channel picks the store

| Message | Store | Stored as |
|---|---|---|
| `{kind}.{code}.telemetry.…` | VictoriaMetrics | A series for each number or boolean in the payload |
| `{kind}.{code}.evt.…` | VictoriaLogs | The whole payload |
| A twin write, `$KV.twin.thing.{code}.{prop}` or `$KV.twin.location.{code}.{prop}` | VictoriaMetrics if the value is a number or a boolean, VictoriaLogs if not | A series for each property, or a record for each change |
| `heartbeat` and `cmd` | Nothing | The [watchdog](../vendor/services/docs/watchdog.md) turns silence into an event |

The service reads the kind from token 0, the code from token 1 and the channel from token 2. That is the [ADR 0008](./0008-application-namespace.md#1-one-subject-grammar) grammar for every application that stores anything. It is also the shape of a Thing on the default prefix, `{thing_type_code}.{thing}`, once its operation suffix starts with a channel, as [Message Design §2](../concepts/message-design.md#2-identity-in-the-subject-facts-in-the-payload) already asks of every new message. The service skips and counts a message whose token 2 is neither `telemetry` nor `evt`.

**Telemetry.** The payload is a JSON object. Each top-level number is a sample, and each boolean is a sample of 1 or 0. Text, arrays and nested objects are skipped. Flatten a nested object at the source if it must be stored. The series is `thing_<field>`, with the labels `org`, `kind` and `thing`. A text field never becomes a label, because nothing bounds it. The time is `ts`, or the time JetStream stored the message if there is no `ts`.

**Twin writes.** A number or a boolean is a sample of `twin_<prop>`, with `org` and a `thing` or `location` label from the key's first token. Any other value goes to VictoriaLogs as a record with `prop` and `value`, so a status or a firmware version keeps a list of its changes. A key that starts with anything else is skipped. In a metric name, each character that a name cannot hold becomes `_`.

**Events.** VictoriaLogs stores the payload as it came, minus the fields that rule 7 drops, plus `kind`, `code`, `subject` and `msg_id` (the `Nats-Msg-Id` header). `kind` and `code` are its stream fields. The time is `ts`, or the stored time. A body that is not JSON is kept as `raw`, as [Message Design §7](../concepts/message-design.md#7-handle-bad-messages) says. The field is `code` and not `thing`, because an event's token 1 is a location as often as a Thing: access control's scope is its site.

**Only streams.** The service reads the streams that its config names, with one durable consumer each, and the twin bucket's stream, `KV_twin`. It creates no stream. What no stream holds has no history. A stream may hold several channels, and each message goes where its own channel says. A stream's `max_age` is how long a store can be down before the history has a gap, so make it a week or more.

### 3. One history service per organization

`history` lives in `stone-age-io/services` and is built like the watchdog ([ADR 0005](../vendor/services/docs/decisions/0005-watchdog-service.md)): the kit for NATS and health, a Thing of its own whose credential the kit's keeper keeps current ([ADR 0009](./0009-thing-credentials-in-kit.md)), and a NATS micro service with `metadata.code`. It does three jobs.

**It writes.** It batches messages for each store, and it acknowledges them when the store accepts the batch. While a store is down it acknowledges nothing, the server delivers again with a growing delay, and the stream holds the rest. A crash between a write and its acknowledgement can write a batch twice. VictoriaMetrics' deduplication keeps one copy of a sample (rule 4). A query on events can drop a repeat by `msg_id`.

**It answers queries.**

| Subject | Request | Reply |
|---|---|---|
| `history.cmd.metrics.query` | The Prometheus `query` parameters, as JSON | VictoriaMetrics' answer, unchanged |
| `history.cmd.metrics.query_range` | The Prometheus `query_range` parameters | The same |
| `history.cmd.events.query` | The LogsQL `query`, `start`, `end` and `limit` | VictoriaLogs' answer, unchanged |

A request mirrors the backend's own API, with the limits and errors that [ADR 0006 §3 to §5](../vendor/services/docs/decisions/0006-history-services.md#3-requests-mirror-the-backends-own-api) designed: a limit on range and points, a timeout, a limit on concurrent queries, and a reply over the NATS payload limit refused, never cut short. For events, `limit` is required and has a maximum.

The subjects have no scope token, because an account runs one history service. The helpdesk has no scope inside a tenant account for the same reason (ADR 0008 rule 1). So the console needs no lookup to find the service. A second instance joins the same queue group.

**It serves the inventory.** Each minute it calls `GET /api/me/inventory` (rule 5). It serves the answer at `GET /inventory` on its HTTP port, as `stone_thing_info` and `stone_location_info` with the labels that ADR 0004 rule 3 lists, and the organization's VictoriaMetrics scrapes it. A scraper marks a series stale when it disappears, so a moved Thing no longer has two info series ([ADR 0004, Limits](./0004-long-term-data-and-location-path.md#limits-to-know)). Step 1 checks this. If the service cannot reach the platform, it keeps serving the last answer, and `history_inventory_age_seconds` says how old that answer is.

Its configuration names no Thing Type, no field and no subject:

| Variable | What it is |
|---|---|
| `NATS_URL`, `THING_CODE` | As for the watchdog |
| `PLATFORM_URL` and the Thing's login | The keeper's settings, as for the watchdog. The inventory call uses the same session. |
| `ORG_CODE` | The `org` label. The service refuses an inventory whose `organization` is different. |
| `METRICS_URL`, `EVENTS_URL` | The organization's VictoriaMetrics and VictoriaLogs |
| `STREAMS` | The streams to read, in addition to `KV_twin` |
| `DROP_FIELDS` | Field names removed from every record before it is written (rule 7). The default is `cred`. |

The limits from ADR 0006 §4 are also settings.

The service holds no tenant logic and no role logic. The account limits what it reads, NATS permissions limit who can ask it (rule 6), and the databases belong to the organization (rule 4).

**Each store is one writer and one reader in the code.** A second database for the same job, such as another metrics database, would be a second pair. Write an interface for the pairs then, not before.

### 4. One VictoriaMetrics and one VictoriaLogs per organization

Each organization gets its own database processes and data folders. There are no tenant ids, no auth proxy and no label to enforce. To remove an organization's history, delete two folders.

| Store | Default retention |
|---|---|
| VictoriaMetrics | 13 months, so that you can compare a year with the year before |
| VictoriaLogs | 90 days |

Retention is a setting of each organization's databases. Events default to a shorter time because the history store is not their system of record. accessd's audit and the helpdesk's tickets are. The history store is for reports, and for questions that cross applications.

Every series keeps its `org` label, so a dashboard still works if organizations share a database later. Turn on VictoriaMetrics' deduplication (`-dedup.minScrapeInterval`) for the repeated samples in rule 3.

Grafana or Perses reads the organization's VictoriaMetrics directly. Its own logins then decide who sees the data, not NATS roles. That is the same as today.

**Sharing a database is deferred.** With one service and two databases for each organization, a host runs three processes per organization. When that is too many: VictoriaLogs has tenants built in. Single-node VictoriaMetrics does not, so metrics would need the cluster version, or an auth proxy that enforces the `org` label. Only the service's URLs and a header would change.

### 5. `GET /api/me/inventory`, for a Thing with `reads_inventory`

The route is bound to `things` with no record id, like [`GET /api/me/leaf-config`](../leaf-nodes.md#3-get-apimeleaf-config). It answers only when all of these are true:

- The caller is a Thing session.
- The Thing's `reads_inventory` is set.
- The Thing is active.
- Its organization is active.

It returns the whole organization in one answer, with a fixed list of fields:

```json
{
  "organization": "northwind",
  "things": [
    {"code": "TP-003", "name": "Temperature Probe 003", "type": "temp-probe",
     "location": "KC-DC1-CH1", "location_path": "/KC-DC1/KC-DC1-CH1/"}
  ],
  "locations": [
    {"code": "KC-DC1-CH1", "name": "Chiller 1", "type": "zone",
     "path": "/KC-DC1/KC-DC1-CH1/"}
  ]
}
```

An empty optional field is left out. The route never returns a record id, `metadata`, a serial, or anything from `nats_*` or `nebula_*`. There is no paging.

`reads_inventory` is a boolean on `things`, off by default. Only an owner or admin can set or clear it, when a Thing is created or edited, as for attaching a NATS user ([Authorization §2](../authorization.md#2-capability-matrix)). Members can create and edit Things, so the rules must refuse the field from a member. When an owner clears it, the service's next call is refused.

**Why a flag, when `leaf-config` has none.** `leaf-config` returns public trust material and the caller's own credential, so a check there would protect nothing ([Leaf Nodes §3](../leaf-nodes.md#3-get-apimeleaf-config)). The inventory is not public. Today no Thing can read it ([Authorization §6](../authorization.md#6-gateways-and-the-edge)), and a sensor's login is stored in plain text in its flash. Reading the inventory is a grant, so the grant goes on the one record that holds it, where an owner can see it and take it away. This is the purpose-built route that ADR 0008 named under [What would make us revisit this](./0008-application-namespace.md#what-would-make-us-revisit-this).

### 6. Reading history is a NATS permission, in two halves

| Permission | What it reads | Give it to |
|---|---|---|
| Publish on `history.cmd.metrics.>` | Numbers about things | Anything that draws a chart, such as wall screens and viewers |
| Publish on `history.cmd.events.>` | Events, which often say who did what | Roles that you trust with that |

The NATS role linked to a login decides, as it decides every other read on the bus ([Authorization §1](../authorization.md#1-the-five-tenant-roles)). The service checks nothing. The demo seed's `console-readonly` role gets `history.cmd.metrics.>`. `console-operator` already allows both.

A request does not identify its sender, so the service cannot tell who asked. A record of who ran which report would need its own decision.

### 7. What an event may hold

| Data | Rule |
|---|---|
| **A secret:** anything that grants access when someone replays it. A card or credential value, a password, a token, a seed. | Never in an event. |
| **About a person:** a name, an email address, a phone number, the address of a personal device, free text written by or about someone. | Only by reference, as a code or an id. The application that owns the person gives the name when someone reads the event. |
| **About a thing:** readings, states, reasons, codes. | Kept. |

The producer enforces this by leaving the field out, as [Message Design](../concepts/message-design.md#leave-out-what-readers-must-not-see) already asks. The service's `DROP_FIELDS` is the backstop. It removes the named fields at any depth before it writes a record, and its default list is `cred`.

**Why people by reference.** A log store removes data by age. Do not count on finding and removing one person's records later. If events hold only a code, deleting or renaming the person in their application changes every report, and nothing in the history store changes. Rule 1 applies the same rule to Things.

**Why `cred` is dropped and not hashed.** Anyone can reverse a plain hash of a 26-bit card number by trying every value. A keyed hash needs a key for each organization, kept somewhere. Not storing the value is simpler. accessd's own audit keeps what an investigation needs, under its own rules.

**What the console shows.** A person who lives in another application's database, such as an access control cardholder, appears in the console as a reference. That application's own screens show the name.

---

## What this changes

| Where | Change |
|---|---|
| ADR 0004 | Rule 3 here replaces rule 4. The feed goes when the service ships: the nats-auth-manager config, the token bucket, the poll rules in `demo/inventory` and the two Telegraf inventory inputs. Rules 1 to 3, 5 and 6 stand. |
| ADR 0006 (services) | Superseded. Its read design continues in rule 3, as one service that also writes. Its status changes in the services repository. |
| `demo/telegraf` | Removed when the service ships, with its choice to leave out `$KV.twin.>`. Observability keeps one sentence: Telegraf can still read telemetry for anyone who prefers it. |
| The demo rules | Subjects move to `{kind}.{code}.telemetry.…` and `{kind}.{code}.evt.…`. Today their token 2 is a Thing's code. |
| [Thing Types](../thing-types.md) | The examples show suffixes that start with a channel, `evt.motion` and not `motion`. |
| [Message Design](../concepts/message-design.md) | §4 gets the three rows of rule 7. |
| [Authorization](../authorization.md) | §2 gets `reads_inventory`. §6 says that a Thing reads the inventory only through the route, and only with the flag. |
| [Observability](../observability.md) | Rewritten around rule 2 and the service. |
| [Stability](../stability.md) | The route and its fields become 1.0 surfaces. |
| Access control | `evt.*.tap` stops carrying `cred`. |
| Kiosk | `evt.transaction.complete` and `evt.timeclock.punch` stop carrying `user_name`. `user_code` stays. |
| rule-router | The face reader example rules (`rules/http/webhooks.yaml` and the `http-form-webhook` template) stop publishing `userName`. `userId` stays. |
| `stone-esp32` | `atoms3-ble.yaml` publishes known tags by Thing code and a count of other devices, not every address it hears. |
| Helpdesk | To decide in the helpdesk: its events carry ticket titles, which people write. |

---

## Implementation order

1. **Check the join on VictoriaMetrics**, with the demo as it is: `@ end()` in MetricsQL, the series names, and that a scraped info series goes stale after a move. This is ADR 0004 step 5, which is still open, and every later step assumes that it works.
2. **The platform.** `reads_inventory` and its rule, the route, Go tests, and a section in `scripts/test-authz.sh`. Update the CHANGELOG and Stability in the same change.
3. **The service.** The writers, the routing, the drop list, `/inventory`, the query endpoints and health, with tests against a real `nats-server`, VictoriaMetrics and VictoriaLogs. A contract template with the `history` Thing Type and its NATS role, as the watchdog has.
4. **The demo.** Subjects that start with a channel, one VictoriaMetrics, one VictoriaLogs and one history service for Northwind, and the old feed and Telegraf configs removed.
5. **The applications.** The field changes above, each in its own repository.
6. **The console.** History on charts through `history.cmd.metrics.query_range`, and an events table through `history.cmd.events.query`, both filtered by location path through PocketBase.
7. **The docs** in [What this changes](#what-this-changes).

---

## Consequences

### Good

- History has one way in, a stream, and one rule for where each message goes, its channel.
- No configuration names a Thing Type or a field. A new Thing Type whose suffixes start with a channel, and which a stream covers, has history with no other change.
- Events keep who and why, and LogsQL can still count and group them.
- ESPHome devices get history from the twin that they already write.
- The inventory reaches the TSDB without a viewer login, a token in KV, a poll limit or a duplicate-series window.
- The console joins against the inventory that it already reads, so it needs nothing from the TSDB to show names and places.

### Costs we are accepting

- **We own a service.** Its tests must cover what Telegraf's maturity covered.
- **Three processes per organization:** the service and two databases.
- **A Thing Type's messages have history only when a stream covers them,** as console replay already requires, and only if its suffixes start with a channel.
- **Telemetry stores numbers and booleans only.** A text fact goes in an event or in the twin.
- **People appear by reference** wherever their own application is not the reader.
- **Dashboards still show where a Thing is now,** not where it was (ADR 0004).

### Sharp edges

- **A redelivered event is stored twice.** A query that counts events must drop repeats by `msg_id`.
- **Grafana reads the database directly,** so NATS roles do not limit it.
- **The service cannot tell who asked** for a report.
- **A stream's `max_age` is the outage budget.** A store that is down for longer leaves a gap.

---

## What would make us revisit this

- **Too many processes per organization** on a shared host. Then one VictoriaLogs with tenants, and VictoriaMetrics cluster or an auth proxy.
- **A record of who ran which report** becomes a requirement.
- **Logs must be stored.** Add a `log` channel to ADR 0008 rule 2. It takes the events path, unless its volume needs a different one.
- **History as it happened** is needed for Things that cannot report their own location (ADR 0004).
- **Another reader needs the route** to return fields that it does not return.

---

## Rejected alternatives

- **Telegraf per organization.** It drops an event's text unless the config lists every field, and each organization's config is hand-written and full of traps (see [Context](#context)).
- **Vector or Redpanda Connect.** Either can move events whole, but each organization would still carry a config in a mapping language. Our conventions are easier to test in Go than in a config.
- **Keeping ADR 0004's feed.** Five parts and three sharp edges, to deliver what one route returns.
- **The platform pushes the inventory onto each tenant's bus, or into KV.** Tried and removed in v0.17.0 (ADR 0004). The Control Plane stays an admin-only NATS client (ADR 0008 rule 5).
- **VictoriaMetrics scrapes the platform directly.** That needs a Thing's password in VictoriaMetrics' config, and a second way to authenticate on the platform.
- **Any Thing may read the inventory.** Every sensor's login would then read the building's layout.
- **A flag on the Thing Type.** A member can create a Thing of any type, and the grant would not be on the record that uses it.
- **A viewer login for the service.** That gives a machine a person's login, which ADR 0008 rejects.
- **Events in VictoriaMetrics as counters.** This is what access control's demo config does. It keeps the counts and drops who and why.
- **One shared VictoriaMetrics and VictoriaLogs from the start.** Tenant ids, an auth proxy and label enforcement, before anyone needs them.
- **ADR 0006's two read services, plus a writer.** Three processes per organization for one job.
- **Hashing `cred`.** Anyone can reverse it without a key, and a key means a secret for each organization to keep.
- **Storing names and removing them later.** A log store is not built to find and remove one person's records.
