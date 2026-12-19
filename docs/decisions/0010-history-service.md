---
path: platform/decisions/0010-history-service
nav_order: 100
---
# ADR 0010: One History Service per Organization

**Status:** Accepted, 2026-12-17. Implemented, 2026-12-18: every step of the implementation order is built. It is released in platform v0.27.0, services v0.6.0, access control v0.5.0 and kiosk v0.3.0. Step 1 of the [implementation order](#implementation-order), the check on VictoriaMetrics, ran on 2026-12-18 and changed rules 1, 3 and 4. See [Step 1 results](#step-1-results). Step 2, the platform route, is in platform v0.27.0 (2026-12-18) and changed rule 5: a suspended organization gets an answer, and a path is served as stored. Step 3, the service, is in services v0.6.0 (2026-12-18) and changed no rule. [Step 3 notes](#step-3-notes) lists what it settled that the rules leave open. Step 4, the demo, is in platform v0.27.0 (2026-12-18) and changed no rule. [Step 4 notes](#step-4-notes) lists what it settled. Step 5, the applications, is released in access control v0.5.0 and kiosk v0.3.0 (2026-12-18) and changed no rule. [Step 5 notes](#step-5-notes) lists what it settled, including a kiosk event the table missed. Step 6 became a Grafana recipe in platform v0.27.0 (2026-12-18) instead of console code. It changed rule 1, whose join now reads the inventory over two scrapes, and rule 6, which now says who reads the stores without NATS. See [Step 6 results](#step-6-results). Step 7, the docs, changed no rule. [Step 7 notes](#step-7-notes) lists what it settled.
**Date:** 2026-12-17

> This ADR is ecosystem-scoped, like [ADR 0008](./0008-application-namespace.md). It decides how each organization keeps its telemetry and events for months, how Grafana and NATS clients read them, and how stored data gets its place and name from the inventory. It adds one platform route, one service in [`stone-age-io/services`](https://github.com/stone-age-io/services), and rules for what an event may hold.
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
| Grafana, vmalert | `stone_thing_info` and `stone_location_info`, which the history service serves for VictoriaMetrics to scrape (rule 3). VictoriaLogs cannot join, so a Grafana variable lists the codes under a path from those series, and the events query filters by them. |
| The console | Nothing for now: the console draws no history (step 6, amended 2026-12-18). If it does one day, PocketBase, which it already reads. "Everything under BD-3" is the filter `location.path ~ '/BD-3/'`. That gives a list of codes, the history query filters by them, and names come from the same records. |
| rule-router | The subject or the payload. Fixed equipment may carry its location in its subject, as ADR 0003 allows. A Thing that moves reports its location in its payload. |

There is no copy of the inventory in KV. Build one when a rule needs a fact that is in neither the subject nor the payload, and not before.

**A dashboard reads the inventory `@ now()`, over a window of two scrapes.** This is the query of ADR 0004 rule 5, with two changes:

```
avg by (location) (
  thing_celsius
    * on(org, thing) group_left(name, location, location_path)
      default_rollup(stone_thing_info[2m] @ now())
)
```

ADR 0004 used `@ end()` to mean "the inventory as it is now", and it does not always mean that. With the response cache on, VictoriaMetrics rounds the end of a range down to a whole step, so `@ end()` can read the inventory from more than a step before ([Step 1 results](#step-1-results)). `now()` is MetricsQL and not PromQL. That is acceptable, because VictoriaMetrics is the store.

The window is at least twice the inventory's scrape interval: `[2m]` for a scrape each minute, as in the demo. Without it, a chart looks back one step from now, and at a step shorter than the scrape interval it usually finds no inventory and draws nothing ([Step 6 results](#step-6-results)). `default_rollup` reads the last value, as a bare series name does. Unlike `last_over_time`, it stops at the staleness marker that ends a moved Thing's old series, so the Thing counts once.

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

The subjects have no scope token, because an account runs one history service. The helpdesk has no scope inside a tenant account for the same reason (ADR 0008 rule 1). So a client needs no lookup to find the service. A second instance joins the same queue group, and VictoriaMetrics scrapes only one of them (below).

*(Amended 2026-12-19: the subjects are `history.{code}.cmd.metrics.query`, `.metrics.query_range` and `.events.query`, under the instance's Thing code, and rule 6's permissions are `history.*.cmd.metrics.>` and `history.*.cmd.events.>`. The watchdog had moved to `watchdog.{code}.cmd.*` for the same one-per-account case ([services ADR 0005, As implemented, item 4](../vendor/services/docs/decisions/0005-watchdog-service.md#as-implemented)), and the two account services should not read ADR 0008 rule 1 opposite ways. The scope token is the Thing code, as the Agent's, so the console can join the endpoints to the Thing. A client knows the code, or finds it with `$SRV.INFO.history`. There is still one instance per account. Shipped in the services release after v0.6.0.)*

**It serves the inventory.** Each minute it calls `GET /api/me/inventory` (rule 5). It serves the answer at `GET /inventory` on its HTTP port, as `stone_thing_info` and `stone_location_info` with the labels that ADR 0004 rule 3 lists, and the organization's VictoriaMetrics scrapes it. When a Thing moves, the scrape that first shows its new location also ends the old series with a staleness marker. So the Thing never has two info series, which ADR 0004's pushed series did for minutes after a move ([ADR 0004, Limits](./0004-long-term-data-and-location-path.md#limits-to-know)). Step 1 confirmed this. If the service cannot reach the platform, it keeps serving the last answer, and `history_inventory_age_seconds` says how old that answer is.

- **VictoriaMetrics scrapes exactly one history instance.** Two targets that serve the same inventory give each Thing two info series, and every join then fails with a duplicate-series error.
- **While the scrape fails, location panels are empty.** VictoriaMetrics marks every series from a failed target stale at once. The readings are not affected, and the panels come back at the next good scrape. Alert on the scrape's `up` series.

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

Every series keeps its `org` label, so a dashboard still works if organizations share a database later. Run VictoriaMetrics with `-dedup.minScrapeInterval=1ms`. A batch that rule 3 writes twice is then stored once, and readings a second apart are all kept. Do not use a larger value. VictoriaMetrics keeps one sample in each interval, so a larger value also drops real readings.

Grafana or Perses reads the organization's VictoriaMetrics directly. Its own logins then decide who sees the data, not NATS roles. That is the same as today.

**Sharing a database is deferred.** With one service and two databases for each organization, a host runs three processes per organization. When that is too many: VictoriaLogs has tenants built in. Single-node VictoriaMetrics does not, so metrics would need the cluster version, or an auth proxy that enforces the `org` label. Only the service's URLs and a header would change.

### 5. `GET /api/me/inventory`, for a Thing with `reads_inventory`

The route is bound to `things` with no record id, like [`GET /api/me/leaf-config`](../leaf-nodes.md#3-get-apimeleaf-config). It answers only when all of these are true:

- The caller is a Thing session.
- The Thing's `reads_inventory` is set.
- The Thing is active.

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

An empty optional field is left out. The route never returns a record id, `metadata`, a serial, or anything from `nats_*` or `nebula_*`. There is no paging. A Thing or Location with no code is left out, since nothing can address it.

**A path is served as stored.** A location made before codes ([ADR 0003](./0003-human-friendly-codes-and-default-subject.md)) has its id as its path segment, so the path of everything under it carries that id. Leaving the path out would empty every path query on that subtree, which is worse.

**A suspended organization still gets an answer.** Suspension withdraws the organization's NATS account and nothing else. Its members still read the inventory in the console, so a refusal here would protect nothing. The service loses NATS at the same moment, so it has nothing new to place.

`reads_inventory` is a boolean on `things`, off by default. Only an owner or admin can set or clear it, when a Thing is created or edited, as for attaching a NATS user ([Authorization §2](../authorization.md#2-capability-matrix)). Members can create and edit Things, so the rules must refuse the field from a member. When an owner clears it, the service's next call is refused.

**Why a flag, when `leaf-config` has none.** `leaf-config` returns public trust material and the caller's own credential, so a check there would protect nothing ([Leaf Nodes §3](../leaf-nodes.md#3-get-apimeleaf-config)). The inventory is not public. Today no Thing can read it ([Authorization §6](../authorization.md#6-gateways-and-the-edge)), and a sensor's login is stored in plain text in its flash. Reading the inventory is a grant, so the grant goes on the one record that holds it, where an owner can see it and take it away. This is the purpose-built route that ADR 0008 named under [What would make us revisit this](./0008-application-namespace.md#what-would-make-us-revisit-this).

### 6. Reading history is a NATS permission, in two halves

| Permission | What it reads | Give it to |
|---|---|---|
| Publish on `history.cmd.metrics.>` | Numbers about things | Anything that draws a chart, such as wall screens and viewers |
| Publish on `history.cmd.events.>` | Events, which often say who did what | Roles that you trust with that |

*(Amended 2026-12-19: `history.*.cmd.metrics.>` and `history.*.cmd.events.>`, now that the subjects carry the Thing code; see rule 3.)*

The NATS role linked to a login decides, as it decides every other read on the bus ([Authorization §1](../authorization.md#1-the-five-tenant-roles)). The service checks nothing. The demo seed gives `console-readonly` neither, because the console draws no history (step 6). `console-operator` already allows both.

A request does not identify its sender, so the service cannot tell who asked. A record of who ran which report would need its own decision.

**A reader that skips NATS.** Grafana and the stores' own UIs read VictoriaMetrics and VictoriaLogs over HTTP, so no NATS role limits them. The network decides who reaches a store, and Grafana's own users decide who sees a panel. Give the VictoriaLogs data source only to the people you would give `history.cmd.events.>`. Grafana's open-source edition cannot limit a data source to some users of one Grafana organization. So put the VictoriaMetrics data source where every viewer of the organization can use it, and the VictoriaLogs data source in a separate Grafana organization, or a separate Grafana, for the people you trust with events.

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
| ADR 0004 | Rule 3 here replaces rule 4. The feed goes when the service ships: the nats-auth-manager config, the token bucket, the poll rules in `demo/inventory` and the two Telegraf inventory inputs. Rules 1 to 3, 5 and 6 stand, and rule 5's query uses the join of rule 1. |
| ADR 0006 (services) | Superseded. Its read design continues in rule 3, as one service that also writes. Its status changes in the services repository. |
| `demo/telegraf` | Removed when the service ships, with its choice to leave out `$KV.twin.>`. Observability keeps one sentence: Telegraf can still read telemetry for anyone who prefers it. |
| The demo rules | Subjects move to `{kind}.{code}.telemetry.…` and `{kind}.{code}.evt.…`. Today their token 2 is a Thing's code. |
| [Thing Types](../thing-types.md) | The examples show suffixes that start with a channel, `evt.motion` and not `motion`. |
| [Message Design](../concepts/message-design.md) | §4 gets the three rows of rule 7. |
| [Authorization](../authorization.md) | §2 gets `reads_inventory`. §6 says that a Thing reads the inventory only through the route, and only with the flag. |
| [Observability](../observability.md) | Rewritten around rule 2 and the service. |
| [Stability](../stability.md) | The route and its fields become 1.0 surfaces. |
| Access control | `evt.*.tap` stops carrying `cred`. |
| Kiosk | `evt.transaction.complete` and `evt.timeclock.punch` stop carrying `user_name`. `user_code` stays. `evt.receipt.transaction` stops carrying the worker's name and email (step 5). |
| rule-router | The face reader example rules (`rules/http/webhooks.yaml` and the `http-form-webhook` template) stop publishing `userName`. `userId` stays. |
| `stone-esp32` | `atoms3-ble.yaml` publishes known tags by Thing code and a count of other devices, not every address it hears. |
| Helpdesk | Decided in step 5: its events keep what its notifications need, and its outbound stream stays out of a history service. |

---

## Implementation order

1. **Check the join on VictoriaMetrics.** Done on 2026-12-18. See [Step 1 results](#step-1-results).
2. **The platform.** `reads_inventory` and its rule, the route, Go tests, and a section in `scripts/test-authz.sh`. Update the CHANGELOG and Stability in the same change.
3. **The service.** The writers, the routing, the drop list, `/inventory`, the query endpoints and health, with tests against a real `nats-server`, VictoriaMetrics and VictoriaLogs. A contract template with the `history` Thing Type and its NATS role, as the watchdog has. Built on 2026-12-18. See [Step 3 notes](#step-3-notes).
4. **The demo.** Subjects that start with a channel, one VictoriaMetrics, one VictoriaLogs and one history service for Northwind, and the old feed and Telegraf configs removed. Built on 2026-12-18. See [Step 4 notes](#step-4-notes).
5. **The applications.** The field changes above, each in its own repository. Built on 2026-12-18. See [Step 5 notes](#step-5-notes).
6. **Grafana, not the console.** Amended on 2026-12-18. The step first planned history on the console's charts and an events table there. Grafana already charts both stores and joins the inventory, so the console keeps to inventory, provisioning and live operations. The platform demo gets a Grafana recipe instead: data sources for one organization's VictoriaMetrics and VictoriaLogs, a dashboard of readings by location (the join of rule 1), and a dashboard of events filtered by location. Built on 2026-12-18. See [Step 6 results](#step-6-results).
7. **The docs** in [What this changes](#what-this-changes). Built on 2026-12-18. See [Step 7 notes](#step-7-notes).

---

## Step 1 results

Run on 2026-12-18, on single-node VictoriaMetrics v1.151.0 (the official Windows release, its hash checked against the GitHub release). A small HTTP server stood in for the service's `/inventory`, and VictoriaMetrics scraped it every 5 seconds. Six hours of readings, one a minute, went in through `/api/v1/import`, in the shape that rule 2 gives them. Each Thing's reading was a constant, so each average had one correct answer. The test scripts are not kept in a repository.

| Question | Result |
|---|---|
| Does MetricsQL run the join? | Yes, with `@ end()` and with `@ now()`. Every point in the six hours joined, though the inventory had been scraped for only a few minutes. A reading from another organization with the same code joined nothing. The path filter and `label_values` of ADR 0004 rule 6 worked. A name with a quote, a backslash and a non-ASCII letter came through the scrape unchanged. |
| Does a scraped inventory stop the duplicate after a move? | Yes. The scrape that first showed TP-002 in its new location ended the old series with a staleness marker. Over 3 minutes at 1-second steps, no Thing had two info series. The move applied to all six hours, with the response cache on and off. |
| What does a pushed inventory do after a move? (ADR 0004 today) | Both series answered instant queries for about 4 minutes. MetricsQL did not refuse the join, as ADR 0004 says it would. It counted the Thing in both locations, with no error. |
| When does MetricsQL refuse a duplicate? | Only when the two copies agree on every label that the join copies. With two scrape targets that served the same inventory, every join failed with a 422 error. |
| What is `end()` with the response cache on? | For queries of 73 points or more, the end of the range rounded down to a whole step, and sometimes one step more: 5 minutes 34 seconds early at a 5-minute step. Queries of 7 and 13 points were not rounded. With a 5-minute step, a move took more than 5 minutes to appear. With `@ now()` it appeared after the next scrape, with the cache on and off. |
| What happens while the scrape fails? | Every info series went stale at once, and every location join that ended now came back empty. `last_over_time(stone_thing_info[10m])` kept the panels drawing, but it counted a Thing that had moved in those 10 minutes in both places. |
| Does `-dedup.minScrapeInterval=1ms` handle a batch written twice? | Yes. The same batch, written twice, was stored once, and three readings a second apart were all kept. Without the flag, every count doubled. |
| What does the scrape add? | The labels `job` and `instance`. The join ignores them. |

**What this changed:** rule 1 reads the inventory `@ now()`, rule 3 has one scrape target and an alert on `up`, and rule 4 gives the deduplication value.

**Not covered:** Grafana itself (variables and repeated panels), VictoriaMetrics cluster, the real service, write volume and retention.

---

## Step 3 notes

Built on 2026-12-18 and tested against an embedded `nats-server`, VictoriaMetrics v1.151.0 and VictoriaLogs v1.56.0. The service's documentation is [history](../vendor/services/docs/history.md). These are the points that the rules leave open, as built:

| Point | As built |
|---|---|
| Event records | They also carry `org`, as every series does (rule 4). A payload field named like one of the service's own fields is kept as `payload.<name>`. |
| Twin records | `kind` is `twin`, and `code` is the key's code, so the stream fields of rule 2 work for them too. A delete or a purge stores nothing. A property named in `DROP_FIELDS` is not stored. |
| `ts` | A `ts` that is not an RFC 3339 string falls back to the stored time, as a missing one does. |
| Consumers | One durable consumer named `history` on each stream. The contract role grants that name on any stream and nothing else, so `STREAMS` changes with no role change. A new consumer starts at the stream's first message, so a first start writes the history the stream already holds. Samples are stored once (rule 4). Events are written again, as rule 3 already allows. |
| Redelivery | After 30 seconds, then 1, 2 and 5 minutes, then every 5 minutes, while the stream keeps the message. |
| Events queries | `start` is required as well as `limit`, so `MAX_RANGE` bounds every query. `MAX_EVENTS` is 1000 by default. |
| `/inventory` | It asks for `METRICS_TOKEN` when that is set, as `/metrics` does: it is the organization's layout. |
| Fresh points | A plain instant query does not see a point newer than VictoriaMetrics' `-search.latencyOffset`, 30 seconds by default. A query `@ now()` does, so rule 1's join is not affected. |

**Not covered:** write volume, VictoriaMetrics cluster, and Grafana itself.

## Step 4 notes

Built on 2026-12-18 in the platform's `internal/demoseed`, `demo/rules`, `demo/dashboards` and `demo/history`. The whole chain ran on a fresh seed: the Northwind rules, the stream, VictoriaMetrics v1.151.0 scraping `/inventory`, VictoriaLogs v1.56.0 and the service. Readings, the location join of rule 1, twin values and events all came back through `history.cmd.*`.

| Point | As built |
|---|---|
| Prefixes | Every seeded Thing Type that no application owns has the platform default, `{thing_type_code}.{thing}`. Access control (`acc.{location}`) and the kiosk (`kiosk.{thing}`) keep their applications' prefixes. No demo subject carries a location. The join supplies it. |
| Channels | Each operation's suffix starts with a channel. A reading is `telemetry`; a door, a shipment, a cycle, an alarm and a dispatch are `evt`. A setpoint, a mode, a curtailment ceiling, diagnostics, the two requests and the dock display's render are `cmd`. The three echoes of an instruction in force are events: `evt.setpoint`, `evt.mode` and `evt.curtail`. |
| Roles | The seeded `device`, `gateway` and `application` roles name kinds (`temp-probe.>`), not subject roots. `application` sends commands on `*.*.cmd.>`. The `gateway` role carries every device kind, because the hub forwards to a leaf only what the uplink may subscribe to. |
| Stream | One, `COLDCHAIN`, with two filters per kind: `{kind}.*.telemetry.>` and `{kind}.*.evt.>`. A filter such as `temp-probe.>` also captures `cmd`, and a stream that captures a request answers it with its own ack, ahead of the responder. |
| Publishing | The rules publish core, with a UUIDv7 `Nats-Msg-Id` and a UTC `ts` (`{@timestamp()}`: rule-router's `{@timestamp.iso}` carries the local offset). A stream stores a core publish all the same. |
| History Thing | Made with the services contract and `stone thing provision`, not by the seed, so the contract has one copy. An owner ticks **Can read the inventory** in the console. |
| Volume | The Northwind rules put about 55 messages a minute in the stream, about 80 MB over seven days. |

**Not covered:** Ironbridge and Galewind, which have no history in the demo, and the access-control and kiosk subjects, which are step 5.

---

## Step 5 notes

Built on 2026-12-18. Released on 2026-12-18 in access control v0.5.0 and kiosk v0.3.0. The helpdesk changed only its docs, and `stone-esp32` has no changelog.

| Repository | As built |
|---|---|
| access-control | The tap event names the cardholder by `user` and carries no `cred`. New `events` rows hold no credential, and an entry-disarm's audit row names the cardholder (`by_user`). The value stays on the controller, in its diagnostics page and its `tap decided` log line, which is where someone traces an unknown card. The disarm sink already required `allow_grant`, the one reason that proves the credential was checked. The demo's Telegraf config is gone: Northwind's history service reads `ACC_EVENTS` beside `COLDCHAIN`. |
| kiosk | `evt.transaction.complete` and `evt.timeclock.punch` carry no `user_name`. The managed-mode receipt, `evt.receipt.transaction`, carried the worker's name and email, and the table above missed it. It now names the worker by id and code, and the controller fills in the name and email from its own users. Five fields hold free text that the controller needs: a punch's `note` and `reason`, an admin close's `notes`, and the `reason` of a stock adjustment and of a lifecycle change. They stay on the events, and a history service that reads `KIOSK_EVENTS` sets `DROP_FIELDS=cred,note,notes,reason`. |
| rule-router | The form webhook example and its template publish `userId` and not `userName`. |
| `stone-esp32` | A `known_tags` substitution of `address=code` pairs names the BLE tags that are Things. The summary on `evt.ble` is `{"tags":[{"code","rssi"}],"others":N}`. No address leaves the device. |
| helpdesk | Its outbound events keep ticket titles, comment bodies, and people's names and email addresses. Its notifications need them, and the helpdesk is the system of record for tickets. Its Wire Protocol says that its outbound stream does not go to a history service. No code changed. |

**A sharp edge:** `DROP_FIELDS` matches a name, not a meaning. The kiosk's free-text `reason` and access control's reason code share a name, so a service that reads both streams drops both. accessd's own audit keeps the code. An application that adds a free-text field should give it a name that no code uses, such as `note`.

---

## Step 6 results

Run on 2026-12-18 with Grafana OSS 13.4.0 and the VictoriaLogs data source plugin v0.36.1 (both hashes checked against their releases), against the step 4 demo: the Northwind rules, the service, VictoriaMetrics v1.151.0 scraping `/inventory` each minute, and VictoriaLogs v1.56.0. The recipe is `demo/history/grafana` in the platform repository: two data sources and two dashboards, loaded by Grafana's provisioning.

| Question | Result |
|---|---|
| Does rule 1's join draw a chart? | Not as first written. In a range query, `stone_thing_info @ now()` looks back one step from now. At a 15-second step, which Grafana uses for a 30-minute panel, it found no inventory five times in six. At 30 seconds or more it answered. Step 1 scraped every 5 seconds, so it did not see this. |
| What fixes it? | A window of two scrapes. `default_rollup(stone_thing_info[2m] @ now())` answered six times in six, and rule 1 now uses it. |
| Does the window count a moved Thing twice? | Not with `default_rollup`. A Thing moved and moved back. Each move ended the old series with a staleness marker, and the Thing had one info series at every check. `last_over_time` over the same window gave it two for about 80 seconds. |
| How long does a move take to show? | Up to two minutes. The service reads the inventory each minute, and VictoriaMetrics scrapes it each minute. |
| Can a dashboard filter events by location? | Yes. Two hidden variables list the Things and the locations under the picked path, each from one instant query of the info series over the same window. The events query is `code:in($things) or code:in($locations)`. Neither variable has a custom all value, so "All" is the full list of codes. Under Trailer 1180, only REEFER-1180's events showed. Under Kansas City, a Springfield door sensor's events did not. An empty list matches nothing. |
| How does a panel count events? | `count_uniq(msg_id, _time)`. A redelivered event is stored twice with the same `msg_id` and time ([sharp edges](#sharp-edges)). A twin record has no `msg_id`, and its time tells it apart. No event was redelivered during the run, so on the demo's data the count equalled `count()`. |

**What this changed:** rule 1's join reads the inventory over two scrapes, rule 6 says who reads the stores without NATS, and the console draws no history.

**Not covered:** the split into two Grafana organizations that rule 6 describes, Grafana's alerting, and Perses.

---

## Step 7 notes

Built on 2026-12-18 in this repository. [Observability](../observability.md) is rewritten around rule 2 and the service, and [Message Design §4](../concepts/message-design.md#leave-out-what-readers-must-not-see) has rule 7's three rows. Twelve other pages changed, most to drop the Telegraf pipeline. Four things were not in the table:

- **A location prefix keeps the channel as token 2.** [Thing Types](../thing-types.md#default-prefix) suggested `freezer.{location}.{thing}` for fixed equipment. That puts the Thing's code in token 2, so the service skips every message of the type. The example is now `freezer.{location}` with suffixes such as `evt.{thing}.door`, the shape access control uses.
- **A request and its reply are `cmd`.** The camera example's snapshot operations moved to `cmd.snapshot`, so a stream on `camera.*.evt.>` does not capture them, and the default-prefix stream example has two filters, not `sensor.>`.
- **The platform's own metrics go to the operator's VictoriaMetrics** on a platform that several organizations share. An organization's instance holds that organization's history ([Health & Metrics](../health-metrics.md)).
- **Stability's last time-series gap is closed** by steps 1 and 6.

ADRs 0003 and 0004 and the upgrade notes in Operations still name Telegraf and the feed where they record what was built then. ADR 0004 has an amendment that says the feed is gone.

---

## Consequences

### Good

- History has one way in, a stream, and one rule for where each message goes, its channel.
- No configuration names a Thing Type or a field. A new Thing Type whose suffixes start with a channel, and which a stream covers, has history with no other change.
- Events keep who and why, and LogsQL can still count and group them.
- ESPHome devices get history from the twin that they already write.
- The inventory reaches the TSDB without a viewer login, a token in KV, a poll limit or a duplicate-series window.
- The console draws no history, so it has no charting or paging of its own to keep. Grafana does that, against the same stores.

### Costs we are accepting

- **We own a service.** Its tests must cover what Telegraf's maturity covered.
- **Three processes per organization:** the service and two databases.
- **A Thing Type's messages have history only when a stream covers them,** as console replay already requires, and only if its suffixes start with a channel.
- **Telemetry stores numbers and booleans only.** A text fact goes in an event or in the twin.
- **People appear by reference** wherever their own application is not the reader.
- **Dashboards still show where a Thing is now,** not where it was (ADR 0004).
- **History is in Grafana,** with its own logins for each organization, apart from the console's.

### Sharp edges

- **A redelivered event is stored twice.** A query that counts events must drop repeats by `msg_id`.
- **Grafana reads the database directly,** so NATS roles do not limit it.
- **The service cannot tell who asked** for a report.
- **A stream's `max_age` is the outage budget.** A store that is down for longer leaves a gap.
- **One scrape target only.** A second scrape of the same inventory breaks every join.
- **Location panels are empty while the inventory scrape fails** for longer than rule 1's two-minute window. Do not fix this with `last_over_time`: it counts a Thing that moved in both places.

---

## What would make us revisit this

- **Too many processes per organization** on a shared host. Then one VictoriaLogs with tenants, and VictoriaMetrics cluster or an auth proxy.
- **A record of who ran which report** becomes a requirement.
- **Logs must be stored.** Add a `log` channel to ADR 0008 rule 2. It takes the events path, unless its volume needs a different one.
- **History as it happened** is needed for Things that cannot report their own location (ADR 0004).
- **Another reader needs the route** to return fields that it does not return.
- **People want history in the console,** beside the Thing or the location, more than they want Grafana. Rule 1's console row says how the console would filter.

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
- **History on the console's charts and in an events table there** (step 6 as first planned). A second charting tool to build and keep, while Grafana already reads both stores. The console's charts work on live messages; history needs ranges, steps, paging and its own errors.
