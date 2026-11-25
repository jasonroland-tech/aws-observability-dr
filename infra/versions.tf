terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  #   terraform init -backend-config="bucket=lakeview-tfstate-<dev account id>"
  backend "s3" {
    key          = "observability/dev.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

locals {
  tags = {
    Project     = "lakeview-patient-portal"
    Environment = "dev"
    Owner       = "sre-team"
    ManagedBy   = "terraform"
  }
}

provider "aws" {
  region = var.region
  default_tags { tags = local.tags }
}

# Disaster recovery region: backup copies live here.
provider "aws" {
  alias  = "dr"
  region = var.dr_region
  default_tags { tags = local.tags }
}
