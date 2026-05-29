pipeline {
    agent any
    
    environment {
        PROJECT_ID = 'project-373417a5-5022-4bd6-959'
        ARTIFACT_REGISTRY_REGION = 'asia-south1'
        REPO_NAME = 'my-app-repo'
        GITOPS_REPO = 'https://github.com/karaninsphere/gitops-manifests.git'
        
        IMAGE_NAME = "${ARTIFACT_REGISTRY_REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}/my-app"
        BUILD_VERSION = "${env.BUILD_NUMBER}-${env.GIT_COMMIT.take(8)}"
        
        DOCKER_BUILDKIT = '1'
    }
    
    stages {
        stage('Checkout Code') {
            steps {
                checkout scm
                script {
                    echo "Building version: ${BUILD_VERSION}"
                }
            }
        }
        
        stage('Build Docker Image') {
            steps {
                script {
                    sh "docker build -t ${IMAGE_NAME}:${BUILD_VERSION} -t ${IMAGE_NAME}:latest ."
                }
            }
        }
        
        stage('Test Docker Image') {
            steps {
                script {
                    sh """
                        docker run -d --name test-${BUILD_VERSION} -p 8081:80 ${IMAGE_NAME}:${BUILD_VERSION}
                        sleep 5
                        curl -f http://localhost:8081 || exit 1
                        docker stop test-${BUILD_VERSION}
                        docker rm test-${BUILD_VERSION}
                    """
                }
            }
        }
        
        stage('Authenticate to GCP') {
            steps {
                withCredentials([file(credentialsId: 'gcp-sa-key', variable: 'GCP_KEY')]) {
                    sh """
                        gcloud auth activate-service-account --key-file=\${GCP_KEY}
                        gcloud config set project ${PROJECT_ID}
                        gcloud auth configure-docker ${ARTIFACT_REGISTRY_REGION}-docker.pkg.dev --quiet
                    """
                }
            }
        }
        
        stage('Ensure Artifact Registry') {
            steps {
                script {
                    withCredentials([file(credentialsId: 'gcp-sa-key', variable: 'GCP_KEY')]) {
                        sh """
                            gcloud artifacts repositories describe ${REPO_NAME} --location=${ARTIFACT_REGISTRY_REGION} --quiet || \
                            gcloud artifacts repositories create ${REPO_NAME} \
                                --repository-format=docker \
                                --location=${ARTIFACT_REGISTRY_REGION} \
                                --description="CI/CD pipeline images"
                        """
                    }
                }
            }
        }
        
        stage('Push to Artifact Registry') {
            steps {
                script {
                    retry(3) {
                        sh """
                            docker push ${IMAGE_NAME}:${BUILD_VERSION}
                            docker push ${IMAGE_NAME}:latest
                        """
                    }
                }
            }
        }
        
        stage('Update GitOps Repository') {
            steps {
                script {
                    withCredentials([string(credentialsId: 'github-token', variable: 'GITHUB_TOKEN')]) {
                        sh """
                            rm -rf gitops-manifests
                            git clone https://\${GITHUB_TOKEN}@github.com/karaninsphere/gitops-manifests.git
                            cd gitops-manifests
                            sed -i 's|image: .*|image: ${IMAGE_NAME}:${BUILD_VERSION}|g' cloud-run.yaml
                            git config user.email "jenkins@ci-system.com"
                            git config user.name "Jenkins CI"
                            git add cloud-run.yaml
                            git commit -m "Deploy: ${BUILD_VERSION} [skip ci]"
                            git push origin main
                        """
                    }
                }
            }
        }
        
        stage('Trigger Argo CD') {
            steps {
                script {
                    withCredentials([string(credentialsId: 'argocd-password', variable: 'ARGO_PASS')]) {
                        sh """
                            argocd login localhost:8443 --username admin --password \${ARGO_PASS} --insecure
                            argocd app sync my-cloud-run-app --force --prune --timeout 300
                            argocd app wait my-cloud-run-app --timeout 300
                        """
                    }
                }
            }
        }
    }
    
    post {
        success {
            script {
                echo "SUCCESS! Image: ${IMAGE_NAME}:${BUILD_VERSION}"
            }
        }
        failure {
            script {
                echo "Pipeline failed at stage: ${env.STAGE_NAME}"
            }
        }
        always {
            script {
                sh "docker system prune -f || true"
            }
        }
    }
    
    options {
        timeout(time: 30, unit: 'MINUTES')
        retry(1)
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }
}
