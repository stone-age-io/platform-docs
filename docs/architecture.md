---
path: platform/design/architecture
nav_order: 10
---
# Architecture

The platform separates **control** (who and where) from **data** (what and
how). This page covers that split. The Data Plane itself has four layers. See
[Platform Layers](./platform-layers.md) for those.

---

## 1. Control Plane vs. Data Plane

```mermaid
graph TB
    subgraph Platform["Platform Components (each a single binary)"]
        direction TB
        
        subgraph ControlPlane["Control Plane"]
            PB["PocketBase<br/>REST API + UI<br/>Provisioning Hooks"]
        end
        
        subgraph DataPlane["Data Plane"]
            NATS["NATS.io<br/>Messaging & Streams"]
            Nebula["Nebula<br/>Mesh Networking"]
        end
        
        PB -->|"Provisions Accounts and Users"| NATS
        PB -->|"Generates CAs, Certs, and Configs"| Nebula
    end
    
    subgraph External["External"]
        Admin["Admin User<br/>(Browser)"]
        Thing["IoT Device<br/>(Edge)"]
    end
    
    Admin -->|"HTTPS<br/>Management"| PB
    Admin -.->|"WebSocket<br/>Live Data"| NATS
    
    Thing -.->|"1. HTTPS<br/>(Bootstrap Only)"| PB
    Thing -->|"2. NATS/MQTT<br/>(Telemetry)"| NATS
    Thing -->|"3. UDP<br/>(Mesh VPN)"| Nebula
    
```

### The Control Plane

**Powered by PocketBase.** The Control Plane is the source of truth for
inventory and identity.

- **Identity:** Users, Organizations and Memberships.
- **Inventory:** Things, Thing Types, Locations and Floorplans.
- **Credentials:** NATS JWTs, Nebula certificates and API tokens.
- **Provisioning:** PocketBase hooks provision infrastructure when you change
  records.
- **Authorization:** the PocketBase API rules on each collection
  ([Authorization & Roles](./authorization.md)).

### The Data Plane

**Powered by NATS.io and Nebula.** The Data Plane moves all telemetry and
commands from things (devices, applications) and users.

- **Messaging:** pub/sub, request/reply and streaming through NATS.
- **Connectivity:** peer-to-peer mesh networking through Nebula.

---

## 2. Component Topology

The platform is a small set of independent binaries that talk over NATS
subjects. You can deploy, upgrade and scale each one on its own.

The smallest deployment is **one** binary: `stone-age serve --nats` runs the
NATS server inside the Control Plane ([ADR 0001](./decisions/0001-embedded-nats-server.md)).
If you run `nats-server` as its own process, a Control Plane restart does not
stop the Data Plane. Add every other component when you need it.

| Component | Role | Binary | Add it when you need... |
|---|---|---|---|
| **Control Plane** | Identity, inventory, provisioning, embedded UI | `stone-age` | Always required |
| **NATS** | Messaging, streams, KV | `nats-server`, or embedded with `serve --nats` | Always required: as its own process, inside the Control Plane, or [hosted by Synadia Cloud](./hosted-nats.md) |
| **Nebula Lighthouse** | Mesh VPN directory and hole punching | `nebula` | Secure edge connectivity |
| **Agent** | Edge telemetry, service checks, remote exec | `agent` | Devices or servers to manage |
| **Rule engine** | Layer 1 event logic (router, gateway, scheduler) | `rule-router` | Automation, webhooks, scheduled publishes |
| **Stream processor** | Layer 2 windowed or stateful computation | eKuiper, Benthos, custom Go/Rust | Window aggregations, stream joins, anomaly detection |
| **History service** | Layer 3: writes an organization's streams to its stores, one per organization | `history`, from the services repository | Long-term storage |
| **History stores** | Numbers and events, one pair per organization | VictoriaMetrics, VictoriaLogs | Long-term storage |
| **Dashboards** | Historical charts and alerts | Grafana, Perses | Historical analysis |

### Bootstrapping the NATS Server from the Control Plane

When you initialize PocketBase, the platform generates a NATS Operator JWT, a
System Account JWT, a System User, a resolver configuration and a `nats-server`
config file. Export them with one command:

```bash
./stone-age nats export --output ./nats-config/
```

Then run `nats-server -c ./nats-config/nats.conf`. From that point, PocketBase
sends every account and user change to the running cluster over the System
Account. You do not edit config files or restart servers.

