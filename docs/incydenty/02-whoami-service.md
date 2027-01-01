# 02: whoami niedostępne przez błąd w Service

Data: 2027-01-01. Obie awarie wywołane celowo.

## Awaria A: błędny selector

**Opis:** W Service zmieniłem `selector` na etykietę, której nie ma żaden pod. Service istniał, ale nie miał dokąd wysłać ruchu. Pod whoami cały czas działał.

**Objawy:**
- strona: błąd 503 („no available server”)
- ENDPOINTS: `<unset>`

**Naprawa:** `git revert HEAD` i push.

## Awaria B: błędna nazwa Service

**Opis:** W `metadata.name` zmieniłem nazwę Service. Argo CD utworzyło usługę z nową nazwą i usunęło starą (`prune`). Ingress nadal wskazywał na `whoami`, czyli na usługę, która już nie istniała.

**Objawy:**
- strona: błąd 404
- ENDPOINTS: `No resources found in apps namespace`

**Naprawa:** `git revert HEAD` i push.

## Jak sprawdzić

```
kubectl get endpointslices -n apps -l kubernetes.io/service-name=whoami
```

## Wnioski

- Działający pod nie oznacza, że strona jest dostępna.
- 404: sprawdzam Ingress i nazwę Service.
- 503: sprawdzam selector i stan podów.
- Szybciej wykryłby to alert sprawdzający samą stronę, a nie tylko poda.