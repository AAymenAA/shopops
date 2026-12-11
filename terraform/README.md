# Terraform : ShopOps (Learner Lab)

**Statut : écrit mais jamais exécuté.** Aucun `plan`, `apply` ni `destroy` n'a encore été lancé. Ne pas le déclarer validé avant un `apply/destroy` complet réussi.

## Ressources
VPC 10.0.0.0/16 (2 sous-réseaux publics, IGW, sans NAT), EKS + 2 nœuds `t3.medium` (LabRole) + add-ons `aws-ebs-csi-driver` et `metrics-server`, 5 dépôts ECR `shopops-*`, tables DynamoDB `shopops-carts` (avec index `idx_global_customerId`) et `shopops-incidents`, bucket S3 des rapports, SNS, Lambda, alarme CloudWatch, EC2 Jenkins + Elastic IP.

Hors Terraform (à faire avec kubectl/helm, voir le README racine) : StorageClass `gp3`, namespaces et manifestes `retail`, kube-prometheus-stack, HPA.

## Prérequis avant `apply`
1. Supprimer les ressources créées à la main qui portent les mêmes noms (cluster `retail-store`, tables DynamoDB, bucket `shopops-reports-*`, topic SNS, Lambda, alarme, dépôts ECR `shopops-*`, Jenkins et son Elastic IP). Sinon : erreurs « already exists ».
2. Vérifier `eks_version` (variable) et le nom du profil d'instance (`jenkins_instance_profile`).

## Bootstrap du state (une seule fois)
```bash
ACC=$(aws sts get-caller-identity --query Account --output text)
aws s3api create-bucket --bucket shopops-tfstate-$ACC --region us-east-1
aws s3api put-bucket-versioning --bucket shopops-tfstate-$ACC --versioning-configuration Status=Enabled
aws dynamodb create-table --table-name shopops-tf-lock --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH --billing-mode PAY_PER_REQUEST --region us-east-1
```

## Utilisation
```bash
cd terraform
terraform init
terraform plan
terraform apply
# ... tests ...
terraform destroy
```
Si `terraform destroy` échoue sur le VPC, supprimer d'abord les Services Kubernetes de type LoadBalancer (`kubectl delete svc --all -n retail`), car leurs Load Balancers bloquent la suppression des sous-réseaux.

## Points à vérifier au premier essai
- Les AMI/paquets du script `jenkins-user-data.sh` (non testé).
- `jenkins_instance_profile` : le nom exact dans le compte.
- `public_access_cidrs` : y ajouter l'IP de CloudShell pour utiliser kubectl.
- Le chargement du Jenkinsfile et du job `shopops-pipeline` reste manuel (le job n'est pas décrit dans Terraform).
