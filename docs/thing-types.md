---
path: platform/manage/thing-types
nav_order: 20
---
# Thing Types

Thing Types are the **contract layer** of Stone-Age.io. A Thing Type describes
what a kind of participant does on the bus, as data: what it publishes, what it
subscribes to and what it answers.

A single IP camera is a **Thing**. The description "an IP camera publishes
motion events, answers snapshot requests and accepts PTZ commands" is its
**Thing Type**.

Thing Types describe subjects. They do not describe payload shape, and they do
not set NATS permissions (§5). For how to shape a subject and a payload, see
[Message Design](./concepts/message-design.md).

---

## 1. The Contract / Instance Model

Every Thing has two parts:

- **The Thing** is one device, service, application or agent. It has a unique
  code, a location, credentials and metadata. It is in the `things`
  collection.
- **Its Thing Type** is the contract for that kind of thing. It is in the
  `thing_types` collection.

The Thing Type says "things of this kind publish motion events, answer snapshot
requests and accept PTZ commands." The Thing says "I am CA-9KD-4PX, in
warehouse-a, of type ip_camera." Together they give the exact subjects
CA-9KD-4PX uses on NATS.

Many Things share one contract. A Thing does not declare its own behavior. It
points to the contract.

---

## 2. The Two Collections

### `thing_types`

The contract record for a kind of participant.

