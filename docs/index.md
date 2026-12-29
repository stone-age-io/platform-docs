---
path: platform
nav_order: 10
access: public
---
# Platform

**Make your equipment and your apps talk. Simple.**

Stone-Age.io is one open-source platform for everything from the door
controllers, sensors and machines on your sites to the cloud services you log
into separately today. Equipment connects if it speaks HTTP, MQTT or NATS. A
cloud service connects through the [rule engine](./automation.md), which
receives its webhooks and polls its API. You do not replace any of them.

The platform has one place to register equipment and the people who use it,
one real-time bus for what the equipment and the cloud services report, and
one encrypted network to reach the equipment. Each piece does one job, so you
can adopt only what you need now.

---

## Who It Is For

- **Managed service providers** who build their own branded RMM or IoT
  platform, with each customer in its own NATS account and Nebula CA.
- **System integrators** who deploy edge logic for smart buildings, industrial
  automation or fleet management.
- **Enterprise IT** teams who manage infrastructure across buildings, offices,
  factories or cloud providers and must keep their data under their own control.

## Find your page

| Section | What it covers |
| :--- | :--- |
| **[Start Here](./sections/start.md)** | Run the platform, add a customer, connect a device. |
| **[How It Works](./sections/design.md)** | The two planes, the layers, tenancy and the digital twin. |
| **[Records and Tools](./sections/manage.md)** | What you manage, the console, dashboards and the `stone` CLI. |
| **[Devices and Sites](./sections/devices.md)** | NATS, MQTT and Nebula, the Agent, and sites that work offline. |
| **[Automation and History](./sections/data.md)** | Rules, stream processing, long-term storage and your own applications. |
| **[Run the Platform](./sections/operate.md)** | Configuration, backups, upgrades and monitoring. |
| **[Reference](./sections/reference.md)** | Roles, API routes, stability, versions, terms and decisions. |

| If you... | Start with |
| :--- | :--- |
| **want to see what it does** | [Getting Started](./getting-started.md). One container, then `demo-seed` gives you three tenants, a map, floor plans, signed identities and edge gateways. |
| **run an integration business** | [Onboard a Tenant](./onboard-a-tenant.md), then [Authorization & Roles](./authorization.md) and [Stone CLI](./stone-cli.md). |
| **have a device to connect** | [Connect Your First Device](./first-device.md). |
| **run IT or operations for a facility** | [Connectivity](./connectivity.md), then [Observability](./observability.md) to send events to the stack you already run. |
| **are evaluating the engineering** | [Architecture](./architecture.md), the [decision records](./decisions.md) and [Stability](./stability.md). |

---

## The Problem It Solves

A private, multi-tenant IoT platform needs the same four parts every time: a
message broker, an overlay network, an identity and inventory store, and a place
for the logic. Each part is mature.

The difficulty is that "customer A cannot see customer B" must be true in all
four at once, and each one models tenancy differently. The broker has its own
tenant model, the VPN has another, the database has a `WHERE` clause, and the
rule engine usually has none. Isolation is only as strong as the weakest part.
Nothing in the stack tells you when the four drift apart, because each part does
exactly what its configuration says.

The usual answer is a hosted platform that owns all four. That works, but you
pay egress fees, you use proprietary APIs, and your data must leave the building.

::: note What this platform does *not* claim
It does not claim fewer moving parts. With every layer running, you have a
Control Plane, a broker, an overlay network, an Agent at each site, a rule
engine, a stream processor, a history service and its two stores. That is
nine component types.

The claim is about where the tenant boundary lives, and about starting small and
leaving easily.
:::

---

## What the Platform Commits To

**One tenant boundary, provisioned once.** Creating an Organization mints an
isolated NATS Account and a private Nebula CA in the same operation. A NATS
account is a closed subject namespace, so a tenant cannot reach outside it,
whatever its permissions say. A Nebula host cannot present a certificate that
another organization's CA trusts. On the bus and the mesh there is no
application filter to forget. The Control Plane's own records are the
exception: on a shared instance every tenant's inventory and issued credentials
sit in one database, scoped by its API rules ([Authorization](./authorization.md)).

