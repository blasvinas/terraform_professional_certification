resource "local_file" "file1" {
  content = templatefile("${path.module}/servers.tftpl", {
    servers = {
      server01 = "10.1.1.1"
      server02 = "10.1.1.2"
      server03 = "10.1.1.3"
    }
  })
  filename        = "${path.module}/servers1.conf"
  file_permission = "0644"
}

# Another way
resource "local_file" "file2" {
  content         = templatefile("${path.module}/servers.tftpl", { servers = var.servers })
  filename        = "${path.module}/servers2.conf"
  file_permission = "0644"
}
