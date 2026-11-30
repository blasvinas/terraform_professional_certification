# Nested `for` Expressions in Terraform

This example demonstrates how to put one
[`for` expression](https://developer.hashicorp.com/terraform/language/expressions/for)
**inside** another to combine every element of one list with every element of
a second list.

The scenario: there are two lists, `[1, 2, 3]` and `["a", "b", "c"]`. A nested
`for` expression pairs each number with each letter (`"1,a"`, `"1,b"`, ...),
producing all 9 combinations. No providers or resources are used; the result
is only returned as an output.

## Files

| File      | Purpose                                                                 |
| --------- | ----------------------------------------------------------------------- |
| `main.tf` | Defines the two lists as local values and an output with a nested `for` expression. |

## The Configuration

```hcl
locals {
  list1 = [1, 2, 3]
  list2 = ["a", "b", "c"]
}

output "result" {
  value = [for number in local.list1 : [for letter in local.list2 : "${number},${letter}"]]
}
```

### How it works

The expression has an **outer** and an **inner** `for`:

```text
[for number in local.list1 : [for letter in local.list2 : "${number},${letter}"]]
│                            └──────────────── inner for ─────────────────────┘│
└───────────────────────────────── outer for ──────────────────────────────────┘
```

1. The **outer** `for` loops over `list1`. For each `number`, it produces one
   element: the result of the inner `for`.
2. The **inner** `for` loops over `list2`. For each `letter`, it produces the
   string `"${number},${letter}"`. It can use `number` from the outer loop.
3. Each inner `for` returns a list of 3 strings, so the result is a **list of
   3 lists**: one inner list per number.

| `number` (outer) | Inner `for` result         |
| ---------------- | -------------------------- |
| `1`              | `["1,a", "1,b", "1,c"]`    |
| `2`              | `["2,a", "2,b", "2,c"]`    |
| `3`              | `["3,a", "3,b", "3,c"]`    |

The inner `for` runs once per outer element, so there are 3 × 3 = 9
combinations in total.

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

No infrastructure is created; only the output is saved in the state:

```text
Outputs:

result = [
  [
    "1,a",
    "1,b",
    "1,c",
  ],
  [
    "2,a",
    "2,b",
    "2,c",
  ],
  [
    "3,a",
    "3,b",
    "3,c",
  ],
]
```

### 3. Read the output

```bash
terraform output -json result
# [["1,a","1,b","1,c"],["2,a","2,b","2,c"],["3,a","3,b","3,c"]]
```

### 4. Experiment in the console

```bash
terraform console
```

#### Access one combination

The result is a list of lists, so it needs two indexes: the first selects the
number's list and the second selects the letter:

```text
> [for number in local.list1 : [for letter in local.list2 : "${number},${letter}"]][1][2]
"2,c"
```

#### Flatten into a single list

`flatten()` turns the list of lists into one list of 9 strings:

```text
> flatten([for number in local.list1 : [for letter in local.list2 : "${number},${letter}"]])
["1,a", "1,b", "1,c", "2,a", "2,b", "2,c", "3,a", "3,b", "3,c"]
```

#### Build a map instead of a list

Curly braces on the outer `for` produce a map, keyed by number:

```text
> {for number in local.list1 : number => [for letter in local.list2 : "${number}${letter}"]}
{
  "1" = ["1a", "1b", "1c"]
  "2" = ["2a", "2b", "2c"]
  "3" = ["3a", "3b", "3c"]
}
```

Map keys are always strings, so the numbers become `"1"`, `"2"`, `"3"`.

#### Filter: where you put `if` matters

`if` on the **outer** `for` removes the whole inner list:

```text
> [for number in local.list1 : [for letter in local.list2 : "${number},${letter}"] if number != 2]
[["1,a", "1,b", "1,c"], ["3,a", "3,b", "3,c"]]
```

`if` on the **inner** `for` only empties the inner list, so an empty list is
left in its place:

```text
> [for number in local.list1 : [for letter in local.list2 : "${number},${letter}" if number != 2]]
[["1,a", "1,b", "1,c"], [], ["3,a", "3,b", "3,c"]]
```

#### Use `setproduct()` instead

`setproduct()` builds all combinations of two (or more) lists directly. Each
combination is a list such as `[1, "a"]`:

```text
> [for pair in setproduct(local.list1, local.list2) : "${pair[0]},${pair[1]}"]
["1,a", "1,b", "1,c", "2,a", "2,b", "2,c", "3,a", "3,b", "3,c"]
```

This gives the same result as `flatten()` with a nested `for`, in a single
loop.

Exit the console with `exit` or `Ctrl+D`.

## Real-World Use

Nested `for` expressions are commonly used to create one resource per
combination of two lists, for example one subnet per network and availability
zone. Because `for_each` needs a flat map, the result is flattened and turned
into a map with a unique key:

```hcl
locals {
  networks = ["app", "db"]
  zones    = ["us-east-1a", "us-east-1b"]

  subnets = flatten([
    for network in local.networks : [
      for zone in local.zones : {
        key     = "${network}-${zone}"
        network = network
        zone    = zone
      }
    ]
  ])
}

resource "aws_subnet" "this" {
  for_each          = { for s in local.subnets : s.key => s }
  availability_zone = each.value.zone
  # ...
}
```

This creates 4 subnets: `app-us-east-1a`, `app-us-east-1b`, `db-us-east-1a`
and `db-us-east-1b`. (This snippet is an illustration; it is not part of this
example.)

## Key Takeaways

- A `for` expression can contain another `for` expression; the inner one can
  use the outer one's variable.
- The inner `for` runs once for every element of the outer `for`, so two
  lists of 3 give 3 × 3 = 9 combinations.
- Nesting `[...]` inside `[...]` produces a list of lists; use two indexes to
  read one value, or `flatten()` to get a single list.
- Put `if` on the outer `for` to drop whole groups, or on the inner `for` to
  filter inside each group.
- `setproduct()` is a shorter way to get all combinations of several lists.
- Flatten nested results and convert them to a map with unique keys to use
  them with `for_each`.
