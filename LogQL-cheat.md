### Ściąga LogQL (Grafana → Explore → Loki)

> **Zasada:** Zawsze zaczynaj od zawężenia etykiet w `{...}` (`namespace`, `pod`, `container`), a dopiero potem dokładaj filtry tekstu.

#### 1. Operatory etykiet (wewnątrz `{...}`)
| Operator | Znaczenie | Przykład |
| :--- | :--- | :--- |
| `=` | Dokładne dopasowanie | `{namespace="apps"}` |
| `!=` | Wykluczenie dokładne | `{namespace!="kube-system"}` |
| `=~` | Wyrażenie regularne (regex) | `{namespace="apps", pod=~"uptime-kuma.*"}` |
| `!~` | Wykluczenie regexem | `{namespace="apps", pod!~"whoami.*"}` |

#### 2. Filtry linii (po `{...}`, można łączyć jak `grep`)
| Operator | Znaczenie | Przykład |
| :--- | :--- | :--- |
| `|=` | Zawiera dokładny tekst (najszybsze) | `|= "GET"` |
| `!=` | Nie zawiera dokładnego tekstu | `!= "health"` |
| `|~` | Pasuje do regexa (`(?i)` = bez wielkości liter) | `|~ "(?i)(error|warn|fail)"` |
| `!~` | Nie pasuje do regexa | `!~ "(?i)(/ready|/metrics|/healthz)"` |

#### 3. Gotowe zapytania na co dzień
* **Wszystkie aplikacje:**
  `{namespace="apps"}`
* **Kilka przestrzeni nazw naraz:**
  `{namespace=~"apps|argocd|cert-manager"}`
* **Dokładne słowo bez szumu:**
  `{namespace="apps"} |= "GET" != "health" != "metrics"`
* **Błędy i ostrzeżenia w całym klastrze:**
  `{namespace=~".+"} |~ "(?i)(error|warn|warning|fail|fatal|panic|exception)"`
* **Błędy w `apps`:**
  `{namespace="apps"} |~ "(?i)(error|fail|refused|timeout)"`
* **Traefik (kody 404/5xx):**
  `{namespace="kube-system", pod=~"traefik.*"} |~ "(?i)(error|404|500|502|503)"`
* **ArgoCD (synchronizacja / błędy):**
  `{namespace="argocd"} |~ "(?i)(error|outofsync|failed|conflict)"`
* **Cert-manager:**
  `{namespace="cert-manager", container="cert-manager-controller"} |~ "(?i)(error|issuing|ready|failed)"`
* **Monitoring bez szumu z healthchecków:**
  `{namespace="monitoring"} !~ "(?i)(/ready|/metrics|/healthz|200 OK)"`

#### 4. Zapytania metryczne (wykresy)
* **Ile linii logów na 5 min per `namespace`:**
  `sum by (namespace) (count_over_time({namespace=~".+"}[5m]))`
* **Ile linii logów na minutę per Pod w `apps`:**
  `sum by (pod) (count_over_time({namespace="apps"}[1m]))`
* **Błędy na sekundę (okno 5 min) per `namespace`:**
  `sum by (namespace) (rate({namespace=~".+"} |~ "(?i)(error|fail|fatal)" [5m]))`
