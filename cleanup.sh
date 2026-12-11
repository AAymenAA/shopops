#!/bin/bash
# Nettoyage FinOps fin de session Learner Lab (a lancer manuellement, apres verification)
set -u
REGION=us-east-1
CLUSTER=retail-store

# 1. Supprimer les Load Balancers (ui -> NodePort)
kubectl patch svc ui -n retail -p '{"spec":{"type":"NodePort"}}'
kubectl patch svc monitoring-grafana -n monitoring -p '{"spec":{"type":"ClusterIP","loadBalancerSourceRanges":null}}'

# 2. Monitoring : desinstaller et supprimer les PVC (disques EBS gp3)
helm uninstall monitoring -n monitoring
kubectl delete pvc --all -n monitoring

# 3. Pods de test eventuels
kubectl delete pod crash-test load-test ebs-test -n default --ignore-not-found

# 4. Verification
echo "--- Load Balancers restants ---"
aws elbv2 describe-load-balancers --region $REGION --query "LoadBalancers[].LoadBalancerName" --output text
aws elb describe-load-balancers --region $REGION --query "LoadBalancerDescriptions[].LoadBalancerName" --output text
echo "--- Volumes EBS disponibles (non attaches) ---"
aws ec2 describe-volumes --region $REGION --filters Name=status,Values=available --query "Volumes[].VolumeId" --output text
echo "--- Elastic IP ---"
aws ec2 describe-addresses --region $REGION --query "Addresses[].{Ip:PublicIp,Instance:InstanceId}" --output table
