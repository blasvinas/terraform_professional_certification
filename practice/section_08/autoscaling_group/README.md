# EC2 Auto Scaling Group with a Launch Template

This example shows how to create an **EC2 Auto Scaling group** (ASG) that
launches instances from a **launch template**. The ASG keeps the number of
running instances between a minimum and a maximum, spreads them across
availability zones, and replaces instances that become unhealthy.

The configuration creates two resources in `us-east-1`:

| Resource                    | AWS object                                                               |
| --------------------------- | ------------------------------------------------------------------------ |
| `aws_launch_template.lt`    | Launch template `lt01`: `t3.micro`, Amazon Linux 2023 AMI                 |
| `aws_autoscaling_group.asg` | Auto Scaling group `asg01`: min 1, desired 2, max 3, in `us-east-1a` and `us-east-1b` |

```
aws_launch_template.lt (lt01, version $Latest)
        │
        ▼
aws_autoscaling_group.asg (asg01)   min 1 ≤ desired 2 ≤ max 3
        ├── us-east-1a ──► EC2 instance (t3.micro)
        └── us-east-1b ──► EC2 instance (t3.micro)
```

> **Cost:** unlike a launch template on its own, the ASG **starts EC2 instances**
> (two `t3.micro`). They are billed while they run. Run `terraform destroy` when
> you are done.

## Project Layout

```
autoscaling_group/
├── main.tf                    # provider + aws_launch_template.lt + aws_autoscaling_group.asg
├── variables.tf               # lt_name, instance_type, ami_id, asg_name
├── terraform.tfvars           # values for the four variables
├── versions.tf                # required_providers: hashicorp/aws >= 6.0
├── .terraform.lock.hcl        # dependency lock file (hashicorp/aws 6.75.0)
├── terraform.tfstate          # local state (empty after destroy)
└── terraform.tfstate.backup   # previous state, with lt01 and asg01
```

| File                       | Purpose                                                                                     |
| -------------------------- | ------------------------------------------------------------------------------------------- |
| `versions.tf`              | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                      |
| `variables.tf`             | Four required `string` inputs: `lt_name`, `instance_type`, `ami_id`, `asg_name`.            |
| `terraform.tfvars`         | Sets the four inputs. Loaded automatically.                                                 |
| `main.tf`                  | The launch template and the Auto Scaling group that uses it.                                |
| `.terraform.lock.hcl`      | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`).     |
| `terraform.tfstate`        | Local state. Empty because both resources have been destroyed.                              |
| `terraform.tfstate.backup` | Previous state. `asg01` with launch template `lt01` (`lt-058ae5bdeba363751`), version `$Latest`, health check type `EC2`. |

## Concepts

### Capacity: min, desired, max

| Setting            | Here | Meaning                                                                  |
| ------------------ | ---- | ------------------------------------------------------------------------ |
| `min_size`         | `1`  | The ASG never has fewer instances                                        |
| `desired_capacity` | `2`  | The number of instances the ASG keeps running now                        |
| `max_size`         | `3`  | The ASG never has more instances                                         |

`min_size <= desired_capacity <= max_size` must hold. If an instance stops or
fails its health check, the ASG terminates it and launches a new one to get back
to `desired_capacity`. Scaling policies and scheduled actions change
`desired_capacity` within the min/max range.

### Where instances run

There are two ways to place the instances:

| Argument              | Value                         | Network used                                      |
| --------------------- | ----------------------------- | ------------------------------------------------- |
| `availability_zones`  | `["us-east-1a", "us-east-1b"]` (this example) | The **default subnet** of each AZ in the **default VPC** |
| `vpc_zone_identifier` | List of subnet IDs            | The given subnets, in any VPC (recommended)       |

Use one or the other, not both. The ASG spreads instances evenly across the
zones. With `desired_capacity = 2` and two zones, there is one instance in each.

### Launch template version

`version = "$Latest"` makes the ASG use the newest template version for
**new** instances. Changing the launch template does **not** change running
instances. They keep their old settings until they are replaced. To roll out a
new version, use `latest_version` with an `instance_refresh` block (see
[Rolling out template changes](#rolling-out-template-changes)).

Other choices: `"$Default"`, a fixed number, or
`aws_launch_template.lt.latest_version`. With `latest_version`, Terraform shows
the version change in the plan.

### Health checks

| `health_check_type` | An instance is unhealthy when...                          |
| ------------------- | --------------------------------------------------------- |
| `EC2` (default)     | The EC2 status checks fail or the instance is not running |
| `ELB`               | Additionally, a load balancer target group health check fails |

`health_check_grace_period` (default `300` seconds) gives new instances time to
boot before health checks count.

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

| Variable        | Type     | Description                    | Value                   |
| --------------- | -------- | ------------------------------ | ----------------------- |
| `lt_name`       | `string` | Launch template name           | `lt01`                  |
| `instance_type` | `string` | Launch template instance type  | `t3.micro`              |
| `ami_id`        | `string` | Launch template image id       | `ami-00f520ee0512d18fc` |
| `asg_name`      | `string` | Autoscaling group name         | `asg01`                 |

`ami-00f520ee0512d18fc` is Amazon Linux 2023 (x86_64) in `us-east-1`. AMI IDs
differ per region and are replaced over time. See
[`launch_template`](../launch_template/README.md#about-the-ami-id) for how to look
up the latest AMI.

### `main.tf`

```hcl
provider "aws" {
  region = "us-east-1"
}
resource "aws_launch_template" "lt" {
  name          = var.lt_name
  instance_type = var.instance_type
  image_id      = var.ami_id
}

