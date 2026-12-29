---
path: platform/platform-ui-entities
nav_order: 60
---
# Platform Entities

This page describes the main records you manage: Organizations and their
members, Locations, Things and their types. [The Console](./console.md)
describes how the Stone Age Console shows and edits them.

These records are in the **Control Plane** (PocketBase). They are the source of
truth for identity, inventory and relationships. They decide what the **Data
Plane** carries: NATS subjects, KV buckets and Nebula certificates. See
[Architecture](./architecture.md).

---

## 1. Organizations & Memberships

Every record belongs to an Organization. A user can belong to several
Organizations.

### Organizations

- **Isolation:** each Organization has its own NATS Account and Nebula
  Certificate Authority.
- **Organization code:** a short slug such as `acme` or `northwind`. It is the
  **only globally unique identifier in the platform**. Every other code is
  unique only within its Organization.
  - If you do not supply one, the platform derives it from the name. A leading
    digit is valid (`816tech`).
  - The managed-org subject rewrite, sibling apps and external data joins all
    use it to name the tenant.
  - Every Organization has one: a create hook fills it in when you leave it
    blank (on other records a code is optional). **You cannot change it once
    set**. Creation refuses a
    code that is already in use and does not invent `acme-2`, because the code
    goes into signed account JWTs and printed labels.
  - It can't be a channel name: `cmd`, `evt`, `heartbeat` or `telemetry`. A
    name that derives to one, such as "Telemetry", needs an explicit code
    ([ADR 0011](./decisions/0011-application-roots-and-managed-apps.md#4-a-code-is-never-a-channel-name)).
  - See [ADR 0002](./decisions/0002-organization-code-namespace.md).
- **Ownership:** an Organization has an **Owner** field. The field grants
  nothing by itself: setting it gives that user an `owner` membership, and the
  membership role is the authority. The console offers **Leave Org** to every role but `owner`, though the API lets an owner leave too ([Authorization, footnote 13](./authorization.md#2-capability-matrix)). Only a **Platform Operator** can create, edit
  or delete the Organization record. The record holds the tenancy flags and
  drives NATS Account and Nebula CA provisioning. The platform refuses to delete
  an Organization until it is suspended and has no Things, Locations or Nebula
  hosts. See [Authorization §3](./authorization.md#3-cross-organization-identities).
- **Suspension:** a Platform Operator can clear an Organization's **Active**
  flag. This withdraws its NATS account, and every device, agent and browser in
  the tenant disconnects from the hub at once. Devices on a site's leaf node
  keep working locally
  ([Leaf Nodes §8.1](./leaf-nodes.md#81-what-reaches-a-site-and-when)). No
  credential is revoked, so everything reconnects
  when you set the flag again. Nebula is not affected, and the tenant can still
  sign in to the console and read its records. You cannot suspend the operator
  or system organizations. See [Authorization §3.1](./authorization.md#31-suspending-an-organization).
- **Invites:** Owners and Admins invite users by email. The invite contains a
  secure token for onboarding. An invite can offer any role except `owner`.

### Memberships

A Membership links a User to an Organization with one of five roles: `owner`,
`admin`, `member`, `viewer` or `dashboard`. What each can do is in
[Authorization §1](./authorization.md#1-the-five-tenant-roles), with the full
[capability matrix](./authorization.md#2-capability-matrix).

**The NATS identity is on the membership, not the user**, because a user can
belong to several organizations. Only an Owner or Admin can choose it (on the
member's detail page). Every role can read its own linked identity and clear
the link from Settings. What a login can do on the bus comes from that
identity's NATS role, which is set separately. Any role can rotate its own
credential unless it is suspended
([Authorization §4](./authorization.md#self-service-rotation)).

### Platform Operators and SuperUsers

Two roles sit outside any organization. A **Platform Operator**
(`users.is_operator`) creates, edits, suspends and deletes Organizations and
reads the audit log; use one for daily administration. A **SuperUser** is a
database service account that ignores API rules, for infrastructure work in the
admin UI (`/_/`). See
[Authorization §3](./authorization.md#3-cross-organization-identities).

### Permissions

PocketBase API rules are the only enforcement. The console hides what a role
cannot reach, but a hidden button is still a reachable endpoint for anyone with
a token. See [Authorization & Roles](./authorization.md).

---

## 2. Locations

Locations are the physical or logical hierarchy of your sites. They answer
*"Where is this thing?"*

### Concepts

- **Hierarchy:** Locations have parents and children, for example
  `Global > North America > Chicago > Warehouse A > Row 4`.
- **Location code:** an identifier such as `CHI-W-A`, unique within the
  Organization (ignoring case).
  - It must match `^[A-Za-z0-9][A-Za-z0-9_-]{0,62}$`: no dots, NATS wildcards
    or spaces, and it can't be a channel name such as `cmd`
    ([why](./thing-types.md#what-a-code-may-contain)).
  - Use the name already on the door or drawing (`RM-204`). A Location saved
    with no code gets a [generated one](./thing-types.md#generated-codes) under
    its type's prefix.
  - It names the Location's **digital twin** keys in NATS KV. Sibling apps use it
    to find a ticket or work order. It is the payload of the site's
    [QR label](#5-codes-and-qr-labels).
  - **You cannot change it once set**, because every twin key, label and
    external record that uses it would be orphaned. The Location's **type** is
    also frozen once set.
- **Path:** the server computes it on every save. It is the Location's code and
  the code of each ancestor, from the root down, with `/` between them and at
  both ends: `/KC/BD-3/RM-204/`.
  - The end slashes stop `/BD-3/` from matching inside `/BD-30/`.
  - "Everything under BD-3" is one filter: `location.path ~ '/BD-3/'` on Things
    and `path ~ '/BD-3/'` on Locations.
    [Long-term dashboards](observability.md#5-where-things-are-joining-against-the-inventory)
    filter by site this way.
  - `~` is SQL `LIKE`, so `_` in a code matches any one character. Both slashes
    are required, so this rarely matters.
  - Moving a Location rewrites its path and every path below it in the same
    save. The server refuses a move under the Location itself or one of its
    descendants.
  - Deleting a parent makes each child a root, with its subtree.
  - The server ignores a path sent by a client. The Location page shows the
    path. See [ADR 0004](decisions/0004-long-term-data-and-location-path.md).
- **Metadata:** a JSON field for site data such as time zone, contacts or local
  gateway IPs.

The console draws Locations on a map, one pin per site, and on floor plans
([The Console §2](./console.md#2-map-and-floor-plans)).

---

## 3. Things

A **Thing** is anything that produces or consumes data, or an asset you want to
record. A Thing is a PocketBase **auth record**. The same record is the
device's identity on the bus and the mesh. See
[Inventory-as-Identity](./architecture.md#31-inventory-as-identity).

The identity relations are optional. A Thing with neither is an asset-tracking
record and nothing more.

![A Thing in the console: type, code, location, metadata, its NATS and Nebula identities, and its subjects](https://raw.githubusercontent.com/stone-age-io/platform/main/docs/images/thing.png)

### Concepts

- **Identity:** Things are an auth collection, so a Thing can sign in to the
  PocketBase API to fetch its own configuration. If the password is lost, an
  Owner or Admin can set a new one in the **Authentication** card on the
  Thing's edit form. Type it and save. The platform shows a generated Thing
  password only once, at creation, and only to an Owner or Admin. A `member`
  who creates a Thing never sees its password.
- **Thing code:** the same character rules as the Location code. It is used in
  NATS subjects (for example `camera.CA-9KD-4PX`), as the join key for sibling
  apps, and as the payload of the device's [QR label](#5-codes-and-qr-labels).
  **You cannot change it once set.**
  - Leave it blank on the create form, and the server generates one under the
    Thing Type's prefix, such as `CA-9KD-4PX`.
  - To code a batch of devices, create the records, then print their labels
    from the list.
  - If a code is already stencilled on the hardware (`DOOR-1`), type that code.
  - See [Generated codes](./thing-types.md#generated-codes).
- **Type:** frozen once set. The code prefix and the default subject come from
  it. To fix a wrong type, delete and recreate the Thing, ideally before you
  provision it. See [A type is frozen once set](./thing-types.md#a-type-is-frozen-once-set).
- **Metadata:** device data that changes rarely, such as hardware revision,
  install date or calibration offsets.
- **Active:** an Owner/Admin switch that takes the device out of service and
  keeps its record and history. **Deactivation is a real decommission.** It
  ends the device's sessions, suspends its NATS identity and blocklists its
  Nebula certificate. The detail view shows a banner, and the list greys the
  row.
  - **Deactivate a Thing before you delete it.** A delete does not touch either
    identity, so the server refuses it while an identity is still active.
  - [Authorization §4.2](./authorization.md#42-taking-a-device-out-of-service)
    has the four effects, when each one applies, and what reactivation does.

### Infrastructure Binding

Binding puts an inventory record on the bus. It is **optional and
reversible**. The create form has three modes for each identity: `auto` (mint
a new one), `link` (attach an existing one) and `none`.
`POST /api/org/things` creates the Thing and both identities in one
transaction, so a device is never half-provisioned.

Each `auto` section has a **Key held by device** checkbox. With
it checked, the device makes its own private key, and the platform holds only
the public half. The identity shows **Waiting for the device** until the
device enrolls its key. The choice cannot change after create. See
[NATS Security §4](./concepts/nats-security.md#device-held-keys) and
[Overlay Network §2](./concepts/overlay.md#device-held-keys).

A Thing usually links to:

- **A Thing Type:** the contract that declares which subjects the Thing uses.
  See [Thing Types](./thing-types.md).
- **A NATS user:** so the device can publish telemetry. Its publish and
  subscribe permissions come from the `nats_roles` record on that NATS user,
  plus any per-user overrides. An Owner or Admin writes these. They do not come
  from the Thing Type. See [Thing Types §5](./thing-types.md#5-relationship-to-nats-roles).
- **A Nebula host:** for encrypted access to the device, such as maintenance or
  SSH.

Only an Owner or Admin can set `nats_user` or `nebula_host`. Otherwise a member
could point a Thing at a privileged identity, authenticate as the Thing, and
read credentials that are not theirs. A Thing a member creates stays
unprovisioned until an Owner or Admin links its identities. See
[Authorization §2](./authorization.md#2-capability-matrix).

A Thing's subjects are the inputs to your Layer 1 rules, so choose clean codes
and subject patterns early. The Thing Type declares the pattern once, and every
Thing of that type follows it.

---

## 4. Types

Types classify your inventory and locations.

- **Location Types** categorize Locations, for example `Campus`, `Building`, `Room`
  or `Cabinet`. They only classify.
- **Thing Types** are the platform's **contract layer**. A Thing Type declares
  a **subject prefix** (a template such as `camera.{thing}`, or blank for the
  default `{thing_type_code}.{thing}`) and a set of **operations**. See
  [Thing Types](./thing-types.md).
- **Thing Operations** are shared records, one per verb (publish, subscribe,
  request, reply), each with a subject suffix. One `heartbeat` operation is
  usually linked from every Thing Type that sends heartbeats.

Both kinds of type have an optional **code prefix** of 1 to 4 capital letters
(`CA`, `BLD`). The platform puts it at the start of every code it generates for
a record of that type. Thing prefixes and Location prefixes are separate sets
in an organization, so a generated Thing code never looks like a Location code.
A prefix change applies to future codes only.

All three are in the **Types** menu in the sidebar. **Only Owners and Admins
can create, edit and delete them**, and only they see the Types menu, because
the console has no read-only view of a type. Every role in the organization can
still *read* types through the API, because a member's Thing form and the
Publisher widget resolve subjects from them.

---

## 5. Codes and QR Labels

A Location or Thing with a **code** can carry a printed QR label.
[The Console §5](./console.md#5-printing-qr-labels) covers printing them.

- **The payload is the bare code**, for example `DOOR-1`. It is not a URL and
  not `org/kind/code`. Anyone can replace a sticker in a public corridor. With a
  URL payload, a forged label could send a person to any content. With a bare
  code, a forged label can at most open the wrong record in an app the person
  is already signed in to. A short code also prints larger and survives
  scratches better.
- **You scan inside an app.** The [Scanner widget](./dashboards.md) reads these
  labels. Sibling apps read the *same* label with their own scanners and open
  their own view of the record, such as a work-order history. Nothing opens the
  decoded string as a destination, and there is no resolver service.
- **The label shows only the Organization's own data.** The top line is the
  organization's **code** (or its name if it has no code), then the record's
  code and name. A Location label adds a **Site** marker. A Thing code is unique
  only within its organization, so `AHU-1` alone is ambiguous to a technician
  who services several customers. There is **no provider brand**, because that
  setting is per deployment and says nothing about who owns or services a
  device. There is no type, because the name already says what the thing is.

Codes are unique only within an Organization. A scanner looks up a code in all
organizations and, if there are several matches, asks you to pick one. See
[ADR 0002](./decisions/0002-organization-code-namespace.md).