The Control Plane owns the NATS Operator key and creates the server's identity
files. After NATS starts, it manages its own lifecycle. You can run several NATS
servers or a cluster from one Control Plane, and scale or reconfigure them
without PocketBase. The Control Plane does not supervise the servers.

`stone-age serve --nats` runs a NATS server inside the Control Plane from the
same exported config. The NATS Operator, identity hierarchy and file are the same.
The one difference is that the Data Plane now shares a process with the Control
Plane. This mode is off by default. See [Operations §2.1](./operations.md#21-where-the-nats-server-runs)
and [Getting Started](./getting-started.md).

### Key Properties of This Topology

- **The Control Plane is an admin-only NATS client.** PocketBase connects on the
  System Account and publishes account and credential changes
  (`$SYS.REQ.CLAIMS.UPDATE` and related admin subjects). It does not publish or
  subscribe on tenant subjects. With NATS as its own process, a PocketBase
  restart pauses new provisioning but does not stop tenant traffic. With
  `serve --nats`, a restart is a short outage of the whole bus.
- **Every runtime component is a NATS client.** Agents publish telemetry. The
  rule engine subscribes and publishes derived events. Stream processors read
  and write NATS. The history service reads streams and writes to its stores.
- **Components can share a host or be spread out.** A small deployment can run
  the Control Plane, NATS, a Nebula lighthouse and the rule engine on one host.
  A large one can run them centrally, with NATS leaf nodes and rule engines at
  each site. The components only know about NATS.
- **Each component scales on its own.** The rule engine keeps no state between
  messages and scales horizontally. NATS clusters
  horizontally. The Control Plane scales vertically, because it is a
  low-traffic metadata store. Stream processors scale per pipeline.

```mermaid
flowchart LR
    subgraph Central["Central Deployment"]
        CP["Control Plane<br/>(stone-age)"]
        NATSC["NATS Cluster"]
        NEB["Nebula Lighthouse"]
        RR["rule-router"]
        HS["History service"]
        ST[("VictoriaMetrics<br/>VictoriaLogs")]
    end
    
    subgraph Edge["Customer Site A"]
        LEAF["NATS Leaf Node"]
        AGENT1["Agent"]
        RR_EDGE["rule-router<br/>(optional local)"]
    end
    
    subgraph Edge2["Customer Site B"]
        LEAF2["NATS Leaf Node"]
        AGENT2["Agent"]
    end
    
    CP -.->|"provisions<br/>at create-time"| NATSC
    CP -.->|"provisions<br/>at create-time"| NEB
    
    RR <-->|"subscribe/publish"| NATSC
    HS -->|"consume"| NATSC
    HS --> ST
    
    LEAF <-->|"outbound NATS"| NATSC
    LEAF2 <-->|"outbound NATS"| NATSC
    
    AGENT1 -->|"publish"| LEAF
    RR_EDGE <-->|"subscribe/publish"| LEAF
    AGENT2 -->|"publish"| LEAF2
```

The same design runs on a laptop and on a multi-site MSP deployment. To grow,
you add components. You do not change how they connect.

---

## 3. Multi-Tenancy & Infrastructure Isolation

The infrastructure enforces tenancy. When you create an **Organization**, the
platform creates these primitives for it:

| Platform Entity | Infrastructure Primitive | Isolation Method |
| :--- | :--- | :--- |
| **Organization** | **NATS Account** | Cryptographic multi-tenancy through NATS Operator mode. |
| **Organization** | **Nebula CA** | Each Org gets its own Certificate Authority. |
| **Thing** (auth record) | **NATS User** | A Thing can have its own NATS user, signed by the Org's Account. |
| **Membership** (User to Org link) | **NATS User** (relation) | A Membership points to a NATS user in that Org's Account, so the person has a credential scoped to that organization. |

A compromised device in *Organization A* has no cryptographic path to messages
or network traffic in *Organization B*.

### 3.1 Inventory-as-Identity

Many systems keep two registries: an asset database that knows the lobby camera
exists, and a device-management system that knows what the camera can do on the
network. The two drift apart. Someone removes a device from one and forgets the
other.

In Stone-Age.io, **the inventory record is the identity.**

A `things` record is a PocketBase **auth record**. It has credentials and can
sign in to the API to fetch its own configuration. It has a relation to a
`nats_users` record (its messaging identity) and a relation to a `nebula_hosts`
record (its mesh identity). One row is four things:

| The row is... | Which means... |
| :--- | :--- |
| An **inventory entry** | It has a code, a name, a location, a type and metadata |
| A **login** | It can authenticate against the REST API and read its own record |
| A **messaging identity** | Its NATS user is signed by the Org's Account, with permissions from its NATS role |
| A **mesh node** | Its Nebula host has a certificate from the Org's CA |

**The halves are optional.** `POST /api/org/things` takes a `mode` for each
identity: `auto` (mint a new one), `link` (attach an existing one) or `none`. A
Thing with `none` on both is a plain inventory row that never appears on the
bus. This is [depth 1](./index.md#start-where-you-need-to). A `member` can
create and edit inventory, but only an Owner or Admin can attach identities.

**One action changes the asset and the credential.** When you clear `active` on
a Thing, the platform ends its API sessions, suspends its NATS identity and
blocklists its Nebula certificate, in the same operation.
[Authorization §4.2](./authorization.md#42-taking-a-device-out-of-service) has
the four effects and when each one applies.

The same idea applies to Organizations (**Infrastructure-as-Tenant**). Creating
an Organization provisions its NATS Account and Nebula CA with it. Deleting one
needs it suspended and empty first ([Authorization §3](./authorization.md#3-cross-organization-identities)).

### Authorization inside an Organization

Cryptography separates tenants. Inside a tenant, the role on the Membership
record controls access, and the PocketBase API rules enforce it. See
[Authorization & Roles](./authorization.md).

```mermaid
graph TB
    subgraph OrgA
        direction TB
        A_Header["<b>Customer: ACME Corp</b>"]
        
        subgraph A_Infra["Infrastructure"]
            A_NATS["NATS Account A<br/> Signing Key A"]
            A_CA["Nebula CA A<br/> Root Cert A"]
        end
        
        subgraph A_Assets["Assets"]
            A_User["Alice<br/>(Admin)"]
            A_Thing["Sensor-01<br/>(Device)"]
        end
        
        A_NATS -.->|"JWT Auth"| A_User
        A_NATS -.->|"JWT Auth"| A_Thing
        A_CA -.->|"Certificate"| A_Thing
    end
    
    subgraph OrgB
        direction TB
        B_Header["<b>Customer: TechStart Inc</b>"]
        
        subgraph B_Infra["Infrastructure"]
            B_NATS["NATS Account B<br/>Signing Key B"]
            B_CA["Nebula CA B<br/>Root Cert B"]
        end
        
        subgraph B_Assets["Assets"]
            B_User["Bob<br/>(Admin)"]
            B_Thing["Gateway-99<br/>(Device)"]
        end
        
        B_NATS -.->|"JWT Auth"| B_User
        B_NATS -.->|"JWT Auth"| B_Thing
        B_CA -.->|"Certificate"| B_Thing
    end
```

---

## 4. Live State

PocketBase holds the inventory of a Thing. NATS KV holds its live state, in two
buckets for each organization: `twin` for what the device reports, and
`twin_desired` for what people and rules want. See
[The Digital Twin](./digital-twin.md).

---

## 5. The Chain of Trust

How NATS keys, JWTs and signing work, and how Nebula certificates and CAs work,
is in [NATS Security](./concepts/nats-security.md) and
[Overlay Network](./concepts/overlay.md). What the platform adds:

- **The Control Plane holds the NATS Operator key.** Each organization's Account
  is signed by it, and each Thing's and person's User by that Account.
- **The servers run a full resolver**, and the Control Plane publishes each new
  or changed Account JWT on `$SYS.REQ.CLAIMS.UPDATE`. There is no separate
  account server. A site's leaf node is the exception: it preloads its own copy
  of the Account JWT, which its Agent refreshes
  ([Leaf Nodes §8.1](./leaf-nodes.md#81-what-reaches-a-site-and-when)).
- **Each organization has its own Nebula CA**, with one or more networks under
  it. Hosts talk only to hosts whose certificates come from the same CA.

---

## 6. Compatibility

### Third-Party Applications

The platform manages the infrastructure, so any application that sends or
receives data can connect. Webhooks, WebSockets and MQTT clients all work.

### MQTT

The NATS server accepts MQTT clients on its own listener. See
[Connectivity §1](./connectivity.md#mqtt-clients).

---

## 7. Where to Go Next

- Subject contracts: [Thing Types](./thing-types.md)
- Layer 1: [Automation](./automation.md)
- Layer 2: [Stream Processing](./stream-processing.md)
- Layer 3: [Observability](./observability.md)
