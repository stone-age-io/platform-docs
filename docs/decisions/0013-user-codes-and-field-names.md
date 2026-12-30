---
path: platform/reference/decisions/0013-user-codes-and-field-names
nav_order: 130
---
# ADR 0013: People Have Codes, and Applications Share Field Names

**Status:** Accepted, 2026-12-29. Implemented, 2026-12-30, and released in kit v0.5.0, kiosk v0.9.0, access control v0.11.1 and helpdesk v0.6.0.
**Date:** 2026-12-29

> This ADR is ecosystem-scoped, like [ADR 0008](./0008-application-namespace.md). It gives a person a code on the same rules as a Thing, and gives every application the same names for the same payload fields. The changes are in the kit, access control, the kiosk, the helpdesk and the platform's demo. The platform's schema does not change.
>
> It extends [ADR 0003](./0003-human-friendly-codes-and-default-subject.md) to people and adds field names to ADR 0008 rule 3.

---

## Context

A Thing and a Location are the same record in every application, because they
have a code. A person is not, and the applications also spell the same facts
in different ways.

**The same person has three names.**

| Application | Record | What an event calls the person |
|---|---|---|
| Kiosk | `users.code`, required and permanent | `user_code`, with the node's own `user_id` beside it |
| Access control | `cardholders.external_id`, optional and not unique | `user`: the cardholder's record id |
| Helpdesk | `users`, by email | Nothing |

So a rule cannot take a door event and act on the same person in the kiosk.
The door event holds an id that only access control's database knows.

**The kiosk's code is also a key.** While a worker's `badge` is blank, their
`code` scans as their badge. The code is in every event the kiosk publishes.
[ADR 0010 rule 7](./0010-history-service.md) says that an event never holds
something that grants access when it is replayed.

**An employee number is not a good code.** Both staff imports read the `code`
column as the employee number. The number belongs to payroll, which can change
it, and a contractor or a visitor has none.

**Field names differ.** All of these are in released versions:

- Access control uses camelCase (`updatedAt`, `lastSeen`, `thingType`). Every
  other application uses `snake_case`.
- `location` is a code from the Agent and access control, and free text in a
  helpdesk ticket. `thing` is a code in access control's webhook, and free
  text in a helpdesk ticket.
- Access control's `actor` is an operator's email, `badge:` and a record id,
  or a value that also turns up in `user`.
- Kiosk events carry record ids beside the codes. Each id belongs to one
  node's database, so no other reader can use it.

Nothing is in production yet, so this is the cheapest time to rename a
field.

## Decision

Six rules.

### 1. A person has a code, on the same rules as a Thing

The person's own record has `code`. Everything else refers to them as
`user_code`.

