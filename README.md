# secure-infra-lab

A small home lab that shows a secured delivery pipeline end to end: a containerized static web app, a CI pipeline with security gates, Kubernetes manifests, Ansible deployment, and Prometheus/Grafana monitoring.

## What is in this repo

| Path | Purpose |
|---|---|
| `Dockerfile`, `docker-compose.yml` | Static site on `nginx-unprivileged` (Alpine), published on `127.0.0.1:8080` |
| `index.html`, `preview.jpeg` | The web page served by the container |
| `k8s/` | Kubernetes manifests: `deployment.yaml`, `service.yaml`, `ingress.yaml` |
| `monitoring/kps-values.yaml` | Values for the kube-prometheus-stack (Prometheus, Grafana, node-exporter) |
| `ansible/` | Playbook that starts Docker and deploys the app on the lab server |
| `.github/workflows/ci.yml` | CI pipeline (see below) |
| `.github/dependabot.yml` | Automatic updates for GitHub Actions and Docker |

## Lab environment

- Debian 13 virtual machine in VirtualBox, reached over SSH
- Docker runs the app container; a lightweight Kubernetes cluster runs the monitoring stack
- Services start automatically after boot (systemd)

## CI pipeline

Every push and pull request runs two jobs:

1. **lint-secrets**
   - Hadolint checks the Dockerfile
   - Gitleaks scans the repository history for leaked secrets
2. **build-scan-push** (starts only if the first job passes)
   - Builds the image with `--no-cache`
   - Trivy scans it and fails the build on any HIGH or CRITICAL vulnerability
   - On `main`, the image is pushed to GitHub Container Registry: `ghcr.io/rossiav802-code/secure-infra-lab`

Dependabot keeps the actions and the base image up to date; its pull requests go through the same checks.

## Deploy with Ansible

On the lab server:

```bash
cd ansible
ansible-playbook -i inventory.ini playbook.yml --ask-become-pass
```

The playbook makes sure Docker is enabled and running, builds and starts the container, and checks that the site answers with HTTP 200 on port 8080. It is idempotent, so it can be run repeatedly.

## Monitoring

Prometheus collects metrics from the node and the cluster; Grafana is reachable through an SSH tunnel and is not exposed to the network.

```bash
ssh -p 2222 -L 3000:<grafana-service-ip>:80 vboxuser@127.0.0.1
# then open http://localhost:3000
```

![Grafana: Node Exporter / Nodes](docs/grafana.png)
![Grafana: disk and network](docs/grafana-disk-network.png)

The gaps in the graphs are periods when the virtual machine was switched off.

## Security notes

- **Non-root runtime.** The image is based on `nginx-unprivileged` and the container runs as UID 101. The build step briefly uses UID 0 only to patch packages, and the user is set numerically (`USER 0`, `USER 101`) to satisfy Hadolint rule DL3066.
- **Vulnerability found and fixed by the pipeline.** Trivy blocked the first build: nginx 1.30.6 had 6 HIGH/CRITICAL CVEs, fixed in 1.30.7. A plain `apk upgrade` did not help, because the base image pins nginx and its four optional modules (geoip, image-filter, njs, xslt) to the same exact version, so apk would not upgrade nginx alone. The modules are not used by a static site, so the Dockerfile removes them and then upgrades nginx. The container now runs nginx 1.30.8 and the scan is clean.
- **Unpinned `apk add` is intentional.** Hadolint rule DL3018 is suppressed for that one line, because pinning the nginx version would stop the image from receiving security patches on rebuild. The base image tag is covered by Dependabot.
- **No secrets in the repository.** Gitleaks runs on every push; the workflow token has read-only permissions except where the image push needs `packages: write`.
- **Network exposure.** The app listens on `127.0.0.1` only, and Grafana is accessed through an SSH tunnel.
