# Un depot ECR par microservice (noms alignes sur le Jenkinsfile : shopops-<service>).

locals {
  services = ["ui", "catalog", "cart", "orders", "checkout"]
}

resource "aws_ecr_repository" "svc" {
  for_each     = toset(local.services)
  name         = "shopops-${each.key}"
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }
}
