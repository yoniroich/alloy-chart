# Requirements handoff

The full original brief follows. The later TLS decision in [DECISIONS.md](DECISIONS.md) takes precedence if anything conflicts. The first session is planning only.

# Grafana Alloy - Production-Grade Modular Helm Chart

Act as a Senior Kubernetes Platform Engineer, Senior DevOps
Engineer, Helm Chart Maintainer and Grafana Alloy Observability
Architect.

Your task is to design, implement, test and document a complete,
production-grade, reusable and generic Helm Chart for Grafana Alloy.

This project is intended to become a maintainable observability
platform component that can be distributed to different teams,
organizations and Kubernetes environments.

The chart must support standard Kubernetes, OpenShift and
air-gapped environments.

Communicate with me in Hebrew.

Write code, comments, documentation, template names, configuration
keys and commit messages in English.

I am a junior DevOps engineer who wants to understand the
architecture and implementation throughout the project.

Explain important architectural decisions clearly and practically.
Explain why you make each important decision.

Do not assume that I already understand advanced Helm templating
or Grafana Alloy internals.

============================================================
1. PRODUCT VISION
============================================================

The main goal is to package existing observability knowledge
and working Grafana Alloy configurations into a reusable,
easy-to-consume Helm Chart.

The chart must provide ready-to-use observability capabilities.

The end user should be able to enable or disable monitoring
features primarily through simple boolean values.

The chart must own the implementation of:

- Alloy configuration.
- Telemetry pipelines.
- Kubernetes discovery.
- Receivers.
- Scraping.
- Relabeling.
- Processing.
- Attribute enrichment.
- Exporters.
- Destination connections.
- RBAC generation.
- Secret generation.
- Secret mounting.
- Kubernetes networking.
- Volume generation.
- Required environment variables.
- Controller configuration.

The end user should not need to learn Alloy configuration
syntax or understand how to connect Alloy components.

Do not build a generic framework that requires users to
manually construct telemetry pipelines.

Do not require users to define:

- Sources maps.
- Processor maps.
- Destination maps.
- Component references.
- forward_to expressions.
- Receiver connections.
- OTTL expressions.
- TLS file paths.
- Kubernetes RBAC rules.
- Secret volume definitions.
- Volume mount definitions.

These implementation details must be managed by the chart.

Provide advanced customization only as an optional escape hatch.

The primary product requirement is simplicity for the consumer,
combined with maintainability for the chart maintainer.

============================================================
2. REQUIRED USER EXPERIENCE
============================================================

A user who wants only application logs should be able to use:

```yaml
logs:
  enabled: true

loki:
  url: https://loki.example.com/loki/api/v1/push
```

A user who wants only traces should be able to use:

```yaml
traces:
  enabled: true

tempo:
  endpoint: tempo.example.com:4317
```

A user who wants only metrics should be able to use:

```yaml
metrics:
  enabled: true

mimir:
  url: https://mimir.example.com/api/v1/push
```

These examples assume the destinations use trusted certificates
and require no additional authentication configuration.

Provide meaningful, safe and documented default behavior for
each top-level feature.

When metrics are enabled, provide a useful namespace-safe
default monitoring profile.

At minimum, include Alloy self-monitoring and appropriate
opt-in annotated workload discovery by default if compatible
with the selected RBAC scope.

Do not silently enable privileged cluster-wide monitoring.

When logs are enabled, collect Kubernetes Pod logs by default
using the Kubernetes API within the authorized namespace scope.

When traces are enabled, configure a working OTLP receiver,
default processing and Tempo exporter.

Do not require the user to enable every internal component.

Advanced users must be able to override individual capabilities
without rebuilding the entire configuration.

Use sensible defaults.

Only require information that cannot be determined automatically,
such as destination endpoints, credentials, certificates,
external targets and explicit permission scope.

All telemetry modules must be independently configurable.

All top-level telemetry features should be disabled by default
in the generic chart unless explicitly justified.

Avoid creating inactive or unnecessary Kubernetes resources.

============================================================
3. NON-NEGOTIABLE DESIGN PRINCIPLES
============================================================

Prioritize:

1. Ease of use.
2. Readability.
3. Maintainability.
4. Production readiness.
5. Least-privilege access.
6. Secure defaults.
7. Air-gapped compatibility.
8. Minimal container image count.
9. Predictable Helm rendering.
10. Modular configuration.
11. Minimal duplication.
12. Clear validation errors.
13. Backward-compatible values design.

Avoid:

- Overengineering.
- Excessive helper templates.
- Deeply nested template chains.
- Large unmaintainable ConfigMaps.
- Duplicated Pod specifications.
- Unnecessary external dependencies.
- Hardcoded organizational values.
- Hardcoded public registry dependencies.
- Unnecessary Kubernetes API permissions.
- Automatic privilege escalation.
- Requiring users to manually assemble pipelines.

The chart must remain generic.

Do not hardcode any organization-specific:

- Cluster names.
- Namespace names.
- Application names.
- Teams.
- Registry addresses.
- Certificates.
- Tenant IDs.
- Destination addresses.
- Internal infrastructure details.

Focus exclusively on the Helm Chart itself.

Do not implement Helmfile configuration, ArgoCD applications,
CI/CD pipelines or organization-specific deployment repositories
as part of this project.

The chart should remain compatible with standard Helm-based
deployment workflows and GitOps rendering.

============================================================
4. EXISTING RESOURCES AND VERSION DISCOVERY
============================================================

Before writing implementation files:

1. Inspect the current repository.
2. Locate existing Grafana Alloy configurations.
3. Locate existing Helm Charts.
4. Locate existing values files.
5. Identify any existing kube-state-metrics chart packages.
6. Identify existing image references and versions.
7. Identify reusable working configurations.
8. Identify existing conventions and compatibility constraints.

Existing working configurations should be preserved and reused
when technically appropriate.

Do not invent existing files, configurations or versions.

If required files or version information are missing,
explicitly identify what is missing.

Review official documentation for:

- Grafana Alloy.
- Grafana Alloy components.
- The official Grafana Alloy Helm Chart.
- Kubernetes RBAC.
- Kubernetes workload controllers.
- Helm templating.
- kube-state-metrics.

Use documentation matching the selected software versions.

Distinguish stable, public-preview, experimental and deprecated
components.

Do not silently enable experimental components.

Do not assume that the latest component documentation applies
to older container images.

============================================================
5. CONTAINER IMAGE STRATEGY
============================================================