- **Generated when blank**, as `XXX-XXX`. A typed code is accepted if it
  follows the [character rules](../codes.md#2-what-a-code-may-contain).
- **Unique in the application, ignoring case.**
- **Never changed once set.** The ledger and stored events outlive the person's
  employment. For the same reason, deactivate a person who leaves. Do not
  delete them, or give their code to somebody else.
- **No user type and no prefix.** A Thing's prefix is a label for hardware
  (`CA-9KD-4PX`), and a Thing with no prefix also gets `XXX-XXX`. That is not a
  clash: the field name, `user_code` or `thing_code`, says which one it is, and
  nothing looks a code up in both.
- **In payloads and KV keys, not in message subjects.**

A shared card, such as a fire department's lockbox card, is a cardholder like
any other and gets a generated code.

### 2. An employee number is data beside the code

- **People:** `external_id`, optional, unique when set, and editable. It is a
  field and not metadata, because imports and payroll match on it.
- **Things and Locations:** a serial number or an asset tag goes in `metadata`.
  That needs no change.

Access control has the field, and the kiosk gains it. The helpdesk needs neither
this field nor a code: its requesters are matched by email, and none of its messages has to
name the same person in another application.

### 3. A code is never a credential

The kiosk stops accepting `code` as a badge: only `badge` scans. The kiosk and
access control refuse a badge or a card value that equals that person's own
code, so nobody brings the problem back by copying one into the other.

### 4. One application creates the code, and the others import it

Two applications that each generate a code give one person two codes, and a
code cannot be corrected later. So the first application that knows a person
creates the code, and the next one gets it from a CSV file.

- **Each application exports its people** with `code`, `external_id`, `name`
  and `email`. That file is the next application's import. It has no badge or
  card value: those are secrets, and two readers can report one card as two
  different values.
- **An import finds the existing person** by the first of `code`, `external_id`
  and `email` that is filled in. If two of them belong to different people, the
  row is an error.
- **An import never changes a code.** A new person with a blank `code` gets a
  generated one.

There is no code service and no shared people directory.

### 5. The platform holds no user code

Nothing in the platform would read the field, and most workers and cardholders
have no console login. Adding it later breaks nothing.

When a platform feature must say who did something, the code goes on
`memberships`, not on `users`: a user is one record across every organization.
The field then ships with that feature, and with a rule. Today's update rule
lets a person edit their own membership except for a list of fields, so a new
`code` would be theirs to change until it is on that list.

### 6. One name for each field

| Name | Holds | Use it for |
|---|---|---|
| `code`, `location` | Codes | The record that the message or KV value is about: the sender of a heartbeat or telemetry, or the record a KV key names |
| `thing_code`, `location_code`, `user_code`, `<kind>_code` | A code | Any other record. A word in front says which one, such as `original_checkout_user_code`. |
| `thing_note`, `location_note` | Free text | What a person typed |
| `external_id` | Another system's identifier | An employee number |
| `<kind>_id` | A record id | A record that has no code, such as a transaction. Never beside that record's code. |
| `actor` | A record id | The application's own operator who issued a command. Never a name or an email address. |

- **These names and `snake_case` apply to everything on the bus**: messages,
  replies and KV values, and to webhook bodies. A bucket that only one
  application reads is no exception, because a rule with no exceptions is
  easier to keep. An HTTP route that only an application's own console calls is
  outside it.
- **A list of codes is `<kind>_codes`.**
- **A command from a badge holder carries `user_code`, not `actor`.** The two
  never share a field.

`ts` and the names of other times stay as ADR 0008 rule 3 has them.

---

## What changes in each application

| Application | Change |
|---|---|
| **Kit** | `codes` gains the generator, moved from the platform's `hooks/codes.go`. The platform, access control and the kiosk use it, which meets the kit's three-program rule. Each one checks its own database for a duplicate. |
| **Kiosk: people** | Only `badge` scans. A blank `code` is generated. Workers gain `external_id`, in the import, in the new export and **in the timeclock CSV**, because payroll matches on the employee number and that file has only `user_code` today. |
| **Kiosk: messages** | Events lose `user_id` and `item_id`, which nothing reads, and keep `user_code` and `item_code`. `item_instance_id` stays: the controller uses it to pair a returned tool with its checkout. `instance.update` can no longer change a unit's `code`. |
| **Access control: people** | `cardholders.code`. `external_id` becomes unique when set. In the CSV, `code` means the code and no longer the employee number. A new export. |
| **Access control: policy** | The key `user.{id}` becomes `user.{user_code}`, with `code` in the value, and a credential's `user` becomes `user_code`. The controller then has the code when it decides. Every other field takes rule 6's names: `autoSchedule` becomes `auto_schedule_code`, `controller` becomes `controller_code`, and a group's `portals` becomes `portal_codes`. The names are defined in one Go package, which the ESP32 board's firmware also runs. |
| **Access control: messages** | A tap carries `user_code` when it knows the person, for a card and for a badge remote unlock, and `actor` when an operator opened the door. accessd stores the operator's name beside `actor` in its own event log, as it does for a cardholder. The status bucket, the health report, the events and the webhook use rule 6's names, so `controller` becomes `controller_code`, and the webhook's `location`, `thing` and `thingType` become `location_code`, `thing_code` and `thing_type`. |
| **Helpdesk** | The free-text `thing` and `location` become `thing_note` and `location_note`, the names of the ticket fields that store them. In the outbound event, `visit.location` becomes `location_note`, in envelope version 3. |
| **Platform demo** | The payload field `thing` becomes `code`, and `operator` becomes `user_code`. |
| **Agent, services, stone-esp32** | None found. |

**On upgrade:**

- **An existing cardholder's code is their `external_id`**, when it follows the
  character rules and nobody else has it. Otherwise it is generated. People
  loaded into both applications from one file then keep one code. A later
  change of employee number goes in `external_id` only.
- **A kiosk worker with no `badge` cannot scan until they get one.** The upgrade
  lists them. Copying the code into `badge` would keep their cards working, but
  anybody who reads the kiosk's events could copy those cards.
- **Old field names stop at once**, as in ADR 0008, because nothing is in
  production. accessd and its controllers are upgraded together.
- **A controller discards the policy it cached before the upgrade.** It keeps
  policy on disk, and the board keeps it in flash. Read with the new names, an
  old entry would lose fields such as the lock's type and relay, and fall back
  to defaults that can be wrong for the door. The cache gets a format version,
  and an entry from any other version is not loaded.

## Implementation order

1. **Kiosk badges (rule 3).** It depends on nothing else here.
2. **The generator in the kit**, and the platform using it, with no change in
   behavior.
3. **The rest of the kiosk.**
4. **Access control.**
5. **The helpdesk**, then the platform's demo and any rule that files tickets.

Each release that renames a field is a minor version with an entry in
[Upgrade Notes](../upgrade-notes.md).

## Consequences

### Good

- A rule can join a door event to a kiosk worker with one field.
- A contractor, a visitor and a shared card are all addressable.
- A changed employee number changes one field in each application, and no
  history.
- A reader who knows one application's payloads can read the others'.
- Stored events name nobody by email address.

### Costs we are accepting

- **Every consumer of access control's and the kiosk's messages changes once**:
  rules, dashboards, stream processors and webhook receivers.
- **Older stored events keep the old names.** A query over a long time reads
  both.

### Sharp edges

- **A controller on a different version from accessd denies everybody**, because
  it does not recognize the cardholders. That is the safe direction, but test a
  door after the upgrade.
- **The first start after the upgrade needs NATS.** Until the new policy
  arrives, the controller has no cached one to use.
- **Two applications that both generated a code for one person stay split.** The
  repair is to delete one record and import the person again, and that record's
  history keeps the old code. Import before you add people by hand in the
  second application.
- **A publisher that still sends the helpdesk `thing` or `location` gets no
  error.** The helpdesk ignores a field that it does not know, so the ticket
  opens without the note.

## What would make us revisit this

- **A platform feature that must say who did something.** Rule 5 says where the
  code goes.
- **A third application that keeps its own list of people.** Moving CSV files
  between three is where a shared directory would start to earn its place.
- **Hardware that needs a serial number before its organization is known.** That
  is a manufacturer's number, and it goes in `metadata`.

## Rejected alternatives

- **The employee number as the code.** Payroll can change it, and not everybody
  has one.
- **A user type and a prefix.** Each application already has roles, and a
  person's role changes.
- **One fixed prefix for every person, such as `U-`.** It would help only
  somebody who reads a code with no label beside it. Give your Thing Types a
  prefix instead, and every bare `XXX-XXX` is probably a person.
- **Adding `code` to the policy and leaving the rest in camelCase.** It is the
  safer change for a live site, but there is none. It would leave two styles
  and two ways to name a person, for good.
- **A small service that issues codes**, such as [hfid.org](https://app.hfid.org/).
  Codes are unique only within one organization, so each application can check
  its own database. A service would be one more thing to run, and it could not
  tell that two records are the same person.
- **Keeping both the id and the code in an event.** The id belongs to one
  database, and a reader that uses it breaks at the next kiosk.
- **`location_code` for a sender's own location too.** The Agent's `code` and
  `location` are in its [stable contract](../stability.md#the-agent).
