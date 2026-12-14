# Fuchka Express Goes Cloud-Native (Module 14)

The Tea Adda / Fuchka Express 3-tier app (React + nginx → Django → PostgreSQL) from Module 13 is taken off the single Docker Compose server. It now runs on **Kubernetes**, built and deployed by a cleaned-up **Jenkins** pipeline, and the whole cluster is described in **Terraform**.

This repo covers **Mission 1: Pipeline Makeover** and **Mission 2: Kubernetes Kitchen**. Missions 3–8 are not part of this submission (see [Scope](#scope)).

```
fuchka-express-cloud-native/
├── app/
│   ├── Jenkinsfile                # Mission 1: the refactored pipeline
│   ├── backend/                   # Django API (/api/health/, /api/info/)
│   ├── frontend/                  # React, served by nginx (config is an env template)
│   ├── docker-compose.yml         # old target, still selectable with DEPLOY_TARGET
│   └── deploy.sh                  # compose deploy / mark-good / rollback
├── terraform/
│   ├── kind-cluster/              # Mission 2, stack 1: kind cluster + metrics-server
│   └── k8s-app/                   # Mission 2, stack 2: namespace, config, DB, backend, frontend, HPA
├── scripts/linux/
│   ├── m14-setup.sh               # installs Jenkins, Terraform, kubectl on the VM
│   ├── aws-emulator.sh            # S3 bucket + DynamoDB lock table for Terraform state
│   └── aws.sh                     # aws-cli in Docker
└── screenshots/
```

---

## Mission 1: Pipeline Makeover

### Before vs After

| | Before (Module 13, Mission 4) | After (this repo) |
|---|---|---|
| **Job type** | Single-branch pipeline job | **Multibranch Pipeline**: every branch gets its own build |
| **Timeout** | None: a stuck build could hang forever | `timeout(30 min)` |
| **Timestamps** | Yes | Yes |
| **Build history** | Last 20 builds kept | Last **10** (`buildDiscarder(logRotator(numToKeepStr: '10'))`) |
| **Concurrent builds** | Disabled | Disabled (`disableConcurrentBuilds()`) |
| **Repeated values** | Image names written out in full; app name and registry repeated | One `environment {}` block: `APP_NAME`, `REGISTRY`, `DOCKERHUB_USER`, and the image names built from them |
| **Branch rules** | Every push deployed | `Test` and `Build` on **every branch**; `Push` and `Deploy` **only on `main`** (`when { branch 'main' }`) |
| **Deploy target** | Docker Compose over SSH only | `DEPLOY_TARGET` choice: **`kubernetes`** (default) or **`docker-compose`** |
| **Deploy method** | `scp` + `ssh` + `docker compose up` | `terraform apply -var="image_tag=<sha>"` → `kubectl rollout status` |
| **Rollback** | Custom `last_good_tag` file | `kubectl rollout undo` (k8s). The compose target keeps `last_good_tag`. |
| **Health check** | `curl /api/health/` | Readiness/liveness probes in k8s, plus a `Smoke test` stage on `/api/info/` |
| **Secrets** | `db-password` sent over SSH into `secrets.env` | `db-password` → `TF_VAR_db_password` → Kubernetes Secret (never in Git or state files in the repo) |
| **How it changes** | Committed straight to `main` | **Only through Pull Requests.** No UI edits, no Replay. |

### The pipeline

```
 every branch / PR           main only
┌──────────┐ ┌──────┐ ┌───────┐   ┌──────┐ ┌───────────────────────────┐ ┌────────────┐
│ Checkout │→│ Test │→│ Build │ → │ Push │→│ Deploy: kubernetes        │→│ Smoke test │
└──────────┘ └──────┘ └───────┘   └──────┘ │   or Deploy: docker-compose│ └────────────┘
                                           └───────────────────────────┘
```

- **Checkout** – `TAG` = short Git SHA. The same tag is used for the image, the Terraform variable and `APP_VERSION`.
- **Test** – the Django tests in a throw-away `python:3.12-slim` container (SQLite).
- **Build images** – runs on every branch, so a broken Dockerfile fails the PR, not `main`.
- **Push to Docker Hub** – `main` only, using the `dockerhub` credential.
- **Deploy: kubernetes** – `main` + `DEPLOY_TARGET=kubernetes`. Steps:
  1. `aws-emulator.sh` makes sure the state bucket and lock table exist.
  2. `terraform apply` on `kind-cluster` (does nothing once the cluster exists).
  3. `terraform apply -var="image_tag=$TAG"` on `k8s-app`, with `TF_VAR_db_password` coming from the `db-password` credential.
  4. `kubectl rollout status` for postgres, backend and frontend.
  - If any step fails, the stage's `post { failure }` runs **`kubectl rollout undo`** on backend and frontend.
- **Deploy: docker-compose** – `main` + `DEPLOY_TARGET=docker-compose`. This is the old path, now run locally on the VM, with its `last_good_tag` rollback.
- **Smoke test** – `curl` on `/api/info/` of whichever target was deployed.

### PR workflow (how every pipeline change was made)

1. `git checkout -b feature/<change>` from `main`.
2. Edit `app/Jenkinsfile` (or Terraform), commit, `git push -u origin feature/<change>`.
3. Jenkins builds the feature branch: only Checkout → Test → Build run. Push and Deploy are skipped (shown as *skipped due to when conditional*, see S2).
4. Open a Pull Request on GitHub once the branch build is green.
5. Merge the PR. Jenkins builds `main`, which pushes and deploys.

PRs in this repo:

| PR | Branch | What |
|---|---|---|
| #1 | `feature/kubernetes-kitchen` | Mission 2: Terraform for kind + the app on Kubernetes |
| #2 | `feature/pipeline-makeover` | Mission 1: refactored Jenkinsfile + this README |

---

## Mission 2: Kubernetes Kitchen

Everything is Terraform. It is split into **two stacks** so the app can be redeployed many times without touching the cluster.

### Stack 1: `terraform/kind-cluster`

| Resource | Why |
|---|---|
| `kind_cluster.fuchka` (provider **tehcyx/kind**) | One control-plane node, Kubernetes in Docker on the VM. `extra_port_mappings` publishes NodePort **30080** on the VM, so the shop is reachable at `http://192.168.56.10:30080`. Writes the kubeconfig (`kind-fuchka` context). |
| `helm_release.metrics_server` (provider **helm**) | The HPA needs CPU metrics. Uses `--kubelet-insecure-tls` because kind's kubelet certificates are self-signed. |

### Stack 2: `terraform/k8s-app` (provider **hashicorp/kubernetes**)

| File | Resources |
|---|---|
| `main.tf` | **Namespace** `fuchka-jubayerdevops`, **ConfigMap** `tea-adda-config` (DB host/name/user, `SERVED_FROM`, nginx resolver + backend host), **Secret** `tea-adda-db` (password from `var.db_password` ← `TF_VAR_db_password` ← Jenkins credential) |
| `database.tf` | Headless **Service** `postgres` + **StatefulSet** `postgres` (postgres:16-alpine) with a **1 Gi PVC** (`volume_claim_template`), `pg_isready` probes |
| `backend.tf` | **Deployment** `backend` (2 replicas, RollingUpdate maxUnavailable 0, readiness + liveness on **`/api/health/`**), ClusterIP **Service** on 8000, **HPA** `autoscaling/v2`: **70 % CPU, 2–5 pods** |
| `frontend.tf` | **Deployment** `frontend` (2 replicas, probes on `/`), **NodePort Service** on **30080** |
| `variables.tf` / `outputs.tf` | `image_tag` (required, the Git SHA), `db_password` (sensitive, no default); outputs are the namespace, the images and the shop URL |

**Requests/limits on every container:**

| Container | Requests | Limits |
|---|---|---|
| postgres | 100m / 128Mi | 500m / 512Mi |
| backend | 100m / 128Mi | 500m / 256Mi |
| frontend | 50m / 32Mi | 200m / 128Mi |

### Design decisions

- **`wait_for_rollout = false`** – Terraform only sends the new spec. Jenkins checks the result with `kubectl rollout status`, so a bad image triggers `kubectl rollout undo` instead of leaving Terraform hanging. `revision_history_limit = 5` keeps old ReplicaSets around to undo to.
- **`ignore_changes = [spec[0].replicas]`** on the backend – the HPA owns the replica count. Without it, every `terraform apply` would reset the backend to 2 pods.
- **One frontend image for both targets** – nginx's config is now `nginx/default.conf.template`, which the official nginx image fills from env vars at start-up:
  - Compose: `NGINX_RESOLVER=127.0.0.11`, `BACKEND_HOST=backend`
  - Kubernetes (ConfigMap): `kube-dns.kube-system.svc.cluster.local`, `backend.fuchka-jubayerdevops.svc.cluster.local`
- **"served from"** – the backend reads `SERVED_FROM` (ConfigMap: `Kubernetes 🚀`; Compose: `Docker Compose 🐳`), and the page shows the shop name, the flavor and **"(served from Kubernetes 🚀)"**.
- **Remote state with locking** – S3 backend and DynamoDB lock table, on the same AWS emulator (moto) as Module 13, with **separate keys**:
  - `module14/kind-cluster/terraform.tfstate`
  - `module14/k8s-app/terraform.tfstate`
  - Module 13 stays on `eid-rush/terraform.tfstate`.

---

## How to run it

**1. VM setup** (Ubuntu 24.04 with Docker, `192.168.56.10`, 16 GB RAM host):

```bash
git clone https://github.com/jubayerdevops/fuchka-express-cloud-native.git
cd fuchka-express-cloud-native
sudo bash scripts/linux/m14-setup.sh      # Jenkins + Java 21, Terraform, kubectl, inotify limits
```

**2. Jenkins** (`http://192.168.56.10:8080`):
- Install the suggested plugins, plus **Docker Pipeline** and **Pipeline: Multibranch** (normally already included).
- Add two credentials (*Manage Jenkins → Credentials → Global*):

  | ID | Kind | Value |
  |---|---|---|
  | `dockerhub` | Username with password | Docker Hub user + access token |
  | `db-password` | Secret text | the Postgres password |

- *New Item → Multibranch Pipeline*:
  - Branch source **Git** → `https://github.com/jubayerdevops/fuchka-express-cloud-native.git` (public repo, no credentials)
  - **Script Path `app/Jenkinsfile`**
  - *Scan triggers: periodically, 1 minute*. The VM is on a host-only network, so GitHub webhooks can't reach it.

**3. Run:** merge a PR into `main`, or open `main` → *Build with Parameters* → `DEPLOY_TARGET=kubernetes`.

**4. Check:**

```bash
kubectl -n fuchka-jubayerdevops get all,pvc,hpa,cm,secret
curl http://192.168.56.10:30080/api/info/     # ... "served_from": "Kubernetes 🚀"
```

**Manual run without Jenkins** (same commands the pipeline uses):

```bash
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=ap-south-1
bash scripts/linux/aws-emulator.sh
terraform -chdir=terraform/kind-cluster init && terraform -chdir=terraform/kind-cluster apply
export TF_VAR_db_password='<password>'
terraform -chdir=terraform/k8s-app init && terraform -chdir=terraform/k8s-app apply -var="image_tag=<git-sha>"
```

**Clean up:**

```bash
terraform -chdir=terraform/k8s-app destroy -var="image_tag=x"
terraform -chdir=terraform/kind-cluster destroy
```

---

## Screenshots

All taken from the first real run on 2026-12-15 (`main` build #1, commit `9bc4023`, 8 min 51 s).

### Mission 1: Pipeline Makeover

**S1: Multibranch job, one build per branch**
![S1](screenshots/s1-multibranch.png)

**S2: Feature branch: Test + Build run, Push/Deploy/Smoke test skipped by `when { branch 'main' }`**
![S2](screenshots/s2-branch-build.png)

**S3: `main` build: all green, `DEPLOY_TARGET=kubernetes` (docker-compose stage skipped)**
![S3](screenshots/s3-main-build.png)

**S4: Every change merged through a Pull Request**
![S4](screenshots/s4-pull-requests.png)

### Mission 2: Kubernetes Kitchen

**S5: Terraform from Jenkins: kind cluster + metrics-server created, then the app stack with `image_tag=<sha>`**
![S5](screenshots/s5-terraform-apply.png)

**S6: Everything in `fuchka-jubayerdevops`: 2 backend + 2 frontend pods, postgres StatefulSet, NodePort 30080, HPA `cpu 3%/70%` 2–5 pods, PVC 1Gi Bound**
![S6](screenshots/s6-kubectl.png)

**S7: The shop at `http://192.168.56.10:30080`: "(served from Kubernetes 🚀)", Postgres connected, version = Git SHA**
![S7](screenshots/s7-shop-k8s.png)

**S8: Remote state with locking: two separate keys under `module14/` in the S3 bucket, and their entries in the DynamoDB lock table (AWS emulator on the VM)**
![S8](screenshots/s8-remote-state.png)

**S9: Automatic rollback: a broken readiness probe was merged on purpose (PR #4). `rollout status` timed out after 180 s, so `post { failure }` ran `kubectl rollout undo`. The old pods kept serving the whole time (maxUnavailable 0), and the fix was merged in the next PR.**
![S9](screenshots/s9-rollback.png)

**S9b: `kubectl rollout history` after the undo.** Revision 1 (good) → 2 (broken probe) → `rollout undo` copies revision 1 forward as **revision 3**. That is why revision 1 is no longer listed.
![S9b](screenshots/s9b-rollout-history.png)

---

## Status and picking this up again

**Status (2026-12-15):**
- Missions 1 and 2 are complete, merged through PRs, and **run end-to-end on the VM**. The first `main` build deployed to kind and was green (screenshots above).
- On the first deploy, the backend restarted 3 times while Postgres was still pulling its image, then became ready on its own. The pipeline's `rollout status` waited it out.
- The rollback was tested on purpose (S9, PR #4): the bad rollout was undone automatically, then the probe was fixed in the next PR and `main` went green again.
- All 9 screenshots are in the README.

**Checklist to resume:**
1. Start the VM (`192.168.56.10`). Give it at least **6 GB RAM**: kind, Jenkins and the app together use about 4 GB.
2. `git pull` the repo on the VM, then run `sudo bash scripts/linux/m14-setup.sh` (safe to run again).
3. In Jenkins, check the credentials `dockerhub` and `db-password` and the Multibranch job (Script Path `app/Jenkinsfile`).
4. Build `main` with `DEPLOY_TARGET=kubernetes`. Open `http://192.168.56.10:30080`.
5. To demo the rollback again, make the backend fail on purpose and merge that through a PR:
   - Change the readiness path to `/api/broken/` in `terraform/k8s-app/backend.tf` (as in PR #4).
   - The build goes red with `rollout undo` in the log.
   - Revert the change with another PR right afterwards, or every `main` build stays red.

**Gotchas to remember:**
- **The AWS emulator (moto) keeps state in memory.** If the `aws-emulator` container restarts, both Terraform state files are lost, but the kind cluster still exists. Fix it with one of these:
  - Delete the cluster (`docker rm -f fuchka-control-plane`) and let the pipeline recreate everything.
  - `terraform import` the resources.
- **Jenkins must be in the `docker` group** (the setup script does this and restarts Jenkins). If a build says `permission denied ... docker.sock`, run `sudo systemctl restart jenkins`.
- **The kubeconfig belongs to the `jenkins` user** (`/var/lib/jenkins/.kube/config`). To use kubectl as yourself, run `sudo cat` on that file into `~/.kube/config`.
- **After `kubectl rollout undo`, Terraform's state still has the bad tag.** That is fine: the next green build applies a new tag and fixes the drift.
- **The VM froze once (out of memory) and rebooted, which wiped the emulator's state.** Cause: `main` was building while another big image was downloading, and the VM had **no swap**. Fix used: a 2 GB swapfile (`/swapfile`, in `/etc/fstab`), then `docker rm -f fuchka-control-plane` and a rebuild of `main`.
- **A merge to `main` starts a deploy build by itself.** That includes docs-only PRs. Don't run other heavy work on the VM at the same time.
- **No webhooks:** the VM is on a host-only network, so Jenkins scans the repo every minute instead.
- **Ports:** Jenkins 8080, Compose shop 8088, Kubernetes shop 30080, AWS emulator 4566.

**If continuing to Missions 3–8:**
- Swap the kind stack for EKS (`terraform/kind-cluster` → an `eks` stack) and keep `k8s-app` as it is. Only the provider's kubeconfig/context changes.
- Move images to ECR and set `REGISTRY` in the Jenkinsfile's `environment {}`.

## Scope

Only **Mission 1** and **Mission 2** are in this submission. Missions 3–8 need a real AWS account (EKS/ECR and similar), which I don't have, and there wasn't enough time. Everything here runs locally on a single VM. The AWS emulator only stands in for the Terraform state backend.
