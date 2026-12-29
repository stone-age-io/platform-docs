---
path: platform/reference/decisions/0010-history-service-implementation
nav_order: 101
---
# ADR 0010: Implementation Notes

> The implementation log of [ADR 0010](./0010-history-service.md). The decision is there, and the rule and step numbers here refer to it.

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
| How does a panel count events? | `count_uniq(msg_id, _time)`. A redelivered event is stored twice with the same `msg_id` and time ([sharp edges](./0010-history-service.md#sharp-edges)). A twin record has no `msg_id`, and its time tells it apart. No event was redelivered during the run, so on the demo's data the count equalled `count()`. |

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
