# Glossary

> **Status:** Baseline v2 — infrastructure simulation · **Applies to:** L1–L3  
> **Date:** 2026-12-12  
> **Related:** [PRD](../product/prd.md) · [Topology schema](topology-schema.md) · [Scenario schema v2](scenario-schema.md)

Terms are listed as used in product copy, documentation, and code. Code identifiers use the English term; UI copy may phrase it naturally but must not imply a real effect. Historical terms from `v0.1.0`–`v0.3.0` are retained at the end for migration and context.

## Core

| Term | Definition |
| --- | --- |
| **Active run** | The single run currently accepting simulation commands. Only one is allowed. |
| **Command trace** | Ordered record of user interventions with simulated timestamps, used for reproducibility. |
| **Determinism** | Same engine version + inputs + command trace ⇒ byte-equivalent observable output. |
| **Engine version** | Version of the simulation semantics, recorded on each run. |
| **Event** | Immutable, ordered domain fact persisted before UI publication. |
| **Evidence** | Event, log, metric, request trace, or observation used for diagnosis. |
| **Golden run** | Test fixture comparing canonical simulator output for fixed inputs. |
| **Primary reason** | Stable code + human explanation for a non-healthy service, component, zone, or topology. |
| **Run** | One deterministic simulation session bound to topology/scenario snapshots, seed, versions, and command trace. |
| **Simulation time** | Virtual elapsed time in milliseconds; advanced by fixed 100 ms ticks. |
| **Snapshot** | Immutable topology + scenario + seed + version inputs captured at run start. |
| **Virtual time** | See simulation time. |
| **Plan phase** | Design and validation before a run starts. |
| **Live phase** | The run itself: virtual clock, requests, interventions, evidence. |

## Topology

| Term | Definition |
| --- | --- |
| **Topology** | A versioned graph of zones, nodes, services, components, edges, and certificates. |
| **Topology hash** | SHA-256 of the canonical topology JSON, excluding layout; proves input identity. |
| **Zone** | A failure domain and network boundary containing nodes. |
| **Node** | A logical compute host with capacity inside a zone. |
| **Failure domain** | A group of nodes that can fail together; used to spread replicas. |
| **Blast radius** | The set of services, components, and zones affected by one failure. |
| **Service** | A deployable unit with runtime, replicas, resources, ports, health check, and restart policy. |
| **Instance** | One running replica of a service, placed on one node. |
| **Component** | A typed infrastructure resource: DNS, load balancer, cache, database, queue, object storage, observability, firewall. |
| **Edge** | A directed relationship: `request` (traffic route) or `dependency` (`from` uses `to`). |
| **Route** | A load-balancer host/path rule to an upstream service. |
| **Request** | A simulated unit of traffic with path, status, latency, hops, and outcome. |
| **Trace** | The ordered hops and outcomes of one request. |
| **Certificate** | A simulated TLS certificate with validity window and trust state. |
| **Health ring** | The visual ring around a node or zone that encodes derived health, paired with icon and label. |
| **Level of detail (LOD)** | Canvas presentation that changes detail with zoom; never changes the model. |
| **List fallback** | A table view with parity for selection, editing, and validation; not a read-only afterthought. |

## Components

| Term | Definition |
| --- | --- |
| **DNS (simulated)** | Name resolution with records, TTL, resolver cache, and propagation. Never resolves on the network. |
| **Load balancer / reverse proxy (simulated)** | Listeners, host/path routes, health checks, TLS termination, timeouts, and retries. |
| **Cache (simulated)** | TTL, hit/miss, capacity, eviction, and upstream pressure. |
| **Database (simulated)** | Connection pool, query latency, read/write split, replicas, lag, and failover. |
| **Replica** | A database that follows a primary and can serve reads or be promoted. |
| **Queue (simulated)** | Enqueue/dequeue, backlog, visibility timeout, retries, and dead-letter. |
| **Worker** | A service that drains a queue; modelled as a service with worker behaviour. |
| **Object storage (simulated)** | Capacity, bandwidth, latency, errors, and availability. |
| **Observability (simulated)** | Logs, metrics, traces, alerts, and evidence links. |
| **Firewall / subnet (simulated)** | Zone defaults and ordered allow/deny rules; never touches the host firewall. |

