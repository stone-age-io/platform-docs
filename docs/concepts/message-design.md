---
path: concepts/message-design
nav_order: 35
---
# Message Design

NATS carries bytes and never reads them. A
[Thing Type](../thing-types.md) describes subjects, not payloads, and nothing in
the platform checks a payload. So the shape of a message is a choice that each
publisher makes.

This page owns the rules for the shape of a subject and a payload. Follow
them, and a new device or application fits with the Agent, the rule engine,
the helpdesk, access control and the [kiosk](../vendor/kiosk/README.md). Most
rules name a component that follows them, so you can see a working example.

---

## 1. Choose the kind of message first

Each message says one of six things. The kind decides the transport.

| Kind | What it says | Transport | Example |
| :--- | :--- | :--- | :--- |
| **Event** | Something happened. | Publish, stored in a stream | An access decision at a door: `acc.hq.evt.door.lobby-main.tap` |
| **Command** | Do this now. | Core NATS publish. A one-way intake may be stored (§2). | A strike pulse: `acc.hq.cmd.door.lobby-main.grant` |
| **Request** | Answer me. | Request and reply | The Agent's health: `agents.gw-99.cmd.health` |
| **State** | This is true now. | A KV key, latest value wins | A reported temperature: key `thing.S01.temp` in `twin` |
| **Liveness** | I am alive. | Core NATS publish, not stored | The Agent's heartbeat: `agents.gw-99.heartbeat` |
| **Intent** | This must be true, also after a restart. | A record write, or a key in `twin_desired` | A setpoint, or an alarm area's arm state |

Three rules follow from the table:

