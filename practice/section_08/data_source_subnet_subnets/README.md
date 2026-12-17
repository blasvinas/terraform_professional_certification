# Data Sources: `aws_subnets` and `aws_subnet`

This example shows how to look up existing subnets with two related data
sources:

- **`aws_subnets`** (plural) finds **all** subnets that match a filter and
  returns their **IDs** as a list.
- **`aws_subnet`** (singular) reads **one** subnet and returns **all its
  attributes**: VPC, CIDR block, availability zone, tags and more.

The configuration finds the subnets tagged `Env = Test`, takes the first ID,
and reads that subnet's details:

```
data.aws_subnets.subnets               data.aws_subnet.subnet
filter tag:Env = Test     ── ids[0] ──►  id = subnet-0d822cfc279442fb9
ids = ["subnet-0d82..."]                 vpc_id, cidr_block, availability_zone, tags, ...
```

No resources are created. The configuration only reads data.

## Project Layout

```
data_source_subnet_subnets/
├── main.tf                 # provider "aws" (us-east-1) + data "aws_subnets" + data "aws_subnet"
├── outputs.tf              # output "subnets" (list of IDs) + output "subnet" (all attributes)
├── versions.tf             # required_providers: hashicorp/aws >= 6.0
└── .terraform.lock.hcl     # dependency lock file (hashicorp/aws 6.75.0)
```

| File                  | Purpose                                                                                 |
| --------------------- | --------------------------------------------------------------------------------------- |
| `versions.tf`         | Declares the `hashicorp/aws` provider with a minimum version of `6.0`.                  |
| `main.tf`             | Configures the provider for `us-east-1`, finds subnets by tag, and reads the first one. |
| `outputs.tf`          | Outputs the list of matching subnet IDs and the attributes of the first subnet.         |
| `.terraform.lock.hcl` | Created by `terraform init`. Fixes the installed version of `hashicorp/aws` (`6.75.0`). |

There is no `terraform.tfstate` yet, because `terraform apply` has not been run.

## Concepts

### `aws_subnets` and `aws_subnet` compared

|                       | `aws_subnets` (plural)                        | `aws_subnet` (singular)                                   |
| --------------------- | --------------------------------------------- | --------------------------------------------------------- |
| Returns               | `ids`: a list of subnet IDs                   | One subnet with all its attributes                        |
| Matches               | Zero, one or many subnets                     | Exactly one subnet                                        |
| No match              | No error: `ids = []`                          | Error: `no matching EC2 Subnet found`                     |
| More than one match   | All IDs are returned                          | Error: `multiple EC2 Subnets matched`                     |
| Selection arguments   | `filter`, `tags`                              | `id`, `filter`, `tags`, `vpc_id`, `cidr_block`, `availability_zone`, `default_for_az`, `state`, ... |

The two are often used together. `aws_subnets` finds the IDs, and
`aws_subnet` reads the details of one. You can also loop over every ID:

```hcl
data "aws_subnet" "each" {
  for_each = toset(data.aws_subnets.subnets.ids)
  id       = each.value
}

output "cidr_blocks" {
  value = { for id, s in data.aws_subnet.each : id => s.cidr_block }
}
```

### Filters

A `filter` block uses the names and values of the EC2 `DescribeSubnets` API
(the same as `aws ec2 describe-subnets --filters`):

| Filter name                    | Example values                   |
| ------------------------------ | -------------------------------- |
| `tag:<KEY>`                    | `tag:Env` = `["Test"]`           |
| `tag-key`                      | `["Env"]` (any value)            |
| `vpc-id`                       | `["vpc-0c67c57877889268e"]`      |
| `availability-zone`            | `["us-east-1a", "us-east-1b"]`   |
| `default-for-az`               | `["true"]`                       |
| `map-public-ip-on-launch`      | `["true"]`                       |

- Several values in **one** filter are combined with **OR**.
- Several `filter` blocks are combined with **AND**.
- `values` are always strings, also for `true` / `false`.
- For tags, a shorter form also works: `tags = { Env = "Test" }`.

### The order of `ids`

`aws_subnets` does not guarantee the order of `ids`. With several matches,
`ids[0]` can be a different subnet on another run. Use `sort(...)[0]` for a
stable choice, or make the filter specific enough to match one subnet.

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
provider "aws" {
  region = "us-east-1"
}

data "aws_subnets" "subnets" {
  filter {
    name   = "tag:Env"
    values = ["Test"]
  }
}

data "aws_subnet" "subnet" {
  id = data.aws_subnets.subnets.ids[0]
}
```

- `aws_subnets.subnets` finds every subnet in `us-east-1` with the tag
  `Env = Test`, in any VPC.
- `aws_subnet.subnet` reads the first ID. The reference creates a dependency, so
  Terraform reads `aws_subnets` first.
- If no subnet has the tag, `ids` is empty and `ids[0]` fails:

  ```
  Error: Invalid index
    on main.tf line 13, in data "aws_subnet" "subnet":
    13:   id = data.aws_subnets.subnets.ids[0]
  The given key does not identify an element in this collection value: the
  collection has no elements.
  ```

  A `precondition` can give a clearer message:

  ```hcl
  data "aws_subnet" "subnet" {
    id = data.aws_subnets.subnets.ids[0]

    lifecycle {
      precondition {
        condition     = length(data.aws_subnets.subnets.ids) > 0
        error_message = "No subnet with tag Env = Test found in us-east-1."
      }
    }
  }
  ```

### `outputs.tf`

```hcl
output "subnets" {
  value = data.aws_subnets.subnets.ids
}

