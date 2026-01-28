# Generate an ED25519 SSH key pair
resource "tls_private_key" "ssh_key" {
  algorithm = "ED25519"
}

# Write the private key to local disk
resource "local_file" "ssh_key" {
  content         = tls_private_key.ssh_key.private_key_openssh
  file_permission = "0600"
  filename        = "${path.module}/id_rsa"
}

# Not really needed but lets write the public key too
resource "local_file" "ssh_key_pub" {
  content         = tls_private_key.ssh_key.public_key_openssh
  file_permission = "0640"
  filename        = "${path.module}/id_rsa.pub"
}

# Create the ssh key in openstack
resource "openstack_compute_keypair_v2" "ssh-key" {
  name       = "${local.prefix}-sshkey"
  public_key = tls_private_key.ssh_key.public_key_openssh
}