- **A command does not go in KV.** A "reboot now" that stays in a bucket runs
  again at the next start. Send it as a message. See
  [The Digital Twin §2](../digital-twin.md#2-what-belongs-in-twin_desired-and-what-does-not).
- **Intent that must survive a restart is not a command.** Access control sends
  a door's posture override as a command, and a reboot clears it. It writes an
  area's arm state to a record instead, because a reboot must not disarm a
  building. Its protocol says so: there is no `cmd.arm` subject.
- **Keep liveness out of streams.** A stored heartbeat is noise, and an old
  heartbeat replayed after an outage is wrong. Store only the change from
  online to offline. Access control publishes one `evt.state` event for each
  change. The Agent's stream stores `agents.*.telemetry.>`, not `agents.>`, so
  its heartbeats stay out.

---

## 2. Identity in the subject, facts in the payload

The subject says **who** and **what kind**. The payload holds the facts.

- **The server checks subjects, never payloads.** NATS permissions are subject
  patterns ([NATS Security §5](./nats-security.md#5-permissions)). So the
  subject is the only part of a message that the server controls.
- **Read identity from the subject when it matters.** The helpdesk reads the
  tenant from the subject only, and it ignores an organization id in the
  payload. The import that delivers the message writes the organization code
  into the subject, so a customer cannot claim another customer's code.
- **A payload can repeat identity for convenience.** Each Agent payload carries
  `code`, `location` and `ts`, so a stored message makes sense alone. A
  consumer that makes a security decision still reads the subject.

### The subject grammar

```
{owner}.{scope}.{channel}.{rest}
```

| Part | What it is | Example |
| :--- | :--- | :--- |
| `{owner}` | One literal token: whoever defines the subjects under it | `camera`, `agents`, `acc` |
| `{scope}` | A code. A Thing's code, unless the application scopes by site. | `CA-9KD-4PX`, `gw-99`, `hq` |
| `{channel}` | The kind of message, from the table below | `evt` |
| `{rest}` | The owner's to define. It ends with what happened, or what to do. | `door.lobby-main.alarm` |

A Thing Type's default subject has this shape
([Thing Types §3](../thing-types.md#default-prefix)), and so does every
application's ([ADR 0008](../decisions/0008-application-namespace.md)). An
application's scope can be longer than one code, or empty, as the helpdesk's
is, but its length never changes. Only a scope of one code gives the
organization's history service the shape it reads.

| Channel | Kind (§1) | Stored |
| :--- | :--- | :--- |
| `evt` | Event | Yes |
| `telemetry` | Measurement | Yes |
| `cmd` | Command or request | No, except a one-way intake |
| `heartbeat` | Liveness | Never |

- **One filter selects one kind of message**, such as `acc.*.evt.>`. Give a
  stream `sensor.*.telemetry.>` and `sensor.*.evt.>`, never `sensor.>`.
- **Never store a request that expects an answer.** The stream sends its own
  acknowledgement to the requester, ahead of the real reply. A one-way intake
  is different: the helpdesk stores `helpdesk.cmd.tickets.create` in its own
  stream, because a ticket must survive a restart and no publisher waits for a
  reply.
- **The history service reads token 0 as the kind, token 1 as the code and
  token 2 as the channel.** It keeps `telemetry` in VictoriaMetrics and `evt`
  in VictoriaLogs, and it skips a subject with anything else in token 2
  ([Observability §4](../observability.md#4-what-is-kept-and-where)).
- **An application may add a channel of its own** for raw input, such as access
  control's `tap`, as long as no stream captures it.

### Who owns the first token

**A first token has exactly one owner**
([ADR 0011](../decisions/0011-application-roots-and-managed-apps.md)): a Thing
Type whose Things publish for themselves, or an application. A Thing Type
never takes a root that it does not own.

These are in use:

| First token | Owner |
| :--- | :--- |
| `agents` | The Agent |
| `acc` | Access control |
| `kiosk` | The kiosk |
| `helpdesk` | The helpdesk |
| `watchdog`, `history` | The services with those names |
| `owntracks` | The OwnTracks phone app, where you use it |
| A Thing Type's code, or the first token of its own prefix | That type's Things |

**Another vendor's application can have a root too.** An MQTT application
often fixes its own topics, so let it keep them:

1. **Choose a first token that nobody uses.** The same admin controls the
   Thing Types and the applications, and the platform does not check for a
   clash.
2. **Give its credential only that root**, such as `owntracks.{code}.>`. The
   server then enforces the ownership.
3. **Copy what you need into our shape with a rule.** The history service does
   not read the vendor's subjects, and no other application knows its fields.
   The phone rule in
   [ADR 0012](../decisions/0012-positions-and-tracking.md#3-a-phone-is-a-thing-and-runs-owntracks-over-mqtt)
   is an example.

There is no shared root such as `app.{app}.…`. It would move the code to token
2 and the channel to token 3.

### When the location goes in the subject

**Leave it out by default, because Things move.** If you move a trailer or a
loaner tablet, every subject with its location in it changes. Its history stays
under the old site, a subscriber that filters on the new site misses it, and
its NATS permissions still point at the old site. A device that knows its
position reports it in the payload. For the rest, long-term storage adds the
location from inventory when you query
([ADR 0004](../decisions/0004-long-term-data-and-location-path.md)).

**Put it in when a permission must stop at one site.** Subscriptions and
streams can filter on data instead. Permissions can't, because NATS authorizes
on subjects and never reads payloads. Access control uses `acc.{location}` for
this reason: a controller's role can be `acc.hq.>`.

- **The location is then the scope, and the Thing goes after the channel**:
  `acc.hq.evt.door.lobby-main.tap`. A prefix of `acc.{location}.{thing}` would
  put the Thing in token 2, where the channel belongs.
- **Do this for events and commands, not for telemetry.** The history service
  labels a reading with token 1. Two freezers that publish
  `freezer.hq.telemetry.…` write to one series, and their readings mix. Use
  `freezer.{thing}`.

**You cannot wildcard part of a code.** A `*` matches exactly one whole token.
If the site is inside the code (`WHA-CAM-042`), `camera.WHA-*.>` is literal
text, not a pattern. There is also no negation: no pattern says "every camera
except this one".

---

## 3. Refer to things by code

**Ids for storage. Codes for addressing.** A record id belongs to one database.
A code, such as `TP-4KD-7PX` or `BLDG-C`, is the same in every system and never
changes. [Codes](../codes.md) has the rules for what one may contain and how it
is generated.

- **Use codes in subjects, payloads and KV keys.** The helpdesk takes
  `thing_code` and `location_code` in a ticket event. The kiosk names a worker
  by `user_code`.
- **Use an id only for a record that has no code,** such as a transaction.
- **A person goes in the payload, not in the subject.** Devices and
  applications publish. People are what the message is about.

---

## 4. Payload format

Use a **JSON object** at the root. The rule engine reads fields by name, such
as `{temp}` or `{device.zone}`, so an object is the easiest shape for every
consumer.

This is an Agent telemetry message, shortened:

```json
{
  "code": "gw-99",
  "location": "hq",
  "cpu_usage_percent": 15.2,
  "memory_free_gb": 8.5,
  "ts": "2026-10-24T14:02:11Z"
}
```

| Convention | Example | Who does it |
| :--- | :--- | :--- |
| **Time as an RFC 3339 string in UTC, named `ts`** | `"ts": "2026-10-24T14:02:11Z"` | The Agent, access control, the helpdesk and kiosk |
| **The unit in the field name** | `cpu_usage_percent`, `memory_free_gb` | The Agent |
| **Numbers as JSON numbers** | `"temp": 21.5`, not `"21.5"` | The Agent |
| **Fixed strings for states and reasons** | `"reason": "deny_schedule_closed"` | Access control |
| **No `null`.** Leave out an empty optional field. | No `assignee` key when nobody is assigned | The helpdesk |
| **Ignore fields that you do not know** | A consumer skips an unknown key | The helpdesk |

- **`ts` is when the thing happened,** as the producer saw it. A device clock
  can be wrong. JetStream also records when it stored each message. Every
  event, heartbeat and telemetry payload carries `ts`. A command or a reply
  may.
- **Any other time has a domain name,** such as `completed_at`,
  `recorded_at` or `punched_at`. Never use a generic name such as
  `occurred_at`, `timestamp` or `time`: a time that needs no specific name is
  `ts` ([ADR 0008](../decisions/0008-application-namespace.md) rule 3).
- **A fixed string is a public contract.** Access control's reason codes flow
  into events, dashboards and reports. A renamed value breaks each consumer
  that matches on it.
- **A rule that writes JSON must quote optional fields.** A missing field
  becomes an empty string, so `"card": {card}` gives invalid JSON. Write
  `"card": "{card}"`.

### Name the same fact the same way

A rule that joins two applications can then copy a field without translating
it.

| Name | Holds | Use it for |
| :--- | :--- | :--- |
| `code`, `location` | Codes | The record that the message is about: the sender of a heartbeat or telemetry, or the record a KV key names |
| `thing_code`, `location_code`, `user_code` | A code | Any other Thing, Location or person. A word in front says which one, such as `original_checkout_user_code`. |
| `<kind>_code` | A code | Any other record that has one, such as `item_code`. A list is `<kind>_codes`. |
| `thing_note`, `location_note` | Free text | What a person typed |
| `<kind>_id` | A record id | A record that has no code, such as `transaction_id` |
| `actor` | A record id | The application's operator who issued a command. Never a name or an email address. |
| `ts` | A time | When it happened |

Use `snake_case` for every field.

::: note Not every application follows this table yet
Use it for anything new. [ADR 0013](../decisions/0013-user-codes-and-field-names.md)
(accepted, not implemented yet) lists the fields that change. Until then, read each application's
own protocol document. The two differences that matter most in a rule:

- **Access control** names a person in `user`, with a record id, and uses
  camelCase in its KV values.
- **The helpdesk** takes free text in `thing` and `location`. They are codes
  in the Agent's and access control's messages.
:::

### Leave out what readers must not see

Each user with subscribe permission on a subject reads every message on it.
Access control's health reply leaves out recent door decisions for this
reason: each decision holds the raw credential value. Do not put a secret, a
credential or personal data in a payload unless every reader may see it.

An event lasts longer than its message. The organization's history service
keeps events for months, and anyone who may read events reads them all
([ADR 0010](../decisions/0010-history-service.md) rule 7):

| Data | Rule |
| :--- | :--- |
| **A secret:** anything that grants access when someone replays it. A card or credential value, a password, a token, a seed. | Never in an event. |
| **About a person:** a name, an email address, a phone number, the address of a personal device, free text written by or about someone. | Only by reference, as a code or an id. The application that owns the person gives the name when someone reads the event. |
| **About a thing:** readings, states, reasons, codes. | Kept. |

- **The producer leaves the field out.** The history service's `DROP_FIELDS`
  is only a backstop. It removes fields by name, at any depth, and its default
  is `cred`.
- **Give free text a name that no code uses,** such as `note`. `DROP_FIELDS`
  matches a name, not a meaning, so a free-text `reason` and a reason code are
  dropped together.

---

## 5. Version the contract

The helpdesk puts the name and version of its contract in each event:

```json
{
  "schema": "helpdesk.event",
  "version": 2,
  "event_type": "ticket.status_changed",
  "ts": "2026-07-15T14:02:11Z",
  "change": { "field": "status", "from": "open", "to": "in_progress" }
}
```

- **Add a field at any time.** Consumers ignore fields that they do not know
  (§4).
- **Change the version to rename or remove a field, or to change its
  meaning.** Old consumers then know that they cannot read the message.
- **Leave room in the subject.** The helpdesk's intake subject ends in a verb,
  `tickets.create`. The `comment` and `resolve` verbs can come later with no
  change to existing subjects.

---

## 6. Make each consumer safe to run twice

JetStream delivers **at least once** ([Persistence §2](./persistence.md#acknowledgements-and-redelivery)).
Each consumer must handle a second copy of a message. The components use four
methods:

| Method | How it works | Who does it |
| :--- | :--- | :--- |
| **A key from the producer** | The producer sets a stable `dedupe_key`. While a ticket with that key is open, a repeat adds to a count and opens no new ticket. | The helpdesk |
| **A `Nats-Msg-Id` header** | The stream stores each message ID once in its duplicate window. | Every event from the helpdesk, access control and kiosk, and the [rule engine's publishes](../vendor/rule-router/docs/11-configuration.md#duplicate-publishes) from a JetStream trigger |
| **The stream sequence** | The consumer stores the message's sequence number with the result, under a unique index. It skips a sequence that it already stored. | Access control's audit consumer |
| **A write of the end state** | The consumer writes "disarmed", not "change the arm state". A second write changes nothing. | Access control's disarm consumer |

**Set `Nats-Msg-Id` on every publish to a stream**, whatever else the consumer
does ([ADR 0008](../decisions/0008-application-namespace.md)). It costs one
header, and it stops a producer's retry at the stream. A consumer that also
removes duplicates itself keeps doing so, because the stream remembers message
IDs only for its duplicate window. The helpdesk, access control, kiosk and the
rule engine set it.

Prefer messages that state a value ("set to 21") over messages that state a
change ("add 1" or "toggle"). A repeated value is harmless. A repeated change
is a bug.

---

## 7. Handle bad messages

| Problem | What to do | Who does it |
| :--- | :--- | :--- |
| The message is malformed, such as invalid JSON or a missing required field | Log it and acknowledge it. Redelivery cannot repair it. | The helpdesk |
| A dependency failed for a short time, such as the database | Do not acknowledge it, so the server delivers it again. | The helpdesk |
| The message fails each time | Wait longer before each retry, then stop. Access control stops after nine deliveries. The message stays in the stream. | Access control |
| The body is not JSON | Keep the raw text, such as `{"raw": "<body>"}`, so nothing is lost. | Access control |
| Data is missing, such as an unknown credential | Fail safe. Access control denies. | Access control |

::: warning A message that fails each time can block a consumer
If a consumer never acknowledges a bad message and never stops the retries, it
delivers that message again and again. It fills the log and can delay the
messages behind it. Set a maximum number of deliveries on the consumer.
:::

---

## 8. Write the contract down

The platform stores subjects in a Thing Type, but it stores no payload shape.
So write the payload contract in a document, next to the code that publishes
it. The [helpdesk protocol](../vendor/helpdesk/docs/protocol.md), the
[access control protocol](../vendor/access-control/docs/protocol.md) and the
[kiosk protocol](../vendor/kiosk/docs/protocol.md) are examples. Each one has a table of subject, direction, transport and body.

Before you publish a new kind of message, check these:

- [ ] I chose the kind: event, command, request, state, liveness or intent (§1).
- [ ] The first token is mine, or my Thing Type's (§2).
- [ ] The subject holds the identity, then a channel (`evt`, `cmd`,
      `heartbeat` or `telemetry`), and ends with the verb (§2).
- [ ] The subject and payload use codes, not database ids (§3).
- [ ] The fields have the standard names, in `snake_case` (§4).
- [ ] The payload is a JSON object. An event, heartbeat or telemetry payload
      has an RFC 3339 UTC `ts`, and every other time has a domain name (§4).
- [ ] The payload holds nothing that a subscriber must not see (§4).
- [ ] The contract has a name and a version, or a plan for one (§5).
- [ ] A second copy of the message does no harm, and a publish to a stream
      sets `Nats-Msg-Id` (§6).
- [ ] A malformed message is acknowledged and logged, not retried forever (§7).
- [ ] The contract is written down (§8).

---

## 9. Where to Go Next

- What a code may contain, and how one is generated: [Codes](../codes.md)
- Subjects, wildcards and request and reply: [Messaging](./messaging.md)
- Streams, consumers and KV: [Persistence](./persistence.md)
- The subjects a Thing Type declares: [Thing Types](../thing-types.md)
- Rules that read and write payloads: [Automation](../automation.md)
- Three full contracts: [Helpdesk protocol](../vendor/helpdesk/docs/protocol.md),
  [Access control protocol](../vendor/access-control/docs/protocol.md),
  [Kiosk protocol](../vendor/kiosk/docs/protocol.md)
