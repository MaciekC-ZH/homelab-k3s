!/usr/bin/env bash
# Instalacja pojedynczego węzła K3s z wpisem IP maszyny w certyfikacie TLS serwera API
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="--tls-san 192.168.0.186 --write-kubeconfig-mode 644" sh -