pipeline {
    agent any
    
    environment {
        // ===== YOUR CONFIGURATION =====
        PROJECT_ID = 'project-373417a5-5022-4bd6-959'
        ARTIFACT_REGISTRY_REGION = 'asia-south1'
        REPO_NAME = 'my-app-repo'
        GITOPS_REPO = 'https://github.com/karaninsphere/gitops-manifests.git'
        // ================================
        
        // Image configuration
        IMAGE_NAME = "${ARTIFACT_REGISTRY_REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}/my-app"
        BUILD_VERSION = "${env.BUILD_NUMBER}-${env.GIT_COMMIT.take(8)}"
        
        // Docker build arguments
        DOCKER_BUILDKIT = '1'
        BUILDKIT_PROGRESS = 'plain'
    }
    
    stages {
        stage('Checkout Code') {
            steps {
                checkout scm
                script {
                    echo "Building version: ${BUILD_VERSION}"
                    echo "Git Commit: ${env.GIT_COMMIT}"
                    echo "Branch: ${env.BRANCH_NAME}"
                    echo "Artifact Registry: ${ARTIFACT_REGISTRY_REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}"
                }
            }
        }
        
        stage('Build Docker Image') {
            steps {
                script {
                    sh """
                        docker build \\
                            --build-arg BUILD_VERSION=\${BUILD_VERSION} \\
                            --build-arg BUILD_DATE=\$(date -u +'%Y-%m-%dT%H:%M:%SZ') \\
                            --build-arg VCS_REF=\${GIT_COMMIT.take(8)} \\
                            -t ${IMAGE_NAME}:${BUILD_VERSION} \\
                            -t ${IMAGE_NAME}:latest \\
                            .
                    """
                }
            }
        }
        
        stage('Test Docker Image') {
            steps {
                script {
                    sh """
                        # Run container in background
                        docker run -d --name test-\${BUILD_VERSION} -p 8081:80 ${IMAGE_NAME}:${BUILD_VERSION}
                        
                        # Wait for container to be ready
                        sleep 5
                        
                        # Test if container is responding
                        curl -f http://localhost:8081 || exit 1
                        
                        # Clean up
                        docker stop test-\${BUILD_VERSION}
                        docker rm test-\${BUILD_VERSION}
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
                            if ! gcloud artifacts repositories describe ${REPO_NAME} --location=${ARTIFACT_REGISTRY_REGION} --quiet 2>/dev/null; then
                                echo "Creating Artifact Registry repository..."
                                gcloud artifacts repositories create ${REPO_NAME} \\
                                    --repository-format=docker \\
                                    --location=${ARTIFACT_REGISTRY_REGION} \\
                                    --description="CI/CD pipeline images for my-app"
                                echo "Repository created successfully!"
                            else
                                echo "Repository already exists"
                            fi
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
                            
                            # Update image tag in manifest
                            sed -i 's|image: .*|image: ${IMAGE_NAME}:${BUILD_VERSION}|g' cloud-run.yaml
                            
                            # Commit and push
                            git config user.email "jenkins@ci-system.com"
                            git config user.name "Jenkins CI"
                            git add cloud-run.yaml
                            git commit -m "Deploy: ${BUILD_VERSION} - ${env.GIT_COMMIT.take(8)} [skip ci]"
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
                            argocd login localhost:8443 \\
                                --username admin \\
                                --password \${ARGO_PASS} \\
                                --insecure \\
                                --grpc-web
                            
                            argocd app sync my-cloud-run-app \\
                                --force \\
                                --prune \\
                                --timeout 300
                            
                            argocd app wait my-cloud-run-app \\
                                --timeout 300 \\
                                --health \\
                                --operation \\
                                --sync
                            
                            argocd app get my-cloud-run-app
                        """
                    }
                }
            }
        }
    }
    
    post {
        success {
            script {
                echo "🎉 SUCCESS! Pipeline completed!"
                echo "📦 Image: ${IMAGE_NAME}:${BUILD_VERSION}"
                echo "📍 Location: ${ARTIFACT_REGISTRY_REGION}"
                echo "🔗 Argo CD: https://localhost:8443/applications/my-cloud-run-app"
                echo "☁️ Cloud Run: asia-south1 region"
                
                // Clean up old images
                sh """
                    docker images | grep ${REPO_NAME} | awk '{print \$3}' | tail -n +5 | xargs -r docker rmi -f || true
                """
            }
        }
        failure {
            script {
                echo "❌ Pipeline failed at stage: ${env.STAGE_NAME}"
                echo "Check Jenkins logs for details"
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
        retry(2)
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }
}
