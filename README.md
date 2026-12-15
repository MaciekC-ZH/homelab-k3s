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

### Wewnętrzny serwer DNS dla klastra (AdGuard Home + CoreDNS)
* **Przygotowanie węzła (Ubuntu Server):** Zwolnienie portu `53` przez wyłączenie `DNSStubListener` w `systemd-resolved` (`/etc/systemd/resolved.conf.d/adguardhome.conf`), przepięcie `/etc/resolv.conf` oraz otwarcie ruchu `53/udp` i `53/tcp` w zaporze `ufw` dla podsieci lokalnej `192.168.0.0/24`.
* **Wdrożenie AdGuard Home przez GitOps:** Utworzenie manifestów w `03-apps/adguard-home/` (wolumeny `local-path` na konfigurację i dane robocze, usługa `LoadBalancer` na porcie `53` oraz `Ingress` dla `adguard.homelab.lan`) i podpięcie aplikacji w ArgoCD (`02-argocd/apps/adguard-app.yaml`).
* **Konfiguracja DNS Rewrites:** Dodanie reguły wildcard `*.homelab.lan -> 192.168.0.186` w AdGuard Home oraz ustawienie szyfrowanych serwerów upstream DNS-over-HTTPS (Cloudflare / Quad9).
* **Integracja z CoreDNS i naprawa `CrashLoopBackOff`:** Przekierowanie zapytań o domenę `homelab.lan` wewnątrz klastra poprzez obiekt `ConfigMap` (`01-cluster/coredns-custom.yaml`).
  * *Rozwiązany problem:* Użycie nazwy domenowej usługi (`adguard-dns.apps.svc.cluster.local`) w bloku `forward` powodowało błąd inicjalizacji i `CrashLoopBackOff` Poda `coredns` (pętla zależności przy rozwiązywaniu nazwy samego serwera docelowego). Zastąpienie nazwy bezpośrednim adresem `ClusterIP` usługi `adguard-dns` rozwiązało problem, co potwierdził test `nslookup grafana.homelab.lan` wewnątrz klastra.

  ### Zarządzanie sekretami w GitOps (Bitnami Sealed Secrets)
* Wdrożenie kontrolera `sealed-secrets-controller` w przestrzeni `kube-system` poprzez ArgoCD (`01-cluster/sealed-secrets/controller.yaml`).
* Instalacja CLI `kubeseal` lokalnie oraz zapisanie certyfikatu publicznego klastra (`01-cluster/sealed-secrets/pub-cert.pem`) do szyfrowania sekretów offline.
* Weryfikacja pełnego przepływu GitOps na zaszyfrowanym obiekcie `SealedSecret` (`03-apps/whoami/demo-sealed-secret.yaml`) odszyfrowywanym automatycznie do natywnego `Secret` w przestrzeni `apps`.