output "subnet" {
  value = data.aws_subnet.subnet.*
}
```

- `subnets` is the list of matching IDs.
- `subnet` uses the splat `.*` on a single object, which makes it a
  **one-element list** containing all attributes of the subnet. Use
  `data.aws_subnet.subnet` for the object, or for example
  `data.aws_subnet.subnet.cidr_block` for one attribute.

### Typical use

Subnet IDs found this way are passed to resources, so the configuration does not
hard-code IDs that differ between accounts and regions:

```hcl
resource "aws_instance" "web" {
  ami           = "ami-xxxxxxxxxxxxxxxxx"
  instance_type = "t3.micro"
  subnet_id     = data.aws_subnet.subnet.id
}
```

## Prerequisites

- Terraform installed (tested with `1.15.9`)
- AWS credentials with `ec2:DescribeSubnets` in `us-east-1`
- At least one subnet in `us-east-1` with the tag `Env = Test` (see below)

### Tag a subnet

This lab uses the default subnet in `us-east-1a`. Tag it with the AWS CLI:

```bash
# Find the default subnet in us-east-1a
aws ec2 describe-subnets --region us-east-1 \
  --filters Name=default-for-az,Values=true Name=availability-zone,Values=us-east-1a \
  --query 'Subnets[].SubnetId' --output text

# Add the tag
aws ec2 create-tags --region us-east-1 \
  --resources subnet-0d822cfc279442fb9 \
  --tags Key=Env,Value=Test

# Check which subnets have it
aws ec2 describe-subnets --region us-east-1 \
  --filters Name=tag:Env,Values=Test \
  --query 'Subnets[].[SubnetId,VpcId,CidrBlock,AvailabilityZone]' --output table
```

## Step-by-Step Process

### 1. Initialize

```bash
cd section_08/data_source_subnet_subnets
terraform init
```

Installs `hashicorp/aws` `6.75.0`, as recorded in `.terraform.lock.hcl`.

### 2. Plan

```bash
terraform plan
```

Both data sources are read in order, and only the outputs change:

```
data.aws_subnets.subnets: Reading...
data.aws_subnets.subnets: Read complete after 0s [id=us-east-1]
data.aws_subnet.subnet: Reading...
data.aws_subnet.subnet: Read complete after 1s [id=subnet-0d822cfc279442fb9]

Changes to Outputs:
  + subnet  = [
      + {
          + arn                        = "arn:aws:ec2:us-east-1:<ACCOUNT_ID>:subnet/subnet-0d822cfc279442fb9"
          + availability_zone          = "us-east-1a"
          + availability_zone_id       = "use1-az6"
          + available_ip_address_count = 4091
          + cidr_block                 = "172.31.32.0/20"
          + default_for_az             = true
          + id                         = "subnet-0d822cfc279442fb9"
          + map_public_ip_on_launch    = true
          + owner_id                   = "<ACCOUNT_ID>"
          + state                      = "available"
          + tags                       = {
              + Env = "Test"
            }
          + vpc_id                     = "vpc-0c67c57877889268e"
          # (other attributes not shown)
        },
    ]
  + subnets = [
      + "subnet-0d822cfc279442fb9",
    ]
```

`aws_subnets` has the region as its `id` (`us-east-1`). `aws_subnet` has the
subnet ID.

### 3. Apply and read the outputs

```bash
terraform apply
terraform output subnets
terraform output -json subnet | jq -r '.[0] | "\(.id) \(.vpc_id) \(.cidr_block) \(.availability_zone)"'
# subnet-0d822cfc279442fb9 vpc-0c67c57877889268e 172.31.32.0/20 us-east-1a
```

`apply` creates no resources. It stores the data and outputs in
`terraform.tfstate`.

### 4. (Optional) Change the matches

- Tag a second subnet with `Env = Test` and run `terraform plan`. `subnets` now
  has two IDs, and `subnet` shows whichever one is `ids[0]`.
- Remove the tag from all subnets
  (`aws ec2 delete-tags --resources <SUBNET_ID> --tags Key=Env`). `aws_subnets`
  returns an empty list, and `ids[0]` fails with `Invalid index`.

### 5. Clean up

```bash
terraform destroy
```

No AWS resources are deleted. The command only removes the data and outputs from
the state. To remove the lab tag as well:

```bash
aws ec2 delete-tags --region us-east-1 --resources subnet-0d822cfc279442fb9 --tags Key=Env
```

## Key Takeaways

- `aws_subnets` returns the `ids` of **all** matching subnets and does not fail
  when nothing matches (`ids = []`).
- `aws_subnet` returns **all attributes** of exactly **one** subnet, and fails on
  zero or several matches.
- Filters use the EC2 API names (`tag:<KEY>`, `vpc-id`, `availability-zone`,
  ...). Values in one filter are ORed, separate filters are ANDed.
- Combine them: find IDs with `aws_subnets`, then read details with `aws_subnet`
  (one ID, or `for_each` over all IDs).
- The order of `ids` is not guaranteed. Use `sort()` or a precise filter, and
  guard `ids[0]` against an empty list.
