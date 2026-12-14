#!/usr/bin/env bash
# Module 14 one-shot setup for the shop VM (Ubuntu 24.04, Docker already installed).
# Run with: sudo bash scripts/linux/m14-setup.sh
# Installs Jenkins (+ Java 21), Terraform and kubectl. Safe to run again.
# kind and helm are NOT needed as CLIs: the Terraform providers do that work.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Run with sudo"; exit 1; }
export DEBIAN_FRONTEND=noninteractive

echo "==> Base packages + Java 21"
apt-get update -q
apt-get install -y -q curl wget gnupg ca-certificates git openjdk-21-jre-headless
install -d -m 0755 /etc/apt/keyrings

echo "==> Jenkins apt repo"
wget -qO /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
  > /etc/apt/sources.list.d/jenkins.list

echo "==> HashiCorp apt repo (Terraform)"
wget -qO- https://apt.releases.hashicorp.com/gpg | gpg --dearmor --yes -o /etc/apt/keyrings/hashicorp.gpg
echo "deb [signed-by=/etc/apt/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(. /etc/os-release && echo "$VERSION_CODENAME") main" \
  > /etc/apt/sources.list.d/hashicorp.list

apt-get update -q
apt-get install -y -q jenkins terraform

echo "==> kubectl (latest stable)"
KVER="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
curl -fsSLo /usr/local/bin/kubectl "https://dl.k8s.io/release/${KVER}/bin/linux/amd64/kubectl"
chmod +x /usr/local/bin/kubectl

echo "==> Kernel limits for kind"
printf 'fs.inotify.max_user_watches = 524288\nfs.inotify.max_user_instances = 512\n' > /etc/sysctl.d/99-kind.conf
sysctl --system >/dev/null

echo "==> Jenkins may use Docker (kind nodes are Docker containers). Lab only: docker group = root."
usermod -aG docker jenkins
systemctl enable --now jenkins
systemctl restart jenkins

echo
java -version 2>&1 | head -1
terraform version | head -1
kubectl version --client | head -1
docker version --format 'docker {{.Server.Version}}'
free -h | head -2
echo
echo "Jenkins: http://192.168.56.10:8080"
for i in $(seq 1 30); do [ -f /var/lib/jenkins/secrets/initialAdminPassword ] && break; sleep 2; done
echo "Unlock password: $(cat /var/lib/jenkins/secrets/initialAdminPassword 2>/dev/null || echo 'not ready yet')"
