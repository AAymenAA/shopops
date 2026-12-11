# ShopOps : déploiement automatisé d'une plateforme e-commerce sur Amazon EKS (AWS Learner Lab)

Projet DevOps & AWS Cloud, Université Constantine 2, Faculté NTIC (Prof. Meriem Belguidoum).
Application de référence : [aws-containers/retail-store-sample-app](https://github.com/aws-containers/retail-store-sample-app), forkée sous le nom `shopops`.

## Architecture

```
Développeur -> GitHub (Webhook) -> Jenkins (EC2) -> Docker build -> Trivy -> Amazon ECR -> kubectl -> EKS
                                                                                              |
                                   namespace retail : ui, catalog, carts, orders, checkout (+ MySQL/Redis en pods)
                                   namespace monitoring : Prometheus + Grafana (EBS gp3)
                                                                                              |
CloudWatch (alarme CPU noeuds > 75%) -> SNS -> Lambda Python (LabRole) -> DynamoDB (shopops-incidents) + S3 (rapports JSON)
```

Principes Learner Lab : rôle `LabRole` uniquement (aucune clé AWS dans Git), sous-réseaux publics (pas de NAT Gateway), région `us-east-1`.

## Contenu du dépôt

| Chemin | Rôle |
|---|---|
| `Jenkinsfile` | Pipeline : build, scan Trivy, push ECR, déploiement EKS avec rollback automatique si `rollout status` échoue |
| `monitoring/monitoring-values.yaml` | Valeurs Helm de kube-prometheus-stack (stockage gp3 persistant) |
| `monitoring/prometheusrule-crashloop.yaml` | Règle d'alerte `PodCrashLoopBackOff` |
| `monitoring/grafana-dashboard-k8s-namespace-pods.json` | Dashboard Grafana exporté (JSON classique) |
| `lambda/incident_handler.py` | Lambda : écrit l'incident dans DynamoDB et archive un rapport JSON dans S3 |
| `scripts/cleanup.sh` | Nettoyage FinOps de fin de session |
| `terraform/` | Infrastructure as Code (**à compléter**, voir « État d'avancement ») |

## Reproduction pas à pas

Prérequis : session Learner Lab active, AWS CloudShell, cluster EKS `retail-store` avec 2 nœuds managés et l'add-on `aws-ebs-csi-driver`.

### 1. Accès au cluster
```bash
aws eks update-kubeconfig --region us-east-1 --name retail-store
kubectl get nodes
```
Si `kubectl` expire (timeout), vérifier que l'IP de CloudShell figure dans `publicAccessCidrs` du cluster.

### 2. StorageClass gp3 (par défaut)
```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: ebs.csi.aws.com
parameters: {type: gp3, encrypted: "true"}
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
reclaimPolicy: Delete
EOF
```
Test : un PVC de 1Gi + un pod qui écrit dans le volume (résultat : PVC `Bound`, fichier lu), puis suppression.

### 3. Supervision (Prometheus + Grafana)
```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts && helm repo update
# Remplacer CHANGE_ME (mot de passe Grafana) dans monitoring/monitoring-values.yaml
helm install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace \
  -f monitoring/monitoring-values.yaml --wait --timeout 10m
kubectl apply -f monitoring/prometheusrule-crashloop.yaml
```
Accès à Grafana : `kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80`, ou un Service `LoadBalancer` temporaire restreint à son IP avec `loadBalancerSourceRanges`. Importer ensuite `monitoring/grafana-dashboard-k8s-namespace-pods.json`.

### 4. Services AWS managés
- DynamoDB `shopops-incidents` (clé `id`, PAY_PER_REQUEST).
- DynamoDB `shopops-carts` (clé `id` + index global `idx_global_customerId` sur `customerId`).
- Bucket S3 `shopops-reports-<account-id>` avec blocage de tout accès public.
- Topic SNS `shopops-alerts`, Lambda `shopops-incident-handler` (Python 3.12, rôle `LabRole`), permission `lambda:InvokeFunction` pour SNS, abonnement du topic à la Lambda.
- Alarme CloudWatch `shopops-eks-node-cpu-high` (CPUUtilization moyenne > 75 %, période 300 s, dimension = Auto Scaling Group des nœuds EKS), action = topic SNS.

Test de bout en bout : `aws cloudwatch set-alarm-state --alarm-name shopops-eks-node-cpu-high --state-value ALARM --state-reason "Manual end-to-end test"` crée une ligne dans `shopops-incidents` et un JSON dans S3.

### 5. Connexion du service `carts` à DynamoDB
Dans le ConfigMap `carts` (namespace `retail`) : supprimer `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` et `RETAIL_CART_PERSISTENCE_DYNAMODB_ENDPOINT`, puis fixer `RETAIL_CART_PERSISTENCE_DYNAMODB_TABLE_NAME=shopops-carts`, `RETAIL_CART_PERSISTENCE_DYNAMODB_CREATE_TABLE=false` et `AWS_REGION=us-east-1`. Redémarrer avec `kubectl rollout restart deployment/carts -n retail`. Le pod utilise alors le rôle du nœud (aucune clé). Vérification : ajouter un article au panier puis `aws dynamodb scan --table-name shopops-carts`.

### 6. Autoscaling (HPA) et test de charge
```bash
aws eks create-addon --cluster-name retail-store --addon-name metrics-server
kubectl autoscale deployment ui -n retail --min=2 --max=5 --cpu=50%
kubectl run load-test -n default --image=public.ecr.aws/docker/library/busybox:latest --restart=Never -- \
  sh -c "while true; do wget -q -O /dev/null http://ui.retail.svc.cluster.local/; done"
kubectl get hpa ui -n retail -w
kubectl delete pod load-test -n default
```
Résultat observé : charge à 139 % de la cible, passage de 2 à 5 réplicas en environ 3 minutes, puis stabilisation autour de 30 à 40 %.

### 7. Rolling update et rollback
```bash
kubectl set image deployment/ui ui=<ecr>/shopops-ui:broken -n retail   # tag inexistant : ImagePullBackOff, l'ancienne réplique reste Running
kubectl rollout undo deployment/ui -n retail                            # retour à shopops-ui:4
```

### 8. Pipeline Jenkins et Webhook
1. Jenkins sur EC2 avec Docker, Trivy, kubectl, aws-cli et le rôle `LabRole` (pas de clés).
2. Elastic IP associée à l'instance Jenkins, port 8080 ouvert à l'IP de l'administrateur et aux plages IPv4 `hooks` de `https://api.github.com/meta`.
3. GitHub : Settings > Webhooks > `http://<elastic-ip>:8080/github-webhook/`, type `application/json`, événement `push`.
4. Jenkins : job `shopops-pipeline` avec le déclencheur « GitHub hook trigger for GITScm polling ».
5. Un push sur `main` lance automatiquement le build (constaté : « Started by GitHub push »).

Attention : un push sur `main` redéploie les 5 services (environ 30 minutes).

## Sécurité et FinOps

- `LabRole` exclusivement ; aucune clé AWS dans Git (les clés factices du ConfigMap `carts` ont été retirées).
- Le mot de passe Grafana de `monitoring-values.yaml` est un placeholder (`CHANGE_ME`) à remplacer avant l'installation.
- Ports restreints : Grafana limité à une IP, Jenkins (8080) limité à l'administrateur et aux plages GitHub (les plages GitHub peuvent évoluer).
- Nettoyage de fin de session avec `scripts/cleanup.sh`, puis vérification par CLI :
```bash
aws elb describe-load-balancers --region us-east-1 --query "LoadBalancerDescriptions[].LoadBalancerName" --output text
aws elbv2 describe-load-balancers --region us-east-1 --query "LoadBalancers[].LoadBalancerName" --output text
aws ec2 describe-volumes --region us-east-1 --filters Name=status,Values=available --query "Volumes[].VolumeId" --output text
aws ec2 describe-addresses --region us-east-1 --output table
kubectl get svc -A | grep LoadBalancer
```
Dernier contrôle effectué : 0 Load Balancer, 0 volume EBS orphelin, 1 Elastic IP rattachée à Jenkins.

## Observabilité : choix de la règle d'alerte

La règle finale est `increase(kube_pod_container_status_restarts_total[15m]) >= 2` avec `for: 1m`. Les deux premières versions (métrique `waiting_reason` instantanée, puis fenêtre de 5 minutes) n'ont pas déclenché d'alerte à cause du backoff exponentiel de Kubernetes. Voir `docs/postmortem.md`.

## État d'avancement

| Élément | État |
|---|---|
| CI/CD Jenkins + Trivy + ECR + EKS + Webhook | Fait |
| 5 microservices, gp3, HPA, rolling update/rollback | Fait |
| Prometheus/Grafana, dashboard JSON, alerte testée | Fait |
| DynamoDB carts connecté, CloudWatch > SNS > Lambda > DynamoDB + S3 | Fait |
| Post-mortem | Fait |
| Terraform (VPC, EKS, ECR, DynamoDB, Jenkins, state S3) | **À faire** (infrastructure créée manuellement par CLI jusqu'ici) |
| Vidéo de démonstration (5 à 8 min) | À faire |
