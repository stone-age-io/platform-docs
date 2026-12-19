---
path: platform/observability
nav_order: 170
---
# Observability

Observability is **Layer 3** of Stone-Age.io. It answers questions about the
past, such as "what happened last Tuesday" or "how has this changed over the
last month". Layers 0 to 2 handle the present. See
[Platform Layers](./platform-layers.md).

Stone-Age.io does not bundle the databases. Each organization runs its own: a
[history service](./vendor/services/docs/history.md) that reads the
organization's streams, one VictoriaMetrics for numbers, and one VictoriaLogs
for events. Why it works this way is in
[ADR 0010](./decisions/0010-history-service.md).

---

## 1. Bring Your Own Storage

- **Layers 0 to 2 (live path)** handle **present state** and reactions: "what
  is happening now, and what should I do about it?"
- **Layer 3 (your databases)** handles **history and trends**: "what happened
  last Tuesday, and how has it changed?"

Layer 3 **only reads** the bus. The history service reads streams and answers
queries, and it publishes nothing else. You can stop, maintain or replace it,
and Layers 0 to 2 keep running.

> **This page is about your telemetry and events, not the platform's own health.** The binaries report their own health on `GET /api/ready` and `GET /metrics`, with no NATS connection. `/metrics` is open by default, with an optional `metrics.token`. A VictoriaMetrics can scrape them: on a platform that several organizations share, the operator's own, not an organization's. See [Health & Metrics](./health-metrics.md).

> **Administrative history is not here.** Who changed what in the platform is in the Control Plane's audit log and activity feed, not your databases ([Authorization §5](./authorization.md#5-two-histories-the-audit-log-and-the-activity-feed)).

---

## 2. The Suggested Stack

One set for each organization, because each organization is its own NATS
account:

| Part | What it does |
|---|---|
| **Streams** | Hold the organization's `telemetry` and `evt` messages. What no stream holds has no history. |
| **The history service** | Reads the streams and the twin bucket, writes each message to the store that its channel picks (§4), answers queries over NATS (§7), and serves the inventory (§5). It is a Thing of the organization. |
| **VictoriaMetrics** | Numbers: readings and numeric twin values. Keep 13 months, so that you can compare a year with the year before. |
| **VictoriaLogs** | Events, and twin values that are not numbers. Keep 90 days: the applications that publish events keep their own records. |
| **Grafana or Perses** | Charts and searches over both stores. The console's dashboards are for live operation. |

