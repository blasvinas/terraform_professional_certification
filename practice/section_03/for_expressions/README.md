# `for` Expressions in Terraform

This example demonstrates how to use
[`for` expressions](https://developer.hashicorp.com/terraform/language/expressions/for)
to build new collections by transforming, filtering and reshaping existing
ones.

The scenario: a list of environment names is written with inconsistent
capitalization (`Development`, `STAGE`, `Production`), and a map links each
environment to an EC2 instance type. Five outputs show the main forms of the
`for` expression:

| Output               | Input          | Shows how to                                   | Result type |
| -------------------- | -------------- | ---------------------------------------------- | ----------- |
| `environments`       | list           | Transform every element                        | List        |
| `environments_index` | list           | Use the element's index                        | List        |
| `environments_map`  | list           | Build a map from a list                        | Map         |
| `non_prod_env`       | list           | Filter elements with `if`                      | List        |
| `instances`          | map            | Loop over a map's keys and values              | Map         |

## Files

| File               | Purpose                                                                  |
| ------------------ | ------------------------------------------------------------------------ |
| `variables.tf`     | Declares the `environments` (list) and `instances` (map) variables.      |
| `terraform.tfvars` | Sets the three environment names and the instance type per environment.  |
| `outputs.tf`       | Defines five outputs, each using a different form of `for` expression.   |

## The Configuration

### `variables.tf` and `terraform.tfvars`

```hcl
variable "environments" {
  type        = list(string)
  description = "List of environments"
}

variable "instances" {
  type        = map(string)
  description = "Instance type for each environment"
}
```

```hcl
environments = ["Development", "STAGE", "Production"]

instances = {
  dev   = "t3.micro"
  stage = "t3.small"
  prod  = "t3.large"
}
```

Terraform loads `terraform.tfvars` automatically.

### The parts of a `for` expression

```text
[  for env  in var.environments  :  lower(env)  ]
│  └─ name ┘   └─── input ────┘     └ result ┘  │
└──────────── [ ] = the result is a list ──────┘
```

- **`for env`**: a temporary name for the current element.
- **`in var.environments`**: the collection to loop over.
- **`: lower(env)`**: the value to produce for each element.
- **`[ ... ]`** produces a **list**; **`{ ... => ... }`** produces a **map**.

### Output 1: `environments`: transform every element

```hcl
output "environments" {
  value = [for env in var.environments : lower(env)]
}
```

`lower(env)` runs once for every element. The order of the list is kept:

| `env`         | `lower(env)`    |
| ------------- | --------------- |
| `Development` | `development`   |
| `STAGE`       | `stage`         |
| `Production`  | `production`    |

### Output 2: `environments_index`: use the index

```hcl
output "environments_index" {
  value = [for index, env in var.environments : "${index} = ${lower(env)}"]
}
```

With **two names**, the first one is the element's **index** (starting at `0`)
and the second one is the element. The result is:
`["0 = development", "1 = stage", "2 = production"]`.

### Output 3: `environments_map`: build a map from a list

```hcl
output "environments_map" {
  value = { for env in var.environments : env => lower(env) }
}
```

- **Curly braces** with **`key => value`** produce a map.
- Each element becomes one entry: the original name is the key, and the
  lowercase name is the value.
- The map is sorted by key. Uppercase letters sort before lowercase ones, so
  the order is `Development`, `Production`, `STAGE`.

The result:

```text
{
  "Development" = "development"
  "Production"  = "production"
  "STAGE"       = "stage"
}
```

### Output 4: `non_prod_env`: filter with `if`

```hcl
output "non_prod_env" {
  value = [for env in var.environments : env if lower(env) != "production"]
}
```

- **`if condition`** at the end keeps only the elements for which the condition
  is `true`.
- `lower(env)` is used in the condition, so the check works regardless of
  capitalization.
- The **result** is the original `env`, so the capitalization is kept:
  `["Development", "STAGE"]`.

### Output 5: `instances`: loop over a map

```hcl
output "instances" {
  value = { for k, v in var.instances : k => v }
}
```

- With a **map** as input, the two names are the **key** (`k`) and the
  **value** (`v`).
- `k => v` keeps every key and value as they are, so the result has the same
  content as `var.instances`. It shows the basic form; changing either side
  transforms the map (see [step 4](#4-try-other-for-expressions-in-the-console)).

## Prerequisites

- Terraform installed

No providers, network access, or cloud credentials are required.

## Step-by-Step Process

### 1. Initialize the working directory

```bash
terraform init
```

### 2. Apply the configuration

```bash
terraform apply
```

No infrastructure is created; only the outputs are saved in the state. Outputs
are listed in alphabetical order:

```text
Outputs:

environments = [
  "development",
  "stage",
  "production",
]
environments_index = [
  "0 = development",
  "1 = stage",
  "2 = production",
]
environments_map = {
  "Development" = "development"
  "Production" = "production"
  "STAGE" = "stage"
}
instances = {
  "dev" = "t3.micro"
  "prod" = "t3.large"
  "stage" = "t3.small"
}
non_prod_env = [
  "Development",
  "STAGE",
]
```

Notice that the **lists** keep the input order, while the **maps** are sorted
by key (`dev`, `prod`, `stage`).

### 3. Read the outputs

```bash
terraform output non_prod_env
terraform output -json instances
# {"dev":"t3.micro","prod":"t3.large","stage":"t3.small"}
```

### 4. Try other `for` expressions in the console

```bash
terraform console
```

#### More ways to use the map

| Expression                                                    | Result                                                  |
| ------------------------------------------------------------- | ------------------------------------------------------- |
| `{ for k, v in var.instances : k => upper(v) }`               | `{dev = "T3.MICRO", prod = "T3.LARGE", stage = "T3.SMALL"}` |
| `{ for k, v in var.instances : k => v if v != "t3.large" }`   | `{dev = "t3.micro", stage = "t3.small"}`                |
| `{ for k, v in var.instances : v => k }`                      | `{"t3.large" = "prod", "t3.micro" = "dev", "t3.small" = "stage"}` (keys and values swapped) |
| `[ for k, v in var.instances : "${k} uses ${v}" ]`            | `["dev uses t3.micro", "prod uses t3.large", "stage uses t3.small"]` |
| `[ for v in var.instances : v ]`                              | `["t3.micro", "t3.large", "t3.small"]` (one name = the values) |

A `for` expression over a map can produce either a list (`[ ... ]`) or a map
(`{ ... }`).

#### More ways to use the list

| Expression                                                         | Result                                         |
| ------------------------------------------------------------------ | ---------------------------------------------- |
| `[for env in var.environments : upper(env)]`                       | `["DEVELOPMENT", "STAGE", "PRODUCTION"]`       |
| `{for env in var.environments : lower(env) => length(env)}`        | `{development = 11, production = 10, stage = 5}` |
| `toset([for env in var.environments : lower(env)])`                | A set: `["development", "production", "stage"]` |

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

| Form                                           | Result                                | Used in            |
| ---------------------------------------------- | ------------------------------------- | ------------------ |
| `[for x in coll : value]`                      | List                                  | `environments`     |
| `[for i, x in list : value]`                   | List, with the index `i`              | `environments_index` |
| `{for x in coll : key => value}`               | Map                                   | `environments_map` |
| `[for x in coll : value if condition]`         | List with only matching elements      | `non_prod_env`     |
| `{for k, v in map : key => value}`             | Map, from a map's keys and values     | `instances`        |
| `[for k, v in map : value]`                    | List, from a map's keys and values    |                    |
| `{for x in coll : key => value...}`            | Map of lists (groups duplicate keys)  |                    |

## `for` Expressions vs. `for_each`

They have similar names but different jobs:

|               | `for` expression                       | `for_each` meta-argument                  |
| ------------- | -------------------------------------- | ----------------------------------------- |
| What it does  | Builds a new **value** (list or map)   | Creates **multiple resources** or blocks  |
| Where         | Anywhere an expression is allowed      | In a `resource`, `data`, or `module` block |
| Example       | `[for s in var.x : upper(s)]`          | `for_each = toset(var.x)`                 |

They are often combined. For example, `var.instances` could create one
instance per environment with
`for_each = var.instances` and `instance_type = each.value`.

## Key Takeaways

- A `for` expression creates a new collection from an existing one.
- `[ ... ]` produces a list; `{ ... => ... }` produces a map.
- Over a list, two names give the **index** and the element; over a map, they
  give the **key** and the value.
- Add `if condition` at the end to filter elements.
- Map keys must be unique; add `...` to group values with the same key.
- Lists keep their order; maps and sets are sorted.
