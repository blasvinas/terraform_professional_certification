# EC2 Launch Template

This example shows how to create an **EC2 launch template** with the
`aws_launch_template` resource. A launch template stores the settings used to
start EC2 instances (AMI, instance type and optionally more), so instances, Auto
Scaling groups and EC2 Fleet can be launched from it without repeating those
settings.

The configuration creates one launch template, `lt01`, in `us-east-1`:

| Setting         | Value                     | Source             |
| --------------- | ------------------------- | ------------------ |
| Name            | `lt01`                    | `var.lt_name`      |
| Instance type   | `t3.micro`                | `var.instance_type`|
| AMI             | `ami-00f520ee0512d18fc` (Amazon Linux 2023, x86_64) | `var.ami_id` |

Creating a launch template does **not** start an instance and costs nothing.

## Project Layout

```
launch_template/
├── main.tf                    # provider "aws" (us-east-1) + aws_launch_template.name
├── variables.tf               # lt_name, instance_type, ami_id
├── terraform.tfvars           # values for the three variables
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # local state (empty after destroy)
└── terraform.tfstate.backup   # previous state, with launch template lt01 (version 1)
```

| File                       | Purpose                                                                                 |
| -------------------------- | --------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                  |
| `variables.tf`             | Declares three required `string` inputs: `lt_name`, `instance_type`, `ami_id`.          |
| `terraform.tfvars`         | Sets the three inputs. Loaded automatically.                                            |
| `main.tf`                  | Configures the provider and creates the launch template.                                |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`). |
| `terraform.tfstate`        | Local state. Empty because the launch template has been destroyed.                      |
| `terraform.tfstate.backup` | Previous state. `lt01` (`lt-0ebb39803f3f47afa`) with `default_version = 1` and `latest_version = 1`. |

## Concepts

### What a launch template contains

Every setting is optional. Common ones:

| Argument / block                 | Purpose                                             |
| -------------------------------- | --------------------------------------------------- |
| `image_id`                       | AMI                                                 |
| `instance_type`                  | Instance size                                       |
| `key_name`                       | EC2 key pair for SSH                                |
| `vpc_security_group_ids`         | Security groups                                     |
| `user_data`                      | Startup script, **base64-encoded** (`base64encode()`, `filebase64()`) |
| `iam_instance_profile { ... }`   | IAM role for the instances                          |
| `block_device_mappings { ... }`  | Root and extra EBS volumes                          |
| `network_interfaces { ... }`     | Subnet, public IP, security groups per interface    |
| `metadata_options { ... }`       | Instance metadata service, for example `http_tokens = "required"` (IMDSv2) |
| `tag_specifications { ... }`     | Tags for the instances and volumes that are launched |
| `tags`                           | Tags on the launch template itself                  |

Settings that are not in the template can be given when the instance is launched.
Settings given at launch time override the template.

### Versions

A launch template is **versioned**:

- Each change in Terraform creates a **new version**. The template ID and name
  stay the same, so the update is in place (`~`), not a replacement.
- `latest_version` is the newest version. `default_version` is the version used
  when a launch does not name one.
- By default Terraform does **not** change the default version. Set
  `update_default_version = true` to make each new version the default, or set
  `default_version` to a fixed number.
- When launching, choose a version with a number, `$Latest` or `$Default`.

### Launch template vs. launch configuration

Launch **configurations** (`aws_launch_configuration`) are the older, unversioned
equivalent for Auto Scaling groups. AWS no longer supports them for new accounts
and new features. Use launch templates.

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

### `variables.tf` and `terraform.tfvars`

```hcl
variable "lt_name" {
  type        = string
  description = "Launch template name"
}

variable "instance_type" {
  type        = string
  description = "Launch template instance type"
}

