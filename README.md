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

### Samodzielne wdrożenia aplikacji
* **IT-Tools (stateless):** Wdrożenie `corentinth/it-tools:latest` na porcie `80` w przestrzeni `apps` (`03-apps/it-tools/it-tools.yaml`) z dostępem pod domeną `it-tools.homelab.lan` (wpis w pliku `hosts` na Windows).
* **Uptime Kuma (stateful):** Wdrożenie `louislam/uptime-kuma:2` na porcie `3001` z trwałym wolumenem `PersistentVolumeClaim` (`local-path`, `ReadWriteOnce`, `1Gi`) zamontowanym w `/app/data` oraz strategią aktualizacji `Recreate` (ochrona przed blokadą bazy SQLite przy restarcie Poda).

### Szyfrowanie HTTPS / TLS (`cert-manager` + Internal CA)
* **Kontroler:** Wdrożenie `cert-manager` (`v1.21.3`) poprzez ArgoCD (`01-cluster/cert-manager/cert-manager.yaml`) w przestrzeni nazw `cert-manager` z opcjami `CreateNamespace=true` i `ServerSideApply=true` (omija limit rozmiaru adnotacji dla dużych CRD).
* **Wewnętrzne centrum certyfikacji (Internal CA):** Konfiguracja `01-cluster/cert-manager/local-ca.yaml` według wzorca bootstrapowania:
  * `ClusterIssuer` (`selfsigned-issuer`) — tymczasowy wystawca samopodpisujący.
  * `Certificate` (`homelab-root-ca`) — główny certyfikat Root CA (`isCA: true`, algorytm `ECDSA 256`, ważność `87600h` / 10 lat), zapisany w sekrecie `homelab-root-ca-secret`.
  * `ClusterIssuer` (`homelab-ca-issuer`) — docelowy wystawca certyfikatów dla domen `*.homelab.lan` w całym klastrze.
* **Zaufanie po stronie klienta:** Eksport wyłącznie certyfikatu publicznego (`tls.crt`) do pliku `homelab-root-ca.crt` i jednorazowy import do magazynu `Zaufane główne urzędy certyfikacji` (`Cert:\LocalMachine\Root`) w systemie Windows.
* **Pierwsza usługa po HTTPS:** Dodanie adnotacji `cert-manager.io/cluster-issuer: homelab-ca-issuer` oraz sekcji `spec.tls` (`secretName: it-tools-tls`) w `Ingress` aplikacji `it-tools` — działający ruch szyfrowany pod `https://it-tools.homelab.lan`.
* **Lekcja z praktyki:** Przypadkowe nadpisanie pliku z `Deployment` i `Service` w połączeniu z `prune: true` w ArgoCD usunęło zasoby z klastra (błąd `404` z Traefika); szybkie odzyskanie stanu za pomocą `git show HEAD~1:<ścieżka>`.

###  HTTPS na wszystkich usługach
* **Włączenie TLS na pozostałych aplikacjach:** Dodanie adnotacji `cert-manager.io/cluster-issuer: homelab-ca-issuer` oraz sekcji `spec.tls` dla `adguard-ingress`, `uptime-kuma-ingress`, `whoami-ingress`, `argocd-ingress` oraz `grafana-ingress`.
* **Rozwiązane problemy i wnioski z debugowania:**
  * Usunięcie zduplikowanych zasobów AdGuard Home z przestrzeni nazw `default` (powstałych przez brak `metadata.namespace: apps` przy ręcznym `kubectl apply`).
  * Usunięcie starej adnotacji `traefik.ingress.kubernetes.io/router.entrypoints: web`, która ograniczała Traefika do portu `80` i powodowała błędy `404` przy połączeniach HTTPS (`443` / `websecure`).
  * Ręczne zaaplikowanie `argocd-ingress` i `grafana-ingress` (obie definicje nie są jeszcze zarządzane przez ArgoCD) oraz poprawienie `secretName` i `host` w manifeście ArgoCD po kopiowaniu YAML-a.
* **Stan końcowy:** Wszystkie 7 certyfikatów (`homelab-root-ca`, `adguard-tls`, `it-tools-tls`, `uptime-tls`, `whoami-tls`, `argocd-tls`, `grafana-tls`) ze statusem `READY = True` oraz wszystkie 6 `Ingress`ów obsługujące porty `80, 443`.

### Centralne zbieranie logów (Loki + Grafana Alloy)
* **Zmiana architektury (Promtail → Alloy):** Zamiast wycofanego Promtaila (EOL: 2 marca 2026) wdrożono jego oficjalnego następcę — **Grafana Alloy**.
* **Loki (`01-cluster/loki/loki.yaml`):**
  * Wdrożenie `grafana/loki:3.7.11` w trybie single-binary (monolithic) w przestrzeni nazw `monitoring`, zarządzane przez ArgoCD (`02-argocd/apps/loki-app.yaml`).
  * Konfiguracja w `ConfigMap` (`loki-config`): `auth_enabled: false`, port `3100`, zapis na dysku (`filesystem`), schemat indeksowania `tsdb` (`v13`) oraz retencja `168h` (7 dni) obsługiwana przez `compactor`.
  * Trwały wolumen `PersistentVolumeClaim` (`loki-data`, `local-path`, `ReadWriteOnce`, `5Gi`), strategia aktualizacji `Recreate`, `securityContext` (`UID/GID/fsGroup: 10001`), `readinessProbe` na `/ready` oraz wewnętrzny `Service` (`ClusterIP`, port `3100`).
