---
path: platform/reference/stability
nav_order: 30
---
# Stability and the 1.0 Contract

This page lists the parts of the platform that other software depends on. These
are the surfaces that 1.0 will keep stable. Use the list to decide what your
own scripts, devices and applications can safely depend on.

::: note 1.0 is a release candidate
v1.0.0-rc.1 of the platform, the Agent and `stone`, and v1.0.0-rc.2 of
`rule-router`, are out for testing. This page is what 1.0 will promise. Only a
bug found in a release candidate can still change a surface. Until 1.0.0, pin the versions you deploy
([Operations §5.2](./operations.md#52-before-10)).
:::

---

## 1. What "stable" means

After 1.0, the platform follows semantic versioning:

- **A minor or patch release only adds.** It can add a route, a field, a
  config key, a metric or a command. It does not remove or rename one, and it
  does not change what an existing one means.
- **A major release can remove or change a surface,** and it can raise the
  oldest version that you can upgrade from (v0.21.0 for 1.x, see
  [Upgrade Notes §1](./upgrade-notes.md#1-platform)). The CHANGELOG says how to
  migrate.
- **A security fix can break a surface in any release.** The CHANGELOG says so
  at the top of that release.

A client must ignore fields that it does not know. A new field in a response,
a record or a payload is an addition, not a break.

**A list of values can grow too.** A new membership role, readiness check, state
or event type is an addition. A client must accept a value that it does not
know, and not treat it as an error.

---

## 2. The stable surfaces

### HTTP API

| Surface | What is stable | Reference |
| :--- | :--- | :--- |
| The twelve platform routes | The path, the method, who can call it, the request fields and the response fields | [API Reference §1](./api-reference.md#1-the-whole-surface) |
| `GET /api/me/leaf-config` | The eleven field names. The Agent reads them by name. | [API Reference §3](./api-reference.md#get-apimeleaf-config) |
| `GET /api/me/inventory` | The field names, that an empty optional field is left out, and `403` for a Thing without `reads_inventory`. The history service reads the fields by name. | [API Reference §3](./api-reference.md#get-apimeinventory) |
| `POST /api/me/keys` | The body fields `nats_public_key` and `nebula_public_key`, the `enrolled` response, `200` for the key already enrolled and `409` for a different one. The Agent sends the fields by name and acts on the status. | [API Reference §3](./api-reference.md#post-apimekeys) |
| `GET /api/ready` | The response fields, the four states, the check names, and `503` only on `fail` | [Health & Metrics §2](./health-metrics.md#2-get-apiready) |
| `GET /metrics` | The metric names, types and labels | [Health & Metrics §3](./health-metrics.md#3-get-metrics) |
| The record API | The collection names and field names that the Agent, `stone` and sibling apps read. The record API itself is PocketBase's. | [HTTP API](./concepts/http-api.md) |
| What a refused rule returns | A list leaves out the records a rule refuses and answers `200`. A view, update or delete that a rule refuses answers `404`, the same as a record that does not exist. A client must not read a `404` as proof that a record is absent; to decide between create and update, list first. This is PocketBase behavior, and the platform keeps it: it does not tell a caller that a record it may not see exists. | [HTTP API](./concepts/http-api.md#what-a-failed-rule-returns) |
| The device sign-in path | `things` auth with a password, `auth-refresh`, the `nats_user` relation with its `creds_file`, `jwt`, `updated`, `device_key` and `public_key` fields, and the `nebula_host` relation the Agent reads its Nebula config from, with its `device_key` and `public_key` | [The Agent §2](./agent.md#2-provisioning--credential-lifecycle) |
| MQTT bearer tokens | `nats_users.bearer_token`, and that the user JWT is accepted as the MQTT password when it is set | [Connectivity §1](./connectivity.md#mqtt-clients) |

### Authorization

| Surface | What is stable | Reference |
| :--- | :--- | :--- |
| The five membership roles | The role names, and the capability matrix as a lower limit: a release does not remove a capability from a role, except as a security fix | [Authorization §2](./authorization.md#2-capability-matrix) |
| The Platform Operator flag | `users.is_operator`, and that no API call can grant it | [Authorization §3](./authorization.md#3-cross-organization-identities) |
| Row-scoped credentials | A caller reads only its own linked NATS identity, and a Thing only its own identities | [Authorization §4](./authorization.md#4-the-row-scoped-credential-model) |

### Names and identifiers

| Surface | What is stable | Reference |
| :--- | :--- | :--- |
| Codes | The character rules, uniqueness that ignores case, and that a code and a type do not change once set | [Codes §2](./codes.md#2-what-a-code-may-contain) |
| Generated codes | The `PFX-XXX-XXX` shape and its alphabet | [Codes §3](./codes.md#3-generated-codes) |
| The default subject | `{thing_type_code}.{thing}.{operation_suffix}`, and the four template variables | [Thing Types §3](./thing-types.md#3-subject-templates-and-resolution) |
| A Thing's login email | `<thing code>@<organization code>.thing.local` | [API Reference §4](./api-reference.md#post-apiorgthings) |
| The twin | The bucket names `twin` and `twin_desired`, the key shape `<kind>.<code>.<prop>`, and one writing side for each bucket | [The Digital Twin](./digital-twin.md) |
| A leaf's JetStream domain | The gateway Thing's code | [Leaf Nodes §3](./leaf-nodes.md#the-domain-is-the-code-computed-and-never-stored) |
| A QR label's payload | The bare code | [Platform Entities §5](./platform-ui-entities.md#5-codes-and-qr-labels) |
| A Location's `path` | Codes from the root down, with `/` between them and at both ends | [Platform Entities §2](./platform-ui-entities.md#2-locations) |
| Platform subjects in a tenant's account | The managed export subtree, as configured | [Connectivity §1](./connectivity.md#cross-account-subject-sharing-imports--exports) |

### Configuration and commands

| Surface | What is stable | Reference |
| :--- | :--- | :--- |
| `config.yaml` keys and `STONE_AGE_*` variables | The key names, their meaning and their defaults | [Configuration](./configuration.md) |
| `stone-age` commands | `init`, `serve`, `migrate up`, `bootstrap`, `superuser upsert`, `nats export`, and their flags. Under `serve --nats`, `SIGHUP` reloads `nats.conf` into the running server | [Configuration §4.1](./configuration.md#41-what-init-runs), [Operations §2.2](./operations.md#22-reloading-natsconf) |
| The exported `nats.conf` | That a stock `nats-server` accepts it, and that the embedded server reads the same file | [ADR 0001](./decisions/0001-embedded-nats-server.md) |
| `stone` commands | The command names, the flags, the exit status, and the `-o json` and `-o yaml` output. `stone` ships separately, so a flag for a field that a platform release adds can arrive in a later `stone` release; until then, set the field with `stone <type> edit`, `apply` or the console. Each `stone` release names, in its release notes, the platform release its flags were checked against | [Stone CLI §10](./stone-cli.md#10-limitations) |
| The `stone` workspace | One YAML file for each record, and for each stream and KV bucket under `jetstream/`, and that neither `apply` nor `js apply` ever deletes | [Stone CLI §5](./stone-cli.md#5-declarative-workspaces-pull--apply), [§6](./stone-cli.md#jetstream-config-in-a-workspace) |

### Branding

A provider re-skins the console through the [branding overlay](./configuration.md#branding),
with no frontend rebuild.

| Surface | What is stable | Reference |
| :--- | :--- | :--- |
| The overlay | `GET /branding/{path}`, served without login from `branding.dir`, and the file names `branding.json` and `theme.css`. A missing `branding.json` answers `{}`, and a missing `theme.css` an empty stylesheet | [Configuration §`branding`](./configuration.md#branding) |
| `branding.json` | The `appName` and `logo` fields. `logo` is a file name in the same directory | [Configuration §`branding`](./configuration.md#branding) |
| `theme.css` colors | These twenty variables, each an OKLCH triplet such as `49% 0.31 276`, under `[data-theme="light"]` and `[data-theme="dark"]`: `--p`, `--pc`, `--s`, `--sc`, `--a`, `--ac`, `--n`, `--nc`, `--b1`, `--b2`, `--b3`, `--bc`, `--in`, `--inc`, `--su`, `--suc`, `--wa`, `--wac`, `--er` and `--erc`. A release that changes the console's CSS framework keeps these names working | `branding.example/theme.css` in the platform repository |
| The logo hook | The `.brand-logo-img` class on the console's logo `<img>`, for a different logo in each theme. The `<img>`, and the class, are there only when `branding.json` sets `logo` | `branding.example/theme.css` |

The names are DaisyUI v4's, the framework the console uses. Anything else in
`theme.css` is not covered: the shape variables (`--rounded-box` and the
rest), other variables, and any selector for the console's own elements.
Those follow the console's framework and can change in any release.

### The Agent

The Agent has its own repository and version numbers. Its stable surfaces are:

| Surface | What is stable | Reference |
| :--- | :--- | :--- |
| Subjects | `{prefix}.{code}.heartbeat`, `.telemetry.*` and `.cmd.*` | [The Agent §3](./agent.md#3-capabilities) |
| Payload fields | `code`, `location` and `ts` on the heartbeat and on every telemetry payload | [The Agent §3](./agent.md#3-capabilities) |
| Error replies | The `Nats-Service-Error` header, `400` for a refused request and `500` for failed work | [The Agent §3E](./agent.md#e-service-discovery) |
| CLI flags | `-config`, `-leaf-config`, `-version`, and `-service` with `install`, `uninstall`, `start`, `stop` and `restart` | [The Agent §1](./agent.md#getting-the-binary) |
| The generated leaf config | The file name `nats-leaf.conf`, beside the creds file, and that a stock `nats-server -c` runs it | [Leaf Nodes §5](./leaf-nodes.md#5-deploy-flow) |
| Commands | The command names, the request fields and the reply fields | [Agent docs](./vendor/agent/README.md) |
| The micro service name | `stone-agent` | [The Agent §3E](./agent.md#e-service-discovery) |
| `config.yaml` keys | The key names, their meaning and their defaults | [Agent docs](./vendor/agent/README.md) |
| `/ready` and `/metrics` | The check names and the metric names | [Health & Metrics §5](./health-metrics.md#5-the-edge-agent) |

---

## 3. What is not part of the contract

Do not build on these. They can change in any release.

- **The console.** Screen layout, routes, labels, widget configuration and the
  dashboard JSON format. The branding overlay is the exception, as far as
  §2's Branding table goes.
- **`table` output from `stone`.** It is for people. Scripts read `-o json`.
- **Log lines and error message text.** Depend on the HTTP status and the
  response fields, not on the words.
- **The database file.** Table layout, the migrations and the hook code. Read
  and write through the API.
- **The admin UI at `/_/`.** It is PocketBase's own.
- **`demo-seed`.** The tenants, codes, roles and subjects it creates.
- **Collections that are not for clients:** `nats_publish_queue`,
  `nats_system_operator` and `audit_logs`' internal fields.
- **Reference applications, the kit and device firmware.** The Helpdesk,
  Access Control, the Kiosk, the services, the
  [kit](https://github.com/stone-age-io/kit) they are built on, `stone-esp32`
  and `nats-esp32` each have their own versions. They stay before 1.0, so a
  minor version of any of them can break.

`rule-router` has its own version and its own contract:
[Stability](https://github.com/skeeeon/rule-router/blob/main/docs/14-stability.md).

---

## 4. When an upstream breaks something

NATS, Nebula and PocketBase have their own compatibility rules.
[Versions](./versions.md) lists the versions the platform is built on.

**PocketBase is before 1.0, and the record API is its API.** A PocketBase
release can change something in §2: the shape of a record request or response,
the filter syntax, or how a sign-in works. When one does, in this order:

1. **The platform keeps the old behavior for you,** where it can do so in its
   own code, and takes the new PocketBase.
2. **If it cannot, 1.x stays on the older PocketBase.** The change waits for the
   next major release of the platform.
3. **If staying would leave a security hole open,** the break ships in 1.x,
   under the security rule in §1.

The admin UI at `/_/` and the SuperUser API are not covered. They change with
PocketBase.

A new version of `nats-server` or Nebula is a minor release of the platform,
unless it stops credentials, certificates or configs that the platform already
issued from working. That is a break, and the same three steps apply.

---

## 5. Known gaps before 1.0

None known.

---

## 6. Where to Go Next

- Why the surfaces have this shape: [Decisions](./decisions.md)
