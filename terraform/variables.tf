variable "region" {
  type    = string
  default = "us-east-1"
}

variable "cluster_name" {
  type    = string
  default = "retail-store"
}

# Version observee sur les noeuds du cluster cree manuellement. A verifier avec :
# aws eks describe-cluster --name retail-store --query cluster.version
variable "eks_version" {
  type    = string
  default = "1.37"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "node_instance_type" {
  type    = string
  default = "t3.medium"
}

variable "jenkins_instance_type" {
  type    = string
  default = "t3.small"
}

# IP publique de l'administrateur (acces Jenkins et API EKS). Format x.x.x.x/32
variable "admin_cidr" {
  type    = string
  default = "154.254.89.37/32"
}

# Plages IPv4 "hooks" de https://api.github.com/meta (peuvent changer)
variable "github_hook_cidrs" {
  type = list(string)
  default = [
    "9.234.106.48/28",
    "9.234.98.160/28",
    "9.234.98.176/28",
    "192.30.252.0/22",
    "185.199.108.0/22",
    "140.82.112.0/20",
    "143.55.64.0/20",
  ]
}

# Nom du profil d'instance fourni par le Learner Lab (a verifier dans votre compte :
# aws iam list-instance-profiles --query "InstanceProfiles[].InstanceProfileName")
variable "jenkins_instance_profile" {
  type    = string
  default = "LabInstanceProfile"
}

variable "reports_bucket_name" {
  type    = string
  default = "shopops-reports-339712906865"
}
