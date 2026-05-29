pipeline {
    agent any
    
    environment {
        // ===== UPDATE THESE VALUES =====
        PROJECT_ID = 'YOUR_GCP_PROJECT_ID'        // Your GCP Project ID
        ARTIFACT_REGISTRY_REGION = 'us-central1'
        REPO_NAME = 'my-app-repo'
        GITOPS_REPO = 'https://github.com/YOUR_GITHUB_USERNAME/gitops-manifests.git'
        // ================================
        
        IMAGE_NAME = "${ARTIFACT_REGISTRY_REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}/my-app"
        BUILD_VERSION = "${env.BUILD_NUMBER}-${env.GIT_COMMIT.substring(0,8)}"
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
                    sh """
                        docker build -t ${IMAGE_NAME}:${BUILD_VERSION} .
                        docker tag ${IMAGE_NAME}:${BUILD_VERSION} ${IMAGE_NAME}:latest
                    """
                }
            }
        }
        
        stage('Authenticate to GCP') {
            steps {
                withCredentials([file(credentialsId: 'gcp-sa-key', variable: 'GCP_KEY')]) {
                    sh """
                        gcloud auth activate-service-account --key-file=${GCP_KEY}
                        gcloud config set project ${PROJECT_ID}
                        gcloud auth configure-docker ${ARTIFACT_REGISTRY_REGION}-docker.pkg.dev --quiet
                    """
                }
            }
        }
        
        stage('Push to Artifact Registry') {
            steps {
                script {
                    sh """
                        docker push ${IMAGE_NAME}:${BUILD_VERSION}
                        docker push ${IMAGE_NAME}:latest
                    """
                }
            }
        }
        
        stage('Update GitOps Repository') {
            steps {
                script {
                    withCredentials([string(credentialsId: 'github-token', variable: 'GITHUB_TOKEN')]) {
                        sh """
                            rm -rf gitops-manifests
                            git clone https://${GITHUB_TOKEN}@github.com/${GITOPS_REPO#https://github.com/}
                            cd gitops-manifests
                            sed -i 's|image: .*|image: ${IMAGE_NAME}:${BUILD_VERSION}|g' cloud-run.yaml
                            git config user.email "jenkins@ci.com"
                            git config user.name "Jenkins CI"
                            git add cloud-run.yaml
                            git commit -m "Update app to ${BUILD_VERSION} [skip ci]"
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
                            argocd login localhost:8443 --username admin --password ${ARGO_PASS} --insecure
                            argocd app sync my-cloud-run-app --force
                            argocd app wait my-cloud-run-app --timeout 300
                        """
                    }
                }
            }
        }
    }
    
    post {
        success {
            echo "🎉 SUCCESS! Image pushed: ${IMAGE_NAME}:${BUILD_VERSION}"
            echo "🌐 Cloud Run deployment triggered via Argo CD"
        }
        failure {
            echo "❌ Pipeline failed! Check logs above."
        }
    }
}