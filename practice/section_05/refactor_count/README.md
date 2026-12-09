# Refactoring Two Resource Blocks into One with `count` and `moved`

This example shows how to replace **two separate resource blocks** with **one
resource block that uses `count`**, without destroying and recreating the
existing EC2 instances.

Two instances were first created by `aws_instance.server1` and
`aws_instance.server2`. The configuration was then changed to a single
`aws_instance.servers` block with `count = 2`, and two
[`moved` blocks](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring)
tell Terraform which existing instance becomes which `count` index.

## The Problem

Terraform tracks every resource instance by its **address** in the state.
Changing from separate blocks to `count` changes the addresses:

| Before                 | After                     |
| ---------------------- | ------------------------- |
| `aws_instance.server1` | `aws_instance.servers[0]` |
| `aws_instance.server2` | `aws_instance.servers[1]` |

Without extra information, Terraform sees two resources removed from the
configuration and two new ones added. Without the `moved` blocks, the plan is:

```
  # aws_instance.server1 will be destroyed
  # (because aws_instance.server1 is not in configuration)
  # aws_instance.server2 will be destroyed
  # (because aws_instance.server2 is not in configuration)
  # aws_instance.servers[0] will be created
  # aws_instance.servers[1] will be created

Plan: 2 to add, 0 to change, 2 to destroy.
```

That would terminate both servers (and lose anything on them, their IP
addresses and instance IDs) and launch two new ones. The `moved` blocks avoid
this by telling Terraform that the old and new addresses are the same objects.

## Files

| File                       | Purpose                                                                                  |
| -------------------------- | ---------------------------------------------------------------------------------------- |
| `versions.tf`              | Requires `hashicorp/aws` `>= 6.0`. The lock file fixes the installed version (`6.75.0`). |
| `main.tf`                  | The `aws` provider (`us-east-1`), the original two resources (commented out), the new `count` resource and the two `moved` blocks. |
| `variables.tf`             | Required inputs `ami_id` and `instance_type`.                                            |
| `terraform.tfvars`         | `ami_id = "ami-03131b864b200af53"`, `instance_type = "t3.micro"`.                        |
| `terraform.tfstate`        | Local state.                                                                             |
| `terraform.tfstate.backup` | Previous state. It shows the instances at `aws_instance.servers[0]` and `aws_instance.servers[1]` after the move. |
| `.terraform.lock.hcl`      | Dependency lock file.                                                                    |

## The Configuration

### Step A: the original configuration (two resource blocks)

```hcl
resource "aws_instance" "server1" {
  ami           = var.ami_id
  instance_type = var.instance_type
}

resource "aws_instance" "server2" {
  ami           = var.ami_id
  instance_type = var.instance_type
}
```

Two blocks with identical arguments. This is the duplication that `count`
removes.

### Step B: the refactored configuration (current `main.tf`)

```hcl
resource "aws_instance" "servers" {
  count         = 2
  ami           = var.ami_id
  instance_type = var.instance_type
}

moved {
  from = aws_instance.server1
  to   = aws_instance.servers[0]
}

moved {
  from = aws_instance.server2
  to   = aws_instance.servers[1]
}
```

- `count = 2` creates two instances from one block, addressed by index:
  `aws_instance.servers[0]` and `aws_instance.servers[1]`.
- Each `moved` block maps one old address to one new **indexed** address. One
  `moved` block is needed per instance.
- The new block must produce the **same settings** as the old blocks (same
  `ami` and `instance_type`). Otherwise the plan shows updates, or even a
  replacement (a different `ami` forces a new instance), after the move.
- The old resource blocks must be removed (here commented out). A `moved`
  block cannot point `from` an address that still exists in the configuration.

### Variables

| Name            | Type     | Description            | Value in `terraform.tfvars` |
| --------------- | -------- | ---------------------- | --------------------------- |
| `ami_id`        | `string` | AMI ID of the instance | `"ami-03131b864b200af53"`   |
| `instance_type` | `string` | Type of the instance   | `"t3.micro"`                |

## Prerequisites

- Terraform `1.1` or newer (`moved` blocks were added in 1.1). Tested with
  `1.15.9`.
