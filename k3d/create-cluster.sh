#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-vanguard}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "[1/6] Ensuring k3d cluster '${CLUSTER_NAME}' exists..."
if ! k3d cluster list | awk '{print $1}' | grep -qx "${CLUSTER_NAME}"; then
  k3d cluster create "${CLUSTER_NAME}" --servers 1 --agents 2 -p "8081:80@loadbalancer"
else
  echo "Cluster '${CLUSTER_NAME}' already exists."
fi

echo "[2/6] Importing locally built Vanguard images if present..."
for img in debarr/vanguard-api:latest debarr/vanguard-worker:latest debarr/vanguard-client:latest debarr/vanguard-sandbox:latest; do
  if docker image inspect "${img}" >/dev/null 2>&1; then
    k3d image import "${img}" -c "${CLUSTER_NAME}"
  else
    echo "Skipping import of ${img} (not present locally; cluster will pull if published)."
  fi
done

echo "[3/6] Installing ArgoCD..."
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl rollout status deployment/argocd-server -n argocd --timeout=180s

echo "[4/6] Installing kube-prometheus-stack via Helm..."
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl create secret generic vanguard-grafana-admin \
  -n monitoring \
  --from-literal=admin-user=admin \
  --from-literal=admin-password="${GRAFANA_ADMIN_PASSWORD:-vanguard-demo-grafana}" \
  --dry-run=client -o yaml | kubectl apply -f -

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  -n monitoring \
  -f "${ROOT_DIR}/monitoring/kube-prometheus-stack-values.yaml"

echo "[5/6] Applying PrometheusRule & ArgoCD Application..."
kubectl apply -f "${ROOT_DIR}/k8s/base/namespace.yaml"
kubectl apply -f "${ROOT_DIR}/monitoring/prometheus-rules.yaml"
kubectl apply -f "${ROOT_DIR}/argocd/application.yaml"

echo "[6/6] Waiting for vanguard namespace pods..."
kubectl get pods -n vanguard
echo "Done! Add '127.0.0.1 vanguard.localhost' to /etc/hosts and visit http://vanguard.localhost:8081"
