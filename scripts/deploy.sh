#!/usr/bin/env bash
# Build, import into k8s containerd, and deploy cog-tile as a Knative Service.
#
# Usage: bash scripts/deploy.sh [VERSION]
# Default VERSION: 0.1.0

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
VERSION="${1:-0.1.0}"
IMAGE="cog-tile:${VERSION}"
TAR="${REPO_ROOT}/cog-tile-${VERSION}.tar"

echo "==> Building Docker image: ${IMAGE}"
docker build \
  -t "${IMAGE}" \
  -f "${REPO_ROOT}/docker/Dockerfile" \
  "${REPO_ROOT}"

echo ""
echo "==> Saving image to tar: ${TAR}"
docker save "${IMAGE}" -o "${TAR}"

echo ""
echo "==> Importing into k8s containerd (ctr -n k8s.io)"
ctr -n k8s.io images import "${TAR}"

echo ""
echo "==> Applying Knative Service"
kubectl apply -f "${REPO_ROOT}/k8s/ksvc.yaml"

echo ""
echo "==> Waiting for service to become ready..."
kubectl wait --for=condition=Ready ksvc/cog-tile -n knative-pool --timeout=120s

echo ""
echo "==> Service status:"
kubectl get ksvc cog-tile -n knative-pool

echo ""
KOURIER_PORT=$(kubectl get svc kourier -n kourier-system -o jsonpath='{.spec.ports[?(@.name=="http2")].nodePort}' 2>/dev/null || echo "30880")
NODE_IP=$(kubectl get node -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')

echo "==> Testing /healthz"
curl -sf \
  -H "Host: cog-tile.yuiseki.com" \
  "http://${NODE_IP}:${KOURIER_PORT}/healthz"
echo ""

echo ""
echo "==> Testing /metadata (fetches COG header from remote URL)"
curl -s \
  -H "Host: cog-tile.yuiseki.com" \
  "http://${NODE_IP}:${KOURIER_PORT}/metadata" | python3 -m json.tool

echo ""
echo "==> cog-tile deployed successfully!"
echo ""
echo "    Tile URL:    http://cog-tile.yuiseki.com/tiles/{z}/{x}/{y}.png"
echo "    TileJSON:    http://cog-tile.yuiseki.com/tilejson.json"
echo "    Metadata:    http://cog-tile.yuiseki.com/metadata"
echo ""
echo "    Via NodePort (direct):"
echo "      curl -H 'Host: cog-tile.yuiseki.com' http://${NODE_IP}:${KOURIER_PORT}/tiles/13/4005/3974.png"