resource "aws_autoscaling_group" "asg" {
  name             = var.asg_name
  min_size         = 1
  desired_capacity = 2
  max_size         = 3
  launch_template {
    id      = aws_launch_template.lt.id
    version = "$Latest"
  }
  availability_zones = ["us-east-1a", "us-east-1b"]
}
```

- The launch template is the same as in [`launch_template`](../launch_template/README.md),
  with the local name `lt`.
- `launch_template { id = aws_launch_template.lt.id }` creates a dependency, so the
  template is created first and deleted last.
- The instances get the default security group of the default VPC, no key pair
  and no tags. Add `vpc_security_group_ids`, `key_name` and `user_data` to the
  launch template as needed.
- `terraform apply` waits until at least `min_size` instances are in service
  (`wait_for_capacity_timeout`, default `10m`).

### Tagging the instances

Provider `default_tags` and the ASG's own tags are not added to the instances
automatically. Use `tag` blocks with `propagate_at_launch`:

```hcl
resource "aws_autoscaling_group" "asg" {
  # ...
  tag {
    key                 = "Name"
    value               = "asg01-instance"
    propagate_at_launch = true
  }
}
```

The launch template's `tag_specifications` block works as well. AWS always adds
the tag `aws:autoscaling:groupName = asg01` to the instances.

### Rolling out template changes

```hcl
resource "aws_autoscaling_group" "asg" {
  # ...
  launch_template {
    id      = aws_launch_template.lt.id
    version = aws_launch_template.lt.latest_version   # not "$Latest"
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }
}
```

Terraform starts an instance refresh when the ASG's own `launch_template` block
changes. With `version = "$Latest"` the block stays the same when the template
changes, so no refresh starts. With `latest_version`, each new template version
changes the ASG's `version` value. The ASG is updated, and the instances are
replaced on a rolling basis.

### Scaling policies and `desired_capacity`

A target tracking policy adjusts `desired_capacity` automatically:

```hcl
resource "aws_autoscaling_policy" "cpu" {
  name                   = "cpu-50"
  autoscaling_group_name = aws_autoscaling_group.asg.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50
  }
}
```

When a policy changes the capacity, the next `terraform plan` wants to set it
back to `2`. Remove `desired_capacity` from the ASG or add
`lifecycle { ignore_changes = [desired_capacity] }`.

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials that can manage launch templates, Auto Scaling groups and EC2
  instances in `us-east-1`
- A default VPC with default subnets in `us-east-1a` and `us-east-1b`
- The AMI `ami-00f520ee0512d18fc` available in `us-east-1`
- No launch template `lt01` or Auto Scaling group `asg01` in the region

## Step-by-Step Process

### 1. Initialize

```bash
cd section_08/autoscaling_group
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan

