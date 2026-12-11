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
  }

  post {
    always {
      sh 'docker logout $REGISTRY || true'
      cleanWs()
    }
  }
}
