# Conditional Expressions in Terraform

This example demonstrates how to use a
[conditional expression](https://developer.hashicorp.com/terraform/language/expressions/conditionals)
(`condition ? true_value : false_value`) to choose a value based on a
condition.

The scenario: the size of an EC2 instance depends on the environment.
`development` and `stage` get a small `t3.micro`; every other environment (for
example `production`) gets a larger `t3.large`.

## Files

| File                  | Purpose                                                          |
| --------------------- | ---------------------------------------------------------------- |
| `versions.tf`         | Pins the AWS provider (`hashicorp/aws` `6.74.0`).                |
| `providers.tf`        | Configures the AWS provider for the `us-east-1` region.          |
| `variables.tf`        | Declares the `environment` and `ami_id` input variables.         |
| `terraform.tfvars`    | Sets `environment = "development"` and the AMI ID.               |
| `main.tf`             | Defines the `aws_instance` whose `instance_type` uses a conditional. |
| `.terraform.lock.hcl` | Dependency lock file created by `terraform init`.                |

## The Configuration

### `main.tf`

```hcl
resource "aws_instance" "server" {
  ami           = var.ami_id
  instance_type = var.environment == "development" || var.environment == "stage" ? "t3.micro" : "t3.large"
}
```

The conditional has three parts:

```text
var.environment == "development" || var.environment == "stage"   ?   "t3.micro"   :   "t3.large"
└───────────────────────── condition ─────────────────────────┘      └─ if true ─┘     └ if false ┘
```

- **Condition**: `==` compares two values; `||` means "or". The condition is
  `true` when the environment is `development` **or** `stage`.
- **`? "t3.micro"`**: the result when the condition is `true`.
- **`: "t3.large"`**: the result when the condition is `false`.

The `?` and `:` are evaluated last, so no parentheses are needed around the
condition. Adding them, `(a || b) ? x : y`, can still make it easier to read.

### `variables.tf` and `terraform.tfvars`

```hcl
variable "environment" {
  type        = string
  description = "Instance environment"
}

variable "ami_id" {

  type        = string
  description = "Instance ami"
}
```

```hcl
environment = "development"
ami_id      = "ami-000d209a4fc9822c4"
```

Terraform loads `terraform.tfvars` automatically.

## Results by Environment

These results come from `terraform plan -var environment=<value>`:

| `environment`  | Condition | `instance_type` |
| -------------- | --------- | --------------- |
| `development`  | `true`    | `t3.micro`      |
| `stage`        | `true`    | `t3.micro`      |
| `production`   | `false`   | `t3.large`      |
| `dev`          | `false`   | `t3.large`      |
| `Development`  | `false`   | `t3.large`      |

String comparison is exact and case-sensitive, so `dev` and `Development` do
not match and fall through to `t3.large` (see [Notes](#notes)).

## Operators for Conditions

| Operator        | Meaning                     | Example                                |
| --------------- | --------------------------- | -------------------------------------- |
| `==`, `!=`      | Equal, not equal            | `var.environment != "production"`      |
| `<`, `<=`, `>`, `>=` | Number comparison      | `var.server_count > 3`                 |
| `&&`            | And                         | `var.env == "prod" && var.ha`          |
| `\|\|`          | Or                          | `var.env == "dev" \|\| var.env == "stage"` |
| `!`             | Not                         | `!var.enabled`                         |

## Prerequisites

- Terraform installed
- An AWS account with credentials configured (for example `aws configure`, or
  the `AWS_PROFILE` / `AWS_ACCESS_KEY_ID` + `AWS_SECRET_ACCESS_KEY` environment
  variables)
- A default VPC in `us-east-1` (no subnet is set, so AWS uses the default VPC)

> **Cost:** `terraform apply` launches a real EC2 instance. A `t3.large` (any
> environment other than `development` or `stage`) costs considerably more than
> a `t3.micro`. The `plan` steps below do not create anything.

## Step-by-Step Process

### 1. Initialize the working directory

```bash
terraform init
```

### 2. Plan with the default environment

```bash
terraform plan
```

`terraform.tfvars` sets `environment = "development"`, so:

```text
      + instance_type = "t3.micro"
```

### 3. Plan with other environments

The `-var` option overrides the value from `terraform.tfvars`:

```bash
terraform plan -var environment=stage
#     + instance_type = "t3.micro"

terraform plan -var environment=production
#     + instance_type = "t3.large"
```

### 4. Apply and clean up (optional)

```bash
terraform apply
terraform destroy
```

## Other Ways to Write the Same Logic

These all return `"t3.micro"` for `development` (tested in `terraform console`):

```hcl
# Shorter condition with contains()
instance_type = contains(["development", "stage"], var.environment) ? "t3.micro" : "t3.large"

# A lookup table with a default; easy to extend with more environments
instance_type = lookup({
  development = "t3.micro"
  stage       = "t3.micro"
  production  = "t3.large"
}, var.environment, "t3.large")
```

## Common Uses of Conditionals

```hcl
# Create a resource only in some environments (with count)
count = var.environment == "production" ? 1 : 0

# Use a different number of instances
count = var.environment == "production" ? 3 : 1

# Leave an argument unset: null means "use the provider default"
key_name = var.environment == "production" ? "prod-key" : null
```

## Type Rules

Both results must have **compatible types**:

- `true ? "a" : 1` works: the number is converted to a string.
- `null` is allowed as either result.
- `true ? "a" : ["b"]` fails:

  ```text
  Error: Inconsistent conditional result types
  The true and false result expressions must have consistent types. The 'true'
  value is string, but the 'false' value is tuple.
  ```

## Notes

- **Unknown values get the large instance.** Any value other than exactly
  `development` or `stage` (including typos like `dev` or `Development`)
  silently results in a `t3.large`. A `validation` block on the variable would
  catch these mistakes:

  ```hcl
  validation {
    condition     = contains(["development", "stage", "production"], var.environment)
    error_message = "Environment must be development, stage or production."
  }
  ```

  See the [`input_variable_validation`](../input_variable_validation/README.md)
  example.
- **Blank line.** `variables.tf` has an empty line at the start of the
  `ami_id` block. It is harmless, but can be removed.
- **No `Name` tag.** The instance has no tags, so it shows without a name in
  the AWS Console. A tag such as `Name = "server-${var.environment}"` would make
  it easier to find.

## Key Takeaways

- `condition ? true_value : false_value` chooses between two values.
- Build conditions with comparison (`==`, `!=`, `<`, ...) and logical
  (`&&`, `||`, `!`) operators.
- String comparison is exact and case-sensitive.
- Both results must have compatible types; `null` can be used to leave an
  argument unset.
- `contains()` and `lookup()` are useful alternatives when a condition checks
  several values.
- Combine conditionals with `count` (`? 1 : 0`) to create resources only when
  needed.