- AWS credentials that can create, describe and terminate EC2 instances in
  `us-east-1`
- A default VPC in `us-east-1`. The AMI must exist in `us-east-1`.

## Step-by-Step Process

### 1. Create the instances with two resource blocks

Use the Step A configuration in `main.tf` (both blocks active, no `count`
resource and no `moved` blocks), then:

```bash
terraform init
terraform apply
terraform state list
# aws_instance.server1
# aws_instance.server2
```

### 2. Refactor to `count`

Change `main.tf` to the Step B configuration: comment out `server1` and
`server2`, add `aws_instance.servers` with `count = 2`, and add the two `moved`
blocks.

### 3. Plan: the instances are moved, not replaced

```bash
terraform plan
```

```
  # aws_instance.server1 has moved to aws_instance.servers[0]
    resource "aws_instance" "servers" {
        id                                   = "i-046e1fa90a29b02ff"
        tags                                 = {}
        # (40 unchanged attributes hidden)
        # (9 unchanged blocks hidden)
    }

  # aws_instance.server2 has moved to aws_instance.servers[1]
    resource "aws_instance" "servers" {
        id                                   = "i-0c6d9351120792223"
        tags                                 = {}
        # (40 unchanged attributes hidden)
        # (9 unchanged blocks hidden)
    }

Plan: 0 to add, 0 to change, 0 to destroy.
```

The instance IDs stay the same, and `0 to add, 0 to destroy` confirms that no
instance is replaced. Compare with the plan without the `moved` blocks in
[The Problem](#the-problem): `2 to add, 0 to change, 2 to destroy`.

### 4. Apply the move

```bash
terraform apply
```

Only the state is updated. The EC2 instances are not changed.

### 5. Check the result

```bash
terraform state list
# aws_instance.servers[0]
# aws_instance.servers[1]

terraform plan
# No changes. Your infrastructure matches the configuration.
```

Note the quotes when using an indexed address in a shell:

```bash
terraform state show 'aws_instance.servers[0]'
```

### 6. Clean up

```bash
terraform destroy
```

Both instances are billed while they run, so destroy them when done.

## Things to Know About `count`

- Instances are identified by **position**. Lowering `count` removes the
  highest indexes. Removing an element from the middle of a list used with
  `count` shifts the following indexes, and Terraform replaces those instances.
  When instances have distinct identities (names, settings), `for_each` with a
  map or set is usually safer. Refactoring to `for_each` works the same way,
  with string keys (see [`refactor_for_each`](../refactor_for_each/README.md)):

  ```hcl
  moved {
    from = aws_instance.server1
    to   = aws_instance.servers["server1"]
  }
  ```

- `count.index` gives each instance its index, for example
  `tags = { Name = "server-${count.index}" }`. Adding such a tag after the move
  is an in-place update, not a replacement.
- Changing `count` from 2 to 3 later only adds `aws_instance.servers[2]`. The
  existing instances are unchanged.

## Keeping or Removing the `moved` Blocks

After the move has been applied, the `moved` blocks have nothing left to do in
this working directory. They can stay as a record of the change, or be removed.
Keep them while other states (environments, workspaces, team members) may still
contain the old addresses, otherwise those states would plan to destroy and
recreate the instances.

The CLI alternative, without a plan or a record in the code, is:

```bash
terraform state mv aws_instance.server1 'aws_instance.servers[0]'
terraform state mv aws_instance.server2 'aws_instance.servers[1]'
```

## Key Takeaways

- Replacing separate resource blocks with one `count` block changes the
  addresses from `<TYPE>.<NAME>` to `<TYPE>.<NAME>[<INDEX>]`. Without help,
  Terraform plans to destroy and recreate the resources.
- Add one `moved` block per instance, from the old address to the new indexed
  address (`aws_instance.servers[0]`, `[1]`, ...).
- The new block must keep the same settings as the old blocks.
- Check the plan for `has moved to` and `0 to add, 0 to destroy` before
  applying. The instance IDs stay the same.
- `count` identifies instances by index. For instances with their own
  identity, consider `for_each`, with `moved` blocks to string keys.
