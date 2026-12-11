output "cluster_name" {
  value = aws_eks_cluster.main.name
}

output "jenkins_url" {
  value = "http://${aws_eip.jenkins.public_ip}:8080"
}

output "github_webhook_url" {
  value = "http://${aws_eip.jenkins.public_ip}:8080/github-webhook/"
}

output "ecr_repositories" {
  value = { for k, r in aws_ecr_repository.svc : k => r.repository_url }
}

output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}
