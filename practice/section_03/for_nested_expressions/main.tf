locals {
  list1 = [1, 2, 3]
  list2 = ["a", "b", "c"]
}

output "result" {
  value = [for number in local.list1 : [for letter in local.list2 : "${number},${letter}"]]
}