```bash
terraform plan
```

```
  # aws_autoscaling_group.asg will be created
      + availability_zones               = [
          + "us-east-1a",
          + "us-east-1b",
        ]
      + desired_capacity                 = 2
      + health_check_grace_period        = 300
      + max_size                         = 3
      + min_size                         = 1
      + name                             = "asg01"
      + launch_template {
          + id      = (known after apply)
          + name    = (known after apply)
          + version = "$Latest"
        }

  # aws_launch_template.lt will be created
      + name            = "lt01"
      ...

Plan: 2 to add, 0 to change, 0 to destroy.
```

The instances are **not** in the plan. The ASG launches them, so they are not
Terraform resources.

### 3. Apply and verify

```bash
terraform apply
```

```bash
aws autoscaling describe-auto-scaling-groups --region us-east-1 \
  --auto-scaling-group-names asg01 \
  --query 'AutoScalingGroups[].Instances[].[InstanceId,AvailabilityZone,LifecycleState,HealthStatus]' \
  --output table
```

Two instances are `InService`, one in `us-east-1a` and one in `us-east-1b`.

```bash
aws autoscaling describe-scaling-activities --region us-east-1 \
  --auto-scaling-group-name asg01 \
  --query 'Activities[].[StartTime,StatusCode,Description]' --output table
```

### 4. (Optional) Watch the ASG heal itself

Terminate one instance outside of the ASG:

```bash
aws ec2 terminate-instances --region us-east-1 --instance-ids <INSTANCE_ID>
```

The instance count drops below `desired_capacity`, and within a few minutes the
ASG launches a replacement. `describe-scaling-activities` shows both events.
`terraform plan` still shows `No changes`, because the instances are not in the
state.

### 5. (Optional) Change the capacity

Change `desired_capacity` to `3` and run `terraform apply`. The ASG is updated in
place and launches a third instance. A value above `max_size` (`4`) is rejected.

### 6. Clean up

```bash
terraform destroy
```

Terraform deletes the ASG first. The ASG terminates its instances. Then Terraform
deletes the launch template. The instances stay visible as `terminated` for a
while:

```bash
aws ec2 describe-instances --region us-east-1 \
  --filters Name=tag:aws:autoscaling:groupName,Values=asg01 \
  --query 'Reservations[].Instances[].[InstanceId,State.Name,Placement.AvailabilityZone]' --output text
# i-0c843e3baa4c4d02c   terminated   us-east-1a
# i-0a7cfab9510769262   terminated   us-east-1b
```

## Key Takeaways

- `aws_autoscaling_group` keeps between `min_size` and `max_size` instances
  running, aiming for `desired_capacity`, and replaces unhealthy instances.
- The ASG launches instances from a `launch_template` block. Its instances are
  **not** Terraform resources and do not appear in the plan or state.
- `availability_zones` uses the default subnets of the default VPC.
  `vpc_zone_identifier` with subnet IDs works in any VPC.
- `version = "$Latest"` affects only new instances. To replace running instances
  after a template change, use `version = aws_launch_template.lt.latest_version`
  with an `instance_refresh` block.
- Instance tags need `tag { propagate_at_launch = true }` or the template's
  `tag_specifications`.
- If scaling policies change `desired_capacity`, ignore it in Terraform with
  `lifecycle { ignore_changes = [desired_capacity] }`.