| Field | Purpose |
|---|---|
| `code` | Identifier, for example `ip_camera`. Used in subject templates and as a stable reference. Must match `^[A-Za-z0-9][A-Za-z0-9_-]{0,62}$` ([Codes §2](./codes.md#2-what-a-code-may-contain)). **Frozen once set:** the update rule refuses any change. A type saved through the API without a code can be given one later, once. |
| `name`, `description` | Labels for people. |
| `prefix` | Optional, 1 to 4 capital letters (`^[A-Z]{1,4}$`), for example `CA`. The platform puts it at the start of every code it generates for a Thing of this type (`CA-9KD-4PX`). See [Codes §3](./codes.md#3-generated-codes). Unique in the organization, and never the same as a Location Type's prefix. You can change it, and the change applies to future codes only. |
| `subject_prefix` | A template such as `camera.{thing}`, stored as typed. If empty, consumers use `{thing_type_code}.{thing}`. |
| `operations` | Relations to `thing_type_operations`: the verbs this type declares. Optional: a type with none only categorizes. |
| `metadata_schema` | A JSON Schema for the inventory fields usually tracked in a Thing's `metadata`. The Thing form renders it (§7). It is a **form hint**: nothing validates `metadata` against it, a Thing may carry keys it does not list, and the form never blocks a save on it. It is not a message contract either, and nothing validates a payload against it. |

### `thing_type_operations`

Shared verbs. Each record is one thing a Thing Type can do on the bus.

| Field | Purpose |
|---|---|
| `name` | Operation identifier, lowercase snake_case, for example `motion`, `heartbeat`, `ptz`. |
| `capability` | One of `publish`, `subscribe`, `request`, `reply`, read from the Thing's side: `publish` is a subject the Thing sends on, and `subscribe` is one it listens on. |
| `subject_suffix` | Added after the Thing Type's `subject_prefix` to make the full subject. Stored as typed. It can use the same variables as the prefix (§3). |
| `description` | What the operation is for. |

An operation is unique by `(organization, name, capability)`. So one name can
exist for two capabilities. For example, a `heartbeat` publish operation and a
`heartbeat` subscribe operation are different verbs.

**Operations are shared across Thing Types.** One `heartbeat` publish operation
is usually linked from every Thing Type in the org that sends heartbeats:
cameras, gateways, sensors, VMS servers (§4).

The standard tenancy API rules scope both collections to the organization.

---

## 3. Subject Templates and Resolution

Prefixes and suffixes are stored as **literal template strings**. A
`subject_prefix` of `camera.{thing}` is stored with the braces.

### Reserved variables

A consumer joins the prefix and the operation's suffix, then resolves the whole
string for one Thing. So a variable works in either half. A suffix of
`cmd.{thing}.ack` resolves the same way as a prefix.

| Variable | Source |
|---|---|
| `{org}` | `things.organization.code` |
| `{location}` | `things.location.code` |
| `{thing}` | `things.code` |
| `{thing_type_code}` | `things.type.code` |

A variable with no value stays as literal text in the subject, so you can see
it is unresolved. An empty value would make an empty token: a subject that
looks valid and matches nothing.

- **Every Thing and Location has a code.** A record saved without one gets a
  [generated code](./codes.md#3-generated-codes). If an older record still has a blank
  code, the Publisher widget uses the record id for `{thing}`. That is a valid
  token but not a stable one.
- **An organization with no code leaves `{org}` literal.** The platform does
  not use the name, which can contain spaces and dots. Every new organization
  gets a code ([ADR 0002](./decisions/0002-organization-code-namespace.md)).
- **A Thing with no location leaves `{location}` literal.**

### Default prefix

When `subject_prefix` is empty, consumers use `{thing_type_code}.{thing}`
([ADR 0003](./decisions/0003-human-friendly-codes-and-default-subject.md)). Use
it unless you have a reason not to:

- **The type comes first**, so one stream filter captures every Thing of one
  kind.
- **There is no location**, because Things move. A Thing code is unique in its
  organization, and the organization is the NATS account, so the subject is
  unique without it.

### Choosing a prefix of your own

[Message Design §2](./concepts/message-design.md#2-identity-in-the-subject-facts-in-the-payload)
owns the rules for the shape of a subject: the four channels, who may use a
first token, and when a location belongs in it. For a Thing Type they come to
three choices:

| The Thing | Prefix | Operation suffix |
|---|---|---|
| Publishes for itself | Leave it blank | `evt.motion`, `telemetry.reading` |
| Is part of an application, which scopes by Thing | `kiosk.{thing}` | `evt.item.checkout` |
| Is part of an application, which scopes by site | `acc.{location}` | `evt.door.{thing}.tap` |

- **Start every suffix with a channel**: `evt`, `cmd`, `heartbeat` or
  `telemetry`. It must land in token 2, or the history service skips the
  message.
- **A type that sends telemetry needs `{thing}` in token 1.** The history
  service names each reading's Thing from token 1. With a prefix of
  `freezer.{location}`, two freezers at one site write to one series, and
  their readings mix.
- **The central process of an application gets a type of its own**,
  `{app}-server`, with the default prefix
  ([ADR 0011 rule 2](./decisions/0011-application-roots-and-managed-apps.md#2-the-central-process-of-an-application-is-app-server)).

The platform enforces only what an empty prefix resolves to and the
[character rules for codes](./codes.md#2-what-a-code-may-contain). It does not
check a prefix against these rules.

### A type is frozen once set

You can set `things.type` and `locations.type` once and never change them. A
generated code has its type's prefix, and the default subject starts with the
type's code. A type change would make the code wrong and move every subject the
device publishes on.

To fix a wrong type, delete and recreate the record. Do this before you
provision the device, because afterwards you must also reissue its NATS user,
Nebula host and printed label. Give the new record a new code, not the old
one's, or it takes over the old record's subjects and history.

A type that a Thing or Location uses cannot be deleted. The delete would leave
those records with no type, and a blank type can be set again.

### The platform resolver

The resolver is `ui/src/utils/subjectResolver.ts`, the only implementation in
the platform. UI widgets, the Publisher widget in particular, use it to resolve
templates for a Thing. Other consumers do not have to use it. Templates are
data, and any client can resolve them its own way.

### Resolution example

Given:

```
thing_type.code:            camera
thing_type.subject_prefix:  (empty, so the default {thing_type_code}.{thing})
operation.subject_suffix:   evt.motion
thing.code:                 CA-9KD-4PX
```

The subject is `camera.CA-9KD-4PX.evt.motion`. `camera.*.evt.motion` gives
every camera's motion events. `camera.*.evt.>` gives every camera event and is
a filter for a `CAMERA` JetStream stream.

---

## 4. Why Operations Are Shared

Many Thing Types link the same operation. No Thing Type owns it.

Almost every kind of participant sends a `heartbeat`: cameras, gateways,
sensors, VMS servers, AI agents, badge readers. The contract is the same each
time: the suffix is `heartbeat`, the payload is a liveness message, and the
capability is `publish`. So the organization has one `heartbeat` operation
record, linked from every Thing Type that sends one.

- **One definition** for the whole deployment, with no drift between types.
- **Rules can be general.** A rule for "anything that sends a heartbeat" works
  because the operation is the same record everywhere.
- **Thing Types are built from parts.** A new Thing Type is mostly a list of
  existing operations, plus any new ones.

A shared operation's `subject_suffix` must suit every type that links it. A
shared `heartbeat` has the suffix `heartbeat` everywhere. If a type needs
something different, create a separate operation with its own name.

Deleting a Thing Type does not delete its operations. They may still be linked
from other types. An operation with no links stays until someone deletes it.

The server refuses to delete an operation while a Thing Type links it. Remove it
from each type first.

---

## 5. Relationship to NATS Roles

Thing Types do **not** produce NATS permissions. An Owner or Admin writes those
by hand on a NATS role or user. See
[NATS Roles and Permissions](./nats-permissions.md).

---

## 6. A Complete Example

### Shared operations

Records in `thing_type_operations`:

```
name:              heartbeat
capability:        publish
subject_suffix:    heartbeat
description:       Generic liveness heartbeat.

name:              status
capability:        publish
subject_suffix:    evt.status
description:       Online/offline + status message.
```

### Camera-specific operations

```
name:              motion
capability:        publish
subject_suffix:    evt.motion

name:              snapshot_request
capability:        request
subject_suffix:    cmd.snapshot

name:              snapshot_reply
capability:        reply
subject_suffix:    cmd.snapshot

name:              ptz
capability:        subscribe
subject_suffix:    cmd.ptz
```

`snapshot_request` and `snapshot_reply` are two operations with the same
suffix. A Thing Type that *offers* snapshots links `snapshot_reply`. A Thing
Type that *asks for* them links `snapshot_request`.

**Every operation resolves in the Thing's own subjects.** The capability is
read from the device's side, and the subject comes from that Thing's prefix and
code. So `snapshot_reply` on the camera resolves to
`camera.CA-9KD-4PX.cmd.snapshot`, where the camera answers. `snapshot_request`
on a gateway resolves to `gateway.GW-1.cmd.snapshot`, where the gateway sends a
request and a service that subscribes to `gateway.*.cmd.snapshot` answers. The
two do not meet.

A `request` operation therefore describes a Thing that asks a service for
something on its own subject. To call *another* Thing, a client sends a request
to that Thing's `reply` subject. The caller needs no operation for this, only a
NATS role that allows the publish.

### The Thing Type record

```
code:              ip_camera
name:              IP Camera
description:       Network camera with motion detection and PTZ
prefix:            CA
subject_prefix:    camera.{thing}
operations:        [heartbeat, status, motion, snapshot_reply, ptz]
```

### Resolved subjects for one camera

The Thing was saved without a code, so it got `CA-9KD-4PX`. Its type is
`ip_camera`.

| Operation | Capability | Resolved Subject |
|---|---|---|
| `heartbeat` | publish | `camera.CA-9KD-4PX.heartbeat` |
| `status` | publish | `camera.CA-9KD-4PX.evt.status` |
| `motion` | publish | `camera.CA-9KD-4PX.evt.motion` |
| `snapshot_reply` | reply | `camera.CA-9KD-4PX.cmd.snapshot` |
| `ptz` | subscribe | `camera.CA-9KD-4PX.cmd.ptz` |

If you move this camera to another building, none of these subjects change.

::: note A subject is fixed while Things use it
An edit to `subject_prefix` would change the subjects of every Thing of that
type at once, and any stream, rule, permission or subscriber written against
the old prefix would stop matching. So the server refuses a change to the
prefix while any Thing uses the type, with a `400` that gives the count. A
Thing's own type is frozen too, so for a new subject layout, create a new Thing
Type ([ADR 0003](./decisions/0003-human-friendly-codes-and-default-subject.md#the-sharp-edge)).

An operation's `subject_suffix` is the other half of the subject, so it is fixed
in the same way: the server refuses a change while any Thing uses a type that
links the operation. Create a new operation for the new subject. An operation
that a Thing Type links cannot be deleted: remove it from the type first.
:::

---

## 7. Using Thing Types in the UI

Both collections are in the **Types** menu in the sidebar, with Location Types.
Only Owners and Admins see that menu
([Platform Entities §4](./platform-ui-entities.md#4-types)). Members and viewers
use Thing Types through the Thing form and the Publisher widget.

![The Thing Type form: the subject prefix, the selected operations and the subjects they give](https://raw.githubusercontent.com/stone-age-io/platform/main/docs/images/thing-type.png)

- **Thing Types:** list and edit Thing Types. The form has name, description,
  code (required here, because the default subject starts with it), code prefix (uppercased as you type), subject prefix, an operations
  multi-select with a quick-add dialog for new operations, and the inventory
  schema (`metadata_schema`). **"Infer from sample"** takes one example record
  and makes a typed field from each key, for you to review. On the Thing form,
  the schema's fields come first and an **Other fields** list below them holds
  any key the schema does not name. Required fields are marked and ranges are
  shown, but neither stops a save.
- **Thing Operations:** list and edit the shared operations. The form enforces
  the `^[a-z0-9_]+$` name pattern and requires `capability` and
  `subject_suffix`.

### Publisher widget integration

The dashboard `publisher` widget can bind to a **Thing and an operation**. When
bound:

- **The subject resolves** from the Thing (org, location, thing,
  thing_type_code), the Thing Type's prefix and the operation's suffix. It is
  shown read-only.
- **The payload is free text.**

With no binding, the widget has free-text subject and payload inputs.

The Publisher widget is the direct consumer of Thing Types. You do not need to
type `camera.CA-9KD-4PX.evt.motion` by hand.

---

## 8. What Thing Types Don't Describe

Thing Types describe the **subject contract** between a Thing and the bus.
They do not describe platform behavior, runtime configuration or business
logic.

These do not belong in a Thing Type or its operations:

- **State machines or lifecycles** (alarm status, presence, sessions): use NATS
  KV and rule-router rules.
- **Rate limits, priorities, throttles:** use NATS account limits, the NATS
  role, or a rule's `throttle`. Account limits are a Platform Operator setting.
- **Enabled / disabled flags:** put them on the Thing as runtime state.
- **Ownership, cost center, environment tags:** put them in the Thing's
  metadata.
- **Alert thresholds, notification routing:** use rules.
- **Retention and history:** use the stream's `max_age` and the history
  stores' retention ([Observability](./observability.md)).
- **Inheritance or composition of types:** types are flat. Share behavior
  through shared operations.

For a proposed new field, ask: *does it describe the contract between a Thing
and the bus, or platform behavior around it?* Contract fields such as
`content_type` or `qos` belong here. Everything else already has a place.

---

## 9. Where to Go Next

- [Codes](./codes.md): what a code may contain, and how one is generated
- [Message Design](./concepts/message-design.md): the shape of a subject and a payload
- [Architecture](./architecture.md): the Control Plane, the Data Plane and the digital twin
- [Authorization & Roles](./authorization.md): who can read and change a contract
- [Connectivity](./connectivity.md): NATS, where the resolved subjects go
- [Automation](./automation.md): rules that use the subjects Thing Types declare
