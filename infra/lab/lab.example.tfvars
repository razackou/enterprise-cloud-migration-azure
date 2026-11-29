# Copy to lab.tfvars (ignored by Git) and replace all REPLACE values.
subscription_id     = "REPLACE"
resource_group_name = "rg-ecma-lab"
prefix              = "arklabunique"
owner               = "REPLACE"
sql_admin_name      = "REPLACE"
sql_admin_object_id = "REPLACE"
operator_object_id  = "REPLACE"

# Enable after validating VMware/host/VPN CIDRs and creating a public root cert.
enable_vpn           = false
vpn_root_certificate = ""
hub_cidr             = "10.60.0.0/16"
spoke_cidr           = "10.61.0.0/16"
vpn_client_cidr      = "172.29.240.0/24"
