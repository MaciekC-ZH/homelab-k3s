# Homelab K3s Infrastructure

Infrastruktura mojego domowego klastra Kubernetes (**K3s**) uruchomionego na dedykowanej maszynie wirtualnej z Ubuntu Server (`192.168.0.186`).

## Architektura i zasoby
* **Host / Węzeł:** Ubuntu Server (2 vCPU, ~6.5 GB RAM, sieć Bridged `192.168.0.186`)
* **Dystrybucja K8s:** K3s (single-node cluster)
* **Ingress / LoadBalancer:** Traefik + ServiceLB (Klipper)
* **Observability:** Prometheus + Grafana (`kube-prometheus-stack`)

## Struktura repozytorium
* `00-bootstrap/` — konfiguracja węzła, instalacja K3s i podstawowe ustawienia klastra.
* `01-monitoring/` — konfiguracja stosu monitoringu (`values-monitoring.yaml`, dashboardy, alerty).
* `02-apps/` — manifesty i konfiguracje Helm wdrażanych usług domowych.

## Wymagane porty na węźle (UFW)
* `22/tcp` — dostęp administracyjny SSH
* `6443/tcp` — Kubernetes API (`kubectl` / `helm` z sieci lokalnej)
* `80/tcp`, `443/tcp` — ruch HTTP/HTTPS do kontrolera Ingress (Traefik)