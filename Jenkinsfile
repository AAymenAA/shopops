pipeline {
  agent any

  options {
    disableConcurrentBuilds()
    timeout(time: 90, unit: 'MINUTES')
  }

  environment {
    AWS_REGION      = 'us-east-1'
    AWS_ACCOUNT     = '339712906865'
    REGISTRY        = "${AWS_ACCOUNT}.dkr.ecr.${AWS_REGION}.amazonaws.com"
    CLUSTER         = 'retail-store'
    TMPDIR          = '/var/lib/jenkins/tmp'
    TRIVY_CACHE_DIR = '/var/lib/jenkins/trivy-cache'
  }

  stages {
    stage('Prepare Dirs') {
      steps {
        sh 'mkdir -p $TMPDIR $TRIVY_CACHE_DIR'
      }
    }

    stage('ECR Login') {
      steps {
        sh 'aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $REGISTRY'
      }
    }

    stage('Build, Scan, Push') {
      steps {
        script {
          for (svc in ['ui', 'catalog', 'cart', 'orders', 'checkout']) {
            def image = "${env.REGISTRY}/shopops-${svc}"
            stage("Build ${svc}") {
              sh "docker build -t ${image}:${env.BUILD_NUMBER} -t ${image}:latest src/${svc}"
            }
            stage("Scan ${svc}") {
              sh "trivy image --no-progress --timeout 10m --severity HIGH,CRITICAL --exit-code 0 ${image}:${env.BUILD_NUMBER}"
            }
            stage("Push ${svc}") {
              sh "docker push ${image}:${env.BUILD_NUMBER}"
              sh "docker push ${image}:latest"
            }
            stage("Cleanup ${svc}") {
              sh "docker rmi ${image}:${env.BUILD_NUMBER} ${image}:latest || true"
              sh "docker image prune -f || true"
              sh "docker builder prune -af || true"
            }
          }
        }
      }
    }

    stage('Deploy to EKS') {
      steps {
        withEnv(["KUBECONFIG=${env.WORKSPACE}/kubeconfig"]) {
          sh 'aws eks update-kubeconfig --region $AWS_REGION --name $CLUSTER --kubeconfig $KUBECONFIG'
          script {
            // اسم المستودع في ECR : اسم الـ deployment في Kubernetes
            def deployments = [ui: 'ui', catalog: 'catalog', cart: 'carts', orders: 'orders', checkout: 'checkout']

            deployments.each { svc, dep ->
              def image = "${env.REGISTRY}/shopops-${svc}:${env.BUILD_NUMBER}"
              sh "kubectl set image deployment/${dep} ${dep}=${image} -n retail"
            }

            deployments.each { svc, dep ->
              sh """
                kubectl rollout status deployment/${dep} -n retail --timeout=180s || {
                  kubectl rollout undo deployment/${dep} -n retail
                  exit 1
                }
              """
            }
          }
        }
      }
    }
  }

  post {
    always {
      sh 'docker logout $REGISTRY || true'
      cleanWs()
    }
  }
}
