# Combining Lists with `flatten` and `distinct`

This example demonstrates how to use the
[`flatten`](https://developer.hashicorp.com/terraform/language/functions/flatten)
and
[`distinct`](https://developer.hashicorp.com/terraform/language/functions/distinct)
functions, together with a `for` expression, to turn several lists into one
list of **unique** values.

The scenario: a map lists the software installed on each server. Several
servers run `java`. We want a single list of every piece of software used
anywhere, with each name only once:
`["web", "java", "postgres", "mysql"]`.

No providers or resources are used; the result is only returned as an output.

## Files

| File      | Purpose                                                                   |
| --------- | ------------------------------------------------------------------------- |
| `main.tf` | Defines the `servers` map as a local value and an output that combines its lists. |

## The Configuration

```hcl
locals {
  servers = {
    server01 = ["web", "java"]
    server02 = ["java", "postgres"]
    server03 = ["java", "mysql"]
  }
}

output "result" {
  value = distinct(flatten([for value in local.servers : value]))
}
```

### How it works

The expression is evaluated from the inside out, in three steps:

| Step | Expression                                              | Result                                                         |
| ---- | ------------------------------------------------------- | -------------------------------------------------------------- |
| 1    | `[for value in local.servers : value]`                  | `[["web", "java"], ["java", "postgres"], ["java", "mysql"]]`   |
| 2    | `flatten(...)`                                          | `["web", "java", "java", "postgres", "java", "mysql"]`         |
| 3    | `distinct(...)`                                         | `["web", "java", "postgres", "mysql"]`                         |

1. **`for` expression**: loops over the map and returns each server's list
   (`value`), giving a **list of lists**. With a single name, a `for` over a
   map gives only the values. With two names (`for key, value in ...`), the
   first one would be the key (the server name), which is not needed here.
2. **`flatten()`**: merges the nested lists into **one list** of 6 strings.
   `java` now appears three times.
3. **`distinct()`**: removes the duplicates, keeping the **first**
   occurrence of each value, in its original order.

## `flatten` and `distinct` in Detail

These results were tested in `terraform console`:

| Expression                                    | Result                       | Notes                                        |
| --------------------------------------------- | ---------------------------- | -------------------------------------------- |
| `flatten([["a", ["b", ["c"]]], [], "d"])`     | `["a", "b", "c", "d"]`       | Flattens **all** levels; empty lists vanish; single values are kept |
| `distinct(["b", "a", "b"])`                   | `["b", "a"]`                 | Keeps the first occurrence; order is kept    |
| `toset(["web", "java", "java", "postgres", "java", "mysql"])` | `["java", "mysql", "postgres", "web"]` | Also removes duplicates, but **sorts** the values and returns a set |

### `distinct` vs. `toset`

|                       | `distinct(list)`      | `toset(list)`              |
| --------------------- | --------------------- | -------------------------- |
| Removes duplicates    | Yes                   | Yes                        |
| Result type           | List                  | Set                        |
| Order                 | Kept (first occurrence wins) | Sorted              |
| Access by index       | Yes (`[0]`)           | No                         |
| Use with `for_each`   | No (convert to a set) | Yes                        |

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

result = tolist([
  "web",
  "java",
  "postgres",
  "mysql",
])
```

`tolist([...])` shows that `distinct()` returns a real list.

### 3. Read the output

```bash
terraform output -json result
# ["web","java","postgres","mysql"]
```

### 4. Experiment in the console

```bash
terraform console
```

Look at each step on its own:

```text
> [for value in local.servers : value]
> flatten([for value in local.servers : value])
> length(flatten([for value in local.servers : value]))
6
```

The same result can also be written in other ways:

| Expression                                           | Result                                    |
| ---------------------------------------------------- | ----------------------------------------- |
| `distinct(flatten(values(local.servers)))`           | `["web", "java", "postgres", "mysql"]` (`values()` returns the map's lists, no `for` needed) |
| `sort(distinct(flatten(values(local.servers))))`     | `["java", "mysql", "postgres", "web"]` (sorted alphabetically) |

The unique list can also be used to "turn the map around", listing the servers
that run each piece of software:

```text
> {for app in distinct(flatten(values(local.servers))) : app => [for s, apps in local.servers : s if contains(apps, app)]}
{
  "java"     = ["server01", "server02", "server03"]
  "mysql"    = ["server03"]
  "postgres" = ["server02"]
  "web"      = ["server01"]
}
```

Exit the console with `exit` or `Ctrl+D`.

## Notes

- **The order comes from the map keys.** A `for` expression over a map visits
  the keys in sorted order (`server01`, `server02`, `server03`), so the result
  order depends on the server names, not on the order in which they are
  written.

## Key Takeaways

- `flatten()` turns a list of lists (at any depth) into a single flat list.
- `distinct()` removes duplicate values from a list and keeps the order of
  the first occurrences.
- `toset()` also removes duplicates, but returns a sorted set without indexes.
- Read nested function calls from the inside out:
  `for` → `flatten()` → `distinct()`.
- `values(map)` is a shorter way to get all of a map's values as a list.