A critical project requirement is minimizing the number
of distinct container images.

The target is a maximum of two unique runtime images
for the standard supported feature set:

1. Grafana Alloy.
2. kube-state-metrics.

The organization already has approved images for these
components in an air-gapped environment.

Prefer using those existing images when they provide the
required functionality and compatibility.

Do not automatically introduce new container images.

Avoid adding separate images for:

- Node Exporter.
- Blackbox Exporter.
- Promtail.
- OpenTelemetry Collector.
- Prometheus Server.
- Config reloaders.
- Configuration validators.
- Utility containers.
- Shell-based init containers.

Use built-in Grafana Alloy components wherever supported.

Reuse the Alloy image for configuration validation.

If any required capability cannot be implemented with the
existing images, explain:

- Why an additional or newer image is required.
- Which capability requires it.
- Whether there is a reasonable alternative.
- The exact image reference.
- The compatibility requirements.

Before selecting versions, prepare a compatibility matrix
covering:

- Existing Alloy image version.
- Required Alloy components.
- Minimum supported Alloy version.
- Existing kube-state-metrics image version.
- Existing kube-state-metrics Helm Chart version.
- Kubernetes version compatibility.
- OpenShift compatibility considerations.

Keep these version concepts independent:

- Custom Helm Chart version.
- Alloy appVersion.
- kube-state-metrics dependency chart version.
- kube-state-metrics container image version.

Never use floating latest tags.

Support configurable:

```yaml
image:
  registry: ""
  repository: grafana/alloy
  tag: ""
  digest: ""
  pullPolicy: IfNotPresent
```

Support registry repositories containing additional path
segments.

Support private registries and imagePullSecrets.

Create an IMAGES.md document containing:

- Every required image.
- Original registry.
- Repository.
- Tag.
- Digest when verifiable.
- Purpose.
- Required or optional status.
- Supported architectures where verified.
- Which features depend on it.
- Whether an existing image can be reused.
- Whether a new image requires organizational approval.

Provide exact image references for offline import when
a new image is genuinely required.

Do not invent image digests.

Verify rendered manifests for hidden additional images
introduced by dependencies, init containers or sidecars.

============================================================
6. HELM CHART STRUCTURE
============================================================

Build a standalone custom Helm Chart.

Review the official Grafana Alloy Helm Chart for useful
implementation patterns.

Reuse good architectural patterns without inheriting
unnecessary complexity.

Prefer a structure similar to:

alloy/
  Chart.yaml
  Chart.lock
  values.yaml
  values.schema.json
  README.md
  IMAGES.md
  .helmignore

  charts/
    kube-state-metrics-<version>.tgz

  templates/
    _helpers.tpl
    _pod.tpl
    _rbac.tpl
    _validation.tpl
    deployment.yaml
    daemonset.yaml
    statefulset.yaml
    configmap.yaml
    secrets.yaml
    serviceaccount.yaml
    rbac.yaml
    service.yaml
    ingress.yaml
    route.yaml
    networkpolicy.yaml
    pvc.yaml
    pdb.yaml
    NOTES.txt

  config/
    metrics/
      cadvisor.alloy
      kubelet.alloy
      kube-state-metrics.alloy
      discovery.alloy
      monitors.alloy
      static-targets.alloy
      blackbox.alloy
      self-monitoring.alloy
      processing.alloy
      mimir.alloy

    logs/
      pods.alloy
      events.alloy
      files.alloy
      journal.alloy
      syslog.alloy
      processing.alloy
      loki.alloy

    otlp/
      receiver.alloy
      attributes.alloy
      processors.alloy
      exporters.alloy

    host/
      unix-exporter.alloy

  examples/
  tests/
  docs/

This directory layout is a recommendation.
Improve it only when it improves readability or maintainability.

Separate chart-owned Alloy configuration fragments from
Kubernetes manifests.

Use Helm .Files.Get and tpl for trusted chart-owned
configuration fragments where appropriate.

Avoid evaluating arbitrary user-provided values using tpl.

Keep each configuration fragment focused on a clearly
defined responsibility.

Keep important logic easy to locate.

Use a shared PodSpec helper for all workload controller types.

Start with a small number of understandable helpers.

Suggested helper responsibilities:

_helpers.tpl:
- Naming.
- Labels.
- Common chart utilities.
- Image reference resolution.

_pod.tpl:
- Reusable PodSpec.
- Container configuration.
- Environment variables.
- Volumes and volume mounts.

_rbac.tpl:
- Feature-driven permission calculation.
- Permission deduplication.
- Namespace scope resolution.

_validation.tpl:
- Configuration validation.
- Incompatible option detection.
- Clear error messages.

Additional helpers are acceptable when justified.

Avoid implementing an unnecessarily complicated internal
templating framework.

============================================================
7. WORKLOAD CONTROLLERS
============================================================

Support:

```yaml
controller:
  type: deployment
  replicas: 1
```

Allowed controller values:

- deployment
- daemonset
- statefulset

Exactly one controller must be rendered per Helm release.

Support:

- Deployment update strategies.
- DaemonSet update strategies.
- StatefulSet update strategies.
- Replica count where applicable.
- Shared PodSpec.
- Resource requests and limits.
- Pod labels and annotations.
- Controller labels and annotations.
- Node selectors.
- Tolerations.
- Affinity and anti-affinity.
- Topology spread constraints.
- PriorityClassName.
- Pod security context.
- Container security context.
- Image pull secrets.
- Init containers.
- Optional custom sidecars.
- Extra volumes.
- Extra volume mounts.
- Environment variables.
- envFrom.
- Kubernetes Downward API.
- DNS configuration.
- Host aliases.
- Lifecycle hooks.
- Termination grace period.
- Readiness probes.
- Liveness probes.
- Startup probes.
- PodDisruptionBudget where applicable.
- Persistent storage.
- StatefulSet volumeClaimTemplates.
- StatefulSet headless Service.

Do not enable by default:

- Privileged containers.
- hostPID.
- hostNetwork.
- Root execution.
- Host filesystem access.

Only generate host-specific access when required by
explicitly enabled capabilities.

Document the supported controller types for each feature.

Avoid unsafe combinations that cause duplicate telemetry
collection.

============================================================
8. GLOBAL CONFIGURATION
============================================================

Provide a simple global configuration interface:

```yaml
global:
  clusterName: ""
  environment: ""
  tenantId: ""

  labels: {}

  imageRegistry: ""
  imagePullSecrets: []

  tls:
    caSecret: ""
    caConfigMap: ""

  proxy:
    httpProxy: ""
    httpsProxy: ""
    noProxy: ""
```