**Adopt one depth at a time.** You can stop at any [depth](#start-where-you-need-to).
You add the stream processor and the history service when a
question needs them. Each new layer reads the subjects the previous one already
publishes, so nothing gets rewritten.

**Nothing is forked.** NATS and Nebula are upstream builds. The platform
provisions them and is otherwise an ordinary client of both. A site's leaf node
is upstream `nats-server` with a generated config, as its own process or inside
the Agent. Your data is in SQLite, your messages are on NATS, and your history
is in VictoriaMetrics and VictoriaLogs on your own hosts. To leave, keep all three and stop running the Control
Plane.

**No orchestrator.** Components find each other over NATS subjects. There is no
control loop, no sidecar, no service mesh and no Kubernetes requirement. Nebula
is a mesh *VPN*: a network layer, not a service mesh.

```mermaid
graph TB
    subgraph Core["Platform Components"]
        PB["PocketBase<br/>(Control Plane — single binary)<br/>Identity & Orchestration"]
        NATS["NATS.io<br/>(single binary)<br/>Messaging Backbone"]
        NEB["Nebula<br/>(single binary)<br/>Mesh VPN"]
        
        PB -.->|"Provisions Accounts and Users"| NATS
        PB -.->|"Generates CAs and host configs"| NEB
    end
    
    subgraph OrgA["Organization A"]
        A_Acc["NATS Account A"]
        A_CA["Nebula CA A"]
        A_Dev["Sensors, Gateways"]
        
        A_Acc --> A_Dev
        A_CA --> A_Dev
    end
    
    subgraph OrgB["Organization B"]
        B_Acc["NATS Account B"]
        B_CA["Nebula CA B"]
        B_Dev["Controllers, Apps"]
        
        B_Acc --> B_Dev
        B_CA --> B_Dev
    end
    
    NATS ==>|"Cryptographic Isolation"| OrgA
    NATS ==>|"Cryptographic Isolation"| OrgB
    NEB ==>|"Network Isolation"| OrgA
    NEB ==>|"Network Isolation"| OrgB
```

---

## What it is made of

Three open-source projects, each doing one job, plus our own components. There
is no proprietary protocol.

| Part | Job |
| :--- | :--- |
| **PocketBase** | Management: identity, inventory, organizations, locations, a SQLite database, a REST API and an admin UI, in one binary. When you create a Thing, it mints the credentials the Thing fetches on first boot. |
| **NATS.io** | Messaging: pub/sub with native MQTT, JetStream for persistence and replay, key-value buckets for live device state, and leaf nodes that keep a site running when its internet connection fails. |
| **Nebula** | Connectivity: a peer-to-peer mesh with NAT traversal, identity-based firewall rules and outbound-only connections. No port opens on an edge network. |
| **Stone-Age.io** | The console, [`rule-router`](./automation.md) for YAML automation across NATS, HTTP and cron, and an [agent](./agent.md) that reports on and controls one device. |

A [history service](./observability.md) and
[stream processors](./stream-processing.md) connect to the same bus. MQTT is
built into the NATS server ([Connectivity](./connectivity.md#mqtt-clients)), and
HTTP goes in and out through the [rule engine's gateway](./automation.md).

Each component is a single binary, and the smallest working deployment is one
process. The Control Plane, the Agent and `rule-router` run on Linux, Windows
and FreeBSD. The Control Plane also runs on macOS. See
[Architecture §2](./architecture.md#2-component-topology) for every component,
when to add it, and how each one scales.

Self-hosted and hosted accounts run the same binaries, so you can move between
them without a rebuild. Where a feature applies only to hosted accounts, the
page says so.

---

## Start Where You Need To

You do not have to run everything. There are four depths, and you can stop at
any of them.

### 1. An inventory

Things, Locations and their types, over the PocketBase REST API, with a
multi-tenant console. This depth has records only: no messaging, no mesh and no
contracts.

A Thing can exist with no NATS user and no Nebula host, and a Thing Type with
no operations only categorizes. When you add subjects later, you do not
rewrite the inventory.

> **Stop here if** you need a shared, permissioned, multi-tenant record of what you own and where it is. Examples are asset tracking, site surveys, and an equipment register that field techs edit from a phone.

### 2. Identities

Turn on identities. When you create an Organization, the platform provisions an
isolated NATS Account and a private Nebula CA. When you create a Thing, the
platform can mint its NATS user and its Nebula host certificate in the same
transaction. The tenant boundary is now cryptographic, not a `WHERE` clause.

The inventory record from depth 1 is now the identity your device
authenticates as. See [Inventory-as-Identity](./architecture.md#31-inventory-as-identity).

> **Stop here if** devices, services and people must reach each other securely across sites and NAT, and you write your own NATS consumers.

### 3. A contract layer

Declare what each participant says. A **Thing Type** has a subject prefix. Each
of its **operations** has a capability (`publish`, `subscribe`, `request` or
`reply`) and a subject suffix. Together they give the exact subject a Thing
uses, so a consumer can find a device's subjects from the records alone. See
[Thing Types](./thing-types.md).

> **Stop here if** more than one team or vendor writes code against your bus and the subject contract must be written down.

### 4. Everything that consumes it

The rule engine, the Agent, stream processors, and the history service with its
stores. All of them are clients of the same bus. Add each one when you need it.

> **Stop here if** you are building an application, not only running infrastructure.

Each depth adds to the one before. The inventory record you create on day one
stays the same record. It gains identities, contracts and consumers.

---

The depths tell you how much to adopt. [Platform Layers](./platform-layers.md)
tells you which component solves a given problem.

---

## Philosophy

> "Complexity is the enemy of reliability."

Clear Go, plain Vue components and readable YAML over clever abstractions. The
[decision records](./decisions.md) say what was rejected and why, and the
constraints that are not obvious are written down next to the code that depends
on them.
