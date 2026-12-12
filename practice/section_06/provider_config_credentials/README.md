# Provider Configuration: Custom Shared Config and Credentials Files

This example shows how to tell the `aws` provider to read its **settings and
credentials from AWS shared files in a non-default location**. It does this with
the provider arguments `shared_config_files` and `shared_credentials_files`, so
no keys are written in the Terraform code.

The configuration creates one security group, `sg01`, to confirm that the
provider can authenticate with the credentials from those files.

## Project Layout

```
provider_config_credentials/
├── main.tf               # provider "aws" with shared_config_files / shared_credentials_files + aws_security_group.sg
├── versions.tf           # required_providers: hashicorp/aws >= 6.0
└── .terraform.lock.hcl   # dependency lock file (hashicorp/aws 6.75.0)
```

| File                  | Purpose                                                                                   |
| --------------------- | ----------------------------------------------------------------------------------------- |
| `versions.tf`         | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                    |
| `main.tf`             | Configures the `aws` provider to use custom config and credentials files, and creates a security group. |
| `.terraform.lock.hcl` | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`).   |

The files that the provider reads are **outside** the project:

```
/home/blas/aws_config/
├── config        # [default] profile with region = us-east-1
└── credentials   # [default] profile with aws_access_key_id / aws_secret_access_key
```

Both files have mode `600` (only the owner can read them). Do not put these
files in the project directory or in version control.

## Concepts

### AWS shared config and credentials files

The AWS CLI, the AWS SDKs and the Terraform `aws` provider can read settings from
two INI-style files:

| File          | Default location      | Typical content                                         |
| ------------- | --------------------- | ------------------------------------------------------- |
| `config`      | `~/.aws/config`       | `region`, `output`, `role_arn`, `source_profile`, SSO settings |
| `credentials` | `~/.aws/credentials`  | `aws_access_key_id`, `aws_secret_access_key`, `aws_session_token` |

Each file has sections called **profiles**. The `default` profile is used unless
another one is chosen with the provider `profile` argument or the `AWS_PROFILE`
environment variable. Note the header format: `[default]` / `[profile dev]` in
`config`, but `[default]` / `[dev]` in `credentials`.

Example (with fake values):

```ini
# config
[default]
region = us-east-1
```

```ini
# credentials
[default]
aws_access_key_id     = AKIAXXXXXXXXXXXXXXXX
aws_secret_access_key = xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

### Choosing the file locations

There are three ways to set where the files are, from highest to lowest
priority:

| Priority | Config file                        | Credentials file                         |
| -------- | ---------------------------------- | ---------------------------------------- |
| 1        | Provider argument `shared_config_files` | Provider argument `shared_credentials_files` |
| 2        | Environment variable `AWS_CONFIG_FILE`  | Environment variable `AWS_SHARED_CREDENTIALS_FILE` |
| 3        | `~/.aws/config`                    | `~/.aws/credentials`                     |

- Both provider arguments are **lists of paths**. They accept several files.
- The provider arguments only change **where** the files are. Values given
  directly in the provider block (for example `region`, `profile`,
  `access_key`) or in environment variables such as `AWS_ACCESS_KEY_ID` still
  take precedence over values read from the files.

### Where the provider gets credentials

The `aws` provider looks for credentials in this order and uses the first match:

1. Arguments in the `provider` block (`access_key`, `secret_key`, `token`). Not recommended: secrets end up in the code.
2. Environment variables (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`).
3. Shared credentials and config files (this example).
4. Container credentials (ECS task role).
5. Instance profile credentials (EC2 IAM role).

`assume_role`, web identity and SSO profiles are built on top of these.

## The Configuration

### `versions.tf`

```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}
```

### `main.tf`

```hcl
# You can use env variables AWS_CONFIG_FILE and AWS_SHARED_CREDENTIALS_FILE instead

provider "aws" {
  shared_config_files      = ["/home/blas/aws_config/config"]
  shared_credentials_files = ["/home/blas/aws_config/credentials"]
}