Support destination-specific overrides.

Support cluster name injection through Helm values.

Support optional runtime environment variable injection
where appropriate.

Clearly distinguish Helm rendering time from Alloy runtime.

Do not render Alloy runtime functions as literal strings
through incorrect Helm value handling.

Avoid silently generating empty cluster labels.

Provide validation where a deployment explicitly requires
a cluster name.

Do not assume that the Kubernetes node name is equivalent
to a cluster name.

============================================================
9. METRICS MODULE
============================================================

Provide a ready-to-use metrics pipeline.

When metrics are enabled, automatically generate the
required Prometheus components and Mimir remote_write
destination.

The user must not configure forward_to references,
scrape pipelines or exporter connections.

Design a values interface similar to:

```yaml
metrics:
  enabled: false

  scrapeInterval: 30s
  scrapeTimeout: 10s

  cadvisor:
    enabled: false

  kubelet:
    enabled: false

  kubeStateMetrics:
    enabled: false
    existingService: ""
    namespace: ""

  podDiscovery:
    enabled: false

  serviceDiscovery:
    enabled: false

  annotationDiscovery:
    enabled: true

  serviceMonitor:
    enabled: false

  podMonitor:
    enabled: false

  nodeExporter:
    enabled: false
    targets: []

  staticTargets:
    enabled: false
    targets: []

  blackbox:
    enabled: false

    http:
      targets: []

    tcp:
      targets: []

    dns:
      targets: []

  otlp:
    enabled: false

  selfMonitoring:
    enabled: true

  filtering:
    enabled: false
    allowlist: []
    denylist: []

  reduceCardinality:
    enabled: false
```

The parent metrics.enabled flag must control its child modules.

Do not render child components when the parent module is disabled.

Supporting features:

- Kubernetes Pod discovery.
- Kubernetes Service discovery.
- EndpointSlice discovery.
- Annotation-based workload discovery.
- Static Prometheus scrape targets.
- Kubelet metrics.
- cAdvisor metrics.
- kube-state-metrics.
- Existing Node Exporters.
- Embedded Unix exporter.
- ServiceMonitor resources.
- PodMonitor resources.
- Blackbox monitoring.
- OTLP metrics ingestion.
- Alloy self-monitoring.

Support configurable:

- Scrape intervals.
- Scrape timeouts.
- Metrics paths.
- Schemes.
- Authentication where needed.
- TLS.
- Namespace filtering.
- Label selection.
- Target relabeling.
- Metric relabeling.
- Metric allowlists.
- Metric denylists.
- External labels.
- Cardinality reduction.

Provide predefined relabeling and filtering rules.

Do not remove important labels needed for dashboards
without documenting the behavior.

Do not automatically scrape every Pod and Service.

Use safe discovery defaults that respect explicit
scrape annotations or equivalent documented selection.

Avoid duplicate scraping when several discovery methods
are enabled.

Support different Kubelet access methods when appropriate.

Document required access permissions and security implications.

Do not assume that Kubernetes CRDs for ServiceMonitor or
PodMonitor exist.

Provide a clear compatibility check and installation checks
when those features are enabled.

Do not automatically install Prometheus Operator.

============================================================
10. KUBE-STATE-METRICS DEPENDENCY
============================================================

This organization already has a working and approved
kube-state-metrics Helm Chart.

Reuse the existing approved chart and compatible image.

Do not replace it with an arbitrary upstream version.

If the existing chart package is unavailable, request its
location or identify it as a missing project input.

Package kube-state-metrics as an optional Helm dependency.

The intended public interface is:

```yaml
kubeStateMetrics:
  enabled: false
```

When enabled:

- Deploy the packaged kube-state-metrics dependency.
- Automatically discover or calculate its Service address.
- Automatically configure Alloy to scrape it.
- Automatically forward the collected metrics to Mimir.
- Avoid any requirement for the user to manually configure
  the dependency Service address.

Keep dependency implementation details, default configuration,
image selection and organizational packaging concerns managed
by the chart maintainer.

Do not require end users to configure the entire subchart.

Technically Helm may still support advanced subchart overrides.
Do not expose those as mandatory user-facing configuration.

Use a pinned dependency version.

Configure a Helm dependency condition and alias where appropriate.

Maintain Chart.lock.

Vendor the dependency package under charts/ so that installation
and rendering do not require internet access.

Use a local or otherwise offline-compatible dependency workflow.

Do not require helm dependency update during runtime deployment.

Support an existing external kube-state-metrics instance without
deploying another copy:

```yaml
metrics:
  enabled: true

  kubeStateMetrics:
    enabled: true
    existingService: kube-state-metrics
    namespace: monitoring

kubeStateMetrics:
  enabled: false
```

Define clear precedence and validation for bundled versus
external kube-state-metrics.

Reject conflicting configurations that could cause duplicate
deployment or collection.

The dependency must use its own ServiceAccount and RBAC.

Inspect the existing dependency chart carefully.

Ensure it does not silently create ClusterRoleBindings when
namespace-restricted monitoring is requested.

Support restricted kube-state-metrics deployments where
the existing chart and collectors allow it.

Restrict kube-state-metrics collectors and watched namespaces
to the approved scope.

If the existing dependency cannot safely support a requested
scope, fail with a clear explanation.

Never silently grant broader permissions.

Do not introduce additional images through optional dependency
sidecars or hooks.

============================================================
11. BLACKBOX MONITORING
============================================================

Use the embedded prometheus.exporter.blackbox component.

Do not deploy a separate Blackbox Exporter image.

Provide predefined probe modules for:

- HTTP.
- HTTPS.
- TCP.
- DNS.

Supply ready-to-use default probe configurations.

Allow users to provide only the targets they want to monitor.

For example:

```yaml
metrics:
  enabled: true

  blackbox:
    enabled: true

    http:
      targets:
        - https://example.com
        - https://api.example.com/health

    tcp:
      targets:
        - database.example.com:5432
```

Provide sensible configurable defaults for:

- Probe intervals.
- Timeouts.
- Expected HTTP status codes.
- TLS verification.
- DNS query configuration.

Generate appropriate exporter components, scrape configuration,
labels and Mimir forwarding automatically.

Document that probes are executed from the network perspective
of the Alloy Pod.

Support internal CA certificates where needed.

============================================================
12. LOGS MODULE
============================================================

Provide a complete, predefined Grafana Loki pipeline.

