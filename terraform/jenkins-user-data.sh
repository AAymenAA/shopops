#!/bin/bash
# Installation de Jenkins, Docker, Trivy, kubectl (aws-cli est deja present sur Amazon Linux 2023).
# NON TESTE : a valider au premier `terraform apply` (journal : /var/log/cloud-init-output.log).
set -euxo pipefail

dnf update -y
dnf install -y docker git java-17-amazon-corretto-headless
systemctl enable --now docker

# Jenkins (depot officiel)
curl -fsSL https://pkg.jenkins.io/redhat-stable/jenkins.repo -o /etc/yum.repos.d/jenkins.repo
rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key
dnf install -y jenkins
usermod -aG docker jenkins

# Trivy
cat > /etc/yum.repos.d/trivy.repo <<'EOF'
[trivy]
name=Trivy repository
baseurl=https://aquasecurity.github.io/trivy-repo/rpm/releases/$basearch/
gpgcheck=0
enabled=1
EOF
dnf install -y trivy

# kubectl
curl -fsSL -o /usr/local/bin/kubectl "https://dl.k8s.io/release/$(curl -fsSL https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
chmod +x /usr/local/bin/kubectl

# Repertoires utilises par le Jenkinsfile (TMPDIR et cache Trivy)
mkdir -p /var/lib/jenkins/tmp /var/lib/jenkins/trivy-cache
chown -R jenkins:jenkins /var/lib/jenkins

systemctl enable --now jenkins
