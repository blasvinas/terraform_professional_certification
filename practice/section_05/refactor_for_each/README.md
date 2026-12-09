# Refactoring Two Resource Blocks into One with `for_each` and `moved`

This example shows how to replace **two separate resource blocks** with **one
resource block that uses `for_each`**, without destroying and recreating the
existing EC2 instances.

Two instances were first created by `aws_instance.server1` and
`aws_instance.server2`, each with its own AMI and instance type. The
configuration was then changed to a single `aws_instance.servers` block that
loops over a map variable with `for_each`, and two
[`moved` blocks](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring)
tell Terraform which existing instance belongs to which map key.

It is the `for_each` version of [`refactor_count`](../refactor_count/README.md).
Here the two servers have **different settings**, which `for_each` with a map
handles naturally.

## The Problem

Terraform tracks every resource instance by its **address** in the state.
Changing from separate blocks to `for_each` changes the addresses:

| Before                 | After                             |
| ---------------------- | --------------------------------- |
| `aws_instance.server1` | `aws_instance.servers["server1"]` |
| `aws_instance.server2` | `aws_instance.servers["server2"]` |

Without the `moved` blocks, Terraform sees two resources removed and two new
ones added, and plans to terminate and relaunch both instances:

```
  # aws_instance.server1 will be destroyed
  # (because aws_instance.server1 is not in configuration)
  # aws_instance.server2 will be destroyed
  # (because aws_instance.server2 is not in configuration)
  # aws_instance.servers["server1"] will be created
  # aws_instance.servers["server2"] will be created

Plan: 2 to add, 0 to change, 2 to destroy.
```

The `moved` blocks tell Terraform that the old and new addresses are the same
objects, so only the state is updated.

## Files

| File                       | Purpose                                                                                  |
| -------------------------- | ---------------------------------------------------------------------------------------- |
| `versions.tf`              | Requires `hashicorp/aws` `>= 6.0`. The lock file fixes the installed version (`6.75.0`). |
| `main.tf`                  | The `aws` provider (`us-east-1`), the original two resources (commented out), the new `for_each` resource and the two `moved` blocks. |
| `variables.tf`             | The `servers` variable: a `map(map(string))` with the settings of each server.           |
| `terraform.tfvars`         | The values of `servers`: AMI and type for `server1` and `server2`.                       |
| `terraform.tfstate`        | Local state.                                                                             |
| `terraform.tfstate.backup` | Previous state. It shows the instances at `aws_instance.servers["server1"]` and `aws_instance.servers["server2"]` after the move. |
| `.terraform.lock.hcl`      | Dependency lock file.                                                                    |

## The Configuration

### The input: `variables.tf` and `terraform.tfvars`

```hcl
variable "servers" {
  type        = map(map(string))
  description = "Map with the properties of the instances"
}
```

```hcl
servers = {
  "server1" = {
    "ami"  = "ami-03131b864b200af53"
    "type" = "t2.micro"
  },
  "server2" = {
    "ami"  = "ami-0703bfb5ad27af657"
    "type" = "t3.micro"
  }
}
```

A map of maps: the outer **key** is the server name, the inner map holds the
settings. Both steps of the refactor use the same variable, so the settings do
not change.

| Key       | `ami`                   | `type`     |
| --------- | ----------------------- | ---------- |
| `server1` | `ami-03131b864b200af53` | `t2.micro` |
| `server2` | `ami-0703bfb5ad27af657` | `t3.micro` |

### Step A: the original configuration (two resource blocks)

```hcl
resource "aws_instance" "server1" {
  ami           = var.servers["server1"]["ami"]
  instance_type = var.servers["server1"]["type"]
}

resource "aws_instance" "server2" {
  ami           = var.servers["server2"]["ami"]
  instance_type = var.servers["server2"]["type"]
}
```

Each block reads its own entry from the map by key.

### Step B: the refactored configuration (current `main.tf`)

```hcl
resource "aws_instance" "servers" {
  for_each      = var.servers
  ami           = each.value["ami"]
  instance_type = each.value["type"]
}

moved {
  from = aws_instance.server1
  to   = aws_instance.servers["server1"]
}

moved {
  from = aws_instance.server2
  to   = aws_instance.servers["server2"]
}
```

- `for_each = var.servers` creates one instance per map entry. Inside the
  block, `each.key` is the map key (`"server1"`) and `each.value` is the inner
  map (`{ ami = ..., type = ... }`).
- The instances are addressed by **key**: `aws_instance.servers["server1"]`
  and `aws_instance.servers["server2"]`.
- Each `moved` block maps one old address to one new **keyed** address. The
  key in `to` must match a key of `var.servers` exactly.