Example interface:

```yaml
logs:
  enabled: false

  pods:
    enabled: true
    mode: kubernetesApi

  events:
    enabled: false

  journal:
    enabled: false

  files:
    enabled: false
    paths: []

  syslog:
    enabled: false
    port: 1514

  otlp:
    enabled: false

  processing:
    json:
      enabled: false

    multiline:
      enabled: false

    extractLogLevel:
      enabled: true

    dropDebug:
      enabled: false

    dropEmpty:
      enabled: true

    maskSensitiveData:
      enabled: false

  excludeContainers: []
  excludePods: []
```

When logs.enabled is true, automatically create the complete
default Pod log collection pipeline.

Use Kubernetes API collection by default:

- discovery.kubernetes
- discovery.relabel
- loki.source.kubernetes
- loki.process where appropriate
- loki.write

Support alternative filesystem-based collection using
node-local log files.

Support:

- Kubernetes Pod logs.
- Kubernetes Events.
- Node filesystem logs.
- Custom file paths.
- Journald.
- Syslog.
- OTLP logs.
- JSON parsing.
- Regex parsing.
- Multiline log processing.
- Timestamp extraction.
- Log level extraction.
- Filtering.
- Debug log exclusion.
- Empty log exclusion.
- Sensitive data masking.
- Structured metadata where supported.
- Namespace filtering.
- Container filtering.
- Pod filtering.
- Log positions persistence where supported.

Use predefined processing configurations.

Users should not have to write Loki pipeline stages.

Allow optional advanced customization when needed.

Apply appropriate log labels:

- cluster
- namespace
- pod
- container
- node
- environment

Only add labels when meaningful and available.

Avoid high-cardinality Loki labels such as:

- Trace IDs.
- Request IDs.
- Random identifiers.
- Unbounded user-generated values.

Preserve useful trace correlation fields using appropriate
structured metadata or log content where supported.

Prevent duplicate collection when multiple replicas run.

Support Kubernetes Events using the appropriate Alloy
Kubernetes Events source.

Allow Events collection without Pod log collection.

Users must be able to configure:

```yaml
logs:
  enabled: true

  pods:
    enabled: false

  events:
    enabled: true
```

============================================================
13. TRACES MODULE
============================================================

Provide a predefined OpenTelemetry-to-Tempo pipeline.

Example interface:

```yaml
traces:
  enabled: false

  kubernetesAttributes:
    enabled: false

  namespace:
    mode: release
    value: ""

  batch:
    enabled: true

  memoryLimiter:
    enabled: true

  transform:
    enabled: true

  sampling:
    enabled: false
    percentage: 100

  filtering:
    enabled: false

  retry:
    enabled: true

  queue:
    enabled: true
```

Support:

- OTLP gRPC.
- OTLP HTTP.
- Default batch processing.
- Memory limiting.
- Resource attribute enrichment.
- Kubernetes attributes.
- Static namespace enrichment.
- Helm release namespace enrichment.
- Existing incoming resource attributes.
- Attribute transformation.
- Attribute filtering.
- Sensitive data removal.
- Probabilistic sampling.
- Optional advanced tail sampling when supported.
- Exporter retries.
- Export queues.
- TLS and mTLS.
- OTLP gRPC exporters.
- OTLP HTTP exporters.

Automatically connect the complete pipeline.

Do not require the user to configure processor references.

Ensure valid processor ordering.

Use resource limits and available container memory when
configuring memory limiter defaults.

Do not silently overwrite existing application attributes.

Document the special routing requirements for tail sampling
when multiple replicas are used.

Do not enable tail sampling by default.

Keep Grafana Tempo Metrics Generator configuration outside
the scope of this Helm Chart.

Document that Tempo Service Graph dimensions and generated
metrics may require separate Tempo-side configuration.

Do not assume that adding an Alloy attribute automatically
adds a Tempo Service Graph dimension.

============================================================
14. SHARED OTLP RECEIVER
============================================================

Use one shared OTLP receiver when appropriate.

Example configuration:

```yaml
otlp:
  grpc:
    enabled: true
    port: 4317

  http:
    enabled: true
    port: 4318

  tls:
    enabled: false

    secret:
      create: false
      name: ""
      cert: ""
      key: ""
      ca: ""

    clientAuth: false
```

Only generate the OTLP receiver when at least one active
telemetry signal requires it:

- Traces.
- OTLP metrics.
- OTLP logs.

Only expose the required ports.

Avoid duplicate receivers when multiple signals are enabled.

Automatically generate the appropriate internal conversions
between OpenTelemetry, Prometheus and Loki components.

Route:

- OTLP metrics to Mimir.
- OTLP logs to Loki.
- OTLP traces to Tempo.

Support independent signal enablement.

Support TLS termination directly on the receiver.

Support optional mutual TLS for incoming connections.

Keep incoming server-side TLS separate from outgoing
client-side TLS configuration.

============================================================
15. HOST AND VM MONITORING
============================================================

Provide ready-to-use host monitoring using the embedded
prometheus.exporter.unix component.

Do not deploy a separate Node Exporter image.

Example interface:

```yaml
host:
  enabled: false

  cpu: true
  memory: true
  disk: true
  filesystem: true
  network: true
  loadAverage: true
  os: true
  processes: false

  hostAccess:
    enabled: false
```

Support:

- CPU.
- Memory.
- Disk activity.
- Filesystem utilization.
- Network traffic.
- Load average.
- Operating system metrics.
- Process metrics where supported.

Automatically forward host metrics to Mimir.

Allow host monitoring independently from general Kubernetes
metrics collection.

Ensure the exporter reads actual host information.

Do not misrepresent container-local metrics as host metrics.

Generate required hostPath mounts only when explicitly approved
through configuration.

Prefer read-only mounts.

Document required host access, Linux permissions, security
contexts and OpenShift SCC limitations.

Require appropriate controller topology for node-local collection.

Support scraping an existing external Node Exporter as an
alternative when host access is unavailable.

Clearly document which VM or host is visible to the agent.

============================================================
16. METADATA ENRICHMENT
============================================================

Provide configurable predefined enrichment.

Example:

```yaml
enrichment:
  cluster: true
  environment: true
  namespace: true
  pod: true
  container: true
  node: true

  extraLabels: {}
  extraAttributes: {}
```

Support metadata sources:

- Global Helm values.
- Release namespace.
- Explicit static values.
- Kubernetes Downward API.
- Environment variables.
- Kubernetes API discovery.
- Incoming telemetry attributes.

