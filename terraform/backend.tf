# Etat distant. Le bucket et la table de verrouillage doivent exister AVANT `terraform init`
# (voir terraform/README.md, section "Bootstrap du state").
terraform {
  backend "s3" {
    bucket         = "shopops-tfstate-339712906865"
    key            = "shopops/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "shopops-tf-lock"
    encrypt        = true
  }
}
