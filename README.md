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

* **Optymalizacja wydajności monitoringu:** Usunięcie sztywnych limitów CPU (`limits.cpu`) dla Grafany i Prometheusa (eliminacja *CPU throttling* na węźle 2 vCPU), zwiększenie limitu RAM (`1Gi` Grafana / `1.5Gi` Prometheus) oraz ustawienie interwału zbierania metryk `scrapeInterval: 30s`.

### Sieć lokalna i wystawianie usług (Traefik Ingress)
* Utworzenie deklaratywnego manifestu `01-monitoring/grafana-ingress.yaml` (`Ingress` korzystający z wbudowanego kontrolera `traefik` oraz punktu wejścia `web` na porcie `80`).
* Powiązanie lokalnej domeny `grafana.homelab.lan` z wewnętrzną usługą `monitoring-grafana` (eliminacja konieczności ręcznego uruchamiania `kubectl port-forward`).
* Konfiguracja lokalnego rozwiązywania nazw DNS w pliku `hosts` na stacji roboczej (`192.168.0.186 grafana.homelab.lan`) oraz weryfikacja dostępu do panelu Grafany z przeglądarki.

### GitOps z ArgoCD (Instalacja i konfiguracja)
* Utworzenie pliku wartości `02-argocd/values-argocd.yaml` (tryb `server.insecure: true` pod współpracę z Traefikiem, wyłączenie `dex` oraz dostosowanie limitów pamięci dla węzła 2 vCPU).
* Instalacja ArgoCD za pomocą **Helm** w dedykowanej przestrzeni nazw `argocd`.
* Wystawienie interfejsu webowego pod adresem `http://argocd.homelab.lan` przez `02-argocd/argocd-ingress.yaml` (Traefik) oraz wpis w pliku `hosts`.

### Wdrożenie pierwszej aplikacji w modelu GitOps (`whoami`)
* Podpięcie repozytorium `homelab-k3s` w ArgoCD jako źródła prawdy (*Single Source of Truth*).
* Utworzenie manifestów aplikacji testowej `03-apps/whoami/whoami.yaml` (`Deployment`, `Service`, `Ingress` dla `whoami.homelab.lan`) oraz definicji `02-argocd/apps/whoami-app.yaml` z aktywną automatyczną synchronizacją (`automated`, `prune: true`, `selfHeal: true`, `CreateNamespace=true`).
* Weryfikacja automatycznego wdrażania zmian i skalowania replik po wykonaniu `git push`.