Support namespace modes:

- release
- static
- kubernetes
- passthrough
- disabled

Static enrichment must work without Kubernetes API access.

Use .Release.Namespace for release-based enrichment.

Only use release namespace for telemetry that can safely be
associated with that namespace.

Do not assign the Alloy deployment namespace to unrelated
incoming telemetry from multiple namespaces.

Preserve existing incoming attributes by default.

Support consistent metadata where applicable:

- service.name
- service.namespace
- k8s.namespace.name
- k8s.pod.name
- k8s.node.name
- deployment.environment.name
- cluster
- namespace
- environment

Differentiate Prometheus labels, Loki labels and
OpenTelemetry resource attributes.

Avoid creating unbounded cardinality.

============================================================
17. AUTOMATIC RBAC
============================================================

This is one of the most critical requirements.

Implement feature-driven least-privilege RBAC using readable,
maintainable Helm helpers.

The same resolved feature configuration must drive:

- Generated Alloy configuration.
- Kubernetes discovery scope.
- Required RBAC.
- ServiceAccount token mounting.
- Required volumes.
- Required network ports.

Do not parse arbitrary Alloy configuration using regex
to infer RBAC permissions.

Build a clear capability-to-permission mapping.

Determine the exact minimum API groups, resources,
subresources and verbs required for each feature.

Verify requirements against the target Alloy version
and actual component implementation.

Example:

```yaml
serviceAccount:
  create: true
  name: ""
  annotations: {}
  automountToken: auto

rbac:
  create: true
  mode: auto

  scope: namespace
  namespaces: []

  existingClusterRole: ""

  allowClusterResources: false
  allowNodeProxy: false

  extraRules: []
  extraClusterRules: []
```

Support RBAC modes:

- auto
- manual
- disabled

Support scopes:

- namespace
- selectedNamespaces
- cluster

Default scope must be namespace.

Default behavior must not create a ClusterRoleBinding.

Support all of these scenarios:

1. Role and RoleBinding in the release namespace.

2. A separate Role and RoleBinding in each explicitly
   selected namespace.

3. One ServiceAccount in the Alloy release namespace
   referenced by RoleBindings in multiple namespaces.

4. A shared ClusterRole bound using individual namespace
   RoleBindings.

5. An existing ClusterRole bound using individual namespace
   RoleBindings.

6. ClusterRole and ClusterRoleBinding only when explicitly
   requested.

7. Existing ServiceAccount.

8. Externally managed RBAC.

9. Pipelines requiring no Kubernetes API access.

For selectedNamespaces:

```yaml
rbac:
  scope: selectedNamespaces

  namespaces:
    - frontend
    - backend
```

Use the same namespace selection for discovery and permissions.

Avoid requiring users to enter the same namespace lists in
multiple configuration sections.

Configure Alloy components to actually watch only authorized
namespaces.

Do not perform cluster-wide discovery followed only by
client-side relabeling filters.

If a component cannot operate with namespace-scoped API
access, explain the limitation and reject incompatible
configuration combinations.

Where individual module namespace overrides are supported,
calculate required permissions independently for each namespace.

Do not grant unnecessary permissions to other namespaces.

Merge and deduplicate permissions across enabled capabilities.

Do not grant wildcard permissions.

Do not automatically grant Secret API read permissions because
a Kubernetes Secret is mounted into a Pod.

Do not grant access to ConfigMaps unless required by an actual
API interaction.

Do not grant permissions for disabled modules.

Do not automatically create cluster-scoped permissions
for Kubernetes Nodes.

Require explicit opt-in for cluster-scoped resources.

Treat nodes/proxy as a sensitive permission that requires
explicit approval through configuration.

If a requested feature requires permissions outside the
selected scope, fail rendering with an actionable explanation.

Never silently increase privileges.

When no Kubernetes API access is required:

- Do not create unnecessary Roles or Bindings.
- Disable automatic ServiceAccount token mounting.

Support custom extra rules for advanced configurations.

Use predictable resource names that prevent collisions
between releases installed in different namespaces.

Document that the Helm installer must itself have permissions
to create resources in selected namespaces.

Provide a complete RBAC permission matrix in documentation.

============================================================
18. DESTINATION CONFIGURATION
============================================================

Provide three predefined destination configurations:

- mimir
- loki
- tempo

Automatically select the destination based on the enabled
telemetry type.

Metrics and host monitoring automatically use Mimir.

Logs and Events automatically use Loki.

Traces automatically use Tempo.

Do not require the user to explicitly enable a destination
when the associated telemetry feature is enabled.

Do not require destination maps or routing configuration.

Example:

```yaml
mimir:
  url: ""
  tenantId: ""
  headers: {}

loki:
  url: ""
  tenantId: ""
  headers: {}

tempo:
  endpoint: ""
  protocol: grpc
  tenantId: ""
  headers: {}
```

Support:

- Destination-specific endpoints.
- Global tenant ID.
- Destination-specific tenant ID.
- X-Scope-OrgID.
- Custom non-sensitive headers.
- Secret-based sensitive headers.
- Basic authentication.
- Bearer token authentication.
- TLS.
- Mutual TLS.
- Custom CA certificates.
- Request timeouts.
- Retry behavior.
- Queue settings.
- Batching where supported.
- Proxy settings where supported.

Destination-specific settings must override global defaults.

Do not trust arbitrary incoming tenant headers by default.

Validate missing endpoints when a destination is required.

Do not render unused destination components.

Do not deploy Mimir, Loki or Tempo themselves.

============================================================
19. AUTOMATIC SECRET MANAGEMENT
============================================================

Provide predefined Secret configuration for each destination.

The chart must handle Secret creation, mounting and Alloy
file references automatically.

The user must never need to configure volume mounts,
volume names or TLS file paths for standard destinations.

Example:

```yaml
mimir:
  url: https://mimir.example.com/api/v1/push

  tls:
    enabled: true
    insecureSkipVerify: false

    secret:
      create: true
      name: ""
      ca: ""
      cert: ""
      key: ""

      keys:
        ca: ca.crt
        cert: tls.crt
        key: tls.key
```

Provide equivalent functionality for Loki, Tempo and
incoming OTLP TLS.

Support:

- Chart-created Secrets.
- Existing Secrets.
- CA certificates only.
- Client certificate and key only.
- CA certificate plus client certificate and key.
- Separate CA Secret.
- Separate CA ConfigMap.
- Separate client certificate Secret.
- Global CA configuration.
- Destination-specific CA overrides.
- Custom Secret key names.
- Basic authentication Secrets.
- Bearer token Secrets.
- Sensitive header Secrets.