variable "ami_id" {
  type        = string
  description = "launch template image id"
}
```

```hcl
lt_name       = "lt01"
instance_type = "t3.micro"
ami_id        = "ami-00f520ee0512d18fc"
```

None of the variables has a default, so all three are required.
`terraform.tfvars` provides them.

### `main.tf`

```hcl
provider "aws" {
  region = "us-east-1"
}
resource "aws_launch_template" "name" {
  name          = var.lt_name
  instance_type = var.instance_type
  image_id      = var.ami_id
}
```

- The resource's local name is `name`, so its address is
  `aws_launch_template.name`. This is valid, but a descriptive name such as
  `aws_launch_template.web` makes references easier to read.
- The template has only an AMI and an instance type. Instances launched from it
  use the default VPC, default security group and no key pair, unless those are
  given at launch time.
- The template name must be unique in the region. Use `name_prefix` instead of
  `name` to let Terraform generate a unique name.

### About the AMI ID

`ami-00f520ee0512d18fc` is `al2023-ami-2023.12.20261217.0-kernel-6.18-x86_64`
(Amazon Linux 2023, x86_64) in `us-east-1`:

- AMI IDs are **different in every region**.
- AMIs are replaced regularly and **deprecated** later. This one has a
  deprecation date of 2027-03-16.
- The AMI architecture must match the instance type (`x86_64` for `t3.micro`,
  `arm64` for `t4g.micro`).

Instead of a fixed ID, you can look up the latest AMI. Use the
`aws_ami` data source (see
[`section_03/data_sources`](../../section_03/data_sources/README.md)) or the
public SSM parameter:

```hcl
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# image_id = data.aws_ssm_parameter.al2023.value
```

## Using the Launch Template

### With `aws_instance`

```hcl
resource "aws_instance" "web" {
  launch_template {
    id      = aws_launch_template.name.id
    version = "$Latest"            # or a number, or "$Default"
  }
}
```

### With an Auto Scaling group

```hcl
resource "aws_autoscaling_group" "asg" {
  min_size           = 1
  max_size           = 2
  availability_zones = ["us-east-1a"]

  launch_template {
    id      = aws_launch_template.name.id
    version = aws_launch_template.name.latest_version
  }
}
```

Using `latest_version` makes the ASG use each new version. Existing instances
keep their old settings until they are replaced (for example with
`instance_refresh`).

### With the AWS CLI

```bash
aws ec2 run-instances --region us-east-1 \
  --launch-template 'LaunchTemplateName=lt01,Version=$Latest'
```

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials with `ec2:CreateLaunchTemplate`, `ec2:CreateLaunchTemplateVersion`,
  `ec2:DescribeLaunchTemplates`, `ec2:DescribeLaunchTemplateVersions`,
  `ec2:ModifyLaunchTemplate` and `ec2:DeleteLaunchTemplate`
- No launch template named `lt01` in `us-east-1`
- If you launch instances from the template: an AMI that exists in `us-east-1`
  (check with `aws ec2 describe-images --image-ids <AMI_ID>`)

## Step-by-Step Process

### 1. Initialize

```bash
cd section_08/launch_template
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan

```bash
terraform plan
```

```
  # aws_launch_template.name will be created
  + resource "aws_launch_template" "name" {
      + arn             = (known after apply)
      + default_version = (known after apply)
      + id              = (known after apply)
      + image_id        = "ami-00f520ee0512d18fc"
      + instance_type   = "t3.micro"
      + latest_version  = (known after apply)
      + name            = "lt01"
      + region          = "us-east-1"
      ...
    }

Plan: 1 to add, 0 to change, 0 to destroy.
```

Override a variable without editing `terraform.tfvars`:

```bash
terraform plan -var="instance_type=t3.small"
```

### 3. Apply and verify

```bash
terraform apply
terraform state show aws_launch_template.name | grep -E ' id |version|name '
```

```bash
aws ec2 describe-launch-templates --region us-east-1 --launch-template-names lt01 \
  --query 'LaunchTemplates[].[LaunchTemplateId,DefaultVersionNumber,LatestVersionNumber]' --output table

aws ec2 describe-launch-template-versions --region us-east-1 --launch-template-name lt01 \
  --query 'LaunchTemplateVersions[].[VersionNumber,DefaultVersion,LaunchTemplateData.InstanceType,LaunchTemplateData.ImageId]' \
  --output table
```

### 4. (Optional) Create a new version

```bash
terraform apply -var="instance_type=t3.small"
```

The plan shows an **update in place** (`~ instance_type = "t3.micro" -> "t3.small"`).
After the apply, `latest_version = 2` but `default_version = 1`, and both
versions are listed by `describe-launch-template-versions`. Add
`update_default_version = true` to the resource to make new versions the default.

Running `terraform apply` again without `-var` creates version 3 with `t3.micro`.

### 5. Clean up

```bash
terraform destroy
```

Deletes the launch template and all its versions. Instances launched from the
template are not affected, but they are not managed by this configuration.
Terminate them separately.

## Key Takeaways

- `aws_launch_template` stores EC2 launch settings (AMI, instance type, network,
  storage, user data, tags) for `aws_instance`, Auto Scaling groups and EC2 Fleet.
- Launch templates are versioned. Each change creates a new version in place.
  `default_version` changes only with `update_default_version = true` or an
  explicit `default_version`.
- Choose the version at launch with a number, `$Latest` or `$Default`
  (or `latest_version` in Terraform).
- AMI IDs are region-specific and change over time. Look them up with `aws_ami`
  or an SSM parameter instead of hard-coding them.
- Launch templates replace the deprecated launch configurations.
