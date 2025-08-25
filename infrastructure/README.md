# AWS Builder Challenge 2 - ECS Deployment

This Terraform infrastructure deploys the AWS Builder Challenge 2 portfolio website on Amazon ECS with Fargate, behind an Application Load Balancer.

## Architecture Overview

The infrastructure includes:

- **VPC** with public and private subnets across 2 AZs
- **Application Load Balancer** (ALB) in public subnets
- **ECS Fargate Cluster** with auto-scaling capabilities
- **ECR Repository** for Docker images
- **S3 Buckets** for assets and ALB logs
- **CloudWatch** logging and monitoring
- **IAM Roles** with least-privilege access
- **Security Groups** with proper network isolation

## Prerequisites

1. **AWS CLI** configured with appropriate credentials
2. **Terraform** >= 1.0 installed
3. **Docker** for building and pushing images
4. **Node.js** and **npm** for the Next.js application

## Deployment Steps

### Step 1: Setup Infrastructure

1. Navigate to the infrastructure directory:
   ```bash
   cd infrastructure
   ```

2. Copy the example variables file:
   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```

3. Edit `terraform.tfvars` with your desired values:
   ```bash
   # Example configuration
   aws_region = "us-east-1"
   project_name = "my-portfolio"
   environment = "production"
   app_count = 2
   enable_https = false  # Set to true if you have SSL certificate
   ```

4. Initialize Terraform:
   ```bash
   terraform init
   ```

5. Plan the deployment:
   ```bash
   terraform plan
   ```

6. Apply the infrastructure:
   ```bash
   terraform apply
   ```

### Step 2: Build and Push Docker Image

1. Get the ECR repository URL from Terraform output:
   ```bash
   ECR_REPO=$(terraform output -raw ecr_repository_url)
   echo $ECR_REPO
   ```

2. Navigate back to the project root:
   ```bash
   cd ..
   ```

3. Get ECR login token:
   ```bash
   aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin $ECR_REPO
   ```

4. Build the Docker image for production:
   ```bash
   docker build -f Dockerfile.production -t portfolio-app:latest .
   ```

5. Tag and push the image:
   ```bash
   docker tag portfolio-app:latest $ECR_REPO:latest
   docker push $ECR_REPO:latest
   ```

### Step 3: Update ECS Service

After pushing the image, ECS will automatically pull the new image and update the service. You can monitor the deployment:

```bash
# Get the cluster and service names
cd infrastructure
CLUSTER_NAME=$(terraform output -raw ecs_cluster_name)
SERVICE_NAME=$(terraform output -raw ecs_service_name)

# Watch the deployment
aws ecs describe-services --cluster $CLUSTER_NAME --services $SERVICE_NAME --query 'services[0].deployments'
```

### Step 4: Access Your Application

Get the application URL:
```bash
terraform output application_url
```

## Configuration Options

### Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `aws_region` | AWS region for resources | `us-east-1` |
| `project_name` | Name of the project | `aws-builder-challenge-2` |
| `environment` | Environment name | `dev` |
| `vpc_cidr` | CIDR block for VPC | `10.0.0.0/16` |
| `app_count` | Number of containers to run | `2` |
| `cpu` | CPU units for the task | `256` |
| `memory` | Memory for the task in MiB | `512` |
| `enable_https` | Enable HTTPS listener | `false` |
| `domain_name` | Custom domain name | `""` |
| `certificate_arn` | SSL certificate ARN | `""` |

### HTTPS Setup

To enable HTTPS:

1. Create an SSL certificate in AWS Certificate Manager
2. Set `enable_https = true` in your `terraform.tfvars`
3. Provide the `certificate_arn` from ACM
4. Optionally set a `domain_name`
5. Run `terraform apply` to update the infrastructure

### Custom Domain

To use a custom domain:

1. Create a Route53 hosted zone (if not already done)
2. Create an SSL certificate for your domain
3. Set the domain variables in `terraform.tfvars`
4. Create a Route53 A record pointing to the ALB:
   ```bash
   ALB_DNS=$(terraform output -raw alb_dns_name)
   ALB_ZONE_ID=$(terraform output -raw alb_zone_id)
   ```

## Monitoring and Logs

### CloudWatch Logs
Application logs are available in CloudWatch under the log group:
```bash
LOG_GROUP=$(terraform output -raw cloudwatch_log_group_name)
aws logs describe-log-streams --log-group-name $LOG_GROUP
```

### Monitoring
The infrastructure includes CloudWatch alarms for:
- ALB response time
- Unhealthy targets
- ECS service CPU and memory utilization

### Auto Scaling
The ECS service includes auto-scaling policies based on:
- CPU utilization (target: 70%)
- Memory utilization (target: 80%)

## Troubleshooting

### Common Issues

1. **Task not starting**: Check CloudWatch logs for container errors
2. **Health check failing**: Verify the health check path and port
3. **Image pull errors**: Ensure ECR permissions and image exists
4. **Network issues**: Check security groups and subnet routing

### Debug Commands

```bash
# Check ECS service status
aws ecs describe-services --cluster $CLUSTER_NAME --services $SERVICE_NAME

# Check task definitions
aws ecs describe-tasks --cluster $CLUSTER_NAME --tasks $(aws ecs list-tasks --cluster $CLUSTER_NAME --service-name $SERVICE_NAME --query 'taskArns[0]' --output text)

# Check ALB target health
aws elbv2 describe-target-health --target-group-arn $(terraform output -raw target_group_arn)
```

## Cleanup

To destroy all resources:

```bash
cd infrastructure
terraform destroy
```

**Note**: This will delete all resources including S3 buckets and ECR images.

## Security Considerations

- ECS tasks run in private subnets with no direct internet access
- Security groups follow least-privilege principles
- S3 buckets have public access blocked
- IAM roles use minimal required permissions
- Container images are scanned for vulnerabilities

## Cost Optimization

- Uses Fargate Spot capacity when available
- Lifecycle policies for ECR and S3 to manage storage costs
- Auto-scaling to optimize resource usage
- CloudWatch log retention set to 7 days by default

## Additional Resources

- [AWS ECS Documentation](https://docs.aws.amazon.com/ecs/)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Next.js Deployment Guide](https://nextjs.org/docs/deployment)
