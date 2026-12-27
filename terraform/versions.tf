terraform {
  required_version = ">= 1.10"

  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.72"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }

  # State lives in Cloudflare R2 through its S3-compatible API. Credentials and
  # endpoint come from the environment:
  #   AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY  (R2 API token for the bucket)
  #   AWS_ENDPOINT_URL_S3=https://<account_id>.r2.cloudflarestorage.com
  backend "s3" {
    bucket = "terraform-state"
    key    = "platform/terraform.tfstate"
    region = "auto"

    use_path_style              = true
    use_lockfile                = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
  }
}

# Both providers read their tokens from the environment:
# HCLOUD_TOKEN and CLOUDFLARE_API_TOKEN.
provider "hcloud" {}
provider "cloudflare" {}
