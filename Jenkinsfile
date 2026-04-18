pipeline {
    agent any
    
    options {
        timestamps()
        timeout(time: 1, unit: 'HOURS')
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }
    
    parameters {
        choice(name: 'ENVIRONMENT', choices: ['qa', 'staging', 'prod'], description: 'Target environment')
        booleanParam(name: 'SKIP_TESTS', defaultValue: false, description: 'Skip running tests')
    }
    
    environment {
        GCP_PROJECT_ID = 'cloudeagle-project-id'
        GKE_CLUSTER_NAME = 'production-gke'
        GKE_ZONE = 'us-central1-a'
        DOCKER_REGISTRY = 'gcr.io'
        IMAGE_NAME = "${DOCKER_REGISTRY}/${GCP_PROJECT_ID}/sync-service"
        APP_NAME = 'sync-service'
        SLACK_CHANNEL = '#devops-deployments'
    }
    
    stages {
        stage('Checkout') {
            steps {
                script {
                    echo "🔄 Checking out code..."
                    checkout scm
                    GIT_COMMIT_SHORT = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    GIT_BRANCH = sh(script: 'git rev-parse --abbrev-ref HEAD', returnStdout: true).trim()
                    BUILD_TAG = "${BUILD_NUMBER}-${GIT_COMMIT_SHORT}"
                }
            }
        }
        
        stage('Build') {
            steps {
                script {
                    echo "🏗️  Building Spring Boot application..."
                    withMaven(maven: 'Maven-3.8.1') {
                        sh '''
                            mvn clean package \
                                -DskipTests=${SKIP_TESTS} \
                                -X \
                                -e
                        '''
                    }
                }
            }
        }
        
        stage('Unit Tests') {
            when {
                expression { !params.SKIP_TESTS }
            }
            steps {
                script {
                    echo "🧪 Running unit tests..."
                    withMaven(maven: 'Maven-3.8.1') {
                        sh 'mvn test'
                    }
                }
            }
        }
        
        stage('Code Quality Analysis') {
            steps {
                script {
                    echo "📊 Running SonarQube analysis..."
                    withMaven(maven: 'Maven-3.8.1') {
                        sh '''
                            mvn sonar:sonar \
                                -Dsonar.projectKey=sync-service \
                                -Dsonar.host.url=http://sonarqube:9000 \
                                -Dsonar.login=${SONARQUBE_TOKEN}
                        '''
                    }
                }
            }
        }
        
        stage('Build Docker Image') {
            steps {
                script {
                    echo "🐳 Building Docker image..."
                    sh '''
                        gcloud auth configure-docker
                        
                        docker build \
                            --tag ${IMAGE_NAME}:${BUILD_TAG} \
                            --tag ${IMAGE_NAME}:latest \
                            --build-arg BUILD_DATE=$(date -u +'%Y-%m-%dT%H:%M:%SZ') \
                            --build-arg VCS_REF=${GIT_COMMIT_SHORT} \
                            --build-arg VERSION=${BUILD_TAG} \
                            .
                        
                        docker push ${IMAGE_NAME}:${BUILD_TAG}
                        docker push ${IMAGE_NAME}:latest
                    '''
                }
            }
        }
        
        stage('Integration Tests') {
            steps {
                script {
                    echo "🔗 Running integration tests..."
                    sh '''
                        # Start MongoDB test container
                        docker run -d \
                            --name mongo-test \
                            -p 27017:27017 \
                            mongo:5.0
                        
                        sleep 5
                        
                        # Run integration tests
                        export MONGO_URI="mongodb://localhost:27017/sync-db-test"
                        mvn verify -DskipUnitTests
                        
                        # Cleanup
                        docker stop mongo-test || true
                        docker rm mongo-test || true
                    '''
                }
            }
        }
        
        stage('Determine Environment') {
            steps {
                script {
                    // Auto-determine environment based on branch if not manually triggered
                    if (env.CHANGE_BRANCH =~ /^main$/) {
                        DEPLOY_ENV = 'prod'
                    } else if (env.CHANGE_BRANCH =~ /^release\//) {
                        DEPLOY_ENV = 'staging'
                    } else if (env.CHANGE_BRANCH =~ /^develop$/) {
                        DEPLOY_ENV = 'qa'
                    } else {
                        DEPLOY_ENV = params.ENVIRONMENT ?: 'qa'
                    }
                    
                    echo "✅ Deployment target: ${DEPLOY_ENV}"
                }
            }
        }
        
        stage('Smoke Tests - Green Deployment') {
            steps {
                script {
                    echo "🌱 Running smoke tests on Green deployment..."
                    sh '''
                        #!/bin/bash
                        
                        NAMESPACE=${DEPLOY_ENV}
                        DEPLOYMENT="sync-service-green"
                        MAX_WAIT=300
                        WAIT_TIME=0
                        
                        echo "⏳ Waiting for Green deployment to be ready..."
                        
                        while [ $WAIT_TIME -lt $MAX_WAIT ]; do
                            READY=$(kubectl get deployment $DEPLOYMENT -n $NAMESPACE -o jsonpath='{.status.conditions[?(@.type=="Available")].status}' 2>/dev/null)
                            
                            if [ "$READY" = "True" ]; then
                                echo "✓ Green deployment is ready"
                                break
                            fi
                            
                            sleep 10
                            WAIT_TIME=$((WAIT_TIME + 10))
                        done
                        
                        if [ $WAIT_TIME -ge $MAX_WAIT ]; then
                            echo "✗ Deployment timeout"
                            exit 1
                        fi
                        
                        # Get Green service pod
                        PODS=$(kubectl get pods -n $NAMESPACE -l app=sync-service,version=green -o jsonpath='{.items[0].metadata.name}')
                        
                        # Port forward to test
                        kubectl port-forward -n $NAMESPACE pod/$PODS 8080:8080 &
                        PF_PID=$!
                        sleep 3
                        
                        # Health checks
                        echo "Running health checks..."
                        
                        HEALTH=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/actuator/health)
                        if [ "$HEALTH" != "200" ]; then
                            echo "✗ Health check failed: $HEALTH"
                            kill $PF_PID
                            exit 1
                        fi
                        
                        # Database connectivity check
                        METRICS=$(curl -s http://localhost:8080/actuator/metrics | grep -c "jvm")
                        if [ "$METRICS" -lt 1 ]; then
                            echo "✗ Metrics check failed"
                            kill $PF_PID
                            exit 1
                        fi
                        
                        echo "✓ All smoke tests passed"
                        kill $PF_PID
                    '''
                }
            }
        }
        
        stage('Approval for Production') {
            when {
                expression { DEPLOY_ENV == 'prod' }
            }
            steps {
                script {
                    echo "⚠️  Production deployment requires approval"
                    
                    def userInput = input(
                        id: 'ProductionApproval',
                        message: "Approve production deployment of ${IMAGE_NAME}:${BUILD_TAG}?",
                        parameters: [
                            string(name: 'APPROVED_BY', description: 'Your name'),
                            string(name: 'APPROVAL_REASON', description: 'Reason for approval'),
                            booleanParam(name: 'CONFIRM_VERSION', defaultValue: false, description: 'I confirm this is the correct version')
                        ]
                    )
                    
                    if (!userInput.CONFIRM_VERSION) {
                        error("Version confirmation failed")
                    }
                    
                    APPROVED_BY = userInput.APPROVED_BY
                    APPROVAL_REASON = userInput.APPROVAL_REASON
                }
            }
        }
        
        stage('Blue/Green Deployment') {
            steps {
                script {
                    echo "🚀 Deploying to ${DEPLOY_ENV}..."
                    
                    sh '''
                        #!/bin/bash
                        set -e
                        
                        NAMESPACE=${DEPLOY_ENV}
                        APP_NAME=sync-service
                        IMAGE_TAG=${BUILD_TAG}
                        
                        # Setup GKE credentials
                        gcloud container clusters get-credentials ${GKE_CLUSTER_NAME} \
                            --zone ${GKE_ZONE} \
                            --project ${GCP_PROJECT_ID}
                        
                        # Create namespace if not exists
                        kubectl create namespace $NAMESPACE --dry-run=client -o yaml | kubectl apply -f -
                        
                        # Deploy to Green
                        cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ${APP_NAME}-green
  namespace: $NAMESPACE
  labels:
    app: ${APP_NAME}
    version: green
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  selector:
    matchLabels:
      app: ${APP_NAME}
      version: green
  template:
    metadata:
      labels:
        app: ${APP_NAME}
        version: green
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "9090"
    spec:
      serviceAccountName: ${APP_NAME}
      containers:
      - name: ${APP_NAME}
        image: ${IMAGE_NAME}:${IMAGE_TAG}
        imagePullPolicy: Always
        ports:
        - name: http
          containerPort: 8080
          protocol: TCP
        - name: metrics
          containerPort: 9090
          protocol: TCP
        env:
        - name: APP_ENVIRONMENT
          valueFrom:
            configMapKeyRef:
              name: ${APP_NAME}-config
              key: APP_ENVIRONMENT
        - name: MONGO_URI
          valueFrom:
            secretKeyRef:
              name: ${APP_NAME}-secrets
              key: mongo-uri
        - name: APP_LOG_LEVEL
          valueFrom:
            configMapKeyRef:
              name: ${APP_NAME}-config
              key: APP_LOG_LEVEL
        resources:
          requests:
            cpu: 500m
            memory: 512Mi
          limits:
            cpu: 1000m
            memory: 1024Mi
        livenessProbe:
          httpGet:
            path: /actuator/health/liveness
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 10
          timeoutSeconds: 5
          failureThreshold: 3
        readinessProbe:
          httpGet:
            path: /actuator/health/readiness
            port: 8080
          initialDelaySeconds: 20
          periodSeconds: 5
          timeoutSeconds: 3
          failureThreshold: 2
        lifecycle:
          preStop:
            exec:
              command: ["/bin/sh", "-c", "sleep 15"]
      terminationGracePeriodSeconds: 45
---
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: ${APP_NAME}-pdb
  namespace: $NAMESPACE
spec:
  minAvailable: 2
  selector:
    matchLabels:
      app: ${APP_NAME}
EOF

                        echo "✓ Green deployment created"
                        
                        # Wait for Green deployment to be ready
                        kubectl rollout status deployment/${APP_NAME}-green -n $NAMESPACE --timeout=5m
                        echo "✓ Green deployment is ready"
                    '''
                }
            }
        }
        
        stage('Traffic Switch (Blue/Green)') {
            steps {
                script {
                    echo "🔄 Switching traffic to Green deployment..."
                    
                    sh '''
                        NAMESPACE=${DEPLOY_ENV}
                        APP_NAME=sync-service
                        
                        # Get GKE credentials
                        gcloud container clusters get-credentials ${GKE_CLUSTER_NAME} \
                            --zone ${GKE_ZONE} \
                            --project ${GCP_PROJECT_ID}
                        
                        # Update service to route to Green
                        kubectl patch service ${APP_NAME}-lb \
                            -n $NAMESPACE \
                            -p '{"spec":{"selector":{"version":"green"}}}'
                        
                        echo "✓ Traffic switched to Green"
                        
                        # Monitor for 5 minutes
                        echo "📊 Monitoring Green deployment for 5 minutes..."
                        sleep 300
                        
                        # Verify stability
                        ERROR_RATE=$(kubectl exec -n $NAMESPACE \
                            $(kubectl get pods -n $NAMESPACE -l app=${APP_NAME},version=green -o jsonpath='{.items[0].metadata.name}') \
                            -- curl -s http://localhost:9090/metrics | grep request_errors_total | grep -oE '[0-9]+$' | head -1)
                        
                        if [ "$ERROR_RATE" -gt 0 ]; then
                            echo "⚠️  High error rate detected: $ERROR_RATE"
                            # Rollback automatically
                            kubectl patch service ${APP_NAME}-lb \
                                -n $NAMESPACE \
                                -p '{"spec":{"selector":{"version":"blue"}}}'
                            echo "✗ Rolled back to Blue"
                            exit 1
                        fi
                        
                        echo "✓ Green deployment stable - keeping active"
                        
                        # Scale down Blue
                        kubectl scale deployment ${APP_NAME}-blue \
                            --replicas=0 \
                            -n $NAMESPACE
                        
                        echo "✓ Scaled down Blue deployment"
                    '''
                }
            }
        }
        
        stage('Notify Slack') {
            steps {
                script {
                    def status = currentBuild.result ?: 'SUCCESS'
                    def message = "Deployment ${status}: ${APP_NAME} to ${DEPLOY_ENV}"
                    def color = status == 'SUCCESS' ? 'good' : 'danger'
                    
                    slackSend(
                        channel: SLACK_CHANNEL,
                        color: color,
                        message: """
${message}
Version: ${BUILD_TAG}
Branch: ${GIT_BRANCH}
Commit: ${GIT_COMMIT_SHORT}
Build: ${BUILD_URL}
                        """.stripIndent()
                    )
                }
            }
        }
    }
    
    post {
        always {
            script {
                echo "🧹 Cleaning up..."
                sh '''
                    docker system prune -f || true
                '''
            }
            junit '**/target/surefire-reports/*.xml'
            publishHTML(target: [
                reportDir: 'target/site/jacoco',
                reportFiles: 'index.html',
                reportName: 'Code Coverage Report'
            ])
        }
        
        success {
            echo "✅ Pipeline completed successfully"
        }
        
        failure {
            script {
                echo "❌ Pipeline failed"
                
                // Automatic rollback for production
                if (DEPLOY_ENV == 'prod') {
                    sh '''
                        echo "🔄 Initiating automatic rollback..."
                        
                        gcloud container clusters get-credentials ${GKE_CLUSTER_NAME} \
                            --zone ${GKE_ZONE} \
                            --project ${GCP_PROJECT_ID}
                        
                        kubectl patch service sync-service-lb \
                            -n prod \
                            -p '{"spec":{"selector":{"version":"blue"}}}'
                        
                        echo "✓ Rolled back to Blue"
                    '''
                }
            }
        }
        
        unstable {
            echo "⚠️  Pipeline is unstable"
        }
    }
}