resource "aws_security_group" "sg" {
  name = "sg01"
}
```

- The provider block has **no `region`** and **no `profile`**. The provider uses
  the `default` profile, and the region comes from `region = us-east-1` in the
  custom `config` file (unless `AWS_REGION` or `AWS_DEFAULT_REGION` is set).
- The paths are absolute and specific to this machine. The configuration only
  works on a host where these files exist.
- `aws_security_group.sg` has no `vpc_id` and no rules. It is created in the
  default VPC of `us-east-1`, and AWS adds its default "allow all outbound" rule.

> **Note:** the environment variable for the credentials file is
> **`AWS_SHARED_CREDENTIALS_FILE`**. Similar names such as
> `AWS_CREDENTIALS_FILE` or `AWS_CREDENTIAL_FILE` are ignored by the AWS SDK
> and the Terraform provider.

### Alternative: environment variables

The same result without the two provider arguments:

```hcl
provider "aws" {}
```

```bash
export AWS_CONFIG_FILE=/home/blas/aws_config/config
export AWS_SHARED_CREDENTIALS_FILE=/home/blas/aws_config/credentials
terraform plan
```

With environment variables the code has no machine-specific paths, so the same
configuration works on other machines and in CI.

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- `/home/blas/aws_config/config` with a `[default]` profile that sets `region`
- `/home/blas/aws_config/credentials` with a `[default]` profile that has an
  access key allowed to create, describe and delete security groups
- A default VPC in the region (`us-east-1`)

## Step-by-Step Process

### 1. Initialize

```bash
cd section_06/provider_config_credentials
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.
`terraform init` does not need AWS credentials.

### 2. Validate

```bash
terraform validate
# Success! The configuration is valid.
```

`validate` does not read the files or contact AWS.

### 3. Plan

```bash
terraform plan
```

This is the first step that uses the files. The provider reads the region and the
credentials and calls AWS:

```
  # aws_security_group.sg will be created
      + name    = "sg01"
      + region  = "us-east-1"

Plan: 1 to add, 0 to change, 0 to destroy.
```

### 4. Apply and verify

```bash
terraform apply
terraform state list
# aws_security_group.sg
```

Check with the AWS CLI, which can use the same files:

```bash
AWS_CONFIG_FILE=/home/blas/aws_config/config \
AWS_SHARED_CREDENTIALS_FILE=/home/blas/aws_config/credentials \
aws sts get-caller-identity

AWS_CONFIG_FILE=/home/blas/aws_config/config \
AWS_SHARED_CREDENTIALS_FILE=/home/blas/aws_config/credentials \
aws ec2 describe-security-groups --filters Name=group-name,Values=sg01
```

### 5. (Optional) See the error when the files cannot be used

Change a path in `shared_credentials_files` to a file that does not exist, and
make sure no other credentials are available (no `AWS_ACCESS_KEY_ID`, nothing in
`~/.aws/credentials`). `terraform plan` then fails:

```
Error: No valid credential sources found
```

If credentials are still found elsewhere (for example in `~/.aws/credentials`),
the plan succeeds with those. This shows the fallback order described above.
Restore the path afterwards.

### 6. Clean up

```bash
terraform destroy
```

The provider needs the same files to delete the security group.

## Key Takeaways

- `shared_config_files` and `shared_credentials_files` tell the `aws` provider
  where the AWS shared files are. Both are lists of paths.
- They take precedence over the `AWS_CONFIG_FILE` and
  `AWS_SHARED_CREDENTIALS_FILE` environment variables, which take precedence over
  `~/.aws/config` and `~/.aws/credentials`.
- Region and credentials can come from the files, so the provider block can be
  almost empty and hold no secrets.
- Values set directly in the provider block or in `AWS_ACCESS_KEY_ID` /
  `AWS_SECRET_ACCESS_KEY` override values from the files.
- Prefer environment variables over hard-coded absolute paths so the
  configuration works on other machines.
- Keep credentials files out of the project and out of version control, with
  restricted permissions (`chmod 600`).