- `each.value["ami"]` and `each.value["type"]` produce the same values as
  `var.servers["server1"]["ami"]` etc. in Step A, so nothing changes on the
  instances. A different `ami` would force a replacement after the move.
- The old resource blocks must be removed (here commented out).

## Prerequisites

- Terraform `1.1` or newer (`moved` blocks were added in 1.1). Tested with
  `1.15.9`.
- AWS credentials that can create, describe and terminate EC2 instances in
  `us-east-1`
- A default VPC in `us-east-1`. Both AMIs must exist in `us-east-1`.

## Step-by-Step Process

### 1. Create the instances with two resource blocks

Use the Step A configuration in `main.tf` (both blocks active, no `for_each`
resource and no `moved` blocks), then:

```bash
terraform init
terraform apply
terraform state list
# aws_instance.server1
# aws_instance.server2
```

### 2. Refactor to `for_each`

Change `main.tf` to the Step B configuration: comment out `server1` and
`server2`, add `aws_instance.servers` with `for_each = var.servers`, and add
the two `moved` blocks.

### 3. Plan: the instances are moved, not replaced

```bash
terraform plan
```

```
  # aws_instance.server1 has moved to aws_instance.servers["server1"]
    resource "aws_instance" "servers" {
        id                                   = "i-0d50a4bc9a24b8881"
        tags                                 = {}
        # (40 unchanged attributes hidden)
        # (9 unchanged blocks hidden)
    }

  # aws_instance.server2 has moved to aws_instance.servers["server2"]
    resource "aws_instance" "servers" {
        id                                   = "i-01c23ed97b1ab9be3"
        tags                                 = {}
        # (40 unchanged attributes hidden)
        # (9 unchanged blocks hidden)
    }

Plan: 0 to add, 0 to change, 0 to destroy.
```

The instance IDs stay the same, and `0 to add, 0 to destroy` confirms that no
instance is replaced.

### 4. Apply the move

```bash
terraform apply
```

Only the state is updated. The EC2 instances are not changed.

### 5. Check the result

```bash
terraform state list
# aws_instance.servers["server1"]
# aws_instance.servers["server2"]

terraform plan
# No changes. Your infrastructure matches the configuration.
```

Keyed addresses contain double quotes, so wrap them in single quotes in a
shell:

```bash
terraform state show 'aws_instance.servers["server1"]'
```

### 6. Clean up

```bash
terraform destroy
```

Both instances are billed while they run, so destroy them when done.

## Why `for_each` Instead of `count` Here

| | `count` ([`refactor_count`](../refactor_count/README.md)) | `for_each` (this project) |
| --- | --- | --- |
| Instance address | By index: `servers[0]`, `servers[1]` | By key: `servers["server1"]`, `servers["server2"]` |
| Different settings per instance | Needs lists indexed with `count.index` | Natural: `each.value` holds each instance's settings |
| Removing an instance | Removing a middle element shifts later indexes, and those instances get replaced | Remove the map entry. Only that instance is destroyed |
| Adding an instance | Increase `count` | Add a map entry, for example `"server3" = { ami = "...", type = "..." }` |

Because each instance is identified by a stable name, `for_each` is usually
the better choice when the instances are not identical.

## Possible Improvement: an Object Type

`map(map(string))` accepts any inner keys, so a typo such as `"tpye"` is only
found when `each.value["type"]` fails. An object type makes the expected
attributes explicit and is checked when the variable is read:

```hcl
variable "servers" {
  type = map(object({
    ami  = string
    type = string
  }))
  description = "Map with the properties of the instances"
}
```

The resource can then use `each.value.ami` and `each.value.type`. This does not
change any values, so the plan stays `No changes`.

## Keeping or Removing the `moved` Blocks

After the move has been applied, the `moved` blocks have nothing left to do in
this working directory. They can stay as a record of the change, or be removed.
Keep them while other states (environments, workspaces, team members) may still
contain the old addresses.

The CLI alternative, without a plan or a record in the code, is:

```bash
terraform state mv aws_instance.server1 'aws_instance.servers["server1"]'
terraform state mv aws_instance.server2 'aws_instance.servers["server2"]'
```

## Key Takeaways

- Replacing separate resource blocks with one `for_each` block changes the
  addresses from `<TYPE>.<NAME>` to `<TYPE>.<NAME>["<KEY>"]`. Without help,
  Terraform plans to destroy and recreate the resources.
- Add one `moved` block per instance, from the old address to the new keyed
  address. The key must match a key in the `for_each` map or set.
- `each.key` and `each.value` give each instance its name and settings. The
  values must stay the same as before the refactor.
- Check the plan for `has moved to` and `0 to add, 0 to destroy` before
  applying. The instance IDs stay the same.
- `for_each` identifies instances by stable keys, so adding or removing one
  instance does not affect the others.
