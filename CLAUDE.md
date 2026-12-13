# Project Instructions

## Project Overview

This project implements a production-grade modular
Grafana Alloy Helm Chart.

The complete project requirements are documented in:

- docs/REQUIREMENTS.md

## Context Management

At the beginning of each development session:

1. Read docs/REQUIREMENTS.md.
2. Read docs/ARCHITECTURE.md if available.
3. Read docs/DECISIONS.md if available.
4. Read docs/PROGRESS.md if available.
5. Inspect relevant existing implementation files.

Treat approved project requirements and architectural
decisions as the source of truth.

## Core Principles

- Simple boolean-driven end-user configuration.
- Predefined telemetry pipelines.
- Automatic least-privilege RBAC.
- Namespace-scoped permissions by default.
- Automatic Secret creation and mounting.
- Air-gapped compatibility.
- Maximum two standard runtime images.
- Reuse the existing approved kube-state-metrics chart.
- Prefer readable and maintainable Helm templates.
- Avoid unnecessary complexity.

## TLS Decision

The organization uses a shared internal CA for Mimir,
Loki and Tempo.

Support a global CA Secret with destination-specific
overrides.

Support independent client certificates and private keys
for each destination.

Keep the chart generic and do not hardcode these values.

## Development Workflow

- Communicate with the user in Hebrew.
- Write code and documentation in English.
- Work incrementally.
- Explain important implementation decisions.
- Do not silently change approved requirements.
- Do not introduce unnecessary dependencies.
- Validate changes before completing each phase.
- Never claim a test passed unless it was executed.
- Never commit credentials or private keys.
- Do not deploy to a real cluster without approval.

## Documentation Maintenance

After each completed phase:

- Update docs/PROGRESS.md.
- Record architectural decisions in docs/DECISIONS.md.
- Update docs/ARCHITECTURE.md when appropriate.
- Update relevant user documentation.
- Record executed tests and remaining limitations.

Keep documentation accurate and concise.

## Reference Material

The references directory contains existing configurations
provided for learning and compatibility purposes.

Do not modify reference files.

Do not copy organization-specific values into the generic chart.

## Phase gate

The initial session is architecture and roadmap only. Do not implement, install dependencies, or deploy before user approval. Later approved decisions in `docs/DECISIONS.md` supersede conflicting details in the original brief.
