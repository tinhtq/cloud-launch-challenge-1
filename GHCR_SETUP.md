# GitHub Container Registry (GHCR) Setup

This project is configured to use GitHub Container Registry (GHCR) instead of Amazon ECR for container image storage. This provides several benefits:

- **Free for public repositories**
- **Integrated with GitHub Actions** - no additional authentication setup required
- **Multi-platform builds** - supports both AMD64 and ARM64 architectures
- **Automatic cleanup** via GitHub's package retention policies

## Configuration Changes Made

### 1. Updated Variables
- Changed `docker_image` default to use GHCR format: `ghcr.io/username/repo:latest`
- Added `create_ecr_repository` variable (default: false) to optionally disable ECR

### 2. Modified Terraform Infrastructure
- Made ECR repository creation conditional
- Updated ECS task definition to use `var.docker_image` instead of ECR URL
- Added output for the Docker image being used

### 3. GitHub Actions Workflow
Created one workflow:

#### `build-push-ghcr.yml` - Build and Push to GHCR
- Triggers on push to main/master/develop branches
- Builds and pushes to GHCR automatically
- Supports multi-platform builds (AMD64/ARM64)
- Uses GitHub Actions cache for faster builds
- Works with pull requests for testing

Note: This workflow only handles container building and pushing. For AWS deployment, you'll need to use the local deployment script or set up your own deployment workflow.

## Setup Instructions

### 1. Update Repository Settings

1. Go to your GitHub repository settings
2. Navigate to **Actions** → **General**
3. Under "Workflow permissions", ensure "Read and write permissions" is selected
4. Check "Allow GitHub Actions to create and approve pull requests"

### 2. Configure Package Permissions

1. Go to your repository's **Packages** tab
2. Click on your package name
3. Go to **Package settings**
4. Under "Manage Actions access", add your repository with "Write" permissions

### 3. Set Up GitHub Repository (for GHCR)

Add these to your repository for GHCR access:

**Repository Settings** → **Actions** → **General**:
- Ensure "Read and write permissions" is selected
- Check "Allow GitHub Actions to create and approve pull requests"

**Package Permissions** (after first build):
1. Go to repository's **Packages** tab
2. Click on your package name
3. Go to **Package settings**
4. Under "Manage Actions access", add your repository with "Write" permissions

## Deployment Workflows

### Automatic Image Building
1. Push code to `main`, `master`, or `develop` branch
2. GitHub Actions automatically builds and pushes image to GHCR
3. Image is tagged with branch name and `latest` (for main/master)
4. Multi-platform builds support both AMD64 and ARM64

### Manual Image Building
Use the workflow dispatch feature:
1. Go to **Actions** tab in your repository
2. Select "Build and Push to GHCR" workflow
3. Click "Run workflow" and select branch

### Pull Request Testing
- PRs automatically build images with PR-specific tags
- Images are pushed to GHCR for testing
- No special configuration needed

### Local Deployment
After the image is built and pushed to GHCR, deploy using the local script:

```bash
# Make sure your terraform.tfvars has the correct image
docker_image = "ghcr.io/yourusername/your-repo:latest"

# Deploy infrastructure and update ECS
./deploy.sh
```

## Local Development

### Building Locally

```bash
# Build the image
docker build -f Dockerfile.production -t portfolio-app:latest .

# Tag for GHCR (replace USERNAME/REPO with your details)
docker tag portfolio-app:latest ghcr.io/USERNAME/REPO:latest
```

### Pushing to GHCR Manually

```bash
# Login to GHCR (requires personal access token with packages:write scope)
echo $GITHUB_TOKEN | docker login ghcr.io --username YOUR_USERNAME --password-stdin

# Push the image
docker push ghcr.io/USERNAME/REPO:latest
```

### Using with Different Image Names

Update the `docker_image` variable in your `terraform.tfvars`:

```hcl
# For your personal repository
docker_image = "ghcr.io/yourusername/aws-builder-challenge-2:latest"

# Or for an organization
docker_image = "ghcr.io/yourorg/portfolio-app:latest"
```

## Monitoring and Troubleshooting

### Check Image Status
```bash
# List your packages
gh api user/packages

# View package versions
gh api user/packages/container/REPO-NAME/versions
```

### Debug GitHub Actions
- Check the **Actions** tab for workflow runs
- Look at individual job logs for detailed error information
- Use `workflow_dispatch` to trigger manual runs for testing

### ECS Deployment Issues
```bash
# Check ECS service status
aws ecs describe-services --cluster CLUSTER-NAME --services SERVICE-NAME

# View ECS task logs
aws logs describe-log-groups --log-group-name-prefix /ecs/
```

## Cost Considerations

### GHCR Pricing (as of 2024)
- **Public repositories**: Free unlimited storage and bandwidth
- **Private repositories**: 
  - 500MB storage free per month
  - $0.25/GB/month for additional storage
  - Free bandwidth for GitHub Actions

### Comparison with ECR
- **ECR**: $0.10/GB/month storage + data transfer costs
- **GHCR**: Often cheaper for small to medium projects
- **GHCR**: Better integration with GitHub ecosystem

## Security Best Practices

1. **Use specific image tags** instead of `latest` for production
2. **Enable vulnerability scanning** in repository settings
3. **Regularly update base images** in your Dockerfile
4. **Use least-privilege IAM roles** for AWS access
5. **Monitor package access logs** in GitHub

## Migration from ECR

If migrating from ECR:

1. Set `create_ecr_repository = false` in `terraform.tfvars`
2. Update `docker_image` variable to GHCR URL
3. Run `terraform apply` to update infrastructure
4. Push your image to GHCR
5. Update ECS service to pull from GHCR

The old ECR repository can be deleted after successful migration.