## Product

| Term | Definition |
| --- | --- |
| **Project** | Authoring unit owning one topology, scenarios, and run history. |
| **Library** | The global collection of projects, topologies, scenarios, templates, and imports. |
| **Sandbox** | Free-form mode: build and run any valid topology. |
| **Scenario** | A topology plus objectives, constraints, faults, seed policy, and limits. |
| **Scenario library** | Curated scenarios with tags, difficulty, and expected concepts. |
| **Campaign** | An ordered set of scenarios with completion-based progression; no permanent currency. |
| **Objective / target** | A measurable success condition (health, uptime, error rate, latency, throughput, recovery time, cost). Targets, not stars. |
| **Constraint** | A limit on topology, components, time, or allowed interventions. |
| **Fault** | A deterministic scheduled or injected failure. |
| **Seed policy** | Fixed or random seed; a random seed becomes fixed at run start. |
| **Fidelity profile** | The documented set of consequences modelled at a stage; not full protocol emulation. |
| **Cascade** | A chain of failures where one root cause produces downstream symptoms. |
| **Diagnosis** | An evidence-based explanation: primary reason, contributing factors, first event in the cascade. |
| **Intervention** | A user action during a live run: scale, restart, drain, toggle, edit DNS, expire a certificate, inject or clear a fault. |
| **M1 tutorial scenario** | The `Shared Fate` composition turn, represented as an introductory fixed-topology scenario. |
| **`.koncet.local`** | Reserved simulated hostname suffix; not resolved on the network. |

## Historical terms (v0.1.0–v0.3.0)

| Term | Definition |
| --- | --- |
| **App process** | The simulated process supervised inside a simulated container. It never executes. |
| **Build stage** | One of Validate, Prepare, Build, Package. Fixed order, deterministic duration. |
| **Container (simulated)** | The historical runtime unit; in v2 it maps to a service instance. |
| **Deployment** | The historical name for a service plus its instances and derived health. |
| **Image (simulated)** | Immutable local artifact with layers, tag, digest, and size; not an OCI image. |
| **Proxy (simulated)** | The historical single host/path route; in v2 it is one load-balancer route among many. |
| **Preset** | A built-in starting scenario (Happy Path, Build Failure, Blocked Port, Crash Loop). |
| **Source snapshot** | Immutable copy of the virtual source tree captured at run start. |
| **Source tree** | Virtual files stored in SQLite; never mapped to host files or executed. |
| **App piece** | A composable application in the M1 layer, with an importance weight and typed needs. |
| **Composition canvas** | The M1 free-form placement surface; coordinates are presentation-only. |
| **Composition layer (M1)** | The turn-based systems-composition mode added in `v0.3.0`; now a tutorial scenario. |
| **Dedicated database** | A database socket that isolates one piece from shared-database failure, at a point cost. |
| **Flow** | Weighted share of demand served during an M1 turn, in basis points. |
| **Hypothesis** | A candidate cause selected during M1 diagnosis. |
| **Loadout** | The player's installs and need-to-socket bindings for an M1 turn. |
| **Need (plug)** | A typed requirement declared by an M1 piece. |
| **Point allowance** | The points available on one M1 turn; resets each turn and is never currency. |
| **Repair** | A paid action applied to a copy of an M1 loadout before retrying. |
| **Shared database** | An M1 socket shared by multiple pieces; creates correlated failure. |
| **Socket** | An M1 infrastructure provider for a need. |
| **Target (M1)** | One of the three M1 outcomes: uptime, flow, or remaining points. |
| **Turn** | One compose → resolve → diagnose → result cycle in M1. |
| **Uptime** | Weighted availability across pieces during an M1 turn, in basis points. |
