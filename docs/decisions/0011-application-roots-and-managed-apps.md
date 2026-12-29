---
path: platform/reference/decisions/0011-application-roots-and-managed-apps
nav_order: 110
---
# ADR 0011: One Owner per Root Token, Server Names, and Managed Applications

**Status:** Accepted, 2026-12-19. Implemented, 2026-12-19, and released in platform v0.28.0, helpdesk v0.4.0, access control v0.6.0 and kiosk v0.4.0.
**Date:** 2026-12-19

> This ADR is ecosystem-scoped, like [ADR 0008](./0008-application-namespace.md). It decides who may use a subject's first token, what the central process of an application is called, and how an application that serves several organizations reads its subjects. It adds one validation to the platform and one setting to the helpdesk, and renames three Thing Types.
>
> It replaces the helpdesk sentence of ADR 0008 rule 1 and the "demo keeps its `app.` root" note in [ADR 0003, As implemented](./0003-human-friendly-codes-and-default-subject.md). [What this changes](#what-this-changes) lists each part.

---

## Context

Token 0 of a subject is read two ways. A Thing Type's code is token 0 of its
Things' default subject (`temp-probe.TP-1.telemetry`, ADR 0003 rule 5). An
application's literal token is token 0 of everything it publishes
(`acc.…`, `kiosk.…`, `helpdesk.…`, ADR 0008 rule 1). The two share one list
of names, and the platform checks neither against the other.

Three things showed the gap.

- **The `app.` root.** The contracts gave three central processes a prefix
  under `app.`: `app.acc.{thing}` for accessd, `app.kiosk.{thing}` for the
  kiosk controller and `app.helpdesk.{thing}` for the helpdesk. None of them
  publishes under its own prefix, so the prefix was only a label. It was
  there to keep the process out of its application's tree. An `app.{app}.…`
  root on a subject that is published moves the code to token 2 and the
  channel to token 3, and the history service skips every such message
  ([Thing Types](../thing-types.md#subject-layout-past-the-default-is-guidance)).
  The kiosk controller moved to the default prefix on 2026-12-19.
- **The default prefix can land in the wrong tree.** The default for the
  `helpdesk` type is `helpdesk.{thing}`. Token 1 of `helpdesk.…` is a
  managed organization's code, so a helpdesk Thing `HD-01` reads as an
  organization. `kiosk.{thing}` for the kiosk controller has the same
  problem: it is the kiosk nodes' tree.
- **"Controller" names two different things.** `access-controller` is a door
  controller on a wall. `kiosk-controller` is the software that aggregates the
  kiosk fleet.

The helpdesk also has two subject shapes. A tenant publishes
`helpdesk.cmd.tickets.create`. The managed-organization import rewrites
`helpdesk.>` to `helpdesk.{org}.>`, so the operator account receives
`helpdesk.{org}.cmd.tickets.create`. ADR 0008 rule 1 allows this by letting
the helpdesk's scope count differ between accounts. The helpdesk reads only
the scoped shape, so it cannot run in one account on its own, and the
operator's own staff cannot file a ticket over NATS: their unscoped subject is
refused as unparseable.

## Decision

Four rules.

### 1. Token 0 has exactly one owner

The owner of a token-0 name is one of two things:

- **A Thing Type whose Things publish for themselves.** Its Things use
  `{type}.{code}.…`, the default subject.
- **An application, which defines the grammar under its token.** ADR 0008
  rule 1 applies under it.

They may be the same thing, when an application's Things are its scope:
the `watchdog` and `history` types, whose Things are the service instances,
and `tool-kiosk`, whose prefix `kiosk.{thing}` puts each node at token 1 of
the kiosk tree.

**A Thing Type never takes a root it does not own.** A type whose Things do
not publish under their own prefix, such as an application's central process,
gets its own code and the default prefix.

There is no `app.` root and no shared `app` Thing Type. A type is where the
default role, the metadata schema and the operations live, and the central
processes differ in all three.

### 2. The central process of an application is `{app}-server`

When an application has other Thing Types, its central process's type is
`{app}-server`, with the default prefix. `{app}` is the application's name,
not necessarily its subject token.

| Before | After | Prefix |
|---|---|---|
| `accessd` | `access-server` | `access-server.{thing}` |
| `kiosk-controller` | `kiosk-server` | `kiosk-server.{thing}` |
| `helpdesk` | `helpdesk-server` | `helpdesk-server.{thing}` |

- **Device types are named for what they are**: `access-controller`,
  `tool-kiosk`, `timeclock-terminal`. They do not change.
- **A single-process application keeps code = root.** `watchdog` and
  `history` have no other Thing Types, and their Things are their scope.
- **Binaries and config keys do not change.** accessd is still `accessd`, and
  `accessd.code` still names its Thing. Only the Thing Type's code changes.

### 3. A managed application reads both shapes, with no mode setting

A **managed application** serves several organizations: its server runs in
the operator account, and the managed-organization export brings in what
tenants publish. The helpdesk is the only one today.

- **Clients publish the relative subject, in every account.** For the
  helpdesk that is `helpdesk.cmd.tickets.create`, as ADR 0008 rule 1 gives it
  inside a tenant account. A client never puts an organization code in a
  subject, and never knows whether the server is managed.
- **The import delivers `{app}.{org}.…` at the operator**, as now. The
  organization code is in the operator-signed account JWT, so a tenant cannot
  forge it.
- **The server reads both shapes:**

  | Subject | Organization |
  |---|---|
  | `{app}.{scope}.{channel}.…` (relative) | The server's own, from its required `org_code` setting |
  | `{app}.{org}.{scope}.{channel}.…` | `{org}`, delivered by the import |

  The application's scope count is fixed (ADR 0008 rule 1), so the position
  of the channel token tells the two apart. For the helpdesk, whose scope
  count is zero, a subject is relative when token 1 is `cmd`.
- **The server knows nothing about the export.** It sets no mode and does not
  detect one. Run alone in one account, nothing is imported and every subject
  is relative. Run at the operator, the import adds the scoped shape, and the
  operator's own staff still publish the relative one.
- **A relative subject is filed exactly as a scoped one with `org_code` in
  it.** For the helpdesk that means the same match against `customers.code`,
  ignoring case, and the same warn-and-ack path for an unknown code. The
  server's own organization is a row in `customers` like any tenant.
- **In the operator account, roles keep the scoped shape for the import.** A
  local client allowed to publish `helpdesk.*.cmd.>` could file a ticket as
  any tenant. Clients in the operator account get the relative form only,
  such as publish `helpdesk.cmd.tickets.>`.

The managed-organization export stays one subject, `nats.managed_export_subject`.
When a second managed application exists, the setting becomes a list of
roots, each mapped `{root}.>` to `{root}.{org}.>`. Nothing is built for that
now.

### 4. A code is never a channel name

The platform refuses `cmd`, `evt`, `heartbeat` and `telemetry`, ignoring case,
as the code of an organization, a Thing or a Location.

Rule 3 tells the two shapes apart by the channel's position. An organization
code `cmd` would make `helpdesk.cmd.cmd.tickets.create` read both ways. For an
application with scope tokens, a scope code that is a channel name would do
the same. The four names are ADR 0008 rule 2's list, so they are the same
words everywhere.

## What this changes

| Document or code | Change |
|---|---|
| ADR 0008 rule 1 | The sentence "The helpdesk has no scope inside a tenant account, and at the hub the organization code is its scope" is replaced by rule 3 here. The grammar's two lines stand. |
| ADR 0003, As implemented | "The demo keeps its `app.` root" is superseded by rule 1. It is already amended for the seed. |
| [Thing Types](../thing-types.md) | The paragraph on when `app.` is acceptable becomes rule 1 and rule 2. |
| Platform | `organizations`, `things` and `locations` refuse the four channel names as codes (rule 4). |
| Helpdesk | Required `org_code`, both shapes on the intake consumer and stream, the contract type renamed `helpdesk-server`, and the protocol and configuration docs. |
| Access control | The contract type renamed `access-server`. |
| Kiosk | The contract type renamed `kiosk-server`. |
| Platform demo seed | `kiosk-controller` renamed `kiosk-server`. |
| [Decisions](../decisions.md) | This ADR is listed. |

## Implementation order

1. **The platform validation (rule 4).** The create hooks refuse the four
   names. A migration lists any organization, Thing or Location that already
   has one, and warns. *(Amended 2026-12-19, before it was built: this step
   first had the migration refuse to run, as the code backfill in ADR 0002
   did. A code is frozen, and an organization's code can never change, so a
   refusal would stop a deployment nobody could repair. A Thing or Location
   can be recreated with another code.)*
2. **The helpdesk (rule 3).**
   - `org_code` is required whenever NATS is on; startup refuses without it.
     *(As built: `nats.org_code`, `HELPDESK_NATS_ORG_CODE`, beside the
     helpdesk's other NATS settings. Helpdesk 49825b4.)*
   - The intake stream and consumer take `helpdesk.cmd.tickets.>` beside
     `helpdesk.*.cmd.tickets.>`. A JetStream consumer has taken several filter
     subjects since nats-server 2.10.
   - A test files one relative and one scoped ticket and checks each customer.
   - The contract renames the type and documents the operator-side role.
3. **The renames (rule 2)** in the three contracts and the platform's demo
   seed.
4. **The docs:** the amendments above and the decisions list.

### Moving an existing Thing to a renamed type

A Thing's type is frozen once set ([ADR 0003 rule 4](./0003-human-friendly-codes-and-default-subject.md#4-a-records-type-is-frozen-once-set)),
so a renamed type means recreating the Thing:

1. `stone apply` the new contract. It creates the new type beside the old one.
2. Deactivate the old Thing, which revokes its NATS credential. Then delete the
   Thing, and delete its NATS user too. The server refuses to delete a Thing
   whose identity is still active, and the inactive NATS user would keep the
   username that the new Thing needs. The revocation is on the account, so it
   outlives both records. *(Corrected 2026-12-21: this step said that the
   delete takes the credential with it.)*
3. Create a Thing of the new type **with the same code**. ADR 0003 warns
   against reusing a code because the new Thing inherits the old one's
   subjects and history. Here that is what we want: these processes publish
   nothing under their own prefix, and their config names them by code.
4. Give it a NATS user and the process its new password.
5. Delete the old type once no Thing uses it.

## Consequences

### Good

- One rule decides every token-0 question: who owns it.
- No subject or permission gains a token, and the history service reads every
  application the same way.
- "Controller" means hardware again.
- The helpdesk runs alone in one account with one setting, and the operator's
  staff can file tickets over NATS.
- A client of a managed application is the same in both modes.
- The next managed application follows rule 3, and the platform change it
  needs is a list where there is one subject.

### Costs we are accepting

- **Three Things are recreated** in each organization that runs them, with
  new NATS credentials.
- **`org_code` is a breaking setting** for the helpdesk.
- **Four words can't be codes.** ADR 0002 avoided a reserved-word list for
  organization codes; this adds one, because the subject grammar needs it.
- **The operator account still sees two shapes.** The second shape is the
  import's signature on the organization, not an accident.

### Sharp edges

- **An operator-side role that grants `helpdesk.>` lets a local client file a
  ticket as any tenant.** Roles are the guard inside the operator account.
- **An application's own channels**, such as access control's `tap` and the
  kiosk's `sighting`, are not in rule 4's list. A scope code equal to one of
  them would be ambiguous only if that application became managed. *(Amended
  2026-12-24: kiosk v0.5.0 removed `sighting`.)*

## What would make us revisit this

- **A second managed application.** Build the list of export roots then.
- **A tenant that needs to address one of several servers.** Rule 3 assumes
  one server per application at the operator.
- **A Thing Type that needs to publish under a root it does not own.** That
  would break rule 1, and it should be its own decision.

## Rejected alternatives

- **One `app` Thing Type for every central process.** The types differ in
  default role, metadata schema and operations, which would move to every
  Thing.
- **An `app.` root.** It adds a token to every subject and permission, and the
  history service would read the wrong tokens.
- **The server connects to each managed organization's account.** One
  connection and one credential lifecycle per organization, in one process,
  where NATS already has export and import.
- **The client puts its organization code in the subject**, with a literal
  export per organization. One shape everywhere, but every client needs its
  organization's code, and a wrong one is dropped silently.
- **A multi-organization mode setting.** In managed mode it would misread the
  operator's own relative subjects, and a setting that disagrees with what is
  imported fails silently. The subject already says which shape it is.
