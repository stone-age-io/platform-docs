---
path: platform/reference/decisions
nav_order: 60
---
# Decisions

- [ADR 0001: Embed the NATS Server in the Control Plane Binary](decisions/0001-embedded-nats-server.md)
- [ADR 0002: Root the Public Namespace at the Organization Code](decisions/0002-organization-code-namespace.md)
- [ADR 0003: Human-Friendly Codes, Type Prefixes, and a Location-Free Default Subject](decisions/0003-human-friendly-codes-and-default-subject.md)
- [ADR 0004: Long-Term Data Carries Codes; Location Comes From Inventory](decisions/0004-long-term-data-and-location-path.md)

ADRs 0005 to 0007 decide things in the services repository and live there. These are vendored copies.

- [ADR 0005: A Watchdog Service for Message Absence](vendor/services/docs/decisions/0005-watchdog-service.md)
- [ADR 0006: History Services for Metrics and Logs](vendor/services/docs/decisions/0006-history-services.md) (deferred; superseded by ADR 0010)
- [ADR 0007: creds-keeper, Platform-Managed Credentials for Account Services](vendor/services/docs/decisions/0007-creds-keeper.md)

ADRs 0008 to 0013 are ecosystem-scoped, like ADR 0002, and live here.

- [ADR 0008: One Namespace, Event Shape and Identity for Applications](decisions/0008-application-namespace.md) (accepted, implemented)
- [ADR 0009: Applications Keep Their Own Thing Credentials, Through the Kit](decisions/0009-thing-credentials-in-kit.md) (accepted; kit v0.2.0, services v0.5.0, helpdesk v0.3.0, access control v0.4.0, kiosk v0.2.0). [Implementation notes](decisions/0009-thing-credentials-in-kit-implementation.md)
- [ADR 0010: One History Service per Organization](decisions/0010-history-service.md) (accepted; released in platform v0.27.0, services v0.6.0, access control v0.5.0 and kiosk v0.3.0). [Implementation notes](decisions/0010-history-service-implementation.md)
- [ADR 0011: One Owner per Root Token, Server Names, and Managed Applications](decisions/0011-application-roots-and-managed-apps.md) (accepted; released in platform v0.28.0, helpdesk v0.4.0, access control v0.6.0 and kiosk v0.4.0)
- [ADR 0012: One Position Format, and No Tracking Service](decisions/0012-positions-and-tracking.md) (proposed)
- [ADR 0013: People Have Codes, and Applications Share Field Names](decisions/0013-user-codes-and-field-names.md) (accepted; released in kit v0.5.0, kiosk v0.9.0, access control v0.11.1 and helpdesk v0.6.0)