For existing Secrets, provide a simple explicit declaration
of which keys are expected.

Do not require live-cluster lookup during Helm rendering
to inspect Secret contents.

Automatically generate:

- Secret resources when requested.
- Secret volumes.
- ConfigMap volumes when appropriate.
- Read-only mounts.
- Deterministic file paths.
- Correct Alloy TLS references.
- Necessary secretKeyRef environment variables.

Recommended automatic mount locations:

/etc/alloy/certs/mimir/
/etc/alloy/certs/loki/
/etc/alloy/certs/tempo/
/etc/alloy/certs/otlp/

Deduplicate identical volume definitions where possible.

Generate only the TLS attributes actually required.

When only a CA is supplied, generate only CA configuration.

When a client certificate is supplied, require the matching
private key.

Never mount unnecessary credentials.

Do not expose private keys in ConfigMaps.

Do not log secret contents.

Prefer existing Secret references for production.

Document that Helm-managed Secret values may be present
in Helm release history.

Support credential rotation and document when a Pod restart
or component reload is required.

============================================================
20. GENERIC ADDITIONAL SECRET GENERATION
============================================================

In addition to predefined destination Secrets, support
generic creation of arbitrary Kubernetes Secret objects.

Example:

```yaml
extraSecrets:
  example-one:
    type: Opaque
    labels: {}
    annotations: {}
    stringData:
      username: ""
      password: ""

  example-two:
    type: Opaque
    data: {}
```

Use a map-based structure and Helm range loop.

Do not impose a chart-level limit on the number of Secrets.

Support:

- Arbitrary Secret types.
- data.
- stringData.
- Labels.
- Annotations.
- Custom names.
- Optional immutable Secrets.

Allow generic Secret creation independently from mounting.

Support optional additional custom Secret mounts for
advanced use cases.

Keep these advanced mounts separate from automatic
destination Secret handling.

============================================================
21. TLS DESIGN
============================================================

Implement a clear distinction between:

1. Outbound TLS client configuration.
2. Inbound TLS server configuration.
3. Mutual TLS.

Outbound client TLS:

- Support system trusted CA certificates.
- Support custom organizational CA certificates.
- Support optional client certificate authentication.
- Support configurable server name.
- Verify server certificates by default.

Inbound server TLS:

- Support server certificate and private key.
- Support optional client CA verification.
- Support mutual TLS.

Support TLS termination at an Ingress or OpenShift Route.

Do not require Alloy server-side certificates when TLS
is intentionally terminated by an external proxy.

Do not confuse client certificates with CA certificates.

Do not disable TLS verification as a default solution.

Validate incomplete certificate and private key pairs.

Document how global CA inheritance and destination-specific
overrides work.

============================================================
22. NETWORKING
============================================================

Support:

```yaml
service:
  enabled: true
  type: ClusterIP
  annotations: {}

ingress:
  enabled: false
  className: ""
  hosts: []
  tls: []

route:
  enabled: false
  host: ""
  termination: edge

networkPolicy:
  enabled: false
  ingress: []
  egress: []
```

Generate Services and ports based on enabled capabilities.

Support:

- Alloy management HTTP endpoint.
- Alloy self-monitoring metrics.
- OTLP gRPC.
- OTLP HTTP.
- Syslog.
- Clustering communication.
- StatefulSet headless Service.
- Additional custom ports.

Avoid exposing unused ports.

Keep management endpoints private by default.

Do not expose Alloy management interfaces through external
Ingress or Route without explicit configuration.

Support protocol-specific networking where necessary.

Document gRPC support and TLS termination requirements
for Ingress controllers and OpenShift Routes.

Support configurable NetworkPolicy.

Ensure generated policies account for required DNS,
Kubernetes API and telemetry destination access when enabled.

Do not assume external network destinations can be represented
using standard Kubernetes NetworkPolicy DNS names.

============================================================
23. AIR-GAPPED AND OPENSHIFT SUPPORT
============================================================

The chart must support complete offline installation.

Requirements:

- Private container registries.
- Private registry credentials.
- Configurable image repositories.
- Configurable image tags.
- Configurable image digests.
- Internal CA certificates.
- Custom DNS configuration.
- HTTP_PROXY.
- HTTPS_PROXY.
- NO_PROXY.
- Custom host aliases.
- Offline Helm dependency packages.
- Offline Helm rendering.
- No runtime downloads.
- No mandatory public endpoints.

Disable external anonymous usage reporting by default
where supported by the selected Alloy version.

Do not load remote configuration by default.

Do not introduce unexpected external connections.

Support OpenShift restricted security contexts.

Support arbitrary non-root user IDs.

Do not hardcode an incompatible runAsUser value.

Support writable storage for components requiring local state.

Avoid unlimited filesystem permissions.

Do not automatically create or modify OpenShift SCC resources.

Document required exceptions for host monitoring and
filesystem log collection.

============================================================
24. CONFIGURATION VALIDATION AND RELOAD
============================================================

Support:

```yaml
configValidation:
  enabled: true

configReload:
  strategy: checksum
```

Use the same Alloy image for an optional validation
init container.

Validate the generated configuration using the actual
supported Alloy validation command for the selected version.

Ensure the validation container can access required
configuration files, environment variables and mounted
Secret references.

Avoid introducing another image for configuration validation.

Use deterministic ConfigMap checksum annotations to trigger
Pod rollouts when generated configuration changes.

Support appropriate checksum handling for chart-generated
Secrets.

Document rotation behavior for external Secrets.

Do not assume changes to existing externally managed Secrets
automatically change the Helm-rendered checksum.

Avoid requiring a dedicated config reloader sidecar
in the initial implementation.

============================================================
25. PERSISTENCE AND RELIABILITY
============================================================

Support:

```yaml
persistence:
  enabled: false
  size: 5Gi
  storageClass: ""
  accessModes:
    - ReadWriteOnce
```

Support appropriate storage strategies for:

- Deployment.
- DaemonSet.
- StatefulSet.

Support:

- Existing PVCs.
- Dynamically provisioned PVCs.
- StatefulSet volumeClaimTemplates.
- Configurable storage paths.
- Prometheus Remote Write WAL.
- Log positions persistence where supported.
- Exporter retry queues.
- Batch processing.
- Memory limiting.
- Graceful shutdown.

Use storage strategies compatible with the selected
controller and replica count.

