# `for` Expressions in Terraform

This example demonstrates how to use a
[`for` expression](https://developer.hashicorp.com/terraform/language/expressions/for)
to build a new collection by transforming each element of an existing one.

The scenario: a list of environment names is written with inconsistent
capitalization (`Development`, `STAGE`, `Production`). A `for` expression runs
`lower()` on every element, producing a clean list:
`["development", "stage", "production"]`.

## Files

| File                  | Purpose                                                              |
| --------------------- | -------------------------------------------------------------------- |
| `versions.tf`         | Pins the AWS provider (`hashicorp/aws` `6.74.0`).                    |
| `providers.tf`        | Configures the AWS provider for the `us-east-1` region.              |
| `variables.tf`        | Declares the `environments` variable of type `list(string)`.         |
| `terraform.tfvars`    | Sets `environments` to three names with mixed capitalization.        |
| `outputs.tf`          | Outputs the list converted to lowercase with a `for` expression.     |
| `.terraform.lock.hcl` | Dependency lock file created by `terraform init`.                    |

## The Configuration

### `variables.tf` and `terraform.tfvars`

```hcl
variable "environments" {
  type        = list(string)
  description = "List of environments"
}
```

```hcl
environments = ["Development", "STAGE", "Production"]
```

Terraform loads `terraform.tfvars` automatically.

### `outputs.tf`

```hcl
output "environments" {
  value = [for env in var.environments : lower(env)]
}
```

The `for` expression has four parts:

```text
[  for env  in var.environments  :  lower(env)  ]
│  └─ name ┘   └─── input ────┘     └ result ┘  │
└──────────── [ ] = the result is a list ──────┘
```

- **`for env`**: a temporary name for the current element.
- **`in var.environments`**: the collection to loop over.
- **`: lower(env)`**: the value to produce for each element.
- **`[ ... ]`**: square brackets produce a **list** (or tuple). Curly braces
  `{ ... }` would produce a map (or object).

Terraform runs `lower(env)` once for every element:

| `env`         | `lower(env)`    |
| ------------- | --------------- |
| `Development` | `development`   |
| `STAGE`       | `stage`         |
| `Production`  | `production`    |

## Prerequisites

- Terraform installed
- Network access to the Terraform Registry (for `terraform init`)

No resources are created, so no cloud credentials are needed. The AWS provider
is declared in `versions.tf` and `providers.tf`, but nothing uses it (see
[Notes](#notes)).

## Step-by-Step Process

### 1. Initialize the working directory

```bash
terraform init
```

### 2. Apply the configuration

```bash
terraform apply
```

No infrastructure is created; only the output is saved in the state:

```text
Apply complete! Resources: 0 added, 0 changed, 0 destroyed.

Outputs:

environments = [
  "development",
  "stage",
  "production",
]
```

The order of the input list is kept.

### 3. Read the output

```bash
terraform output -json environments
# ["development","stage","production"]
```

### 4. Try other `for` expressions in the console

```bash
terraform console
```

#### Produce a list: `[for ... : value]`

| Expression                                                         | Result                                         |
| ------------------------------------------------------------------ | ---------------------------------------------- |
| `[for env in var.environments : upper(env)]`                       | `["DEVELOPMENT", "STAGE", "PRODUCTION"]`       |
| `[for i, env in var.environments : "${i}: ${lower(env)}"]`         | `["0: development", "1: stage", "2: production"]` |
| `[for env in var.environments : lower(env) if lower(env) != "stage"]` | `["development", "production"]`             |
| `toset([for env in var.environments : lower(env)])`                | A set: `["development", "production", "stage"]` |

- **Two names (`i, env`)**: for a list, the first is the **index** and the
  second is the element.
- **`if ...`**: keeps only the elements for which the condition is `true`.

#### Produce a map: `{for ... : key => value}`

| Expression                                                         | Result                                         |
| ------------------------------------------------------------------ | ---------------------------------------------- |
| `{for env in var.environments : lower(env) => upper(env)}`         | `{development = "DEVELOPMENT", production = "PRODUCTION", stage = "STAGE"}` |
| `{for env in var.environments : lower(env) => length(env)}`        | `{development = 11, production = 10, stage = 5}` |

- **`key => value`**: each element produces one map entry.
- The resulting map is sorted by key.

#### Loop over a map

```text
> [for k, v in {a = 1, b = 2} : "${k}=${v}"]
["a=1", "b=2"]
```

For a map, the two names are the **key** and the **value**.

#### Duplicate keys and grouping

Every key in a map must be unique. If two elements produce the same key,
Terraform fails. For example, with `["Development", "DEV", "Production"]` and
the key `lower(substr(env, 0, 3))`:

```text
> {for env in var.e : lower(substr(env, 0, 3)) => env}
Error: Duplicate object key
Two different items produced the key "dev" in this 'for' expression. If
duplicates are expected, use the ellipsis (...) after the value expression to
enable grouping by key.
```

Adding `...` after the value groups the values for each key into a list:

```text
> {for env in var.e : lower(substr(env, 0, 3)) => env...}
{
  "dev" = ["Development", "DEV"]
  "pro" = ["Production"]
}
```

Exit the console with `exit` or `Ctrl+D`.

## `for` Expression Syntax Summary

| Form                                           | Result                                |
| ---------------------------------------------- | ------------------------------------- |
| `[for x in coll : value]`                      | List                                  |
| `[for i, x in list : value]`                   | List, with the index `i`              |
| `[for k, v in map : value]`                    | List, from a map's keys and values    |
| `{for x in coll : key => value}`               | Map                                   |
| `{for x in coll : key => value...}`            | Map of lists (groups duplicate keys)  |
| `[for x in coll : value if condition]`         | List with only matching elements      |

## `for` Expressions vs. `for_each`

They have similar names but different jobs:

|               | `for` expression                       | `for_each` meta-argument                  |
| ------------- | -------------------------------------- | ----------------------------------------- |
| What it does  | Builds a new **value** (list or map)   | Creates **multiple resources** or blocks  |
| Where         | Anywhere an expression is allowed      | In a `resource`, `data`, or `module` block |
| Example       | `[for s in var.x : upper(s)]`          | `for_each = toset(var.x)`                 |

They are often combined, for example
`for_each = { for s in var.servers : s.name => s }`.

## Notes

- **The AWS provider is not used.** `versions.tf` and `providers.tf` declare the
  AWS provider, but there are no AWS resources. `terraform init` still
  downloads it. The two files can be removed; the example works the same
  without them.

## Key Takeaways

- A `for` expression creates a new collection from an existing one.
- `[ ... ]` produces a list; `{ ... => ... }` produces a map.
- Use two names (`i, x` or `k, v`) to get the index or key as well as the
  value.
- Add `if condition` to filter elements.
- Map keys must be unique; add `...` to group values with the same key.
- The order of a list is kept; maps and sets are sorted.
