---
path: platform/devices/nats-permissions
nav_order: 20
---
# NATS Roles and Permissions

What an identity can do on the bus comes from its NATS permissions, and from
nothing else. This page covers how the platform sets them. How a user JWT
carries permissions, and why deny wins, is in
[NATS Security §5](./concepts/nats-security.md#5-permissions).

---

## 1. Roles and users

Permissions belong to the NATS user, usually through a reusable **NATS Role**
(`nats_roles`) with optional per-user overrides. They are publish and subscribe
allow and deny patterns. The platform combines the role's lists with the user's
own lists.

- **For a whole fleet,** one role with wildcards is the simple choice.
- **To limit a device to its own subjects,** leave the role's list empty and put
  subjects with the Thing's code on that device's NATS user.
  [A Device on Its Own](./device-on-its-own.md) has a full list for one Thing.

**Only Owners and Admins can read or write `nats_roles`,** because the platform
copies a role's permission fields **exactly** into the user JWT it signs.

> **A NATS role is not a membership role.** The five **membership** roles (`owner`, `admin`, `member`, `viewer`, `dashboard`) control who can read or write platform records. See [Authorization](./authorization.md).

**A Thing Type does not set permissions.** It declares the subjects that a kind
of Thing uses. Its templates help you write a role, which usually needs the
wildcard forms of the resolved subjects, but you write the permissions by hand.

---

## 2. An empty allow list grants nothing

If the role and the user together allow no subject in one direction, the signed
JWT denies everything in that direction. To allow everything in the account,
write `>` explicitly. Publish and subscribe are separate, so a role with only
subscribe subjects gives a subscribe-only user.

---

## 3. Requests, replies and discovery

The platform adds none of these for you:

- A user that **sends** requests needs `_INBOX.>` on subscribe to receive the
  replies.
- A user that **answers** requests needs either *Response Permissions* on its
  role, or `_INBOX.>` on publish.
- A NATS micro service that should be **discoverable** needs `$SRV.>` on
  subscribe. The Agent is one ([The Agent §3E](./agent.md#e-service-discovery)),
  and so are access-control's two binaries
  ([protocol](./vendor/access-control/docs/protocol.md#service-discovery)),
  the helpdesk ([protocol](./vendor/helpdesk/docs/protocol.md#1-the-whole-surface)),
  the kiosk's three binaries ([protocol](./vendor/kiosk/docs/protocol.md#6-service-discovery)),
  watchdog ([watchdog](./vendor/services/docs/watchdog.md))
  and rule-router
  ([observability](./vendor/rule-router/docs/12-observability.md#service-discovery)).
- A dashboard widget that asks the hub for its connections needs
  `$SYS.REQ.ACCOUNT.PING.>` on publish, and no `$SYS` deny
  ([Leaf Nodes §7](./leaf-nodes.md#7-is-the-gateway-up)).

---

## 4. Role limits

**A role limit left unset is `-1`, and `0` is refused.** A role's
`max_subscriptions`, `max_data` and `max_payload` go into each user JWT it
signs. On a role, `-1` means the role sets no limit of its own, and the
account's limit still applies, because NATS uses the lower of the two. In a
JWT, `0` means none: a credential with 0 subscriptions is disconnected as soon
as it connects, so it cannot publish either. A write that sets a role limit to
`0` gets a `400` that says so. For a publish-only user, leave the subscribe
allow list empty instead.

**A role can be too large.** The platform signs a role's subjects into the
credentials of each user that holds it. A save that takes those credentials over
4,096 bytes, which is about 75 subjects of 30 characters, gets a `400` that
gives the size. Use wildcards, or split the role. A role that was already larger
before platform v0.36.0 keeps working: you can make it smaller, but not larger.
A user's own permissions do not count towards the limit.

A user whose own permissions are added to a large role can have credentials over
4,096 bytes. The embedded nats-server (2.15.4) accepts them. If you run an
older nats-server that refuses the connection, raise `max_control_line` in its
configuration.

---

## 5. Where to Go Next

- Who can choose the identity that a login or a Thing uses: [Authorization §4](./authorization.md#4-the-row-scoped-credential-model)
- What stops a credential: [NATS Security §6](./concepts/nats-security.md#6-revocation-and-expiry)
- The subjects to grant: [Thing Types](./thing-types.md)