- **To set up** the service, its Thing and its permissions, see
  [History §2](./vendor/services/docs/history.md#2-run-it).
- **A working example** is in the platform repository's `demo/history`:
  Northwind's stream, both stores, the service, and a Grafana with two
  dashboards.
- **To remove an organization's history,** stop its stores and delete their
  two data folders.

Telegraf can still read telemetry from NATS for anyone who prefers it. It
keeps numbers, not events.

---

## 3. Data Flow Architecture

1. **A Thing or an application** publishes on `{kind}.{code}.{channel}.…`, or
   writes a value in the twin bucket.
2. **NATS** sends the message to live widgets and rules, and into a stream if
   one covers the subject.
3. **The history service** reads the stream with a durable consumer and writes
   each message to VictoriaMetrics or VictoriaLogs. It acknowledges a message
   when the store has accepted it.
4. **Grafana or Perses** queries the stores. A script, a rule or a wall screen
   can ask the service over NATS instead (§7).

**What happens in an outage:**

- **A store goes down.** The service acknowledges nothing for that store, the
  server delivers the messages again later, and the stream holds the rest. A
  stream's `max_age` is how long a store can be down before the history has a
  gap, so make it a week or more.
- **The service goes down.** Its durable consumers keep their place, and it
  continues from there when it comes back.
- **A batch can be written twice** after a crash. VictoriaMetrics keeps one
  copy when it runs with `-dedup.minScrapeInterval=1ms`. A query that counts
  events drops the repeats by `msg_id` (§6).
- **In every case, the live path (dashboards, alerts, Layer 1 rules) is not
  affected.**

```mermaid
flowchart LR
    Source["<b>Edge Device</b>"]
    PB["<b>Control Plane</b><br/>Inventory"]

    subgraph Platform ["Layers 0-2 (Live Path)"]
        Bus{"<b>NATS JetStream</b>"}
        UI["<b>Console UI</b><br/>Live Widgets"]
        KV[("<b>NATS KV</b><br/>Digital Twin")]
    end

    subgraph BYO ["Layer 3 — Each Organization's History"]
        History["<b>History service</b>"]
        VM[("<b>VictoriaMetrics</b><br/>Numbers")]
        VL[("<b>VictoriaLogs</b><br/>Events")]
        Grafana["<b>Grafana/Perses</b><br/>Analysis"]
    end

    %% Flow
    Source --> Bus

    %% Hot Path
    Bus --> UI
    Bus --> KV

    %% Cold Path
    Bus --> History
    History --> VM
    History --> VL
    VM --> Grafana
    VL --> Grafana
    PB -.->|"inventory"| History

    class Bus,UI,KV platform;
    class History,VM,VL,Grafana byo;

    %% Hot Path Styling (Red)
    linkStyle 1 stroke:#ef4444,stroke-width:2px;
    linkStyle 2 stroke:#ef4444,stroke-width:2px;

    %% Cold Path Styling (Blue)
    linkStyle 3 stroke:#3b82f6,stroke-width:2px;
    linkStyle 4 stroke:#3b82f6,stroke-width:2px;
    linkStyle 5 stroke:#3b82f6,stroke-width:2px;
    linkStyle 6 stroke:#3b82f6,stroke-width:2px;
    linkStyle 7 stroke:#3b82f6,stroke-width:2px;
```

---

## 4. What Is Kept, and Where

The channel in the subject picks the store
([Message Design §2](./concepts/message-design.md#2-identity-in-the-subject-facts-in-the-payload)):

| Message | Store | Kept as |
|---|---|---|
| `{kind}.{code}.telemetry.…` | VictoriaMetrics | `thing_<field>{org, kind, thing}` for each top-level number or boolean in the payload |
| `{kind}.{code}.evt.…` | VictoriaLogs | The payload, plus `kind`, `code`, `org`, `subject` and `msg_id` |
| A twin value, `$KV.twin.thing.{code}.{prop}` or `$KV.twin.location.{code}.{prop}` | VictoriaMetrics if it is a number or a boolean, VictoriaLogs if not | `twin_<prop>{org, thing}` (or `location`), or a record for each change |
| `heartbeat` and `cmd` | Nothing | |

- **Token 2 must be the channel.** The service reads the kind from token 0,
  the code from token 1 and the channel from token 2, and it skips a message
  with anything else there. A Thing Type on the default prefix has this shape
  when its operation suffixes start with a channel, such as `evt.motion`
  ([Thing Types §3](./thing-types.md#3-subject-templates-and-resolution)).
- **Text in telemetry is not kept.** A text field never becomes a label,
  because nothing bounds it. Put a text fact in an event or in the twin.
- **A stream must never hold `cmd`.** It would answer each request with its own
  ack, ahead of the device. Give each kind two filters, `{kind}.*.telemetry.>`
  and `{kind}.*.evt.>`, not `{kind}.>`.
- **An event never holds a secret, and it names a person only by a code or an
  id** ([Message Design §4](./concepts/message-design.md#leave-out-what-readers-must-not-see)).
  The producer leaves the field out. The service's `DROP_FIELDS` removes named
  fields before it writes, as a backstop. Its default is `cred`.

The details are in [History §3](./vendor/services/docs/history.md#3-what-is-stored).

---

## 5. Where Things Are: Joining Against the Inventory

Long-term charts need a legend such as "Dock 3 camera", not `CA-9KD-4PX`, and
they need to group by site. That data is in the platform, not in the reading.
A reading carries only codes, which never change
([ADR 0004](decisions/0004-long-term-data-and-location-path.md)). The history
service puts the inventory into VictoriaMetrics as two **info series**: one
series per record, value `1`, with the record's details as labels.

| Series | Labels |
|---|---|
| `stone_thing_info` | `org`, `thing`, `name`, `thing_type`, `location`, `location_path` |
| `stone_location_info` | `org`, `location`, `name`, `location_type`, `location_path` |

`location_path` is the Location's [path](platform-ui-entities.md#2-locations):
its code and each ancestor's, from the root down, such as `/KC/BD-3/RM-204/`.

**How they get there.** Each minute the service reads
[`GET /api/me/inventory`](./api-reference.md#get-apimeinventory) as its own
Thing, which an owner or admin has marked **Can read the inventory**. It serves
the answer at `GET /inventory`, and VictoriaMetrics scrapes it.

- **Scrape exactly one history instance.** Two targets that serve the same
  inventory give each Thing two info series, and every join then fails with a
  duplicate-series error.
- **A move takes up to two minutes to show:** up to a minute for the service to
  read it, and up to a minute for the scrape.

### The join

```
avg by (location) (
  thing_celsius
    * on(org, thing) group_left(name, location, location_path)
      default_rollup(stone_thing_info[2m] @ now())
)
```

- **Join on `(org, thing)`,** because a code is unique only in its
  organization.
- **`@ now()` reads the inventory as it is now,** and applies it to every
  reading in the range. Moving a Thing loses no readings: only the place they
  are attributed to follows the Thing. Fix a wrong location, and every past
  reading gets the right one.
- **Keep the window,** at least twice the scrape interval. Without it, a chart
  looks back one step from now, and at a step shorter than the scrape interval
  it finds no inventory and draws nothing.
- **Use `default_rollup`, not `last_over_time`.** When a Thing moves, the
  scrape ends its old series with a staleness marker. `default_rollup` stops
  there, so the Thing counts once. `last_over_time` counts it in both places
  until the window has passed.
- **`now()` is MetricsQL,** so the query needs VictoriaMetrics. Do not use
  `@ end()`: with the response cache on, VictoriaMetrics rounds the end of a
  range down to a whole step, so `@ end()` can read an older inventory.

The join does not answer "where was it on Tuesday". If a Thing's past location
matters, as for a trailer, the Thing should report its location in its own
payload.

| Want | How |
|---|---|
| Everything under one place | `default_rollup(stone_thing_info{location_path=~".*/KC/.*"}[2m] @ now())` in the join. PromQL regexes match the whole value, so put `.*` at each end. |
| One line per location inside it | The same, inside `avg by (location)`. |
| Buildings side by side | A variable from `label_values(stone_location_info{location_type="building"}, location)` and a repeated panel, each filtering by path. |

**While the scrape fails** for longer than the window, location panels are
empty. The readings are not affected, and the panels come back at the next
good scrape. Alert on the scrape's `up` series.

---

## 6. Events by Location

VictoriaLogs cannot join. An event carries `kind` and `code`, and its code is a
Thing's or a location's: access control's events carry the site's code. So
filter in two steps:

1. **List the codes under the place,** from the info series in
   VictoriaMetrics, with the same window:
   `default_rollup(stone_thing_info{location_path=~".*/KC/.*"}[2m] @ now())`
   for Things, and the same on `stone_location_info` for locations.
2. **Filter the events by them:** `code:in(...)` in LogsQL.

In Grafana, the two lists are hidden query variables, and the events query is
`code:in($things) or code:in($locations)`. The platform repository's
`demo/history` has the dashboard.

**Count each event once.** A redelivered event is stored twice, with the same
`msg_id` and time. Count with `count_uniq(msg_id, _time)`. A twin record has
no `msg_id`, and its time tells it apart.

---

## 7. Who Can Read History

**Over NATS.** The service answers on three subjects under its Thing code,
with the store's own answer, unchanged:

| Subject | Request |
|---|---|
| `history.{code}.cmd.metrics.query` | The Prometheus `query` parameters, as JSON |
| `history.{code}.cmd.metrics.query_range` | The Prometheus `query_range` parameters |
| `history.{code}.cmd.events.query` | The LogsQL `query`, `start`, `end` and `limit` |

```bash
nats req history.HIST-01.cmd.metrics.query '{"query": "thing_celsius{thing=\"TP-001\"}"}'
```

An organization runs one history service, so a client can be configured with
its code, or find it with `$SRV.INFO.history`, whose metadata carries `code`.
Services v0.6.0 and earlier answered on `history.cmd.*`, with no code.

The limits and errors are in [History §4](./vendor/services/docs/history.md#4-endpoints).
The NATS role of the login decides who may ask, in two halves:

| Permission | What it reads | Give it to |
|---|---|---|
| Publish on `history.*.cmd.metrics.>` | Numbers about things | Anything that draws a chart, such as wall screens and viewers |
| Publish on `history.*.cmd.events.>` | Events, which often say who did what | Roles that you trust with that |

The service checks nothing itself, and it cannot tell who asked.

**In Grafana.** Grafana reads the stores over HTTP, so no NATS role limits it.
Grafana's own users decide who sees a panel, and the network decides who
reaches a store. Grafana's open-source edition gives a data source to a whole
Grafana organization, not to some of its users. So put the VictoriaMetrics
data source where every viewer can use it, and the VictoriaLogs data source in
a second Grafana organization, or a second Grafana, for the people you would
give `history.*.cmd.events.>`. If the stores run without a login, as in the
demo, keep them where only Grafana and the history service can reach them.

---

## 8. Alerts From Historical Analysis

Historical alerts (from vmalert or Grafana alerting) can publish back into
NATS, usually by POSTing to the rule engine's gateway. Layer 1 rules then route
them like any other event.

1. Events go from devices (Layer 0) through streams and the history service to
   VictoriaMetrics and VictoriaLogs (Layer 3).
2. vmalert or Grafana evaluates alert rules on the history.
3. The alert is POSTed to the rule engine's gateway.
4. A Layer 1 rule turns the webhook into a NATS event on a known subject.
5. Your existing alert-routing rules (Slack, PagerDuty and so on) handle it like
   any other alert.

Live and historical alerts use the same subjects, so you keep one notification
system.

---

## 9. Where to Go Next

- How to run the history service, what it stores and its endpoints:
  [History](./vendor/services/docs/history.md)
- Why history works this way: [ADR 0010](./decisions/0010-history-service.md)
- The layer model: [Platform Layers](./platform-layers.md)
- Layer 1 alert patterns: [Automation](./automation.md)
- The platform's own readiness checks and metrics:
  [Health & Metrics](./health-metrics.md)
