---
path: platform/manage/codes
nav_order: 15
---
# Codes

A **code** is the name that every system uses for one record. `CA-9KD-4PX` is
the same camera in a NATS subject, in a helpdesk ticket, on a dashboard and on
the label on its side.

**Ids for storage. Codes for addressing.** A PocketBase id belongs to one
database. Another application, a restored backup or a printed label cannot use
it. A code works in all of them.

This page owns the rules for codes. How codes go into subjects and payloads is
in [Message Design](./concepts/message-design.md).

---

## 1. What Has a Code

| Record | Code | Unique within | If you leave it blank |
|---|---|---|---|
| Organization | `acme-hvac` | The deployment | Made from the name ([ADR 0002](./decisions/0002-organization-code-namespace.md)) |
| Thing | `CA-9KD-4PX` | The organization | [Generated](#3-generated-codes) |
| Location | `RM-204` | The organization | [Generated](#3-generated-codes) |
| Thing Type, Location Type | `ip_camera` | The organization | Stays blank. The console's Thing Type form requires one, because the default subject starts with it. |

Applications give codes to their own records too, such as a kiosk's items and
an access group. People get codes in the applications that know them (§5).

**A code never changes once set.** Subjects, KV keys, stored events, printed
labels and other systems all use it, and nothing could update them all. A name
is different: change it when you like.

---

## 2. What a Code May Contain

`^[A-Za-z0-9][A-Za-z0-9_-]{0,62}$`: letters, digits, `-` and `_`, starting
with a letter or digit, up to 63 characters. This applies to `things.code`,
`locations.code`, `thing_types.code` and `location_types.code`.

Mixed case is allowed on purpose. These codes are the text stencilled on the
hardware (`DOOR-1`, `KC-DC1`, `GW-KC-01`), so lowercasing them would make the
label and the record disagree. An Organization code is different: the platform
makes it from a name and nobody types it on site, so it is lowercase only.

**Four words are never a code.** An Organization, Thing or Location can't
have the code `cmd`, `evt`, `heartbeat` or `telemetry`, in any case. They are
the channel names, and an application that serves several organizations tells
its two subject shapes apart by where the channel sits
([ADR 0011 rule 4](./decisions/0011-application-roots-and-managed-apps.md#4-a-code-is-never-a-channel-name)).
A generated code never is one. A code like `cmd-1` is fine. Thing Type and
Location Type codes are not affected.

**A code is stored as typed, but uniqueness ignores case.** `cam-1` and
`CAM-1` cannot both exist in one organization, and subjects use the stored
spelling exactly, because NATS is case-sensitive. A lookup a person makes can
ignore case, such as a code typed into a scanner (`code:lower = "{value:lower}"` in the
[Scanner widget](./dashboards.md)).

Each excluded character has a reason:

- **`.`** splits one subject token into two. The subject a publisher builds
  and the subject a subscriber expects stop matching, and messages stop
  arriving with no error.
- **`*` and `>`** are NATS wildcards. A code with one widens every permission
  pattern built from it, from one identity to every identity of that kind.
  This is the security case, because NATS permissions go into a signed JWT
  exactly as written.
- **A space** breaks the JetStream domain that a gateway's code becomes.
- **63 characters** is the RFC 1123 label limit, the strictest place a code is
  used.

A record with an older code that breaks these rules still works and can be
read, but cannot be saved until the code is fixed. `code` is frozen in the API
rules, so only a superuser can fix it, in the admin panel (`/_/`). Nothing
rewrites codes in bulk, because codes are on printed labels and in signed
subjects.

---

## 3. Generated Codes

A Thing or Location saved without a code gets one from the server
([ADR 0003](./decisions/0003-human-friendly-codes-and-default-subject.md)):

- **Shape:** `PFX-XXX-XXX` under the type's `prefix` (`CA-9KD-4PX`), or
  `XXX-XXX` when the type has no prefix or the record has no type.
- **Alphabet:** A to Z and 0 to 9, without `0 O 1 I 2 Z`, which people misread.
  Each three-character chunk has at least one letter and one digit, so a chunk
  never spells a word.
- **Random, not sequential.** A mistyped code then almost never matches
  anything, and a scanner says "not found". With sequential codes, a typo of
  `CAM-042` is `CAM-043`, a real device, and the tech opens the wrong record
  with no warning.
- **Unique across both collections.** A generated code never matches any Thing
  or Location code in the organization, with or without a prefix. For the same
  reason, Thing Type and Location Type prefixes are separate sets.

**The prefix is a label, not the type's code.** `CA` starts the codes of
cameras. `ip_camera` is the Thing Type's own code, and it starts their
subjects. You can change a prefix, and only future codes get the new one.

If the hardware already has a code, use it: `DOOR-1` on the door stays
`DOOR-1`. For a Location, use the name on the door or drawing (`RM-204`),
because people read location codes in subjects and paths. Generation is the
fallback.

---

## 4. What Does Not Go in a Code

| You have | Put it in | Why not the code |
|---|---|---|
| A serial number, an asset tag, another system's number | `metadata` | The other system can change or reuse it. The code can't follow. |
| The site or the room | The Thing's `location` | Things move. A wildcard also can't match [part of a code](./concepts/message-design.md#when-the-location-goes-in-the-subject). |
| The kind of device | The Thing Type | The type's prefix already shows it. |
| A card number, a PIN, a password | The application's own credential field | Codes are in events and on labels, where many people read them. **A code identifies. It never grants access.** |

A number printed on the hardware can be the code if nobody will ever renumber
it. If you are not sure, let the server generate the code and put the number in
`metadata`.

---

## 5. Codes for People

The platform gives people no code. Its users are console logins, and a user can
belong to several organizations. The applications that record what people do
hold them: the kiosk's workers and access control's cardholders.

[ADR 0013](./decisions/0013-user-codes-and-field-names.md) (accepted, not
implemented yet) gives people codes on the same rules as Things: generated when blank, and never
changed. An employee number is ordinary data beside the code.

::: note What the applications do today
In the kiosk, a worker's `code` is required and permanent, and it also works as
the worker's badge until you set a **Badge**. Set one for every worker. In
access control, `external_id` holds the employee number, and events name the
person by record id. ADR 0013 lists what changes.
:::

---

## 6. Where to Go Next

- Codes in subjects and payloads: [Message Design](./concepts/message-design.md)
- Printing a code on a label, and scanning it:
  [Platform Entities §5](./platform-ui-entities.md#5-codes-and-qr-labels)
- The subjects a Thing's code goes into: [Thing Types](./thing-types.md)
