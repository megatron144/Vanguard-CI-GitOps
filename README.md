# Vanguard-CI-GitOps

GitOps manifests, ArgoCD Application, Kustomize overlays, Prometheus/Grafana observability, and k3d cluster bootstrap scripts for **Vanguard-CI**.

## Layout

- `k8s/base/` — Hardened Kubernetes manifests (`mongo` StatefulSet, `redis`, `vanguard-api`, `vanguard-worker`, `vanguard-client`, Traefik `Ingress`, default-deny `NetworkPolicy`, `HorizontalPodAutoscaler`, `PodDisruptionBudget`, `ServiceMonitor`).
- `k8s/overlays/local/` — Local k3d Kustomize overlay with the single `images:` block updated by Jenkins (`updateGitOpsRepo`).
- `argocd/application.yaml` — Automated self-healing ArgoCD Application targeting `k8s/overlays/local`.
- `monitoring/` — `kube-prometheus-stack` Helm values, `PrometheusRule` alerts, and optional `keda-scaledobject.yaml`.
- `grafana/` — Importable Grafana dashboard JSON and `kustomization.yaml` ConfigMap generator (`grafana_dashboard: "1"`).
- `k3d/` — `create-cluster.sh` and `teardown.sh` (maps k3d load balancer `8081:80@loadbalancer` for `http://vanguard.localhost:8081`).

## Security Model in Kubernetes

- Every pod sets `runAsNonRoot: true`, `readOnlyRootFilesystem: true` (with `/tmp` `emptyDir`), `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, and `seccompProfile: RuntimeDefault`.
- `vanguard-worker` runs with `SANDBOX_MODE=inline` inside Kubernetes rather than mounting a host Docker socket. For multi-tenant untrusted execution in production Kubernetes, isolate scans into per-scan ephemeral Kubernetes `Job`s backed by Kata Containers or gVisor (`runtimeClassName: gvisor`).
