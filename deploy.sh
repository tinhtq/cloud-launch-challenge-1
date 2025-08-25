#!/bin/bash

# AWS Builder Challenge 2 - ECS Deployment Script
# This script automates the deployment of the Next.js portfolio to AWS ECS

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
REGION=${AWS_REGION:-"us-east-1"}
TERRAFORM_DIR="./infrastructure"

# Function to print colored output
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check if AWS CLI is installed
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed. Please install it first."
        exit 1
    fi
    
    # Check if Terraform is installed
    if ! command -v terraform &> /dev/null; then
        log_error "Terraform is not installed. Please install it first."
        exit 1
    fi
    
    # Check if Docker is installed
    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed. Please install it first."
        exit 1
    fi
    
    # Check if AWS credentials are configured
    if ! aws sts get-caller-identity &> /dev/null; then
        log_error "AWS credentials not configured. Please run 'aws configure'."
        exit 1
    fi
    
    log_info "All prerequisites satisfied!"
}

# Function to deploy infrastructure
deploy_infrastructure() {
    log_info "Deploying infrastructure with Terraform..."
    
    cd "$TERRAFORM_DIR"
    
    # Initialize Terraform if needed
    if [ ! -d ".terraform" ]; then
        log_info "Initializing Terraform..."
        terraform init
    fi
    
    # Check if terraform.tfvars exists
    if [ ! -f "terraform.tfvars" ]; then
        log_warn "terraform.tfvars not found. Creating from example..."
        cp terraform.tfvars.example terraform.tfvars
        log_warn "Please edit terraform.tfvars with your desired values and run this script again."
        exit 1
    fi
    
    # Plan and apply
    log_info "Planning infrastructure changes..."
    terraform plan -out=tfplan
    
    log_info "Applying infrastructure changes..."
    terraform apply tfplan
    
    # Remove plan file
    rm -f tfplan
    
    log_info "Infrastructure deployment completed!"
    cd ..
}

# Function to build and push Docker image
build_and_push_image() {
    log_info "Building and pushing Docker image..."
    
    cd "$TERRAFORM_DIR"
    
    # Get Docker image name from Terraform output
    DOCKER_IMAGE=$(terraform output -raw docker_image)
    
    if [ -z "$DOCKER_IMAGE" ]; then
        log_error "Could not get Docker image from Terraform output"
        exit 1
    fi
    
    log_info "Docker Image: $DOCKER_IMAGE"
    cd ..
    
    # Extract registry and image info
    if [[ "$DOCKER_IMAGE" == ghcr.io/* ]]; then
        log_info "Using GitHub Container Registry (GHCR)"
        log_warn "Please ensure you're logged in to GHCR: docker login ghcr.io"
        REGISTRY="ghcr.io"
    elif [[ "$DOCKER_IMAGE" == *.dkr.ecr.*.amazonaws.com/* ]]; then
        log_info "Using Amazon ECR"
        # Login to ECR
        aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "${DOCKER_IMAGE%%/*}"
        REGISTRY="${DOCKER_IMAGE%%/*}"
    else
        log_warn "Unknown registry type, assuming public registry"
        REGISTRY=""
    fi
    
    # Build image
    log_info "Building Docker image..."
    if [ -f "Dockerfile.production" ]; then
        docker build -f Dockerfile.production -t portfolio-app:latest .
    else
        docker build -t portfolio-app:latest .
    fi
    
    # Tag and push image
    log_info "Tagging and pushing image..."
    docker tag portfolio-app:latest "$DOCKER_IMAGE"
    docker push "$DOCKER_IMAGE"
    
    log_info "Docker image pushed successfully!"
}

# Function to update ECS service
update_ecs_service() {
    log_info "Updating ECS service..."
    
    cd "$TERRAFORM_DIR"
    
    CLUSTER_NAME=$(terraform output -raw ecs_cluster_name)
    SERVICE_NAME=$(terraform output -raw ecs_service_name)
    
    if [ -z "$CLUSTER_NAME" ] || [ -z "$SERVICE_NAME" ]; then
        log_error "Could not get ECS cluster or service name from Terraform output"
        exit 1
    fi
    
    # Force new deployment
    log_info "Forcing new deployment for service: $SERVICE_NAME"
    aws ecs update-service --cluster "$CLUSTER_NAME" --service "$SERVICE_NAME" --force-new-deployment > /dev/null
    
    # Wait for deployment to complete
    log_info "Waiting for deployment to complete..."
    aws ecs wait services-stable --cluster "$CLUSTER_NAME" --services "$SERVICE_NAME"
    
    log_info "ECS service updated successfully!"
    cd ..
}

# Function to show application URL
show_application_url() {
    log_info "Getting application URL..."
    
    cd "$TERRAFORM_DIR"
    APP_URL=$(terraform output -raw application_url)
    
    if [ -n "$APP_URL" ]; then
        log_info "Application is available at: $APP_URL"
        echo ""
        echo "🎉 Deployment completed successfully!"
        echo "🌐 Access your application: $APP_URL"
        echo ""
    else
        log_warn "Could not retrieve application URL"
    fi
    
    cd ..
}

# Function to show help
show_help() {
    echo "AWS Builder Challenge 2 - Deployment Script"
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -h, --help              Show this help message"
    echo "  --skip-infrastructure   Skip infrastructure deployment"
    echo "  --skip-docker           Skip Docker build and push"
    echo "  --infrastructure-only   Deploy only infrastructure"
    echo "  --docker-only           Build and push Docker image only"
    echo ""
    echo "Environment Variables:"
    echo "  AWS_REGION              AWS region (default: us-east-1)"
    echo ""
    echo "Examples:"
    echo "  $0                      Full deployment"
    echo "  $0 --infrastructure-only Deploy infrastructure only"
    echo "  $0 --docker-only        Build and push image only"
    echo "  $0 --skip-infrastructure Skip infrastructure, deploy app only"
}

# Main function
main() {
    local skip_infrastructure=false
    local skip_docker=false
    local infrastructure_only=false
    local docker_only=false
    
    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                show_help
                exit 0
                ;;
            --skip-infrastructure)
                skip_infrastructure=true
                shift
                ;;
            --skip-docker)
                skip_docker=true
                shift
                ;;
            --infrastructure-only)
                infrastructure_only=true
                shift
                ;;
            --docker-only)
                docker_only=true
                shift
                ;;
            *)
                log_error "Unknown option $1"
                show_help
                exit 1
                ;;
        esac
    done
    
    log_info "Starting AWS Builder Challenge 2 deployment..."
    log_info "Region: $REGION"
    echo ""
    
    check_prerequisites
    
    if [ "$docker_only" = true ]; then
        build_and_push_image
        exit 0
    fi
    
    if [ "$skip_infrastructure" = false ]; then
        deploy_infrastructure
    fi
    
    if [ "$infrastructure_only" = true ]; then
        show_application_url
        exit 0
    fi
    
    if [ "$skip_docker" = false ]; then
        build_and_push_image
        update_ecs_service
    fi
    
    show_application_url
}

# Run main function with all arguments
main "$@"
