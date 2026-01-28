# Uses clouds.yaml from ~/.config/openstack/clouds.yaml
# The "cloud" parameter specifies which cloud entry to use
provider "openstack" {
  cloud       = var.openstack_cloud
  use_octavia = true
}