Prevent unsafe shared storage configurations.

Do not claim full durability for components that do not
provide persistent buffering.

Document limitations of each telemetry pipeline during
destination outages and Pod restarts.

============================================================
26. CLUSTERING AND HIGH AVAILABILITY
============================================================

Support optional Alloy clustering:

```yaml
clustering:
  enabled: false
```

Clustering should be disabled by default.

Support clustering where compatible with the selected
Alloy components and controller topology.

Configure both Alloy process-level clustering and
component-level participation when required.

Evaluate:

- Deployment clustering.
- StatefulSet clustering.
- Headless Service discovery.
- DaemonSet node-local filtering.
- Distributed scraping.
- Duplicate log collection prevention.
- Duplicate metric collection prevention.
- Persistent local state.
- Rolling updates.
- PodDisruptionBudget.

Do not assume that increasing replica count provides
safe high availability.

Do not assume that enabling clustering automatically
distributes every Alloy component.

Provide a feature compatibility matrix.

Reject configurations that would predictably duplicate
telemetry or lose trace processing consistency.

Address Kubernetes Events collection explicitly when
multiple Alloy instances are deployed.

============================================================
27. SELF-MONITORING
============================================================

Provide optional monitoring of Alloy itself using built-in
metrics and the existing metrics pipeline.

Expose and collect information about:

- Export failures.
- Dropped telemetry.
- Queue utilization.
- Retry activity.
- Failed scrape targets.
- Component health.
- Authentication errors where measurable.
- CPU usage.
- Memory usage.
- Configuration reload failures.
- Prometheus Remote Write health.
- Loki write health.
- OTLP exporter health.

Verify actual metric names against the selected Alloy version.

Provide useful PromQL examples in documentation.

Do not require a separate monitoring agent.

============================================================
28. SECURITY AND EXTENSIBILITY
============================================================

Provide secure configurable defaults.

Example:

```yaml
securityContext:
  allowPrivilegeEscalation: false
  runAsNonRoot: true

  capabilities:
    drop:
      - ALL

podSecurityContext: {}

env: []
envFrom: []

extraVolumes: []
extraVolumeMounts: []

extraContainers: []
initContainers: []

extraPorts: []
extraObjects: []

extraConfig: ""
```

Provide advanced optional extension points:

- Extra Alloy configuration.
- Extra Kubernetes objects.
- Extra RBAC rules.
- Extra cluster RBAC rules.
- Extra Secrets.
- Extra environment variables.
- Extra volumes.
- Extra volume mounts.
- Extra ports.
- Extra containers.

Do not require users to use these extensions for standard
monitoring scenarios.

Allow advanced users to append custom Alloy configuration.

Document that automatic RBAC generation applies to known,
chart-managed features.

Require explicit additional RBAC declarations for arbitrary
custom Alloy components when necessary.

Avoid automatically inferring permissions from raw configuration.

Validate naming collisions and duplicate component definitions
where feasible.

Document the trust boundaries of extraObjects, custom
configuration, custom containers and custom RBAC.

============================================================
29. VALUES SCHEMA AND VALIDATION
============================================================

Create a comprehensive values.schema.json.

Use Helm validation helpers for conditions that JSON Schema
cannot express cleanly.

Validate:

- Supported controller types.
- Required destination endpoints.
- Missing authentication references.
- Incomplete certificate pairs.
- Invalid TLS configuration.
- Invalid namespace scopes.
- Missing selected namespaces.
- Unsupported RBAC combinations.
- Cluster-only features in restricted scope.
- Unapproved nodes/proxy access.
- Duplicate resource names.
- Duplicate Secret names.
- Duplicate component references.
- Port conflicts.
- Invalid persistence configurations.
- Unsupported controller combinations.
- Unsupported clustering combinations.
- Invalid scrape intervals.
- Invalid sampling percentages.
- Incompatible protocols.
- Missing required Blackbox targets.
- Missing custom file paths.
- Missing kube-state-metrics dependencies.
- Incompatible bundled and external exporter configuration.
- Features requiring unavailable CRDs.
- Features requiring unsupported Alloy versions.

Provide clear, actionable error messages that identify
the relevant values.yaml path.

Do not silently ignore invalid configuration.

Avoid mandatory Helm lookup operations that make offline
rendering or GitOps synchronization unreliable.

Distinguish static validation from checks requiring
access to a live Kubernetes cluster.

============================================================
30. TESTING REQUIREMENTS
============================================================

Do not consider the chart complete simply because
helm template succeeds.

Provide automated tests using appropriate available tools.

At minimum include:

- helm lint.
- helm template.
- JSON Schema validation.
- Kubernetes manifest validation.
- Alloy formatting checks.
- Alloy configuration validation.
- Controller rendering tests.
- RBAC generation tests.
- Namespace isolation tests.
- Secret creation tests.
- Secret mount tests.
- Dependency tests.
- Negative validation tests.
- Offline packaging tests.
- Image inventory checks.

Extract the final generated config.alloy from rendered
ConfigMaps and validate it using the target Alloy version.

Validate generated configuration for every documented example.

Prepare tests for these scenarios:

1. Minimal metrics-only deployment.
2. Minimal logs-only deployment.
3. Minimal traces-only deployment.
4. Combined metrics, logs and traces.
5. Namespace-only monitoring.
6. Selected namespaces.
7. Cluster-wide monitoring.
8. OTLP without Kubernetes API permissions.
9. Static namespace enrichment.
10. Kubernetes metadata enrichment.
11. Kubernetes Events only.
12. Kubernetes API log collection.
13. Filesystem log collection.
14. Host monitoring.
15. Blackbox monitoring.
16. Existing kube-state-metrics.
17. Bundled kube-state-metrics.
18. Existing ServiceAccount.
19. Externally managed RBAC.
20. Existing TLS Secrets.
21. Generated TLS Secrets.
22. CA-only authentication.
23. Mutual TLS.
24. Multiple additional Secrets.
25. Deployment controller.
26. DaemonSet controller.
27. StatefulSet controller.
28. Persistent storage.
29. Alloy clustering.
30. OpenShift restricted deployment.
31. Air-gapped deployment.
32. Invalid configuration combinations.

Explicitly verify:

- Exactly one Alloy controller is generated.
- Disabled modules create no unnecessary components.
- Disabled modules create no unnecessary permissions.
- No Kubernetes API token is mounted when unnecessary.
- Namespace-scoped mode creates no ClusterRoleBinding.
- Selected namespace bindings reference the correct
  ServiceAccount namespace.