* **Grafana Alloy (`01-cluster/loki/alloy.yaml`):**
  * Wdrożenie `grafana/alloy:v1.23.0` jako `Deployment` w przestrzeni nazw `monitoring` z uprawnieniami RBAC wyłącznie do odczytu (`ServiceAccount`, `ClusterRole`, `ClusterRoleBinding` obejmujące m.in. `pods` i `pods/log`).
  * Potok w konfiguracji `config.alloy`: odkrywanie Podów (`discovery.kubernetes`), uporządkowanie etykiet `namespace`, `pod`, `container` (`discovery.relabel`), pobieranie logów przez API Kubernetesa (`loki.source.kubernetes`) i wysyłka do `http://loki:3100/loki/api/v1/push` (`loki.write`).
* **Integracja z Grafaną:** Dodanie Loki (`http://loki:3100`) jako źródła danych (*Data source*) oraz weryfikacja spływających logów w zakładce **Explore** z użyciem zapytań **LogQL**.

### Automatyczne przekierowanie HTTP → HTTPS (Traefik Middleware)
* **Podejście lokalne zamiast globalnego:** Zamiast wymuszać przekierowanie dla całego klastra w `HelmChartConfig`, utworzono dedykowane obiekty `Middleware` (`traefik.io/v1alpha1`, `redirectScheme` z `scheme: https` i `permanent: true`) w pliku `01-cluster/traefik/redirect-https.yaml` dla przestrzeni nazw `apps`, `argocd` oraz `monitoring` (ze względu na domyślną izolację między namespace’ami w Traefiku).
* **Podpięcie do wszystkich usług:** Dodanie adnotacji `traefik.ingress.kubernetes.io/router.middlewares: <namespace>-redirect-https@kubernetescrd` do wszystkich 6 `Ingress`ów (`whoami`, `adguard`, `it-tools`, `uptime`, `argocd`, `grafana`).
* **Weryfikacja:** Wszystkie 6 usług zwraca `308 Permanent Redirect` z nagłówkiem `Location: https://...` (w przypadku `it-tools` wymagane było ręczne odświeżenie stanu w ArgoCD).

### Dashboard logów w Grafanie i limity `inotify` w WSL2
* **Dashboard `Homelab-logi`:** Utworzenie 4-panelowego widoku opartego na źródle Loki i zapytaniach LogQL:
  * `Błędy w klastrze (rate 5m)` (*Time series* — błędy na sekundę per `namespace`),
  * `Liczba logów (okno 5m)` (*Time series* — aktywność per `namespace`),
  * `Błędy w apps` (*Logs*),
  * `Traefik & ArgoCD` (*Logs* — błędy `404`/`5xx` i synchronizacji).
* **Wykryty problem systemowy:** Dashboard natychmiast ujawnił ciągłe błędy `failed to create fsnotify watcher: couldn't initialize inotify: too many open files`.
* **Rozwiązanie:** Podniesienie limitów jądra w WSL2 (`fs.inotify.max_user_instances=1024`, `fs.inotify.max_user_watches=524288`) oraz utrwalenie ich w `/etc/sysctl.conf`. Po zmianie poziom błędów na wykresie spadł niemal do zera.

### Pełny GitOps — wzorzec *App-of-Apps* w ArgoCD
* **Aplikacja-matka (`02-argocd/root-app.yaml`):** Utworzenie `root-app` obserwującego katalog `02-argocd/apps/` (z `prune: true` oraz `selfHeal: true`). Jest to teraz jedyny manifest wymagający ręcznego `kubectl apply` przy stawianiu klastra od zera (np. na drugim komputerze).
* **Przejęcie zasobów dotychczas aplikowanych ręcznie:** Dodanie do `02-argocd/apps/` trzech nowych definicji `Application`:
  * `traefik-middleware-app.yaml` (`01-cluster/traefik`),
  * `argocd-ingress-app.yaml` (`02-argocd`, zawężone przez `directory.include: argocd-ingress.yaml`),
  * `grafana-ingress-app.yaml` (`01-monitoring`, zawężone przez `directory.include: grafana-ingress.yaml`).
* **Poprawka ścieżki `cert-manager`:** Usunięcie literówki w `02-argocd/apps/cert-manager-app.yaml` (`01-cluster/cert-menager` → `01-cluster/cert-manager`), która powodowała błąd `ComparisonError` i status `Unknown`.
* **Stan końcowy:** `root-app` oraz wszystkie 10 podległych aplikacji (`adguard-home`, `argocd-ingress`, `cert-manager`, `grafana-ingress`, `it-tools`, `loki`, `sealed-secrets`, `traefik-middleware`, `uptime-kuma`, `whoami`) ze statusem `Synced` i `Healthy`.