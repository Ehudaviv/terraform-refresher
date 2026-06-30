terraform {
  required_version = ">= 1.5.0"

  backend "s3" {
    bucket         = "terraform-state-bucket"
    key            = "state/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-state-locks"
    encrypt        = true

    # LocalStack specific endpoint configurations
    endpoints = {
      s3       = "http://localhost:4566"
      dynamodb = "http://localhost:4566"
    }

    # Use path-style addressing to avoid DNS resolution issues with LocalStack
    use_path_style = true

    # Disable AWS client validation (required for local emulators)
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true

    # Credentials are emulated
    access_key = "mock_key"
    secret_key = "mock_secret"
  }
}