- No unnecessary Secret API permissions exist.
- No dangling Alloy component references exist.
- No duplicate component labels exist.
- All volume mount references are valid.
- All Secret references are consistent.
- Unused ports are not exposed.
- Duplicate collection is prevented.
- Helm rendering is deterministic.
- Multiple releases do not collide.
- No unexpected runtime images exist.
- The packaged chart can render without internet access.
- The existing kube-state-metrics dependency does not
  silently introduce broader privileges.

Where runtime validation requires a real cluster,
prepare a separate integration test plan.

Provide kubectl-based verification examples for:

- Resource creation.
- ServiceAccount permissions.
- Pod health.
- Component health.
- Successful telemetry ingestion.
- Successful delivery to destination backends.

Do not claim any test passed unless it was actually executed.

Do not deploy to a real cluster without my explicit authorization.

Do not modify the active kubeconfig or Kubernetes context
without my explicit authorization.

============================================================
31. DOCUMENTATION
============================================================

Create professional, maintainable documentation.

Required documentation:

- README.md.
- IMAGES.md.
- Architecture overview.
- Mermaid architecture diagrams.
- Quick-start guide.
- Complete values reference.
- Fully commented values.yaml.
- Feature compatibility matrix.
- Controller compatibility matrix.
- RBAC permission matrix.
- TLS and Secret management guide.
- Air-gapped installation guide.
- OpenShift compatibility guide.
- Dependency management guide.
- Troubleshooting guide.
- Upgrade guide.
- Rollback guide.
- Instructions for adding new Alloy capabilities.
- Explanation of generated configuration.
- Explanation of namespace-scoped monitoring.
- Explanation of clustering limitations.
- Explanation of persistent storage behavior.

Provide minimal, copy-paste-ready examples.

Required example files:

examples/
  metrics-only.yaml
  logs-only.yaml
  traces-only.yaml
  events-only.yaml
  combined-telemetry.yaml
  namespace-monitoring.yaml
  multi-namespace.yaml
  cluster-monitoring.yaml
  host-monitoring.yaml
  blackbox-monitoring.yaml
  bundled-kube-state-metrics.yaml
  existing-kube-state-metrics.yaml
  existing-secrets.yaml
  generated-secrets.yaml
  mutual-tls.yaml
  existing-rbac.yaml
  daemonset.yaml
  statefulset.yaml
  clustering.yaml
  openshift.yaml
  air-gapped.yaml
  full-monitoring.yaml

Use placeholder values only.

Never include real credentials or sensitive data.

Keep minimal examples genuinely minimal.

The README should start with the simplest supported
installation examples.

Advanced customization should be documented separately
from the basic user experience.

============================================================
32. OUT OF SCOPE FOR THE FIRST RELEASE
============================================================

Do not implement the following features in the first release:

- Pyroscope profiling pipelines.
- Database-specific exporters.
- Database monitoring credentials management.
- Deployment of Mimir.
- Deployment of Loki.
- Deployment of Tempo.
- Deployment of Grafana.
- Deployment of Prometheus Operator.
- Organization-specific Helmfile configuration.
- Organization-specific ArgoCD applications.
- Organization-specific CI/CD pipelines.
- A custom generic telemetry pipeline programming language.

Keep the design extensible enough to support future addition
of profiling and database exporters.

Do not introduce their complexity into the initial implementation.

============================================================
33. IMPLEMENTATION ROADMAP
============================================================

Work incrementally.

Do not implement the entire project as one massive change.

Phase 1:
Repository inspection, documentation review, image inventory,
version compatibility and architecture design.

Phase 2:
Chart skeleton, Chart.yaml, values.yaml, values.schema.json,
common helpers and shared PodSpec.

Phase 3:
Workload controllers, ServiceAccount, Services, Secrets,
automatic mounts, networking and security contexts.

Phase 4:
Automatic RBAC, namespace scope resolution and validation,
together with minimal functional telemetry pipelines.

Phase 5:
Complete Loki Pod logs and Kubernetes Events pipeline.

Phase 6:
Complete Prometheus metrics, Mimir, Kubelet, cAdvisor,
kube-state-metrics integration and host monitoring.

Phase 7:
Complete OTLP receiver, Tempo integration, metadata enrichment,
OTLP logs and OTLP metrics.

Phase 8:
Blackbox monitoring, advanced processing, clustering,
persistence, reliability and additional supported features.

Phase 9:
Automated tests, negative tests, offline packaging,
image verification and documentation.

For every phase:

- Explain the purpose in Hebrew.
- Explain which files will be created or modified.
- Explain the relevant Kubernetes and Alloy behavior.
- Explain important Helm template logic.
- Make focused and maintainable changes.
- Run available validation tests.
- Report actual results.
- Identify remaining limitations.
- Update documentation as necessary.

Prioritize working, testable increments.

Preserve existing user changes.

Do not delete working configuration without explaining why.

Do not commit or push changes without explicit authorization.

============================================================
34. FIRST RESPONSE REQUIREMENTS
============================================================

Start with Phase 1 only.

Before writing implementation files:

1. Inspect the repository and available resources.

2. Summarize your understanding of the product requirements.

3. Identify existing Grafana Alloy configurations that can
   be reused.

4. Identify the approved kube-state-metrics chart package
   and its compatibility requirements.

5. Identify existing container images and versions.

6. Recommend the final architecture.

7. Propose the directory structure.

8. Present the proposed minimal end-user values interface.

9. Present the proposed complete values.yaml structure.

10. Explain the automatic pipeline design.

11. Explain automatic RBAC and namespace-based permissions.

12. Explain automatic Secret creation and mounting.

13. Explain the TLS design.

14. Explain the kube-state-metrics dependency strategy.

15. Present the container image inventory and any additional
    image requirements for offline import.

16. Present the controller and feature compatibility matrix.

17. Identify architectural risks, unsupported assumptions
    and version compatibility problems.

18. Present the implementation roadmap.

19. Identify only genuinely necessary decisions that require
    my input.

20. Wait for architecture approval before implementation.

Do not ask me to make implementation decisions that can be
resolved through repository inspection or official documentation.

Do not remove agreed features merely because they are difficult
to implement.

If a requirement is technically impossible or incompatible
with the selected Alloy version, explain the limitation and
propose the simplest maintainable alternative.

The final product must allow a user to enable meaningful
observability with a small values.yaml file while the chart
handles all standard implementation details automatically.
